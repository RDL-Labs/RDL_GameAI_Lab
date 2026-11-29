using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")
isdefined(LW,:configured_processing_sample!) || Base.include(LW,
    joinpath(@__DIR__,"../../src/lw/configured_paths/processing_demonstration.jl"))

const DEMO_CHECK_OBSERVER=LW.IDS[1]
const DEMO_CHECK_TEACHER=LW.IDS[2]
const DEMO_CHECK_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3])]
const DEMO_CHECK_PACKET_FIELDS=Set(["observer","peer","source","capture_us","appearance","place","activity"])

function demo_check_fixture()
    demo_world=LW.world(true)
    for (index,actor) in enumerate(LW.IDS)
        demo_world.inventory[actor]=0
        demo_world.bodies[actor]=LW.RDLBody.Body(10.,0.,90.,0.)
        demo_world.positions[actor]=(100. + index,100.)
    end
    demo_world.positions[DEMO_CHECK_OBSERVER]=(0.,0.)
    demo_world.positions[DEMO_CHECK_TEACHER]=(0.,.75)
    demo_stores=Dict(actor=>0 for actor in LW.IDS)
    demo_foods=LW.food_resources((typed_food=true,food_batch_expiry=true,),demo_world,Any[],Int[],0,demo_stores)
    demo_cargo=Dict(actor=>Any[] for actor in LW.IDS)
    demo_activities=Dict(DEMO_CHECK_TEACHER=>(nothing,nothing,"process_food",nothing,"processing"))
    (;w=demo_world,foods=demo_foods,stores=demo_stores,cargo=demo_cargo,ledger=Any[],activities=demo_activities)
end

function demo_check_view(fixture;now=1_000_000,yaw=0.,facilities=DEMO_CHECK_FACILITIES,
        activities=fixture.activities,display_index=1,illumination=1.)
    LW.configured_processing_demonstration_view(fixture.w,fixture.foods,DEMO_CHECK_OBSERVER,
        DEMO_CHECK_TEACHER,yaw,now,facilities;activities,display_index,illumination)
end

function demo_check_snapshot(fixture)
    deepcopy((food=LW.food_snapshot(fixture.foods),inventory=fixture.w.inventory,
        bodies=Dict(actor=>LW.bodydict(fixture.w.bodies[actor]) for actor in LW.IDS),
        stores=fixture.stores,cargo=fixture.cargo,ledger=fixture.ledger))
end

function demo_check_roundtrip(value)
    checkpoint=IOBuffer();serialize(checkpoint,value);seekstart(checkpoint)
    deserialize(checkpoint)
end

@testset "demonstration samples keep custody, deadlines and single grants" begin
    fixture=demo_check_fixture();teacher=DEMO_CHECK_TEACHER
    @test LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,3,0)==1
    @test fixture.foods.inventory[teacher]==[3]
    @test fixture.w.inventory[teacher]==length(fixture.cargo[teacher])==1
    @test fixture.cargo[teacher]==[nothing]
    @test LW.food_quality(fixture.foods,teacher,1)==2
    @test LW.food_inventory_deadline(fixture.foods,teacher,1)==LW.FOOD_LIFETIME_DAYS[3]
    @test LW.food_prepared_us(fixture.foods,teacher,1)===nothing
    @test fixture.foods.added[3]==1 && fixture.stores[teacher]==0
    @test only(fixture.ledger)["source"]=="processing_demonstration_sample"
    @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(fixture.foods)===nothing
    before_repeat=demo_check_snapshot(fixture)
    @test LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,3,1)==0
    # A changed request cannot turn the same lesson into a second grant.
    @test LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,5,2)==0
    @test demo_check_snapshot(fixture)==before_repeat
    restored=demo_check_roundtrip(fixture)
    @test LW.configured_processing_sample!(restored.foods,restored.w,restored.cargo,restored.ledger,teacher,3,3)==0
    @test demo_check_snapshot(restored)==before_repeat
    @test LW.configured_processing_sample!(restored.foods,restored.w,restored.cargo,restored.ledger,
        DEMO_CHECK_OBSERVER,3,4)==1
    @test LW.configured_processing_sample!(restored.foods,restored.w,restored.cargo,restored.ledger,
        teacher,5,5;lesson="fish-demonstration")==1
    @test LW.food_inventory_deadline(restored.foods,teacher,2)==1
    LW.food_expire_batches!(restored.foods,Any[],Int[],0,1)
    @test restored.foods.inventory[teacher]==[3,LW.RDLBody.SPOILED_FOOD]
    @test restored.foods.game.expired_by_kind[5]==1
    @test restored.w.inventory[teacher]==length(restored.cargo[teacher])==2
    @test LW.food_audit!(restored.foods,restored.w,Int[],0,restored.stores)===nothing
    @test LW.food_age_audit!(restored.foods)===nothing
    @test_throws ErrorException LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,
        fixture.ledger,teacher,0,6;lesson="invalid-kind")
end

@testset "only the displayed food and visible work features leave the boundary" begin
    fixture=demo_check_fixture();teacher=DEMO_CHECK_TEACHER
    @test demo_check_view(fixture)===nothing
    LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,3,0)
    packet=demo_check_view(fixture)
    @test packet!==nothing
    @test Set(keys(packet))==DEMO_CHECK_PACKET_FIELDS
    @test packet["observer"]==DEMO_CHECK_OBSERVER && packet["peer"]==teacher
    @test packet["source"]=="ob:1000000:$(DEMO_CHECK_OBSERVER)" && packet["capture_us"]==1_000_000
    @test packet["appearance"]==LW.RDLBody.FOOD_APPEARANCE[3]
    @test packet["place"]=="visible_facility:brown" && packet["activity"]=="processing"
    @test demo_check_view(fixture;activities=Dict())===nothing
    resting=Dict(teacher=>(nothing,nothing,"rest",nothing,"performed"))
    @test demo_check_view(fixture;activities=resting)["activity"]=="not_processing"
    LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,5,0;lesson="undisplayed-food")
    @test demo_check_view(fixture)==packet
    @test demo_check_view(fixture;display_index=2)["appearance"]==LW.RDLBody.FOOD_APPEARANCE[5]
    @test demo_check_view(fixture;display_index=3)===nothing
    # Private supplies and exact progress can change without changing what was
    # displayed. The learner receives no stock, recipe, success or timer fields.
    LW.food_quality_store_add!(fixture.foods,teacher,1,2,7)
    fixture.foods.personal[teacher][1]+=7;fixture.stores[teacher]+=7;fixture.foods.added[1]+=7
    fixture.foods.progress[teacher]=(UInt8(3),10)
    @test demo_check_view(fixture)==packet
    fixture.foods.progress[teacher]=(UInt8(3),100)
    @test demo_check_view(fixture)==packet
    different_capabilities=[merge(only(DEMO_CHECK_FACILITIES),(id=99,work_radius=99.,processing_kinds=[5]))]
    @test demo_check_view(fixture;facilities=different_capabilities)==packet
    @test all(!haskey(packet,key) for key in ("kind","inventory","stock","quality","deadline",
        "progress","work_stage","remaining_seconds","processing_kinds","facility_id","status","success"))
    @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
end

@testset "demonstration details require current close visible contact" begin
    fixture=demo_check_fixture();teacher=DEMO_CHECK_TEACHER
    LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,3,0)
    @test demo_check_view(fixture)!==nothing
    @test demo_check_view(fixture;yaw=180.)===nothing
    fixture.w.positions[teacher]=(0.,2.)
    @test demo_check_view(fixture)===nothing
    fixture.w.positions[teacher]=(0.,.75)
    push!(fixture.w.obstacles,LW.RDLMigrationProbe.Circle(0.,.35,.1))
    @test demo_check_view(fixture)===nothing
    empty!(fixture.w.obstacles)
    @test demo_check_view(fixture;illumination=0.)===nothing
    @test demo_check_view(fixture;illumination=1.)!==nothing
    @test demo_check_view(fixture;facilities=[])===nothing
    distant_place=[merge(only(DEMO_CHECK_FACILITIES),(x=2.,z=.5))]
    @test demo_check_view(fixture;facilities=distant_place)===nothing
    behind_place=[merge(only(DEMO_CHECK_FACILITIES),(x=0.,z=-.25))]
    @test demo_check_view(fixture;facilities=behind_place)===nothing
    side_place=[merge(only(DEMO_CHECK_FACILITIES),(x=.5,z=.5))]
    @test demo_check_view(fixture;facilities=side_place)!==nothing
    # The teacher remains visible while a separate obstacle hides the place.
    push!(fixture.w.obstacles,LW.RDLMigrationProbe.Circle(.25,.25,.1))
    visible_peer=LW.social_sight(fixture.w,DEMO_CHECK_OBSERVER,0.,1_000_000;
        activities=fixture.activities,illumination=1.)
    @test any(peer->peer["ref"]==teacher && peer["contact"],visible_peer["peers"])
    @test demo_check_view(fixture;facilities=side_place)===nothing
end

@testset "unavailable materials and equipment cannot advance work" begin
    fixture=demo_check_fixture();teacher=DEMO_CHECK_TEACHER
    before_missing=demo_check_snapshot(fixture)
    missing=LW.configured_processing_work_tick!(fixture.foods,fixture.w,teacher,3,DEMO_CHECK_FACILITIES,0)
    @test missing.status=="no_ingredient" && missing.energy==0
    @test demo_check_snapshot(fixture)==before_missing
    LW.configured_processing_sample!(fixture.foods,fixture.w,fixture.cargo,fixture.ledger,teacher,3,0)
    before_no_equipment=demo_check_snapshot(fixture)
    unavailable=LW.configured_processing_work_tick!(fixture.foods,fixture.w,teacher,3,[],1_000_000)
    @test unavailable.status=="preparation_unavailable" && unavailable.energy==0
    @test demo_check_snapshot(fixture)==before_no_equipment
    wrong_equipment=[merge(only(DEMO_CHECK_FACILITIES),(processing_kinds=[5],))]
    unsupported=LW.configured_processing_work_tick!(fixture.foods,fixture.w,teacher,3,wrong_equipment,2_000_000)
    @test unsupported.status=="preparation_unavailable" && unsupported.energy==0
    @test demo_check_snapshot(fixture)==before_no_equipment
    fixture.w.positions[teacher]=(10.,10.)
    before_far=demo_check_snapshot(fixture)
    distant=LW.configured_processing_work_tick!(fixture.foods,fixture.w,teacher,3,DEMO_CHECK_FACILITIES,3_000_000)
    @test distant.status=="preparation_unavailable" && distant.energy==0
    @test demo_check_snapshot(fixture)==before_far
    fixture.w.positions[teacher]=(0.,.75)
    before_body=fixture.w.bodies[teacher]
    worked=LW.configured_processing_work_tick!(fixture.foods,fixture.w,teacher,3,DEMO_CHECK_FACILITIES,4_000_000)
    @test worked.status=="processing"
    @test worked.energy≈LW.body_energy(before_body)-LW.body_energy(fixture.w.bodies[teacher])
    @test worked.energy>0
    @test fixture.foods.work_ticks[teacher]==1 && fixture.foods.progress[teacher]==(UInt8(3),1)
    @test fixture.foods.inventory[teacher]==[3] && fixture.foods.processed[3]==0
    @test fixture.w.inventory[teacher]==length(fixture.cargo[teacher])==1
    @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(fixture.foods)===nothing
end
