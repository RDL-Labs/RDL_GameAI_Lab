include("lesson_checks.jl")

@testset "The common camp and each resident's food store are distinct" begin
    base=JSON3.read(read(ARGS[1]))
    scene=LW.island_village(NamedTuple(base.scene),"four_houses")
    houses=LW.personal_houses(scene,LW.IDS)
    by_actor=Dict(h.owner=>h for h in houses)
    a,b=LW.IDS[1:2]
    ha,hb=by_actor[a],by_actor[b]
    camp=Tuple(scene.home)
    roster=(house_storage_actors=[a],)
    setup(spec;focus=true,shared=false)=LW.configured_house_stores(spec,by_actor,focus,shared)
    @test isempty(setup(scene;focus=false,shared=true))
    @test length(setup((house_storage_actors=LW.IDS,)))==4
    @test_throws "house_storage_requires_own_village_house" setup(roster;focus=false)
    @test_throws "house_storage_requires_own_village_house" setup(roster;shared=true)
    @test_throws "house_storage_requires_own_village_house" setup((house_storage_actors=[a,a],))
    @test_throws "house_storage_requires_own_village_house" setup((house_storage_actors=["visitor"],))
    locations=setup(roster)
    can_access(actor,p)=LW.food_store_access(locations,actor,p,LW.home_activity_inside(p,camp))
    @test !can_access(a,camp)
    @test can_access(b,camp)
    @test !can_access(a,hb.rest_position)
    @test !can_access(b,ha.rest_position)
    @test !can_access(a,ha.entrance)
    @test can_access(a,ha.rest_position)
    edge=ha.rest_position.+(ha.radius*LW.HOUSE_IDLE_RULES.arrival_fraction,0.)
    @test can_access(a,edge)
    @test !can_access(a,edge.+(1e-6,0.))

    # The common room condition also gates attempts to take food.
    overrides=LW.configured_body_overrides(false,false)
    routine(p)=LW.configured_routine_priority(true,false,true,LW.home_activity_inside(p,camp),
        2,"exploration",0,base.clock.day_us,false,overrides;at_store=can_access(a,p))
    @test routine(camp)===nothing
    @test routine(ha.rest_position)["action"]=="retrieve"

    # Delivery must not complete at the fire, while blocked or by going idle.
    state=LW.configured_house_state()
    rows=[LW.D("cost"=>1.,"clear"=>true,"ref"=>string(i-1)) for i in eachindex(LW.ANGLES)]
    order(p;blocked=false,delivery=true)=LW.configured_house_plan!(state,ha,p,0.,0,base.clock.day_us,rows;blocked,delivery)
    @test !LW.configured_house_delivery(state,false,true,true,false,true)
    @test !LW.configured_house_delivery(state,true,false,true,false,true)
    @test !LW.configured_house_delivery(state,true,true,true,false,false)
    @test LW.configured_house_delivery(state,true,true,true,false,true)
    @test order(camp;blocked=true)===nothing && state["mode"]=="active"
    @test order(camp)["action"]=="walk" && state["mode"]=="delivering"
    # Already awake with cargo. A small change in appetite should not reset
    # the destination outside the camp. Real interruptions still apply.
    @test !LW.configured_house_wake!(state,1,base.clock.day_us,.4;inside=false)
    for interrupt in ((;notice=true),(;busy=true),(;danger=true))
        copy_state=deepcopy(state)
        @test LW.configured_house_wake!(copy_state,1,base.clock.day_us,.4;inside=false,interrupt...)
        @test copy_state["mode"]=="active"
    end
    @test LW.configured_house_delivery(state,true,true,false,false,true)
    @test order(ha.entrance)["action"]=="walk"
    @test order(edge;blocked=true)===nothing
    work=order(edge)
    @test work["action"]=="deposit" && work["configured_observation"]
    @test state["mode"]=="delivering" && state["entries"]==0

    foods=(shared=zeros(Int,8),personal=Dict(a=>zeros(Int,8),b=>zeros(Int,8)))
    foods.personal[a][LW.RDLBody.SPOILED_FOOD]=1
    cue(p)=LW.store_odor_signal(foods,p,camp;house_stores=locations)
    @test cue(ha.rest_position)>cue(camp)
    @test cue(ha.rest_position)==LW.store_odor_signal(foods,camp,camp)
end
