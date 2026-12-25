using Test
include("../../src/lw/LW.jl")

approach_food(ref,x,y)=LW.D("ref"=>ref,"right"=>x,"forward"=>y,
    "distance"=>hypot(x,y),"appearance"=>"brown_capped_ovoid")
approach_fishing()=merge(approach_food(20,0.,6.),LW.D("acquisition"=>"fishing"))

function approach_fixture(technique;known=true)
    actor_map=LW.mb_map_state("a")
    actor_map["goal_arrival"]=LW.D("food"=>LW.goal_arrival_state())
    state=actor_map["acquisition"]=LW.acquisition_state()
    loop=LW.BasicLoop("a";probabilistic=true,seed=12)
    LW.mb_search_frontier!(LW.mb_search_resistance_state!(actor_map))
    # The old site is remembered but outside the current observation.
    previous=[approach_food(10,-5.,12.),approach_fishing()]
    known && append!(previous,[approach_food(11,0.,8.),approach_food(12,2.,8.)])
    LW.acquisition_observe!(actor_map,previous,0)
    ref=technique=="explore" ? nothing : technique=="pickup" ? 10 : 20
    method=ref===nothing ? "explore" : LW.acquisition_key(technique,ref)
    state["choice"]=LW.D("method"=>method,"technique"=>technique,"ref"=>ref,
        "seconds"=>300.,"uncertainty"=>1.,"selected_us"=>0)
    technique=="pickup" && (state["choice"]["source"]="memory")
    LW.acquisition_result!(actor_map,technique,ref,300.,1.,false;now=0)
    actor_map,loop,state
end

@testset "Visible food replaces search or an unseen pickup without rewarding rediscovery" begin
    for technique in ("explore","pickup")
        actor_map,loop,state=approach_fixture(technique)
        observed=[approach_fishing(),approach_food(11,0.,8.),approach_food(12,2.,8.)]
        target=only(LW.acquisition_targets!(actor_map,observed,loop,1_000_000;
            rho="coarse",visible_approach=true))
        choice=state["choice"]
        record=only(state["records"])
        @test record["visible_approach"] && record["review_reason"]=="visible_approach"
        @test record["relation_keys"]==["pickup","pickup"]
        @test [c["ref"] for c in record["candidates"]]==[11,12]
        @test all(>(0),record["probabilities"]) && sum(record["probabilities"])≈1
        @test record["choice"]==choice["method"]==LW.acquisition_key("pickup",target["ref"])
        @test choice["ref"]==target["ref"] && target["ref"] in (11,12)
        @test choice["travel_seconds"]==LW.mb_travel_seconds(target["distance"])
        @test only(state["trials"])["status"]=="interrupted"
        @test state["methods"][technique]["completed"]==0
        @test get(state["methods"][technique],"reward",0.)==0

        arrival=actor_map["goal_arrival"]["food"]
        LW.goal_arrival_update!(arrival,target,target["ref"],1.,1_000_000)
        @test arrival["mode"]=="approach" && arrival["target"]==choice["ref"]
        next_rng=deepcopy(loop.rng)
        continued=LW.acquisition_targets!(actor_map,reverse(observed),loop,2_000_000;
            rho="fine",visible_approach=true)
        @test only(continued)["ref"]==arrival["target"]
        @test length(state["records"])==1 && state["choice"]["selected_us"]==1_000_000
        @test rand(loop.rng)==rand(next_rng)
    end
end

@testset "Discovery hands off once, acquisition needs its own success" begin
    actor_map,loop,state=approach_fixture("explore";known=false)
    observed=[approach_food(11,0.,8.)]
    target=only(LW.acquisition_targets!(actor_map,observed,loop,1_000_000;
        rho="coarse",visible_approach=true))
    discovery=only(state["trials"])
    @test discovery["status"]=="achieved" && discovery["evidence"]["ref"]==target["ref"]
    @test !haskey(state["methods"],"pickup")
    LW.acquisition_result!(actor_map,"pickup",target["ref"],state["choice"]["acquire_seconds"],1.,true;now=2_000_000)
    @test last(state["trials"])["predecessor"]==discovery["id"]
    @test state["methods"]["explore"]["completed"]==state["sites"]["pickup:11"]["completed"]==1
end

@testset "Visible approach respects existing commitments and cooldown" begin
    for scenario in (:fishing_only,:fishing_selected,:committed,:cooldown,:returning,:disabled)
        technique=scenario==:fishing_selected ? "fishing" : scenario==:committed ? "pickup" : "explore"
        actor_map,loop,state=approach_fixture(technique)
        observed=scenario==:fishing_only ? [approach_fishing()] : [approach_fishing(),approach_food(11,0.,8.)]
        scenario==:cooldown && (actor_map["goal_arrival"]["food"]["cooldown"]=1)
        scenario==:returning && (actor_map["daily_plan"]=LW.D("active"=>LW.D("choice"=>"home")))
        committed_ref=scenario==:committed ? 10 : nothing
        kwargs=scenario==:disabled ? (rho="coarse",) : (rho="coarse",visible_approach=true)
        previous_method=state["choice"]["method"]
        targets=LW.acquisition_targets!(actor_map,observed,loop,1_000_000;committed_ref,kwargs...)
        @test state["choice"]["method"]==previous_method
        @test isempty(state["records"]) && isempty(state["trials"])
        @test scenario==:fishing_selected ? only(targets)["ref"]==20 : isempty(targets)
    end
end

@testset "A visible goal updates the daily strategy before the next scheduled review" begin
    for known in (false,true)
        actor_map,loop,state=approach_fixture("explore";known)
        daily=actor_map["daily_plan"]=LW.mb_daily_plan_state("a",9)
        LW.mb_plan_context!(actor_map,0,600_000_000,80.,0.)
        LW.mb_daily_request!(actor_map,LW.D("visible"=>Any[]),nothing,false,0,80.,0.,0,600_000_000)
        plan=daily["active"]
        plan["choice"]="food"
        known && push!(daily["known_sites"],11)
        now=1_000_000
        @test plan["strategy"]=="explore" && now<plan["next_us"]
        obs=[approach_food(11,0.,8.)]
        target=only(LW.acquisition_targets!(actor_map,obs,loop,now;rho="coarse",visible_approach=true))
        arrival=actor_map["goal_arrival"]["food"]
        LW.goal_arrival_update!(arrival,target,target["ref"],1.,now)
        LW.mb_daily_request!(actor_map,LW.D("visible"=>obs),nothing,false,0,80.,0.,now,600_000_000;
            approach_ref=target["ref"])
        @test plan["strategy"]=="acquire" && plan["target_ref"]==arrival["target"]==11
        @test only(daily["plan_records"])["completed"]==!known
        @test plan["acquired"]==0
        @test length(daily["decisions"])==2
        LW.mb_daily_request!(actor_map,LW.D("visible"=>obs),nothing,false,0,80.,0.,now+1_000_000,600_000_000;
            approach_ref=target["ref"])
        @test length(daily["decisions"])==2
    end
end

@testset "An exhausted old target cannot cancel a newly observed approach" begin
    actor_map,loop,state=approach_fixture("pickup")
    daily=actor_map["daily_plan"]=LW.mb_daily_plan_state("a",9)
    LW.mb_plan_context!(actor_map,0,600_000_000,80.,0.)
    old=approach_food(10,-5.,12.)
    LW.mb_daily_request!(actor_map,LW.D("visible"=>[old]),nothing,false,0,80.,0.,0,600_000_000)
    plan=daily["active"]
    plan["choice"]="food"
    @test plan["target_ref"]==10
    arrival=actor_map["goal_arrival"]["food"]
    LW.goal_arrival_update!(arrival,old,10,1.,0)
    obs=[approach_food(11,0.,8.)]
    now=1_000_000
    target=only(LW.acquisition_targets!(actor_map,obs,loop,now;rho="fine",visible_approach=true))
    LW.goal_arrival_update!(arrival,target,target["ref"],1.,now)
    LW.mb_daily_request!(actor_map,LW.D("visible"=>obs,"empty_food_sites"=>[10]),nothing,false,0,80.,0.,
        now,600_000_000;approach_ref=target["ref"])
    @test LW.mb_food_site_empty(actor_map,10)
    @test arrival["mode"]=="approach" && arrival["rejections"]==0
    @test arrival["target"]==state["choice"]["ref"]==plan["target_ref"]==11
end
