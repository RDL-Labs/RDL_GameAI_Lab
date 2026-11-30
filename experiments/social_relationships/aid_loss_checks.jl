using Test, Serialization, Random, JSON3
include("../../src/lw/LW.jl")
include("aid_loss_model.jl")
const AID_LOSS_OWNER=first(LW.IDS)
const AID_LOSS_PEER=LW.IDS[2]
const AID_LOSS_SECONDS=17_280.
const AID_LOSS_KIND=Int(LW.RDLBody.COOKED_FISH)
const AID_LOSS_REPORT=Dict{String,Any}()

function aid_loss_fixture(;distress=1.,required=1.,effort=10.)
    map=LW.mb_map_state(AID_LOSS_OWNER)
    LW.food_remember_taste!(map,AID_LOSS_KIND,2,.5,0)
    LW.acquisition_result!(map,"fishing",1,100.,100.,false;now=1,energy=effort/2)
    LW.acquisition_result!(map,"fishing",1,100.,100.,true;now=2,energy=effort/2)
    relation=LW.social_relations_state(AID_LOSS_OWNER;relational=true)
    relation["social_view"]=LW.D("actor"=>AID_LOSS_OWNER,"capture_us"=>0,"peers"=>Any[
        LW.D("ref"=>AID_LOSS_PEER,"contact"=>true,
            "expression"=>(calm=1-distress,distress=distress,fear=0.))])
    relation["food_security"]=LW.food_security_state()
    relation["food_security"]["required"]=required
    relation["food_security"]["estimate"]=LW.D("horizon_seconds"=>AID_LOSS_SECONDS)
    (;map,relation,body=LW.Body(10.,0.,95.,0.))
end
aid_loss_probe(f;stock=4,retention=nothing,delivery=nothing,cost=AID_LOSS_PROBE_RULES.attempt_cost)=
    aid_loss_forecasts(f.relation,f.map,f.body,nothing,AID_LOSS_KIND,stock;now=0,
        horizon_seconds=AID_LOSS_SECONDS,day_seconds=AID_LOSS_SECONDS,attempt_cost=cost,
        retention_probability=retention,delivery_probability=delivery)
function aid_loss_record(name,result)
    AID_LOSS_REPORT[name]=(evidence=result.evidence,comparison=result.comparison,
        give_probability=result.probabilities[2],hold=LW.outcome_snapshot(result.hold),
        give=LW.outcome_snapshot(result.give),trajectories=result.trajectories)
end
serialized_probe(value)=let io=IOBuffer();serialize(io,value);take!(io);end

@testset "aid and inaction share one expected-loss ledger" begin
    fixture=aid_loss_fixture()
    scarce=aid_loss_probe(fixture;stock=1,retention=1.)
    surplus=aid_loss_probe(fixture;stock=6,retention=1.)
    @test scarce.comparison.advantage<surplus.comparison.advantage
    @test scarce.probabilities[2]<surplus.probabilities[2]
    @test scarce.comparison.action.loss>scarce.comparison.hold.loss
    @test length(scarce.candidates)==2 # scarcity does not remove feasible aid
    @test scarce.comparison.hold.loss>0 # the visible unresolved help opportunity
    no_distress=aid_loss_probe(aid_loss_fixture(distress=0.);stock=6,retention=1.)
    @test surplus.probabilities[2]>no_distress.probabilities[2]
    @test no_distress.comparison.hold.net==0.
    @test no_distress.comparison.action.net<0. && no_distress.probabilities[2]<.5
    stable=aid_loss_probe(fixture;stock=4,retention=1.)
    perishable=aid_loss_probe(fixture;stock=4,retention=.25)
    @test perishable.comparison.hold.loss>stable.comparison.hold.loss
    shortage_delta(result)=sum(branch.probability*branch.losses.own_shortage for branch in result.give.branches)-
        sum(branch.probability*branch.losses.own_shortage for branch in result.hold.branches)
    @test shortage_delta(perishable)>shortage_delta(stable)
    # Spoilage also threatens the owner. Isolate truly unneeded surplus before
    # expecting a monotonic shift toward giving; there is no automatic spoilage bonus.
    excess_fixture=aid_loss_fixture(required=0.)
    excess_stable=aid_loss_probe(excess_fixture;stock=4,retention=1.)
    excess_perishable=aid_loss_probe(excess_fixture;stock=4,retention=.25)
    @test excess_perishable.comparison.advantage>excess_stable.comparison.advantage
    @test excess_perishable.probabilities[2]>excess_stable.probabilities[2]
    # No old material/security/waste-relief delta is added to these absolute states.
    @test all(Set(keys(branch.losses))==Set((:food_asset,:own_shortage,:unresolved_peer))
        for branch in perishable.give.branches)
    for result in (scarce,surplus,stable,perishable)
        @test all(row.initial==row.transferred+row.spoiled+row.usable for row in result.trajectories)
        @test result.comparison.action.net-result.comparison.hold.net≈result.comparison.advantage
        @test result.candidates[1]["priority"]==result.comparison.hold.net
        # Common offset normalization preserves the same selection probabilities.
        centered=deepcopy(result.candidates)
        for candidate in centered;candidate["priority"]-=result.comparison.hold.net;end
        loop=LW.BasicLoop("local-aid";probabilistic=true)
        @test LW.method_distribution(loop,centered)≈result.probabilities
    end
    expensive=aid_loss_probe(aid_loss_fixture(effort=80.);stock=4,retention=1.)
    @test expensive.evidence.remembered_effort>stable.evidence.remembered_effort
    @test expensive.probabilities[2]<stable.probabilities[2]
    @test expensive.comparison.action.cost==stable.comparison.action.cost==.002
    @test all(branch.losses.food_asset==0. for branch in expensive.hold.branches if branch.probability>0)
    # Learned past effort is asset importance, not a fresh expense for holding.
    for (name,result) in (("scarce",scarce),("surplus",surplus),("no_visible_distress",no_distress),
            ("stable",stable),("perishable",perishable),("high_acquisition_effort",expensive),
            ("unneeded_stable",excess_stable),("unneeded_perishable",excess_perishable))
        aid_loss_record(name,result)
    end
end

@testset "outcome uncertainty does not discount the attempt cost" begin
    fixture=aid_loss_fixture()
    for probability in (0.,.2,.8,1.)
        result=aid_loss_probe(fixture;delivery=probability,retention=.5,cost=.4)
        free=aid_loss_probe(fixture;delivery=probability,retention=.5,cost=0.)
        @test free.comparison.advantage-result.comparison.advantage≈.4
        @test result.comparison.action.cost==.4
        probability==0 && @test result.comparison.advantage≈-.4
        aid_loss_record("delivery_$(probability)",result)
    end
    result=aid_loss_probe(fixture;stock=1,delivery=0.,retention=.5,cost=0.)
    # Exact expectation of nonlinear shortage, not loss at mean surviving stock.
    actual=sum(branch.probability*branch.losses.own_shortage for branch in result.hold.branches)
    @test actual≈.75
    @test actual!=.5*((1+.5)^2-1)
end

@testset "freeze owner evidence; unseen and unknown are not zero loss" begin
    fixture=aid_loss_fixture()
    fixture.relation["trade_relationship_investment"]=true
    before=serialized_probe((fixture.map,fixture.relation,fixture.body))
    result=aid_loss_probe(fixture)
    @test serialized_probe((fixture.map,fixture.relation,fixture.body))==before
    @test result.evidence.retention_source=="owner_memory" && result.evidence.delivery_source=="owner_relation_MB"
    saved=serialized_probe(result)
    fixture.relation["social_view"]["peers"][1]["expression"]=(calm=1.,distress=0.,fear=0.)
    fixture.map["food_taste_experiences"][LW.food_taste_key(AID_LOSS_KIND,2)]["composition"]=(9.,9.,9.)
    @test serialized_probe(result)==saved
    restored=deserialize(IOBuffer(saved))
    @test LW.outcome_snapshot(restored.give)==LW.outcome_snapshot(result.give)
    # A horizonless expectation of later reciprocity is not a new gift benefit.
    no_future=aid_loss_fixture()
    no_future.relation["trade_relationship_investment"]=true
    investment=LW.trade_investment_peer!(no_future.relation,AID_LOSS_PEER)
    investment["probability"]=.95
    future_result=aid_loss_probe(no_future)
    @test future_result.comparison==aid_loss_probe(aid_loss_fixture()).comparison
    empty!(fixture.relation["social_view"]["peers"])
    @test aid_loss_probe(fixture)===nothing
    unknown=aid_loss_fixture();empty!(unknown.map["food_taste_experiences"])
    @test aid_loss_probe(unknown)===nothing
    wrong=aid_loss_fixture();wrong.relation["food_security"]["estimate"]["horizon_seconds"]=1.
    @test_throws ArgumentError aid_loss_probe(wrong)
    wrong=aid_loss_fixture();wrong.map["actor"]="other"
    @test_throws ArgumentError aid_loss_probe(wrong)
end

@testset "real visible weakness and one optional actual transfer" begin
    fixture=aid_loss_fixture()
    world=LW.world(false);empty!(world.obstacles)
    for actor in LW.IDS;world.positions[actor]=(100.,100.);end
    world.positions[AID_LOSS_OWNER]=(0.,0.);world.positions[AID_LOSS_PEER]=(0.,1.)
    gut=LW.Digestion(macronutrients=true)
    human=LW.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second)
    world.bodies[AID_LOSS_PEER]=human
    observe(;yaw=0.)=LW.social_sight(world,AID_LOSS_OWNER,yaw,0;
        rho="fine",attention=AID_LOSS_PEER,illumination=1.)
    fixture.relation["social_view"]=observe()
    healthy=aid_loss_probe(fixture;retention=1.)
    human.nutrients.fat=50.;human.nutrients.tissue=85.;human.nutrients.gut=(120.,0.,0.)
    @test LW.body_demand(human)==0
    @test aid_loss_probe(fixture;retention=1.).comparison==healthy.comparison
    fixture.relation["social_view"]=observe()
    weak=aid_loss_probe(fixture;retention=1.)
    @test weak.evidence.distress==.25
    @test weak.probabilities[2]>healthy.probabilities[2]
    fixture.relation["social_view"]=observe(yaw=180.)
    @test aid_loss_probe(fixture)===nothing
    aid_loss_record("real_healthy_observation",healthy)
    aid_loss_record("real_weak_observation",weak)
    # A short local execution after selection, not a simulation of the forecast horizon.
    plans=Any[]
    for seed in 1:32
        loop=LW.BasicLoop("aid-loss-local-choice";probabilistic=true,seed)
        push!(plans,LW.choose_method!(loop,weak.candidates,"choice:$seed"))
    end
    @test any(plan->plan["action"]=="continue",plans)
    @test any(plan->plan["action"]=="give",plans)
    chosen=first(filter(plan->plan["action"]=="give",plans))
    world.inventory[AID_LOSS_OWNER]=4;world.inventory[AID_LOSS_PEER]=0
    transferred=LW.communicate!(world,AID_LOSS_OWNER,"aid-loss-local-transfer",chosen["action"],chosen["target"];
        food_kind=chosen["food_kind"],unsolicited=true)
    @test transferred["status"]=="transferred"
    @test world.inventory[AID_LOSS_OWNER]==3 && world.inventory[AID_LOSS_PEER]==1
    @test LW.communicate!(world,AID_LOSS_OWNER,"aid-loss-local-transfer","give",AID_LOSS_PEER;
        food_kind=AID_LOSS_KIND,unsolicited=true)==transferred
    @test world.inventory[AID_LOSS_OWNER]+world.inventory[AID_LOSS_PEER]==4
end

@testset "forecast cost is not H; observed deviation is" begin
    result=aid_loss_probe(aid_loss_fixture();stock=1,retention=1.)
    expected=result.comparison.action.net
    @test expected<0
    loop=LW.BasicLoop("aid-loss-result";probabilistic=true)
    candidate=result.candidates[2]
    LW.choose_method!(loop,[candidate],"measured")
    @test LW.resolve_method!(loop,"measured",nothing,nothing;creditable=false,
        method_forecast=(expected,expected),goal_H_increment=0.)
    @test loop.methods[candidate["method"]].H==0 && loop.H==0
    @test !LW.resolve_method!(loop,"measured",nothing,nothing;creditable=false,
        method_forecast=(expected,expected),goal_H_increment=0.)
    LW.choose_method!(loop,[candidate],"worse")
    @test LW.resolve_method!(loop,"worse",nothing,nothing;creditable=false,
        method_forecast=(expected,expected-2.),goal_H_increment=0.)
    @test loop.methods[candidate["method"]].H≈2. && loop.H==0
    LW.choose_method!(loop,[candidate],"unknown")
    @test LW.resolve_method!(loop,"unknown",nothing,nothing;creditable=false,
        method_forecast=(expected,nothing),goal_H_increment=0.)
    @test loop.methods[candidate["method"]].H≈2.
    @test LW.method_score_parts(loop,candidate).penalty≈2/loop.threshold
end

if !isempty(ARGS)
    mkpath(dirname(abspath(ARGS[1])))
    open(ARGS[1],"w") do io
        JSON3.pretty(io,(scope="local aid forecast; no normal LW hookup or long-run outcome",
            prototype="one known homogeneous fish pile; no meals before horizon; independent unit retention",
            cases=AID_LOSS_REPORT))
    end
end
