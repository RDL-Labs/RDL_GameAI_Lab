using Test, Serialization
include("../../src/lw/LW.jl")
const EA="npc_a";const EB="npc_b";const EC="npc_c"
function expression_world()
    w=LW.world(false);empty!(w.obstacles)
    w.positions[EA]=(0.,0.);w.positions[EB]=(0.,.75);w.positions[EC]=(100.,100.)
    w.bodies[EA]=LW.Body(10.,0.,95.,0.);w.bodies[EB]=LW.Body(10.,0.,95.,1.)
    w.inventory[EA]=0;w.inventory[EB]=0
    w
end
function expression_relation(seed)
    s=LW.social_relations_state(EA;relational=true)
    s["visual_aid"]=LW.visual_aid_state(EA;seed);s
end
@testset "public expressions are ambiguous and visually bounded" begin
    calm=LW.configured_expression(LW.Body(10.,0.,95.,0.))
    @test calm==(calm=1.,distress=0.,fear=0.,fatigue=0.)
    hungry=LW.Body(10.,0.,30.,0.)
    @test LW.body_demand(hungry)==.625 # own demand still uses the legacy reference
    @test LW.configured_expression(hungry)==calm
    @test LW.configured_expression(LW.Body(10.,.5,95.,0.))==(calm=1.,distress=0.,fear=0.,fatigue=.5)
    @test LW.configured_expression(LW.Body(10.,0.,95.,.5)).distress==.5
    @test LW.configured_expression(LW.Body(10.,0.,95.,0.);fear=.75).fear==.75
    @test LW.configured_expression(LW.Body(10.,0.,95.,0.);anxiety=.75).distress==.75
    w=expression_world();v=LW.social_sight(w,EA,0.,0)
    face=only(v["peers"])["expression"]
    @test Set(keys(face))==Set((:calm,:distress,:fear,:fatigue)) && face.distress==1
    @test !haskey(only(v["peers"]),"body")
    w.bodies[EB]=LW.Body(10.,0.,2.,1.)
    @test only(LW.social_sight(w,EA,0.,0)["peers"])["expression"]==face
    @test isempty(LW.social_sight(w,EA,180.,0)["peers"])
    w.positions[EB]=(0.,5.)
    @test only(LW.social_sight(w,EA,0.,0)["peers"])["expression"].distress==1
    push!(w.obstacles,LW.RDLMigrationProbe.Circle(0.,2.,.5))
    @test isempty(LW.social_sight(w,EA,0.,0)["peers"])
end

@testset "nutrition, tissue weakness, and activity fatigue remain distinct" begin
    gut=LW.Digestion(macronutrients=true)
    healthy=LW.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second)
    hungry=deepcopy(healthy)
    hungry.nutrients.sugar=0.;hungry.nutrients.fat=0.
    @test LW.body_demand(hungry)>0
    @test LW.configured_expression(hungry).distress==0.
    @test LW.configured_expression(hungry).fatigue==0.
    weak=deepcopy(healthy);weak.nutrients.tissue=85.
    @test LW.configured_expression(weak).distress≈.3
    with_capacity(capacity;damage=0.)=LW.HumanBody(healthy.burst,0.,damage,deepcopy(healthy.nutrients),
        healthy.hours_per_second,0.,capacity,:observe)
    tired=with_capacity(LW.ActivityCapacity.State(fatigue=.6))
    @test tired.strain==0. && LW.configured_expression(tired).fatigue==.6
    worn=with_capacity(LW.ActivityCapacity.State(wear=.75))
    @test LW.configured_body_appearance(worn).weakness==.75
    @test LW.configured_expression(worn)==(calm=1.,distress=0.,fear=0.,fatigue=.75)
    mixed=with_capacity(LW.ActivityCapacity.State(wear=.4,fatigue=.3))
    @test LW.configured_expression(mixed).fatigue==.5
    @test LW.configured_expression(mixed).distress==0.
    @test LW.configured_expression(with_capacity(LW.ActivityCapacity.State(fatigue=2.))).fatigue==1.
    injured=with_capacity(LW.ActivityCapacity.State(damage=1.);damage=1.)
    @test LW.configured_expression(injured).fatigue==0. # zero fatigue is not Inf/zero capacity
    @test LW.configured_expression(injured).distress==1.
end

@testset "fatigue is observed without manufacturing a food-help cue" begin
    w=expression_world();w.bodies[EB]=LW.Body(10.,.75,95.,0.)
    view=LW.social_sight(w,EA,0.,0)
    rel=expression_relation(1);rel["social_view"]=view
    context=LW.social_observed_context(rel,EB)
    @test context["fatigue"]==.75 && context["distress"]==0.
    @test LW.social_attention(rel,0)==EB
    @test isempty(LW.visual_aid_candidates(rel,view,w.bodies[EA],nothing,zeros(Int,8),[1]))
    @test LW.visual_aid_plan!(rel,view,w.bodies[EA],nothing,[6,0,0,0,0,0,0,0],Int[],0;at_home=true)===nothing
    @test rel["visual_aid"]["candidates"]==0
    # An explicit request still reaches the ordinary response alternatives.
    obs=LW.D("self_id"=>EA,"inventory"=>1,"body"=>LW.D("body_demand"=>0.,"energy"=>95.),
        "messages"=>[LW.D("id"=>"request","sender"=>EB,"kind"=>"request")],
        "others"=>[LW.D("ref"=>EB,"holding_food"=>false)])
    pressure=LW.social_aid_pressure(LW.social_aid_state(EA))
    _,tired_trace=LW.experienced_response(obs,LW.D(),pressure,EA,"fatigue-request";relation=deepcopy(rel),now=0)
    w.bodies[EB]=LW.Body(10.,0.,95.,0.);rel["social_view"]=LW.social_sight(w,EA,0.,0)
    _,calm_trace=LW.experienced_response(obs,LW.D(),pressure,EA,"fatigue-request";relation=deepcopy(rel),now=0)
    @test tired_trace["give_probability"]==calm_trace["give_probability"]==.5
    # Older callers did not observe fatigue; unknown must not become a zero measurement.
    emitted=Dict(EB=>(calm=1.,distress=0.,fear=0.))
    old_view=LW.social_sight(w,EA,0.,0;expressions=emitted)
    @test only(old_view["peers"])["expression"].fatigue===nothing
    rel["social_view"]=old_view
    @test !haskey(LW.social_observed_context(rel,EB),"fatigue")
end

@testset "optional assistance preserves own food and rechecks contact" begin
    w=expression_world();v=LW.social_sight(w,EA,0.,0);chosen=nothing;skipped=0
    for seed in 1:32
        rel=expression_relation(seed)
        p=LW.visual_aid_plan!(rel,v,w.bodies[EA],nothing,[6,0,0,0,0,0,0,0],Int[],0;at_home=true)
        if p===nothing;skipped+=1;else;chosen=(rel,p);end
    end
    @test chosen!==nothing && skipped>0
    rel,p=chosen
    @test p["action"]=="retrieve" && p["target"]==EB
    @test p["context"]["distress"]==1 && p["question"]=="food_delivered"
    @test p["context"]["fatigue"]==0.
    candidate_rel=expression_relation(1)
    LW.visual_aid_plan!(candidate_rel,v,w.bodies[EA],nothing,[1,0,0,0,0,0,0,0],Int[],0;at_home=true)
    @test candidate_rel["visual_aid"]["candidates"]==1
    candidate_rel=expression_relation(1)
    LW.visual_aid_plan!(candidate_rel,v,w.bodies[EA],nothing,[6,0,0,0,0,0,0,0],[1],0;at_home=false)
    @test candidate_rel["visual_aid"]["candidates"]==1
    @test LW.visual_aid_plan!(expression_relation(1),v,w.bodies[EA],nothing,[0,0,0,0,0,6,0,0],Int[],0;at_home=true)===nothing
    candidate_rel=expression_relation(1)
    LW.visual_aid_plan!(candidate_rel,v,LW.Body(10.,0.,40.,0.),nothing,[6,0,0,0,0,0,0,0],Int[],0;at_home=true)
    @test candidate_rel["visual_aid"]["candidates"]==1
    candidate_rel=expression_relation(1)
    LW.visual_aid_plan!(candidate_rel,v,w.bodies[EA],nothing,[6,0,0,0,0,0,0,0],Int[],0;at_home=true,contacts=[Dict("ref"=>EB,"holding_food"=>true)])
    @test candidate_rel["visual_aid"]["candidates"]==1
    @test !LW.visual_aid_executed!(rel,p,"performed") # retrieve is not completed help
    copied=deepcopy(rel)
    w.positions[EB]=(0.,5.)
    @test LW.visual_aid_plan!(copied,LW.social_sight(w,EA,0.,1),w.bodies[EA],nothing,[5,0,0,0,0,0,0,0],[1],1;at_home=true)===nothing
    @test copied["visual_aid"]["abandoned"]==1 && copied["visual_aid"]["loop"].trial===nothing
    w.positions[EB]=(0.,.75)
    next=LW.visual_aid_plan!(rel,LW.social_sight(w,EA,0.,1),w.bodies[EA],nothing,[5,0,0,0,0,0,0,0],[1],1;at_home=true)
    @test next["action"]=="give"
    w.inventory[EA]=1
    result=LW.communicate!(w,EA,"voluntary", "give",EB;food_kind=1,unsolicited=true)
    @test result["status"]=="transferred" && w.inventory[EA]==0 && w.inventory[EB]==1
    @test LW.communicate!(w,EA,"voluntary","give",EB;food_kind=1,unsolicited=true)==result
    @test w.inventory[EB]==1 && isempty(w.answered)
    @test LW.visual_aid_executed!(rel,next,result["status"])
    @test !LW.visual_aid_executed!(rel,next,result["status"])
    @test rel["visual_aid"]["transferred"]==1
    @test only(w.inbox[EB])["reply_to"]===nothing # no request manufactured
    @test_throws ErrorException LW.communicate!(w,EA,"voluntary","give",EB;food_kind=1)
end

@testset "expression context joins existing relation correspondence" begin
    rel=expression_relation(1)
    @test_throws ErrorException LW.social_mb_context(Dict("distress"=>1.1))
    @test_throws ErrorException LW.social_mb_context(Dict("fatigue"=>1.1))
    @test_throws ErrorException LW.social_mb_context(Dict("fatigue"=>-.1))
    @test_throws ErrorException LW.social_mb_context(Dict("reserve"=>0.))
    @test LW.social_mb_context(Dict("fatigue"=>.75))["fatigue"]==.75
    @test LW.social_mb_parts(Dict("fatigue"=>0.),Dict("fatigue"=>1.))==[(0.,1.)]
    for i in 1:4
        LW.social_relation_event!(rel,EB,"aid_given","observed:$i",i;outcome="transferred",context=Dict("distress"=>1.,"fear"=>0.))
    end
    same=LW.social_mb_predict(rel,EB,"aid_given";situation=Dict("distress"=>1.,"fear"=>0.))
    different=LW.social_mb_predict(rel,EB,"aid_given";situation=Dict("distress"=>0.,"fear"=>1.))
    @test same["probability"]>different["probability"]>.5
    fatigue_relation=expression_relation(1)
    for i in 1:4
        LW.social_relation_event!(fatigue_relation,EB,"aid_given","fatigue:$i",i;outcome="transferred",context=Dict("fatigue"=>.75))
    end
    same_fatigue=LW.social_mb_predict(fatigue_relation,EB,"aid_given";situation=Dict("fatigue"=>.75))
    different_fatigue=LW.social_mb_predict(fatigue_relation,EB,"aid_given";situation=Dict("fatigue"=>0.))
    @test same_fatigue["probability"]>different_fatigue["probability"]>.5
end

@testset "LW silent store-to-hand-to-peer assistance and restart" begin
    clock=merge(LW.native_clock(),(day_us=128_000_000,phase_boundaries_us=[0,0,128_000_000,128_000_000],quiet_night_us=128_000_000))
    scene=merge(LW.native_scene(19),(hearing=false,positions=[[0.,0.],[0.,.5],[100.,100.]],home=[0.,0.],
        food=Any[],obstacles=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        initial_inventory=[0,0,0],initial_inventory_kinds=[Int[],Int[],Int[]],
        initial_personal_stock=[6,0,0],
        initial_personal_food_counts=Dict(Symbol(EA)=>[6,0,0,0,0,0,0,0],Symbol(EB)=>zeros(Int,8),Symbol(EC)=>zeros(Int,8)),
        # No initial hunger: the peer's visible concern is its future food forecast.
        reserve=[95.,95.,95.],typed_food=true,social_relationships=true))
    run(seed;kwargs...)=LW.lw_day(scene,clock;days=2,basic_loop=true,landmark_routes=true,food_body=true,social_response=true,choice_seed=seed,kwargs...)
    successes=Int[]
    for seed in 0:3
        r=run(seed);m=r["social_relationships"][EA]["visual_aid"]
        @test r["initial_food"]==6
        m["transferred"]>0 && push!(successes,seed)
        @test r["initial_food"]==r["consumed"]+sum(a["inventory"]+a["personal_stock"] for a in values(r["final_agents"]))
        @test m["transferred"]<=6 # cannot transfer more than available stock
        if m["transferred"]>0
            @test r["social_relationships"][EB]["peers"][EA]["aid_received"]["given"]>0
            @test any(e->e["action"]=="retrieve",r["events"])
            @test any(e->e["action"]=="give" && e["status"]=="transferred",r["events"])
        end
    end
    @test !isempty(successes)
    if !isempty(successes)
        mktempdir() do dir
            a=run(first(successes);checkpoint_dir=dir)
            b=run(first(successes);resume_from=joinpath(dir,"day-001.jls"))
            @test a["social_relationships"]==b["social_relationships"]
            @test a["food_resources"]==b["food_resources"]
        end
    end
end
