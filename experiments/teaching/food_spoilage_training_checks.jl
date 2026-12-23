using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

const SPOILAGE_CHECK_ACTOR=first(LW.IDS)
const SPOILAGE_CHECK_KINDS=Tuple(k for k in LW.RDLBody.FOOD_KIND_IDS if k!=LW.RDLBody.SPOILED_FOOD)
const SPOILAGE_CHECK_COUNT=length(SPOILAGE_CHECK_KINDS)
const SPOILAGE_CHECK_DAY=17_280_000_000
const SPOILAGE_CHECK_FIELDS=Set(["observer","peer","capture_us","source",
    "normal_appearance","changed_appearance","cue"])
spoilage_check_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
spoilage_check_restore(value)=begin io=IOBuffer();serialize(io,value);seekstart(io);deserialize(io) end

function spoilage_check_fixture()
    scene=LW.world(true);empty!(scene.obstacles)
    for (index,actor) in enumerate(LW.IDS)
        scene.positions[actor]=(100. + index,100.)
    end
    scene.positions[SPOILAGE_CHECK_ACTOR]=(0.,0.)
    (;world=scene,station=LW.configured_food_spoilage_station((0.,.75)),
        map=LW.mb_map_state(SPOILAGE_CHECK_ACTOR))
end
spoilage_check_view(fixture;index=1,now=1_000_000,yaw=0.,illumination=1.)=
    LW.configured_food_spoilage_view(fixture.station,fixture.world,SPOILAGE_CHECK_ACTOR,
        yaw,now,index;illumination)

@testset "paired exhibits are real expiry transformations" begin
    fixture=spoilage_check_fixture();station=fixture.station
    kinds=SPOILAGE_CHECK_KINDS
    @test station["kinds"]==kinds && length(kinds)==length(LW.RDLBody.FOOD_KIND_IDS)-1
    @test LW.RDLBody.RAW_SHELLFISH in kinds && LW.RDLBody.COOKED_SHELLFISH in kinds
    normal=station["normal"];changed=station["changed"]
    @test Tuple(normal["foods"].inventory[normal["actor"]])==kinds
    @test changed["foods"].inventory[changed["actor"]]==fill(LW.RDLBody.SPOILED_FOOD,SPOILAGE_CHECK_COUNT)
    @test isempty(normal["foods"].game.expired_by_kind)
    @test all(get(changed["foods"].game.expired_by_kind,k,0)==1 for k in kinds)
    @test sum(values(changed["foods"].game.expired_by_kind))==SPOILAGE_CHECK_COUNT
    @test changed["foods"].game.expiry_day==maximum(LW.FOOD_LIFETIME_DAYS[k] for k in kinds)
    for sample in (normal,changed)
        @test sum(sample["foods"].initial)==SPOILAGE_CHECK_COUNT
        @test sum(sample["foods"].added)==0
        @test sum(values(sample["world"].inventory))==SPOILAGE_CHECK_COUNT
        @test sample["world"].consumed==0
        @test LW.food_audit!(sample["foods"],sample["world"],Int[],0,sample["stores"])===nothing
        @test LW.food_age_audit!(sample["foods"])===nothing
    end
    teacher=LW.D("position"=>(0.,.75))
    display=LW.configured_food_spoilage_setup!(teacher)
    @test LW.configured_food_spoilage_setup!(teacher)===display
    restored=spoilage_check_restore(teacher)
    @test LW.configured_food_spoilage_setup!(restored)===restored["food_spoilage_display"]
end

@testset "restore an in-progress seven-pair display without changing its curriculum" begin
    fixture=spoilage_check_fixture()
    station=fixture.station;position=station["position"]
    legacy=(1,2,3,4,5,7,8)
    station["kinds"]=legacy
    for (name,aged) in (("normal",false),("changed",true))
        sample=LW.configured_food_spoilage_samples(position;kinds=legacy,aged)
        station[name]=sample
        foods=sample["foods"]
        for counts in (foods.shared,foods.initial,foods.added,foods.consumed,foods.processed,
                       foods.scratch,foods.waste["counts"],values(foods.personal)...)
            resize!(counts,8)
        end
    end
    teacher=LW.D("position"=>position,"food_spoilage_display"=>station)
    for index in 1:3
        @test LW.configured_food_spoilage_tick!(fixture.map,station,fixture.world,
            SPOILAGE_CHECK_ACTOR,0.,index*1_000_000)
    end
    restored,actor_map=spoilage_check_restore((teacher,fixture.map))
    display=LW.configured_food_spoilage_setup!(restored)
    @test display===restored["food_spoilage_display"] && display["kinds"]==legacy
    @test LW.configured_food_spoilage_setup!(restored)===display
    for sample in (display["normal"],display["changed"])
        @test length(sample["foods"].initial)==length(LW.RDLBody.FOOD_KIND_IDS)
        @test LW.food_audit!(sample["foods"],sample["world"],Int[],0,sample["stores"])===nothing
        @test LW.food_age_audit!(sample["foods"])===nothing
    end
    lesson=actor_map["food_spoilage_training"]
    @test lesson==fixture.map["food_spoilage_training"]
    for index in 4:length(legacy)
        @test lesson["completed_us"]===nothing
        @test LW.configured_food_spoilage_tick!(actor_map,display,fixture.world,
            SPOILAGE_CHECK_ACTOR,0.,index*1_000_000)
    end
    @test lesson["completed_us"]==7_000_000
    @test Tuple(r["normal_appearance"] for r in lesson["records"])==
        Tuple(LW.RDLBody.FOOD_APPEARANCE[k] for k in legacy)
    @test !LW.configured_food_spoilage_tick!(actor_map,display,fixture.world,
        SPOILAGE_CHECK_ACTOR,0.,8_000_000)
    display["kinds"]=reverse(legacy)
    @test_throws ErrorException LW.configured_food_spoilage_setup!(restored)
    display["kinds"]=legacy
    pop!(display["changed"]["foods"].inventory[display["changed"]["actor"]])
    @test_throws ErrorException LW.configured_food_spoilage_setup!(restored)
end

@testset "only current near visible paired appearances are teaching evidence" begin
    fixture=spoilage_check_fixture();packet=spoilage_check_view(fixture)
    @test packet!==nothing
    @test Set(keys(packet))==SPOILAGE_CHECK_FIELDS
    @test packet["observer"]==SPOILAGE_CHECK_ACTOR
    @test packet["source"]=="ob:1000000:$(SPOILAGE_CHECK_ACTOR)"
    @test packet["normal_appearance"]==LW.RDLBody.FOOD_APPEARANCE[first(fixture.station["kinds"])]
    @test packet["changed_appearance"]==LW.RDLBody.FOOD_APPEARANCE[LW.RDLBody.SPOILED_FOOD]
    @test packet["cue"]==LW.FOOD_SPOILAGE_TEACHING_RULES.rejection_cue
    @test spoilage_check_view(fixture;index=0)===nothing
    @test spoilage_check_view(fixture;index=SPOILAGE_CHECK_COUNT+1)===nothing
    @test spoilage_check_view(fixture;yaw=180.)===nothing
    @test spoilage_check_view(fixture;illumination=0.)===nothing
    fixture.world.positions[SPOILAGE_CHECK_ACTOR]=(0.,-2.)
    @test spoilage_check_view(fixture)===nothing
    fixture.world.positions[SPOILAGE_CHECK_ACTOR]=(0.,0.)
    push!(fixture.world.obstacles,LW.RDLMigrationProbe.Circle(0.,.35,.1))
    @test spoilage_check_view(fixture)===nothing
    empty!(fixture.world.obstacles)
    @test spoilage_check_view(fixture)!==nothing
    before=spoilage_check_bytes(fixture.map)
    @test !LW.configured_food_spoilage_observe!(fixture.map,nothing,1_000_000)
    @test !LW.configured_food_spoilage_observe!(fixture.map,packet,2_000_000)
    wrong_cue=merge(packet,LW.D("cue"=>"no_rejection_observed"))
    @test !LW.configured_food_spoilage_observe!(fixture.map,wrong_cue,1_000_000)
    @test spoilage_check_bytes(fixture.map)==before
    other_map=LW.mb_map_state(last(LW.IDS))
    @test !LW.configured_food_spoilage_observe!(other_map,packet,1_000_000)
    wrong_source=merge(packet,LW.D("source"=>"ob:0:$(SPOILAGE_CHECK_ACTOR)"))
    @test !LW.configured_food_spoilage_observe!(fixture.map,wrong_source,1_000_000)
    @test spoilage_check_bytes(fixture.map)==before
end

@testset "all pairs learn once without personal loss, food, taste or action" begin
    fixture=spoilage_check_fixture();actor_map=fixture.map
    original_map=deepcopy(actor_map)
    physical_before=spoilage_check_bytes((fixture.world,fixture.station))
    initial_survival=[LW.food_storage_survival(actor_map,k,1) for k in fixture.station["kinds"]]
    @test !haskey(actor_map,"food_spoilage_training")
    empty_snapshot=LW.configured_food_spoilage_snapshot(actor_map)
    @test isempty(empty_snapshot["seen"]) && empty_snapshot["completed_us"]===nothing
    @test actor_map==original_map
    for index in 1:SPOILAGE_CHECK_COUNT
        now=index*1_000_000
        @test LW.configured_food_spoilage_tick!(actor_map,fixture.station,fixture.world,
            SPOILAGE_CHECK_ACTOR,0.,now;illumination=1.)
        @test length(actor_map["food_spoilage_training"]["seen"])==index
        @test (actor_map["food_spoilage_training"]["completed_us"]!==nothing)==(index==SPOILAGE_CHECK_COUNT)
        packet=spoilage_check_view(fixture;index,now)
        after=spoilage_check_bytes(actor_map)
        @test !LW.configured_food_spoilage_observe!(actor_map,packet,now)
        @test spoilage_check_bytes(actor_map)==after
        if index<SPOILAGE_CHECK_COUNT
            same_time=spoilage_check_view(fixture;index=index+1,now)
            rewind=spoilage_check_view(fixture;index=index+1,now=now-1)
            @test !LW.configured_food_spoilage_observe!(actor_map,same_time,now)
            @test !LW.configured_food_spoilage_observe!(actor_map,rewind,now-1)
            @test spoilage_check_bytes(actor_map)==after
        end
        if index==3
            actor_map=spoilage_check_restore(actor_map)
            @test !LW.configured_food_spoilage_observe!(actor_map,packet,now)
        end
    end
    lesson=actor_map["food_spoilage_training"]
    @test length(lesson["records"])==SPOILAGE_CHECK_COUNT && length(unique(lesson["seen"]))==SPOILAGE_CHECK_COUNT
    @test Set(record["normal_appearance"] for record in lesson["records"])==
        Set(LW.RDLBody.FOOD_APPEARANCE[k] for k in fixture.station["kinds"])
    @test all(record["elapsed_days"]===nothing for record in lesson["records"])
    conditions=actor_map["food_conditions"]
    @test isempty(conditions["views"]) && isempty(conditions["pending"]) && isempty(conditions["storage"])
    @test LW.food_condition_usable(actor_map,LW.RDLBody.SPOILED_FOOD)==0
    @test conditions["conditions"][LW.RDLBody.FOOD_APPEARANCE[LW.RDLBody.SPOILED_FOOD]]["samples"]==SPOILAGE_CHECK_COUNT
    @test all(record["evidence"]=="teacher_rejection" for record in conditions["records"])
    @test [LW.food_storage_survival(actor_map,k,1) for k in fixture.station["kinds"]]==initial_survival
    for key in ("food_spoilage_training","food_conditions")
        delete!(original_map,key)
    end
    unchanged_map=deepcopy(actor_map)
    delete!(unchanged_map,"food_spoilage_training");delete!(unchanged_map,"food_conditions")
    @test unchanged_map==original_map
    @test all(!haskey(actor_map,key) for key in ("food_taste_experiences","acquisition","food_clock"))
    @test spoilage_check_bytes((fixture.world,fixture.station))==physical_before
    before=spoilage_check_bytes(actor_map)
    @test !LW.configured_food_spoilage_tick!(actor_map,fixture.station,fixture.world,
        SPOILAGE_CHECK_ACTOR,0.,(SPOILAGE_CHECK_COUNT+1)*1_000_000;illumination=1.)
    @test spoilage_check_bytes(actor_map)==before
    snapshot=LW.configured_food_spoilage_snapshot(actor_map)
    empty!(snapshot["records"])
    @test length(lesson["records"])==SPOILAGE_CHECK_COUNT
end

@testset "teacher rejection cannot confirm an unrelated pending owned loss" begin
    fixture=spoilage_check_fixture();actor_map=fixture.map
    fresh=Int[k==LW.RDLBody.FISH_FOOD for k in LW.RDLBody.FOOD_KIND_IDS]
    changed=Int[k==LW.RDLBody.SPOILED_FOOD for k in LW.RDLBody.FOOD_KIND_IDS]
    LW.food_condition_observe!(actor_map,Int[],fresh,true,0,SPOILAGE_CHECK_DAY)
    LW.food_condition_observe!(actor_map,Int[],changed,true,SPOILAGE_CHECK_DAY,SPOILAGE_CHECK_DAY)
    condition_state=actor_map["food_conditions"]
    @test length(condition_state["pending"])==1
    @test !only(condition_state["pending"])["confirmed"]
    owned_before=deepcopy((condition_state["pending"],condition_state["storage"],condition_state["views"],actor_map["food_clock"]))
    for index in 1:SPOILAGE_CHECK_COUNT
        now=SPOILAGE_CHECK_DAY+index*1_000_000
        packet=spoilage_check_view(fixture;index,now)
        @test LW.configured_food_spoilage_observe!(actor_map,packet,now)
    end
    @test (condition_state["pending"],condition_state["storage"],condition_state["views"],actor_map["food_clock"])==owned_before
    @test !only(condition_state["pending"])["confirmed"]
end
