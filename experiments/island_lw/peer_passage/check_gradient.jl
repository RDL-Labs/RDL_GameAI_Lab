using Test
include("gradient_compare.jl")
include("gradient_probe.jl")
load_gradient_probe()

@testset "Egocentric observations and approach pressure" begin
    rules=gradient_rules
    @test configured_peer_gradient(BODY_ACTION,HUMAN_COLLISION_RADIUS)===nothing
    track(d;v=0.,x=0.)=(;position=(x,d),velocity=(0.,v))
    risk(t)=peer_pressure(t,(0.,rules.step),rules)
    @test 0<risk(track(10.))<risk(track(3.))<risk(track(.625))
    @test risk(track(3.;v=-.5))>risk(track(3.))>risk(track(3.;v=.25))
    @test risk(track(3.;v=.5))==risk(track(3.;v=1.))==risk(track(-1.))==0.
    @test risk(track(2.;x=-1.))==risk(track(2.;x=1.))<risk(track(2.))
    @test risk(track(0.))==0.
    @test peer_pressure(track(1.;v=-.5),(0.,0.),rules)>0
    # Advance, turn right, and see the same stationary peer to our left.
    person(angle,lo,hi)=D("angle"=>angle,"range_lower"=>lo,"range_upper"=>hi,
        "distance"=>(lo+hi)/2,"contact"=>hi<=1.25,"ref"=>"B")
    receipt=D("actor"=>"A","right"=>0.,"forward"=>.5,"yaw"=>90.,
        "before_us"=>0,"after_us"=>1_000_000)
    p=person(-90.,0.,1.25)
    @test peer_estimate(p,(0.,1.625),receipt,rules).velocity==(0.,0.)
    @test peer_estimate(p,(0.,3.),receipt,rules).velocity==(.5,0.)
    view(t,peers...)=D("capture_us"=>t,"peers"=>peers)
    old=view(0,person(0.,2.,4.))
    @test only(observed_peers!("A",old,nothing,rules)).velocity==(0.,0.)
    @test only(observed_peers!("A",view(1_000_000,p),receipt,rules)).velocity==(.5,0.)
    observed_peers!("A",old,nothing,rules)
    @test only(observed_peers!("A",view(2_000_000,p),receipt,rules)).velocity==(0.,0.)
    @test isempty(observed_peers!("A",nothing,nothing,rules))
    @test !haskey(peer_observations,"A")
    options(xs...)=gradient_choices(xs,0.,.5,nothing,rules)
    @test options(track(3.)).left.field.expected>options(track(3.)).straight.field.expected
    @test options(track(3.;x=.25)).left.field.expected>options(track(3.;x=.25)).right.field.expected
    @test options(track(3.;x=-.25)).left.field.expected<options(track(3.;x=-.25)).right.field.expected
    @test options(track(3.),track(3.)).left.field.expected<options(track(3.)).left.field.expected
    @test options(track(.1)).straight.candidate==(0.,0.)
    @test options(track(-1.)).straight.candidate==(0.,1.)
end

@testset "Movement remains the parent's walk" begin
    a=first(LW.IDS)
    state=outing[]=outing_state(20261009,false)
    reset_gradient!()
    plan=D("action"=>"walk","method"=>"step_0","direction"=>2,"approach_angle"=>0.)
    sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>3.,"range_lower"=>2.,
        "range_upper"=>4.,"contact"=>false,"ref"=>LW.IDS[2])])
    for protected in (merge(plan,D("safety"=>true)),merge(plan,D("house_target"=>D())),
                      merge(plan,D("action"=>"run")),merge(plan,D("action"=>"rest")))
        before=copy(protected)
        gradient_walk!(a,0,protected,0.,sight,nothing,nothing)
        @test protected==before
    end
    before=copy(plan)
    gradient_walk!(a,0,plan,0.,nothing,nothing,nothing)
    @test plan==before && isempty(peer_steps)
    gradient_walk!(a,0,plan,0.,sight,nothing,nothing)
    @test plan["approach_angle"]!=0 && !only(peer_steps).near
    @test plan["method"]==before["method"] && plan["action"]=="walk"
    # An outstanding side trial must not suppress the next correction.
    again=copy(before)
    gradient_walk!(a,1,again,0.,merge(sight,D("capture_us"=>1_000_000)),nothing,nothing)
    @test again==plan && length(peer_steps)==2
    @test state.pending[a].attempt.source==0
    empty!(frames)
    push!(frames,(positions=[(0.,0.),(0.,.3),(1.,0.),(2.,0.)],))
    outing_feedback!(state,0,Dict(a=>(.3,0.),LW.IDS[2]=>(0.,.3)))
    @test only(state.people[a].turns).status==:unknown
    @test snapshot(state.people[a].side,OUTING_MODE).right_probability==.5
end

@testset "Losing sight during a pass" begin
    a,b=LW.IDS[1:2]
    for absent in (nothing,D("capture_us"=>1_000_000,"peers"=>Any[]))
        state=outing[]=outing_state(20261009,false)
        reset_gradient!()
        intent=D("action"=>"walk","direction"=>2,"approach_angle"=>0.)
        sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>3.,
            "range_lower"=>2.,"range_upper"=>4.,"contact"=>false,"ref"=>b)])
        gradient_walk!(a,0,copy(intent),0.,sight,nothing,nothing)
        @test state.pending[a].peer==b && only(peer_steps).risk>0
        empty!(frames)
        push!(frames,(positions=[(0.,0.),(0.,3.),(1.,0.),(2.,0.)],))
        outing_feedback!(state,0,Dict(a=>(0.,.5),b=>(0.,3.)))
        @test state.pending[a].travel>0
        next_plan=copy(intent)
        gradient_walk!(a,1,next_plan,0.,absent,nothing,nothing)
        @test next_plan==intent && length(peer_steps)==1
        @test !haskey(peer_observations,a) && !haskey(state.near,a)
        push!(frames,(positions=[(0.,.5),(0.,3.),(1.,0.),(2.,0.)],))
        outing_feedback!(state,1,Dict(a=>(0.,1.),b=>(0.,3.)))
        @test !haskey(state.pending,a) && only(state.people[a].turns).status==:unknown
    end
end

@testset "Matched seeds, independent contacts and delivery receipts" begin
    report=JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"gradient.json"))))
    @test report.source_sha==gradient_reference.source_sha
    @test report.seconds==gradient_reference.seconds
    @test report.diameter==gradient_rules.diameter
    @test report.settings==JSON3.read(JSON3.write(gradient_rules))
    for mode in ("turn","gradient")
        @test [r.seed for r in report.runs if r.mode==mode]==
            [r.seed for r in gradient_reference.runs if r.enabled]
    end
    for r in report.runs
        @test Tuple(p.actor for p in r.people)==LW.IDS
        @test sum(e->e.stop-e.start+1,r.episodes;init=0)==r.pair_seconds
        @test all(e->1<=e.start<=e.stop<=report.seconds && 0<=e.closest<=report.diameter &&
            e.a!=e.b && e.a in LW.IDS && e.b in LW.IDS,r.episodes)
        if r.mode=="turn"
            @test r.people==only(v for v in gradient_reference.runs if v.seed==r.seed && v.enabled).people
        else
            s=r.changes
            @test 0<=s.outside<=s.changed<=s.closing<=s.visible
            @test 0<=s.blocked<=s.changed-s.hold && s.half+s.hold<=s.changed
            @test s.left+s.right<=s.changed
        end
        for p in r.people
            refs=[op for d in p.deposits for op in d.refs]
            @test allunique(refs) && p.unloaded==length(refs)
            @test all(d->all(op->any(k->k.op==op && k.t<d.t,p.pickups),d.refs),p.deposits)
            @test all(t->1<=t.depart<=report.seconds &&
                (t.arrival===nothing || t.depart<t.arrival<=report.seconds),p.trips)
            @test all(t->t.status!="touch" || any(e->e.start<=t.done<=e.stop &&
                minmax(String(e.a),String(e.b))==minmax(String(p.actor),String(t.peer)),r.episodes),p.turns)
        end
    end
end
