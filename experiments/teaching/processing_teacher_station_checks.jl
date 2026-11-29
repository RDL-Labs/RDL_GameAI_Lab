using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_processing_demonstration_view) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/processing_demonstration.jl"))
isdefined(LW,:configured_processing_teacher_station) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/processing_teacher_station.jl"))

const STATION_CHECK_DAY_US=86_400_000_000
const STATION_CHECK_OBSERVER=first(LW.IDS)
const STATION_CHECK_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
const STATION_CHECK_FIELDS=Set(["observer","peer","source","capture_us","appearance","place","activity"])

station_check_new(;facilities=STATION_CHECK_FACILITIES,aroma=false)=LW.configured_processing_teacher_station(
    (food_batch_expiry=true,game_proficiency=true,food_aroma=aroma),facilities,(0.,.75);day_us=STATION_CHECK_DAY_US)
function station_check_world()
    station_observer_world=LW.world(true)
    for (index,actor) in enumerate(LW.IDS)
        station_observer_world.positions[actor]=(100. + index,100.)
    end
    station_observer_world.positions[STATION_CHECK_OBSERVER]=(0.,0.)
    station_observer_world
end
function station_check_roundtrip(station)
    serialized=IOBuffer();serialize(serialized,station);seekstart(serialized);deserialize(serialized)
end
station_check_world_snapshot(w)=deepcopy((inventory=w.inventory,positions=w.positions,
    bodies=Dict(actor=>LW.bodydict(w.bodies[actor]) for actor in LW.IDS),inbox=w.inbox,
    hearing=w.hearing,receipts=w.receipts,answered=w.answered,seconds=w.seconds,consumed=w.consumed))
station_check_view(station,w,now;yaw=0.,illumination=1.,visual_obstacles=w.obstacles)=
    LW.configured_processing_teacher_view(station,w,STATION_CHECK_OBSERVER,yaw,now;illumination,visual_obstacles)

@testset "teacher station is an independent, finite physical ledger" begin
    station=station_check_new();actor=station["internal_actor"]
    @test station["status"]=="waiting" && station["started_us"]===nothing
    @test !(station["actor"] in LW.IDS)
    @test station["foods"].inventory[actor]==[3,5]
    @test sum(values(station["world"].inventory))==2
    @test station["foods"].initial[3]==station["foods"].initial[5]==1
    @test all(iszero,station["foods"].added)
    @test LW.configured_processing_teacher_audit!(station)===nothing
    @test_throws ErrorException station_check_new(facilities=Any[])
    @test_throws ErrorException LW.configured_processing_teacher_station(
        (food_batch_expiry=true,),STATION_CHECK_FACILITIES,(0.,.75);day_us=STATION_CHECK_DAY_US,actor=first(LW.IDS))
end

@testset "actual processing, two visible frames, save/resume and no duplicate work" begin
    station=station_check_new();w=station_check_world()
    original_world=station_check_world_snapshot(w)
    @test station_check_view(station,w,0)===nothing
    @test LW.configured_processing_teacher_start!(station,0)
    @test !LW.configured_processing_teacher_start!(station,0)
    @test LW.configured_processing_teacher_tick!(station,0)=="before"
    raw_packet=station_check_view(station,w,0)
    @test raw_packet["appearance"]==LW.RDLBody.FOOD_APPEARANCE[3]
    @test raw_packet["activity"]=="not_processing"
    @test raw_packet["peer"]=="teacher_robot" && raw_packet["source"]=="ob:0:$(STATION_CHECK_OBSERVER)"
    @test Set(keys(raw_packet))==STATION_CHECK_FIELDS
    first_snapshot=LW.configured_processing_teacher_snapshot(station)
    @test LW.configured_processing_teacher_tick!(station,0)=="before"
    @test LW.configured_processing_teacher_snapshot(station)==first_snapshot
    @test LW.configured_processing_teacher_tick!(station,500_000)=="before"
    @test station_check_view(station,w,500_000)===nothing
    @test LW.configured_processing_teacher_tick!(station,1_000_000)=="before"
    @test LW.configured_processing_teacher_tick!(station,2_000_000)=="working"
    @test station_check_view(station,w,2_000_000)["activity"]=="processing"
    @test station["foods"].work_ticks[station["internal_actor"]]==1
    for sec in 3:60;LW.configured_processing_teacher_tick!(station,sec*1_000_000);end
    restored=station_check_roundtrip(station)
    restored_snapshot=LW.configured_processing_teacher_snapshot(restored)
    @test LW.configured_processing_teacher_tick!(restored,60_000_000)=="working"
    @test LW.configured_processing_teacher_snapshot(restored)==restored_snapshot
    @test_throws ErrorException LW.configured_processing_teacher_tick!(restored,59_000_000)
    phase_frames=Dict{Int,Tuple{String,Any}}()
    for sec in 61:246
        LW.configured_processing_teacher_tick!(station,sec*1_000_000)
        LW.configured_processing_teacher_tick!(restored,sec*1_000_000)
        sec in (120,121,122,123,124,125,243,244,245,246) &&
            (phase_frames[sec]=(station["status"],station_check_view(station,w,sec*1_000_000)))
    end
    @test LW.configured_processing_teacher_snapshot(restored)==LW.configured_processing_teacher_snapshot(station)
    @test phase_frames[120][1]=="working"
    @test all(sec->phase_frames[sec][1]=="after",(121,122))
    @test all(sec->phase_frames[sec][2]["appearance"]==LW.RDLBody.FOOD_APPEARANCE[4],(121,122))
    @test all(sec->phase_frames[sec][1]=="before",(123,124))
    @test all(sec->phase_frames[sec][2]["appearance"]==LW.RDLBody.FOOD_APPEARANCE[5],(123,124))
    @test phase_frames[125][1]==phase_frames[243][1]=="working"
    @test all(sec->phase_frames[sec][1]=="after",(244,245))
    @test all(sec->phase_frames[sec][2]["appearance"]==LW.RDLBody.FOOD_APPEARANCE[7],(244,245))
    @test phase_frames[246][1]=="complete"
    @test station["foods"].inventory[station["internal_actor"]]==[4,7]
    @test station["foods"].work_ticks[station["internal_actor"]]==240
    @test length(station["records"])==2 && all(row->row["work_ticks"]==120,station["records"])
    @test station["completed_us"]==246_000_000
    @test station_check_world_snapshot(w)==original_world
    @test LW.configured_processing_teacher_audit!(station)===nothing
    @test LW.configured_processing_teacher_close!(station,STATION_CHECK_DAY_US)=="complete"
    @test station["completed_us"]==246_000_000 && station["interrupted_us"]===nothing
    @test station["foods"].inventory[station["internal_actor"]]==[4,LW.RDLBody.SPOILED_FOOD]
    @test station["foods"].game.expired_by_kind[7]==1
    @test station_check_view(station,w,246_000_000)===nothing
    @test LW.configured_processing_teacher_audit!(station)===nothing
end

@testset "projected teacher obeys normal sight without leaking private state" begin
    station=station_check_new();w=station_check_world()
    LW.configured_processing_teacher_start!(station,0);LW.configured_processing_teacher_tick!(station,0)
    @test station_check_view(station,w,0)!==nothing
    @test station_check_view(station,w,0;yaw=180.)===nothing
    @test station_check_view(station,w,0;illumination=0.)===nothing
    blocker=LW.RDLMigrationProbe.Circle(0.,.375,.1)
    @test station_check_view(station,w,0;visual_obstacles=[blocker])===nothing
    w.positions[STATION_CHECK_OBSERVER]=(0.,-2.)
    @test station_check_view(station,w,0)===nothing
    w.positions[STATION_CHECK_OBSERVER]=(0.,0.)
    original_packet=station_check_view(station,w,0)
    station["foods"].progress[station["internal_actor"]]=(UInt8(3),55)
    @test station_check_view(station,w,0)==original_packet
    @test !haskey(w.positions,"teacher_robot") && !haskey(w.bodies,"teacher_robot")
    normal_sight=LW.social_sight(w,STATION_CHECK_OBSERVER,0.,0;illumination=1.)
    @test all(peer->peer["ref"] in LW.IDS,normal_sight["peers"])
    @test all(peer->peer["ref"]!="teacher_robot",normal_sight["peers"])
end

@testset "unavailable equipment and day end interrupt without false products" begin
    station=station_check_new()
    LW.configured_processing_teacher_start!(station,0)
    LW.configured_processing_teacher_tick!(station,0);LW.configured_processing_teacher_tick!(station,1_000_000)
    empty!(station["facilities"])
    @test LW.configured_processing_teacher_tick!(station,2_000_000)=="interrupted"
    @test station["reason"]=="preparation_unavailable"
    @test station["foods"].work_ticks[station["internal_actor"]]==0
    @test isempty(station["records"]) && station["completed_us"]===nothing
    @test LW.configured_processing_teacher_audit!(station)===nothing
    unfinished=station_check_new()
    LW.configured_processing_teacher_start!(unfinished,10_000_000)
    @test_throws ErrorException LW.configured_processing_teacher_tick!(unfinished,9_000_000)
    LW.configured_processing_teacher_tick!(unfinished,10_000_000)
    @test LW.configured_processing_teacher_close!(unfinished,STATION_CHECK_DAY_US)=="interrupted"
    @test unfinished["completed_us"]===nothing && isempty(unfinished["records"])
    @test unfinished["foods"].inventory[unfinished["internal_actor"]]==[3,LW.RDLBody.SPOILED_FOOD]
    restored=station_check_roundtrip(unfinished)
    @test !LW.configured_processing_teacher_start!(restored,STATION_CHECK_DAY_US)
    @test LW.configured_processing_teacher_tick!(restored,STATION_CHECK_DAY_US+1_000_000)=="interrupted"
    @test restored["foods"].work_ticks[restored["internal_actor"]]==0
    @test LW.configured_processing_teacher_audit!(restored)===nothing
end

@testset "teacher aroma shares real processing, public features and learned distance recall" begin
    off=station_check_new()
    LW.configured_processing_teacher_start!(off,0)
    for sec in 0:2;LW.configured_processing_teacher_tick!(off,sec*1_000_000);end
    @test LW.configured_processing_teacher_aroma(off,2_000_000)===nothing
    @test all(isempty,values(off["aroma_states"])) && isempty(off["aroma_memory"])
    station=station_check_new(aroma=true);w=station_check_world()
    original_world=station_check_world_snapshot(w)
    @test LW.configured_processing_teacher_aroma(station,0)===nothing
    LW.configured_processing_teacher_start!(station,0)
    LW.configured_processing_teacher_tick!(station,0)
    @test LW.configured_processing_teacher_aroma(station,0)===nothing
    LW.configured_processing_teacher_tick!(station,1_000_000)
    @test LW.configured_processing_teacher_aroma(station,1_000_000)===nothing
    LW.configured_processing_teacher_tick!(station,2_000_000)
    cooking=LW.configured_processing_teacher_aroma(station,2_000_000)
    @test Set(propertynames(cooking))==Set((:actor,:position,:features,:strength))
    @test cooking.actor=="teacher_robot" && cooking.position==station["position"]
    @test cooking.features==LW.food_aroma_feature(4)
    @test cooking.strength==LW.FOOD_AROMA_RULE.cooking
    @test station["aroma_memory"]["food_aroma_stats"]["cooking"]==1
    before_repeat=deepcopy(station["aroma_states"])
    @test LW.configured_processing_teacher_tick!(station,2_000_000)=="working"
    @test LW.configured_processing_teacher_aroma(station,2_000_000)==cooking
    @test station["aroma_states"]==before_repeat
    @test station["aroma_memory"]["food_aroma_stats"]["cooking"]==1
    unexperienced=LW.D()
    LW.food_aroma_observe!(unexperienced,STATION_CHECK_OBSERVER,cooking.position,[cooking],2_000_000)
    @test unexperienced["food_aroma"]["observed_ticks"]==1
    @test unexperienced["food_aroma"]["recall_ticks"]==0 && isempty(unexperienced["food_aroma"]["active"])
    @test !haskey(unexperienced,"food_taste_experiences") && !haskey(unexperienced,"processing_mb")
    # This separate fixture begins with one recorded real-meal experience.
    # Smelling must neither create that experience nor add another sample.
    experienced=LW.D()
    LW.food_remember_taste!(experienced,4,2,1.,0);LW.food_aroma_learn!(experienced,4,2)
    LW.food_aroma_observe!(experienced,STATION_CHECK_OBSERVER,cooking.position,[cooking],2_000_000)
    taste_key=LW.food_taste_key(4,2)
    @test experienced["food_aroma"]["active"][taste_key]≈LW.FOOD_AROMA_RULE.cooking
    near_bonus=LW.food_aroma_bonus(experienced,4,2,1.)
    far_position=(cooking.position[1]+LW.FOOD_AROMA_RULE.distance_scale,cooking.position[2])
    LW.food_aroma_observe!(experienced,STATION_CHECK_OBSERVER,far_position,[cooking],3_000_000)
    @test experienced["food_aroma"]["active"][taste_key]≈LW.FOOD_AROMA_RULE.cooking/2
    @test LW.food_aroma_bonus(experienced,4,2,1.)≈near_bonus/2
    @test experienced["food_taste_experiences"][taste_key]["samples"]==1
    LW.food_aroma_observe!(experienced,"teacher_robot",cooking.position,[cooking],4_000_000)
    @test isempty(experienced["food_aroma"]["active"])
    @test station_check_world_snapshot(w)==original_world
    for sec in 3:121;LW.configured_processing_teacher_tick!(station,sec*1_000_000);end
    ready=LW.configured_processing_teacher_aroma(station,121_000_000)
    @test ready.features==LW.food_aroma_feature(4) && ready.strength==LW.FOOD_AROMA_RULE.ready
    @test station["aroma_memory"]["food_aroma_stats"]["ready"]==1
    for sec in 122:124;LW.configured_processing_teacher_tick!(station,sec*1_000_000);end
    @test LW.configured_processing_teacher_aroma(station,124_000_000)==ready
    LW.configured_processing_teacher_tick!(station,125_000_000)
    fish_cooking=LW.configured_processing_teacher_aroma(station,125_000_000)
    @test fish_cooking.features==LW.food_aroma_feature(7) && fish_cooking.strength==LW.FOOD_AROMA_RULE.cooking
    @test LW.configured_processing_teacher_audit!(station)===nothing
end

@testset "teacher scent survives restore and expires without more station work" begin
    station=station_check_new(aroma=true)
    LW.configured_processing_teacher_start!(station,0)
    for sec in 0:150;LW.configured_processing_teacher_tick!(station,sec*1_000_000);end
    LW.configured_processing_teacher_aroma(station,150_000_000)
    restored=station_check_roundtrip(station)
    @test LW.configured_processing_teacher_aroma(restored,150_000_000)==LW.configured_processing_teacher_aroma(station,150_000_000)
    restored_emission=deepcopy(restored["aroma_states"])
    LW.configured_processing_teacher_tick!(restored,150_000_000)
    @test restored["aroma_states"]==restored_emission
    for sec in 151:246
        LW.configured_processing_teacher_tick!(station,sec*1_000_000)
        LW.configured_processing_teacher_tick!(restored,sec*1_000_000)
    end
    @test station["status"]==restored["status"]=="complete"
    @test station["aroma_states"]==restored["aroma_states"]
    @test station["aroma_memory"]==restored["aroma_memory"]
    @test station["aroma_memory"]["food_aroma_stats"]["ready"]==2
    @test station["foods"].work_ticks[station["internal_actor"]]==240
    finished_tick=station["last_tick_us"];completed=station["completed_us"]
    held=LW.configured_processing_teacher_aroma(station,completed+LW.FOOD_AROMA_RULE.tail_us)
    @test held.features==LW.food_aroma_feature(7) && held.strength==LW.FOOD_AROMA_RULE.ready
    @test station["last_tick_us"]==finished_tick && station["completed_us"]==completed
    # No station tick runs at expiry. The first late observation must already
    # have lost half its ordinary 60-second tail, not restart it at observation.
    halfway=STATION_CHECK_DAY_US+div(LW.FOOD_AROMA_RULE.tail_us,2)
    tail=LW.configured_processing_teacher_aroma(station,halfway)
    @test tail.strength≈LW.FOOD_AROMA_RULE.ready/2
    @test tail.features==LW.food_aroma_feature(7)
    @test station["foods"].inventory[station["internal_actor"]]==[4,LW.RDLBody.SPOILED_FOOD]
    @test station["aroma_states"][station["internal_actor"]]["world_food_aroma"]["us"]==STATION_CHECK_DAY_US
    @test LW.configured_processing_teacher_aroma(station,halfway)==tail
    @test LW.configured_processing_teacher_aroma(restored,halfway)==tail
    restored_tail=station_check_roundtrip(station)
    @test LW.configured_processing_teacher_aroma(restored_tail,halfway)==tail
    @test LW.configured_processing_teacher_aroma(station,STATION_CHECK_DAY_US+LW.FOOD_AROMA_RULE.tail_us)===nothing
    @test station["foods"].work_ticks[station["internal_actor"]]==240
    @test station["last_tick_us"]==finished_tick && station["completed_us"]==completed
    @test LW.configured_processing_teacher_audit!(station)===nothing
    @test_throws ErrorException LW.configured_processing_teacher_aroma(station,halfway)
end

@testset "interrupted cooking scent follows the common time tail" begin
    station=station_check_new(aroma=true)
    LW.configured_processing_teacher_start!(station,0)
    for sec in 0:2;LW.configured_processing_teacher_tick!(station,sec*1_000_000);end
    empty!(station["facilities"])
    @test LW.configured_processing_teacher_tick!(station,3_000_000)=="interrupted"
    emission=station["aroma_states"][station["internal_actor"]]["world_food_aroma"]
    @test emission["phase"]=="tail" && emission["us"]==3_000_000
    half_time=3_000_000+div(LW.FOOD_AROMA_RULE.tail_us,2)
    @test LW.configured_processing_teacher_aroma(station,half_time).strength≈LW.FOOD_AROMA_RULE.cooking/2
    @test LW.configured_processing_teacher_aroma(station,3_000_000+LW.FOOD_AROMA_RULE.tail_us)===nothing
    @test station["foods"].inventory[station["internal_actor"]]==[3,5]
    @test station["foods"].work_ticks[station["internal_actor"]]==1 && isempty(station["records"])
    @test LW.configured_processing_teacher_audit!(station)===nothing
    stopped=station_check_new(aroma=true)
    LW.configured_processing_teacher_start!(stopped,0)
    for sec in 0:2;LW.configured_processing_teacher_tick!(stopped,sec*1_000_000);end
    @test LW.configured_processing_teacher_aroma(stopped,2_000_000+LW.FOOD_AROMA_RULE.tail_us)===nothing
    before_rewind=LW.configured_processing_teacher_snapshot(stopped)
    before_rewind_emission=deepcopy(stopped["aroma_states"])
    @test_throws ErrorException LW.configured_processing_teacher_tick!(stopped,3_000_000)
    @test LW.configured_processing_teacher_snapshot(stopped)==before_rewind
    @test stopped["aroma_states"]==before_rewind_emission
    @test LW.configured_processing_teacher_close!(stopped,STATION_CHECK_DAY_US)=="interrupted"
    @test LW.configured_processing_teacher_aroma(stopped,STATION_CHECK_DAY_US)===nothing
    @test stopped["aroma_states"][stopped["internal_actor"]]["world_food_aroma"]["us"]==2_000_000
    @test LW.configured_processing_teacher_audit!(stopped)===nothing
end
