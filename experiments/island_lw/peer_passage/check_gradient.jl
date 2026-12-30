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
    previous=merge(rules,(body_obstacle=false,))
    @test gradient_choices([track(.1)],0.,.5,nothing,previous).straight.candidate==(0.,0.)
    @test options(track(-1.)).straight.candidate==(0.,1.)
end

@testset "Visible body and sampled obstacle use the same surface cost" begin
    rules=gradient_rules
    previous=configured_peer_gradient(BODY_ACTION,HUMAN_COLLISION_RADIUS;
        enabled=true,body_obstacle=false)
    step=(0.,rules.step)
    center=1.
    surface=center-HUMAN_COLLISION_RADIUS
    moving=(position=(0.,center),velocity=step)
    still=(position=moving.position,velocity=(0.,0.))
    @test peer_cost(moving,step,previous,nothing)==0.
    for rho in ("coarse","fine")
        obstacle=D("rho"=>rho,"groups"=>[D("kind"=>"obstacle","points"=>[(0.,surface)])])
        terrain=LW.rho_local_field(obstacle;span=rules.step)
        expected=LW.rho_local_potential(terrain,step,0.).repulsion
        @test peer_cost(moving,step,rules,terrain)≈expected>0.
        @test peer_cost(still,step,rules,terrain)≈max(expected,peer_pressure(still,step,rules))
    end
    @test peer_cost(moving,step,rules,nothing)>peer_cost(moving,(0.,0.),rules,nothing)>0.
    far=(position=(0.,4.),velocity=(0.,0.))
    @test peer_cost(far,step,rules,nothing)==peer_pressure(far,step,rules)>0.
    @test peer_cost(merge(far,(velocity=step,)),step,rules,nothing)==0.
    @test peer_cost(still,step,rules,nothing)>peer_cost(still,(-.5,0.),rules,nothing)
    @test peer_cost(still,(-.5,0.),rules,nothing)==peer_cost(still,(.5,0.),rules,nothing)
end

@testset "Steering is independent of the parent and movement purpose" begin
    a,b=LW.IDS[1:2]
    sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>3.,"range_lower"=>2.,
        "range_upper"=>4.,"contact"=>false,"ref"=>b)])
    for extra in (D("safety"=>true),D("learning_target"=>D()),D("house_target"=>D()),
                  D("camp_trade_target"=>D()),D("social_peer"=>b),D("action"=>"run"))
        outing[]=outing_state(20261009,false)
        reset_gradient!()
        plan=merge(D("action"=>"walk","direction"=>2,"method"=>"chosen"),extra)
        before=deepcopy(plan)
        gradient_walk!(a,0,plan,0.,nothing,nothing,nothing)
        @test plan==before && isempty(peer_steps)
        gradient_walk!(a,0,plan,0.,sight,nothing,nothing)
        s=only(peer_steps)
        @test s.risk>s.remaining && (s.turn!=0 || s.pace!=1)
        @test all(plan[k]==v for (k,v) in before)
        span=plan["action"]=="run" ? BODY_ACTION.run_distance : BODY_ACTION.walk_distance
        @test s.risk≈peer_cost((position=(0.,3.),velocity=(0.,0.)),(0.,span),gradient_rules,nothing)
        @test movement_intent(before,gradient_rules,nothing,.5).span==
            (plan["action"]=="run" ? span/2 : span)
        @test movement_intent(merge(before,D("approach_span"=>.125)),gradient_rules).span==.125
    end
    @test movement_intent(D("action"=>"walk","approach_span"=>0.),gradient_rules)===nothing
end

@testset "Only feasible observed landings can divert a climb" begin
    a,b=LW.IDS[1:2]
    sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>1.,"range_lower"=>.75,
        "range_upper"=>1.25,"contact"=>true,"ref"=>b)])
    for right in (false,true)
        outing[]=outing_state(20261009,false)
        reset_gradient!()
        plan=D("action"=>"climb","direction"=>2,"method"=>"climb_0")
        rows=[D("direction"=>i,"clear"=>i==2 || (i==3 && right),
            "cost"=>i==1 ? nothing : 1.,"distance"=>1.) for i in 0:4]
        rows[2]["clear"]=true # left landing clear but beyond body capacity
        motion=movement_intent(plan,gradient_rules,rows)
        gradient_walk!(a,0,plan,0.,sight,nothing,nothing;motion)
        s=only(peer_steps)
        @test plan==D("action"=>"climb","direction"=>(right ? 3 : 2),"method"=>"climb_0")
        @test s.pace==1 && s.turn==(right ? 45 : 0)
        @test s.risk>0 && (s.remaining<s.risk)==right
    end
end

@testset "Movement remains the parent's walk" begin
    a=first(LW.IDS)
    state=outing[]=outing_state(20261009,false)
    reset_gradient!()
    plan=D("action"=>"walk","method"=>"step_0","direction"=>2,"approach_angle"=>0.)
    sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>3.,"range_lower"=>2.,
        "range_upper"=>4.,"contact"=>false,"ref"=>LW.IDS[2])])
    for protected in (merge(plan,D("action"=>"rest")),merge(plan,D("action"=>"deposit")))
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
    a,b,c=LW.IDS[1:3]
    for mode in (:missing,:empty,:no_hook,:rest,:replacement,:same)
        state=outing[]=outing_state(20261009,false)
        reset_gradient!()
        trial_seconds[]=4
        person=state.people[a]
        intent=D("action"=>"walk","direction"=>2,"approach_angle"=>0.)
        sight=D("capture_us"=>0,"peers"=>[D("angle"=>0.,"distance"=>3.,
            "range_lower"=>2.,"range_upper"=>4.,"contact"=>false,"ref"=>b)])
        gradient_walk!(a,0,copy(intent),0.,sight,nothing,nothing)
        @test state.pending[a].peer==b && only(peer_steps).risk>0
        empty!(frames)
        push!(frames,(positions=[(0.,0.),(0.,3.),(1.,0.),(2.,0.)],))
        outing_feedback!(state,0,Dict(a=>(0.,.5),b=>(0.,3.)))
        @test state.pending[a].travel>0
        learned=snapshot(person.side,OUTING_MODE)
        stream=copy(person.side.loop.rng)
        next_plan=mode==:rest ? D("action"=>"rest") : copy(intent)
        next_sight=D("capture_us"=>1_000_000,"peers"=>Any[])
        if mode in (:replacement,:same,:rest)
            peer=mode==:same ? b : c
            push!(next_sight["peers"],merge(only(sight["peers"]),D("ref"=>peer)))
        end
        if mode!=:no_hook
            gradient_walk!(a,1,next_plan,0.,mode==:missing ? nothing : next_sight,nothing,nothing)
        end
        if mode==:same
            @test state.pending[a].attempt.source==0 && isempty(person.turns)
            @test person.side.loop.rng==stream
            continue
        elseif mode==:replacement
            @test state.pending[a].peer==c && state.pending[a].attempt.source==1
            @test person.side.loop.trial.source==1 && state.near[a]==c
            @test only(keys(peer_observations[a].points))==c
            @test only(person.turns).peer==b && only(person.turns).status==:unknown
            rand(stream) # a new choice for C uses exactly one new draw
        else
            @test next_plan==(mode==:rest ? D("action"=>"rest") : intent) && length(peer_steps)==1
            @test !haskey(state.near,a)
            if mode!=:no_hook
                @test !haskey(state.pending,a) && person.side.loop.trial===nothing
                @test only(person.turns).status==:unknown
            end
            if mode in (:missing,:empty)
                @test !haskey(peer_observations,a)
            end
        end
        @test person.side.loop.rng==stream && snapshot(person.side,OUTING_MODE)==learned
        push!(frames,(positions=[(0.,.5),(0.,3.),(1.,0.),(2.,0.)],))
        # An unseen B crosses A. Only the world can record the contact.
        outing_feedback!(state,1,Dict(a=>(0.,1.),b=>(0.,0.),c=>(1.,0.)))
        @test first(person.turns).status==:unknown && first(person.turns).peer==b
        @test count(t->t.peer==b,person.turns)==1
        @test !haskey(state.pending,a) && person.side.loop.trial===nothing
    end
end

# A visibility audit keeps detailed records per seed outside the repository.
# Check those receipts directly alongside the archived single-turn control.
function gradient_report(path)
    isdir(path) || return JSON3.read(read(path))
    report=JSON3.read(read(joinpath(path,"movement.json")))
    old=JSON3.read(read(joinpath(@__DIR__,"gradient.json")))
    @test old.source_sha==report.source_sha && old.seconds==report.seconds
    runs=Any[r for r in old.runs if r.mode=="turn"]
    for r in report.runs
        trial=JSON3.read(read(joinpath(path,"movement-outing-$(r.seed).json")))
        @test trial.seed==r.seed && length(trial.episodes)==r.contacts
        @test trial.pair_seconds==r.pair_seconds
        @test r.invalid==r.different==0
        trips=[t for p in trial.people for t in p.trips]
        @test length(trips)==r.trips && count(t->t.arrival!==nothing,trips)==r.returns
        @test count(t->t.arrival!==nothing && t.load>0,trips)==r.loaded
        @test sum(p->length(p.pickups),trial.people)==r.pickups
        @test sum(p->p.unloaded,trial.people)==r.deposits
        classes=[m for m in report.movements if m.seed==r.seed]
        @test sum(m->m.visible,classes)==r.visible==trial.changes.visible
        @test sum(m->m.changed,classes)==r.changed==trial.changes.changed
        @test sum(m->m.blind,classes)==r.empty
        push!(runs,(;trial...,mode="gradient"))
    end
    @test all(v==sum(r->r[k],report.runs) for (k,v) in pairs(report.totals))
    (;report.source_sha,report.seconds,report.settings,diameter=report.settings.diameter,runs)
end

@testset "Matched seeds, independent contacts and delivery receipts" begin
    report=gradient_report(get(ARGS,1,joinpath(@__DIR__,"gradient.json")))
    @test report.source_sha==gradient_reference.source_sha
    @test report.seconds==gradient_reference.seconds
    @test report.diameter==gradient_rules.diameter
    # The original archived six-seed run predates the body_obstacle switch.
    expected_settings=haskey(report.settings,:body_obstacle) ? gradient_rules :
        Base.structdiff(gradient_rules,(body_obstacle=true,))
    @test report.settings==JSON3.read(JSON3.write(expected_settings))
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
