using Test, Random, Serialization, JSON3
include("../../src/lw/LW.jl")

const AID_MOTIVE_OWNER=first(LW.IDS)
const AID_MOTIVE_PEER=LW.IDS[2]
const AID_MOTIVE_RESULTS=Dict{String,Any}()

function aid_motive_observation(;need=0.)
    LW.D("self_id"=>AID_MOTIVE_OWNER,"inventory"=>1,
        "body"=>LW.D("body_demand"=>need,"energy"=>100.),
        "messages"=>[LW.D("id"=>"request","sender"=>AID_MOTIVE_PEER,"kind"=>"request")],
        "others"=>[LW.D("ref"=>AID_MOTIVE_PEER,"holding_food"=>false)])
end
function aid_motive_response(relation;need=0.,retention=0.,available=true,pressure=nothing)
    pressure===nothing && (pressure=LW.social_aid_pressure(LW.social_aid_state(AID_MOTIVE_OWNER)))
    # Separate identical decisions, not a repeated experiment on an evolving MB.
    decision_relation=deepcopy(relation)
    pop!(decision_relation,"gradient_maps",nothing)
    action,trace=LW.experienced_response(aid_motive_observation(;need),LW.D(),pressure,
        AID_MOTIVE_OWNER,"aid-motive";relation=decision_relation,retention,available_food=available,now=0)
    record=only(decision_relation["gradient_maps"]["records"])
    candidate=only(filter(row->row["action"]=="give",record["candidates"]))
    (;action,trace,candidate)
end

@testset "no unconditional gift score; own costs and experience still matter" begin
    neutral=LW.social_relations_state(AID_MOTIVE_OWNER;relational=true)
    result=aid_motive_response(neutral)
    @test result.candidate["base"]==0.
    @test !haskey(result.candidate["components"],"baseline")
    @test result.trace["give_probability"]==.5 # limitation of the unchanged shared selector
    @test aid_motive_response(neutral;retention=1.).trace["give_probability"]≈1/(1+exp(1.))
    @test aid_motive_response(neutral;need=.5).trace["give_probability"]<result.trace["give_probability"]
    unavailable=aid_motive_response(neutral;available=false)
    @test unavailable.action[1]=="refuse" && unavailable.trace["give_probability"]==0.
    @test !unavailable.candidate["feasible"]
    friendly=deepcopy(neutral)
    for tick in 1:8
        LW.social_relation_event!(friendly,AID_MOTIVE_PEER,"aid_received","help:$tick",tick;outcome="given")
    end
    @test aid_motive_response(friendly).trace["give_probability"]>result.trace["give_probability"]
    pressure=LW.social_aid_pressure(LW.social_aid_state(AID_MOTIVE_OWNER))
    before=aid_motive_response(neutral;pressure)
    pressure.loop.H=32.;rng=copy(pressure.loop.rng)
    after=aid_motive_response(neutral;pressure)
    @test before==after && pressure.loop.H==32.
    @test rand(copy(pressure.loop.rng),UInt64)==rand(rng,UInt64)
    @test aid_motive_response(neutral)==result
    AID_MOTIVE_RESULTS["neutral"]=result.candidate
    AID_MOTIVE_RESULTS["retention_one"]=aid_motive_response(neutral;retention=1.).candidate
end

@testset "visible weakness is evidence, hidden nutrition is not" begin
    world=LW.world(false);empty!(world.obstacles)
    for actor in LW.IDS;world.positions[actor]=(100.,100.);end
    world.positions[AID_MOTIVE_OWNER]=(0.,0.);world.positions[AID_MOTIVE_PEER]=(0.,1.)
    gut=LW.Digestion(macronutrients=true)
    human=LW.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second)
    world.bodies[AID_MOTIVE_PEER]=human
    observe(;yaw=0.)=LW.social_sight(world,AID_MOTIVE_OWNER,yaw,0;
        rho="fine",attention=AID_MOTIVE_PEER,illumination=1.)
    relation=LW.social_relations_state(AID_MOTIVE_OWNER;relational=true)
    relation["social_view"]=observe()
    healthy=aid_motive_response(relation;retention=1.)
    @test healthy.candidate["context"]["distress"]==0.
    human.nutrients.fat=50.;human.nutrients.tissue=85.
    human.nutrients.gut=(120.,0.,0.) # meal fullness doesn't repair depleted tissue
    @test LW.body_demand(human)==0.
    @test LW.configured_body_appearance(human).weakness≈.3
    # The old observation cannot magically see a new hidden body state.
    @test aid_motive_response(relation;retention=1.)==healthy
    relation["social_view"]=observe()
    weak=aid_motive_response(relation;retention=1.)
    @test weak.candidate["context"]["distress"]==.25
    @test weak.candidate["components"]["appearance"]==.25
    @test weak.trace["give_probability"]>healthy.trace["give_probability"]
    @test weak.candidate["base"]≈sum(values(weak.candidate["components"]))
    @test Set(keys(weak.candidate["context"]))==Set(("need","distress","fear","fatigue"))
    public_peer=only(relation["social_view"]["peers"])
    @test !any(haskey(public_peer,key) for key in ("body","fat","tissue","sugar","alive","reserve"))
    @test public_peer["body_appearance"].build<1.
    # Unsolicited aid already consumes the same visible distress; no new gate.
    giver=LW.Body(10.,0.,95.,0.)
    visual=LW.visual_aid_candidates(deepcopy(relation),relation["social_view"],giver,nothing,zeros(Int,8),[1])
    @test length(visual)==1 && only(visual)["context"]["distress"]==.25
    @test only(visual)["components"]["aid"]>0
    saved=IOBuffer();serialize(saved,relation);seekstart(saved)
    @test aid_motive_response(deserialize(saved);retention=1.)==weak
    relation["social_view"]=observe(yaw=180.)
    @test isempty(relation["social_view"]["peers"])
    @test !haskey(aid_motive_response(relation).candidate["context"],"distress")
    @test aid_motive_response(relation;retention=1.).trace["give_probability"]==healthy.trace["give_probability"]
    push!(world.obstacles,LW.RDLMigrationProbe.Circle(0.,.5,.1))
    relation["social_view"]=observe()
    @test isempty(relation["social_view"]["peers"])
    @test aid_motive_response(relation;retention=1.).trace["give_probability"]==healthy.trace["give_probability"]
    AID_MOTIVE_RESULTS["healthy_visible"]=healthy.candidate
    AID_MOTIVE_RESULTS["weak_visible"]=weak.candidate
end

@testset "visible fatigue does not itself increase food provision" begin
    relation=LW.social_relations_state(AID_MOTIVE_OWNER;relational=true)
    face(fatigue)=(calm=1.,distress=0.,fear=0.,fatigue=fatigue)
    observed(fatigue)=LW.D("peers"=>[LW.D("ref"=>AID_MOTIVE_PEER,"expression"=>face(fatigue))])
    relation["social_view"]=observed(0.)
    rested=aid_motive_response(relation;retention=1.)
    relation["social_view"]=observed(1.)
    tired=aid_motive_response(relation;retention=1.)
    @test tired.trace["give_probability"]==rested.trace["give_probability"]
    @test tired.candidate["context"]["fatigue"]==1.
    @test tired.candidate["components"]["appearance"]==0.
    @test tired.candidate["base"]==rested.candidate["base"]
    # Explicit requests remain eligible; no global fatigue-based refusal was added.
    @test tired.candidate["feasible"]
    AID_MOTIVE_RESULTS["fatigue_only"]=tired.candidate
end

if !isempty(ARGS)
    mkpath(dirname(abspath(ARGS[1])))
    open(ARGS[1],"w") do io
        JSON3.pretty(io,AID_MOTIVE_RESULTS)
    end
end
