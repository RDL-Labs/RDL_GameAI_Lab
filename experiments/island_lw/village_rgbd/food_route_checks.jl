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
    for (i,d) in enumerate((2.5,2.,1.5))
        plan=walk()
        now=(i-1)*1_000_000
        @test offer!(plan,crop(d);t=now,yaw=90.)
        @test plan["food_stride"].built==(i==1)
        @test plan["approach_angle"]≈0. && plan["approach_span"]≈.5
        receipt!(now,(.5,0.))
    end
    @test arrival["last_food_route"]["status"]=="handed_off"
    @test arrival["mode"]=="approach" && !haskey(arrival,"completed")
    @test LW.configured_near_food(false,crop(1.),Dict())["action"]=="pickup"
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
