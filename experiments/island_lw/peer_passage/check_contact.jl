using Test
include("contact_probe.jl")
load_contact_probe()

@testset "Swept discs on the same LW second" begin
    @test configured_body_contact(BODY_ACTION)===nothing
    @test !configured_body_contact(BODY_ACTION;enabled=true).pain
    diameter=gradient_rules.diameter
    still=BodyContact.STILL
    function solve(points,steps;kwargs...)
        frame=BodyContact.solve(points,steps,diameter;kwargs...)
        @test first(frame.times)==0. && last(frame.times)==1. && issorted(frame.times)
        @test all(frame.travel .<= [hypot(s...)+1e-12 for s in steps])
        for i in eachindex(points), j in 1:i-1
            rel(k)=frame.paths[i][k].-frame.paths[j][k]
            @test all(passage_gap(rel(k),rel(k+1))>=diameter-1e-12
                for k in 1:length(frame.times)-1)
        end
        frame
    end
    # Endpoints alone would miss both bodies crossing in a second.
    start=[(-1.,0.),(1.,0.)]
    headon=solve(start,[(2.,0.),(-2.,0.)])
    @test only(headon.impacts).at≈.4
    @test only(headon.impacts).speed≈4.
    @test headon.travel≈[.8,.8]
    @test last(headon.paths[1])[1]<last(headon.paths[2])[1]
    @test isempty(solve(start,[(.5,0.),(-.5,0.)]).impacts)
    @test isempty(solve([(-1.,diameter),still],[(2.,0.),still]).impacts)
    touch=[still,(diameter,0.)]
    for step in (still,(-1.,0.),(0.,1.))
        @test isempty(solve(touch,[step,still]).impacts)
    end
    slide=solve(touch,[(.5,.2),still])
    @test only(slide.impacts).at==0.
    @test last.(slide.paths)==[(0.,.2),touch[2]]
    @test last.(solve(reverse(touch),[still,(.5,.2)]).paths)==reverse(last.(slide.paths))
    @test last.(solve(touch,[(.5,.2),still];clear=(i,p,q)->false).paths)==touch
    triple=solve([start[1],still,start[2]],[(1.,0.),still,(-1.,0.)])
    @test length(triple.impacts)==2 && last(triple.paths[2])==still
    # The first contact deflects the path into a second stationary body.
    corner=solve([still,(diameter,0.),(0.,.8)],[(.5,1.),still,still])
    @test length(corner.impacts)==2
    @test last(corner.paths[1])[2]≈.4
    @test_throws ArgumentError BodyContact.solve([still,still],[still,still],diameter)
end

@testset "Pressure is felt locally without disclosing a person" begin
    speed=BODY_ACTION.walk_distance
    sense(v)=ContactPain.sensation((1.,0.),90.,v,speed)
    @test sense(0.).level==sense(-.1).level==0.
    @test sense(speed/2).level==.25 && sense(speed).level==1.
    @test sense(speed).direction==(0.,1.)
    @test ContactPain.cost([sense(speed)],(0.,speed))==speed
    @test ContactPain.cost([sense(speed)],(-speed,0.))==0.
    @test ContactPain.cost([sense(speed)],(0.,-speed))==0.
    a=first(LW.IDS)
    reset_gradient!()
    setting=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    state=outing[]=contact_state(20261007,setting)
    walk()=D("action"=>"walk","direction"=>2)
    plan=walk()
    gradient_walk!(a,0,plan,0.,nothing,nothing,nothing;sensations=[sense(2speed)])
    @test only(peer_steps).risk>only(peer_steps).remaining
    @test isempty(state.near) && isempty(state.pending) && isempty(peer_observations)
    @test plan["approach_span"]==0.
    fresh=walk()
    gradient_walk!(a,1,fresh,0.,nothing,nothing,nothing)
    @test length(peer_steps)==1 && fresh==walk()
    # A brush on the front right can turn us left without anyone in view.
    brush=ContactPain.sensation(sincosd(45.),0.,speed,speed)
    gradient_walk!(a,2,walk(),0.,nothing,nothing,nothing;sensations=[brush])
    @test last(peer_steps).turn<0
    @test isempty(state.pending) && isempty(state.near) && state.people[a].side.loop.trial===nothing
end

@testset "Blocked at first contact is not an executed pass" begin
    a,b=LW.IDS[1:2]
    empty!(frames)
    push!(frames,(positions=[(0.,0.),(0.,gradient_rules.diameter)],))
    state=outing[]=merge(outing_state(20261007,true),(touches=Set([(a,b)]),))
    sight=D("peers"=>[D("ref"=>b,"angle"=>0.,"contact"=>true)])
    outing_turn!(a,0,D("action"=>"walk","direction"=>2),0.,sight)
    outing_feedback!(state,0,Dict(a=>(0.,0.),b=>(0.,gradient_rules.diameter)))
    @test only(state.people[a].turns).status==:blocked
    @test isempty(state.pending)
    @test all(s->s.executed==0,values(state.people[a].side.experience))
end
