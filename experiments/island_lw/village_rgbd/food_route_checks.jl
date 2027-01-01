include("house_route_checks.jl")

@testset "Approach the observed crop, leave the pickup to LW" begin
    samples(low=LW.ApproachPoint[])=(;range=4.8,surface=(;low,upper=LW.ApproachPoint[],floor=LW.ApproachPoint[]))
    crop(d=2.5;ref=0)=LW.D("right"=>0.,"forward"=>d,"distance"=>d,"ref"=>ref)
    walk()=LW.D("goal_arrival_target"=>0,"question"=>"target_nearer","action"=>"walk","method"=>"step_0")
    arrival=LW.goal_arrival_state()
    LW.goal_arrival_update!(arrival,crop(),0,1.,0)
    offer!(plan,food=crop();surface=samples(),t=0,yaw=0.)=
        LW.configured_food_stride!(plan,arrival,food,surface,yaw,.5,0,t)
    receipt!(t,motion,status="performed")=
        LW.configured_food_stride_result!(arrival,t,motion,status,LW.D("energy"=>-.1))
    for change in (LW.D("goal_arrival_target"=>1),LW.D("action"=>"scan"),LW.D("action"=>"pickup"),
                   LW.D("gradient_roll"=>true),LW.D("method"=>"escape","question"=>"movement_progress"))
        plan=merge(walk(),change)
        @test !offer!(plan) && !haskey(plan,"approach_angle")
    end
    @test !offer!(walk(),crop(1.25))
    @test !offer!(walk(),crop(5.))
    @test !offer!(walk(),merge(crop(),LW.D("acquisition"=>"fishing")))
    @test !offer!(walk();surface=samples([(x,.75) for x in -2.:.1:2.]))
    @test !haskey(arrival,"food_route")
    # Facing east: only local observations and relative deltas are available.
    # At 1.5 LW the cheaper short stride now beats the old endpoint.
    for (i,(d,kind,span)) in enumerate(((2.5,:straight,.5),(2.,:continue_route,.5),(1.5,:corridor,.375)))
        plan=walk()
        now=(i-1)*1_000_000
        @test offer!(plan,crop(d);t=now,yaw=90.)
        @test plan["food_stride"].kind==kind
        @test plan["food_stride"].built==(kind!=:continue_route)
        @test plan["approach_angle"]≈0. && plan["approach_span"]≈span
        receipt!(now,(span,0.))
    end
    @test arrival["last_food_route"]["status"]=="handed_off"
    @test arrival["mode"]=="approach" && !haskey(arrival,"completed")
    @test LW.configured_near_food(false,crop(1.125),Dict())["action"]=="pickup"
    # A failed step expands the local corridor. It is not a failed pickup.
    @test offer!(walk())
    failed=arrival["food_route"]["trial"]
    receipt!(0,(0.,0.),"blocked")
    receipt!(0,(0.,0.),"blocked")
    @test failed["elapsed"]==1 && failed["H"]>0 && arrival["H"]==0.
    other=walk()
    @test offer!(other;t=1_000_000)
    @test failed["status"]=="failed" && other["food_stride"].pressure>0 && other["approach_angle"]!=0.
    receipt!(1_000_000,(0.,0.),"blocked")
    changed=arrival["food_route"]["trial"]
    arrival["entries"]+=1
    same_ref=walk()
    @test offer!(same_ref;t=2_000_000) && same_ref["food_stride"].built
    @test same_ref["food_stride"].pressure==0. && changed["status"]=="interrupted"
    receipt!(2_000_000,(0.,.5))
    old=arrival["food_route"]["trial"]
    @test offer!(walk(),crop(2.);t=4_000_000)
    @test old["status"]=="interrupted"
    LW.configured_close_food_route!(arrival,"interrupted","left_food_approach")
    @test !haskey(arrival,"food_route")
end

@testset "Compare interaction positions, not a prescribed endpoint" begin
    radius=LW.HUMAN_COLLISION_RADIUS
    reach=LW.FOOD_PICKUP_REACH
    rules=LW.HOUSE_ROUTE_RULES
    clear=(low=LW.ApproachPoint[],upper=LW.ApproachPoint[],floor=LW.ApproachPoint[])
    choose(d;surface=clear,bearing=nothing,prior=nothing,span=.5,uncertainty=.25)=
        LW.food_approach_choice(surface,(0.,d),radius,span,1.,0.,rules,reach,
            uncertainty,1.,bearing,prior)
    # A complete corridor and a feasible local turn lose to cheap straight travel.
    simple=choose(2.5;bearing=30.)
    @test simple.kind==:straight
    @test simple.scores[2]>simple.scores[3] && simple.scores[2]>simple.scores[4]
    turn=choose(2.5;surface=merge(clear,(low=[(-.3,.3)],)),bearing=30.)
    @test turn.kind==:local_step && turn.scores[3]>max(turn.scores[2],turn.scores[4])
    @test choose(2.5;prior=[(.45,.45),(0.,1.5)]).kind!=:continue_route
    @test choose(2.5;prior=simple.path.points).kind==:continue_route
    @test choose(2.5;prior=[(0.,.25)]).scores[1]===nothing
    # Holding distance varies with the observed scene/stride; unobserved
    # or obstructed endpoints do not get the same expected reach.
    choices=[choose(d) for d in (1.31,1.7,2.05,2.5,3.3)]
    @test all(c->0<=c.field.distance<=reach && c.positions>1,choices)
    @test length(unique(round(c.field.distance;digits=3) for c in choices))>1
    path=(point=(0.,1.5),cost=1.)
    field(surface,u)=LW.food_approach_field(surface,(0.,2.5),path,reach,radius,u,1.)
    @test field(clear,.1).chance>field(clear,.4).chance
    @test field(merge(clear,(low=[(0.,2.)],)),.25).expected < field(clear,.25).expected
    @test field(merge(clear,(low=[(0.,2.)],)),.25).expected == -path.cost
    side=choose(2.5;surface=merge(clear,(low=[(.05,.7)],)))
    @test side.kind==:corridor && side.scores[2]===nothing
    @test first(side.path.points)[1]<0
    # The first candidate can be obstructed while the final crop is not.
    @test choose(2.5;surface=merge(clear,(low=[(x,.7) for x in -2.:.1:2.],)))===nothing
    @test choose(1.4;span=1.5).field.distance<=reach
end
