using Test, Serialization
include("../../src/lw/LW.jl")
const D=LW.D

@testset "seen during another pickup, remembered on the next comparison" begin
    m=LW.mb_map_state("d")
    loop=LW.BasicLoop("d";probabilistic=true)
    state=m["acquisition"]=LW.acquisition_state()
    state["choice"]=D("method"=>"pickup:474","technique"=>"pickup","ref"=>474,
        "seconds"=>300.,"selected_us"=>0,"uncertainty"=>1.)
    LW.acquisition_result!(m,"pickup",474,300.,1.,false;now=0)
    state["known_sources"]=Dict(100=>true) # No spatial evidence in an old save.
    receipt=D("after_us"=>1_000_000,"action"=>"walk","forward"=>2.,"right"=>0.,"yaw"=>90.)
    LW.mb_search_frontier_step!(m,receipt,D())
    shell=D("ref"=>522,"appearance"=>"ridged_shell","forward"=>5.,"right"=>0.,"distance"=>5.)
    fish=merge(shell,D("ref"=>523,"acquisition"=>"fishing"))
    @test isempty(LW.acquisition_targets!(m,[shell,fish],loop,1_000_000))
    @test state["choice"]["ref"]==474 && state["active"]["site"]==474
    @test isempty(state["records"]) && isempty(state["trials"])
    @test !haskey(state["sites"],"pickup:522") && isempty(m["chunks"])
    @test collect(LW.food_sighting_refs(m))==[522]
    @test isempty(LW.food_sighting_refs(LW.mb_map_state("other")))
    seen=state["sightings"][522]
    @test [seen["right"],seen["forward"]]≈[5.,2.]
    @test !haskey(seen,"stock") && !haskey(seen,"reward")
    @test isempty(LW.food_goal_sources(m,[shell]))
    @test LW.food_sighting_grid(m)["after_us"]==1_000_000
    LW.acquisition_targets!(m,[shell],loop,1_000_000)
    LW.acquisition_finish!(m,"interrupted","parent_purpose_changed")
    io=IOBuffer();serialize(io,m);seekstart(io)
    m=deserialize(io);state=m["acquisition"]
    LW.mb_search_frontier_step!(m,merge(receipt,D("after_us"=>2_000_000,"yaw"=>-90.)),D())
    @test isempty(LW.acquisition_targets!(m,Any[],loop,2_000_000))
    record=only(state["records"]);rows=record["candidates"]
    @test [r["method"] for r in rows]==["pickup:522","explore"]
    @test all(>(0),record["probabilities"])
    candidate=first(rows)
    @test candidate["source"]=="memory" && candidate["evidence"]=="sighting"
    @test candidate["seconds"]>candidate["acquire_seconds"] # Includes cooking.
    @test candidate["observed_us"]==1_000_000
    @test isempty(state["choice"]["observed_keys"])
    # Isolate navigation given the sighting branch, independent of RNG.
    state["choice"]=merge(copy(candidate),D("selected_us"=>2_000_000))
    @test LW.mb_daily_evidence(m,D(),80.,0.,2_000_000)["source"]=="sighting"
    move=D("energy"=>D("rows"=>[D("ref"=>string(i-1),"cost"=>1.) for i in eachindex(LW.ANGLES)]))
    opts=LW.search_candidates(move,nothing,loop)
    # Same feasible row, different perceived bearings. No extra sighting credit
    # for a route that already carries evidence for the selected source.
    raw=only(p for p in opts if p["method"]=="step_90")
    base=raw["priority"]
    cue=merge(raw,D("method"=>"cue:sky:ochre:6","cue_kind"=>"sky","steering_angle"=>90.))
    offset_cue=merge(cue,D("method"=>"cue:light:dim:5","cue_kind"=>"light","steering_angle"=>75.))
    away=merge(only(p for p in opts if p["method"]=="step_-90"),
               D("method"=>"cue:light:dim:-6","cue_kind"=>"light","steering_angle"=>-90.))
    legacy=merge(raw,D("method"=>"light:6","landmark_color"=>nothing,"route"=>nothing,"steering_angle"=>90.))
    linked=merge(cue,D("method"=>"cue:shape:ochre:6","cue_kind"=>"shape","mb_goal_cue"=>D("goal"=>"food")))
    unrelated=merge(raw,D("method"=>"social_approach","social_peer"=>"b"))
    append!(opts,[cue,offset_cue,away,legacy,linked,unrelated])
    LW.food_sighting_project!(m,opts)
    step=argmax(p->p["priority"],filter(p->startswith(p["method"],"step_"),opts))
    @test LW.ANGLES[step["direction"]+1]==90
    @test cue["priority"]≈step["priority"] && legacy["priority"]≈step["priority"]
    @test away["priority"]<base<offset_cue["priority"]<cue["priority"]
    @test linked["priority"]==unrelated["priority"]==base
    @test step["priority"]≈base+LW.FOOD_SIGHTING_RULES.confidence
    @test all(p->p["question"]=="target_observed" && !haskey(p,"food_ref"),opts)
    @test !LW.mb_food_site_empty(m,522)
    LW.mb_search_resistance_observe!(m,D("empty_food_sites"=>[522]),D(),nothing,3_000_000)
    @test LW.mb_food_site_empty(m,522) && LW.selected_food_sighting(m)!==nothing # Can recheck.
    @test LW.mb_daily_evidence(m,D(),80.,0.,3_000_000)["mode"]=="unknown_food"
    LW.acquisition_targets!(m,Any[],loop,3_000_000)
    @test last(state["records"])["review_reason"]=="contradicted"
    @test first(last(state["records"])["candidates"])["priority"]<candidate["priority"]
    LW.mb_search_resistance_observe!(m,D("visible"=>[shell]),D(),nothing,4_000_000)
    @test !LW.mb_food_site_empty(m,522)
    m["chunks"]["success"]=D("goal"=>"food","food_ref"=>522,"successes"=>1,"reward"=>1.,"misses"=>0)
    @test !haskey(only(LW.food_goal_sources(m,Any[])),"sighting")
end

@testset "viewpoint recall uses real edges without inventing harvest or food nodes" begin
    m=LW.mb_map_state("d")
    for k in ("start","coast")
        m["nodes"][k]=D("food"=>false,"home"=>false)
    end
    m["current"]=(key="coast",);m["current_us"]=0
    v=D("ref"=>7,"forward"=>8.,"right"=>0.,"distance"=>8.,"appearance"=>"ridged_shell")
    LW.acquisition_observe!(m,[v],0)
    @test only(LW.food_goal_sources(m,Any[]))["ref"]==7
    m["acquisition"]["choice"]=D("ref"=>7,"technique"=>"pickup")
    @test LW.mb_search(m,"start","food",0).solution===nothing
    m["edges"]["walk"]=D("from"=>"start","to"=>"coast","action"=>"walk","energy_sum"=>1.,
        "samples"=>1,"matches"=>1,"misses"=>0)
    @test haskey(LW.mb_goal_seeds(m,"food",Dict()),"coast")
    @test LW.mb_search(m,"start","food",0).solution.node=="coast"
    @test LW.food_goal_matches(m,D("mb_path"=>["walk"]))
    estimate=LW.mb_route_estimate(m,["walk"],"food")
    parent=LW.mb_parent_estimate!(m,D("mb_path"=>["walk"]),"food",nothing)
    @test estimate["actions"]==parent["baseline_actions"]==2+LW.mb_travel_seconds(8.)
    @test estimate["steps"]==1
    @test !m["nodes"]["coast"]["food"] && isempty(m["chunks"])
    m["acquisition"]["choice"]["ref"]=8
    @test LW.mb_search(m,"start","food",0).solution===nothing
    @test LW.mb_search(m,"start","home",0).solution===nothing
    delete!(m["nodes"],"coast")
    @test isempty(LW.food_goal_sources(m,Any[]))
end

@testset "first look without a landmark, pause and arrival" begin
    m=LW.mb_map_state("d")
    LW.mb_search_frontier!(LW.mb_search_resistance_state!(m))
    v=D("ref"=>9,"forward"=>8.,"right"=>0.,"distance"=>8.,"appearance"=>"ridged_shell")
    LW.acquisition_observe!(m,[v],0)
    @test only(LW.food_goal_sources(m,Any[]))["ref"]==9
    m["acquisition"]["choice"]=D("ref"=>9,"technique"=>"pickup")
    steps=[D("action"=>"walk","direction"=>2,"priority"=>1.)]
    LW.food_sighting_project!(m,steps)
    @test only(steps)["priority"]>1.
    old=deepcopy(steps)
    m["goal_arrival"]=D("food"=>D("mode"=>"approach"))
    LW.food_sighting_project!(m,steps)
    @test steps==old
end
