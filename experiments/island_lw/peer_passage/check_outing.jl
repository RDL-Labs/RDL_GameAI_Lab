using Test
include("outing.jl")
load_outing_probe()

@testset "Use only a single observed peer on the planned walk" begin
    config=configured_outing_passage(BODY_ACTION;enabled=true)
    @test configured_outing_passage(BODY_ACTION)===nothing
    probe(heading;setting=config,visible=true,close=true,angle=0.,plan=D("action"=>"walk"))=begin
        sight=visible ? D("peers"=>[D("ref"=>"B","contact"=>close,"angle"=>angle)]) : nothing
        configured_outing_peer(setting,plan,sight,heading)
    end
    @test probe(0;setting=nothing)===nothing
    @test probe(0;visible=false)===nothing
    @test probe(0;close=false)===nothing
    @test probe(0;plan=D("action"=>"run"))===nothing
    @test probe(0;plan=D("action"=>"walk","house_target"=>D()))===nothing
    @test probe(0;plan=D("action"=>"walk","safety"=>true))===nothing
    @test probe(45)===nothing
    @test probe(45;angle=60.)=="B"
    @test config.turn==30.
    @test probe(config.turn)===nothing
    @test probe(prevfloat(config.turn))=="B"
    @test probe(-config.turn)===nothing
    @test probe(0)=="B"
    peers=[D("ref"=>id,"angle"=>0.,"contact"=>true) for id in ["B","C"]]
    @test configured_outing_peer(config,D("action"=>"walk"),D("peers"=>peers),0.)===nothing
    @test passage_gap((0.,1.),(0.,-1.))==0
    @test passage_gap((.6,1.),(.6,-1.))≈.6
    @test passage_gap((.6,0.),(.6,0.))≈.6
    @test passage_gap((.6,0.),(.9,0.))≈.6
end

@testset "A single turn, incomplete evidence and a closed trial" begin
    actor,peer=LW.IDS[1:2]
    sight=D("peers"=>[D("ref"=>peer,"angle"=>0.,"contact"=>true)])
    step_plan()=D("action"=>"walk","direction"=>2,"approach_angle"=>0.)
    trial_seconds[]=3
    empty!(frames)
    push!(frames,(positions=[(0.,0.),(0.,.9)],))
    for outcome in (:blocked,:touch,:passed,:unknown)
        state=outing[]=outing_state(20261009,true)
        plan=step_plan()
        outing_turn!(actor,0,plan,0.,sight)
        @test abs(plan["approach_angle"])≈30.
        @test plan["action"]=="walk" && plan["direction"]==2
        person=state.people[actor]
        target=outcome==:touch ? (0.,.4) : outcome==:passed ? (1.,.3) : (0.,.9)
        positions=Dict(actor=>outcome==:blocked ? (0.,0.) : (.25,.43),peer=>target)
        outing_feedback!(state,0,positions)
        if outcome==:unknown
            @test isempty(person.turns)
            push!(frames,(positions=[positions[actor],positions[peer]],))
            outing_turn!(actor,1,step_plan(),0.,nothing)
            outing_feedback!(state,1,positions)
            pop!(frames)
        end
        @test only(person.turns).status==outcome
        @test person.side.loop.trial===nothing
        stats=snapshot(person.side,OUTING_MODE)
        @test stats.left+stats.right==Int(outcome in (:touch,:passed))
        @test stats.passed==Int(outcome==:passed)
        @test stats.left_H+stats.right_H==(outcome==:touch ? .5 : 0.)
        @test snapshot(state.people[peer].side,OUTING_MODE).right_probability==.5
        if outcome!=:unknown
            outing_turn!(actor,1,step_plan(),0.,sight)
            @test isempty(state.pending)
        end
    end
end

@testset "Local output uses the same coastal district and actual receipts" begin
    report=JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"outing.json"))))
    reference=JSON3.read(read(joinpath(@__DIR__,"../village_encounters.json")))
    @test reference.input_sha256==report.source_sha
    @test report.home==reference.home
    @test report.clearing==reference.radius
    @test report.deposit==LW.HOME_ACTIVITY_RADIUS
    @test Set(r.seed for r in report.runs if r.enabled)==Set(r.seed for r in report.runs if !r.enabled)
    for r in report.runs
        @test Tuple(p.actor for p in r.people)==LW.IDS
        trace_path=joinpath(@__DIR__,"../../../outputs/village-encounters-v1/doors-$(r.seed)-four_houses.json")
        if !r.enabled && isfile(trace_path)
            @test bytes2hex(open(sha256,trace_path))==r.prefix_sha
        end
        if !r.enabled
            @test all(p->isempty(p.turns) && p.next_right==.5,r.people)
        end
        for p in r.people
            refs=[op for d in p.deposits for op in d.refs]
            @test length(refs)==p.unloaded && allunique(refs)
            @test all(d->all(op->any(k->k.op==op && k.t<d.t,p.pickups),d.refs),p.deposits)
            @test all(t->t.arrival===nothing || t.depart<t.arrival<=report.seconds,p.trips)
            @test all(t->1<=t.t<=t.done<=report.seconds && t.peer!=p.actor &&
                abs(t.turn)==report.setting.turn && (t.side=="right")==(t.turn>0) &&
                (t.status=="blocked")==iszero(t.travel),p.turns)
        end
    end
    for e in report.extensions
        run=only(r for r in report.runs if r.enabled && r.seed==e.seed)
        p=only(p for p in run.people if p.actor==e.actor)
        @test e.prefix_matched==report.seconds
        @test last(p.trips).arrival===nothing
        @test e.trips[length(p.trips)].depart==last(p.trips).depart
        @test [k for k in e.pickups if k.t<=report.seconds]==p.pickups
        @test [d for d in e.deposits if d.t<=report.seconds]==p.deposits
    end
    for p in [report.example...;report.extensions...]
        distances=Dict(t=>hypot(x-report.home[1],z-report.home[2]) for (t,x,z) in p.path)
        for trip in p.trips
            @test distances[trip.depart]>report.clearing
            @test trip.arrival===nothing || distances[trip.arrival]<=report.deposit
            @test all(t<trip.depart || (trip.arrival!==nothing && t>=trip.arrival) ||
                      d>report.deposit for (t,d) in distances)
        end
    end
end
