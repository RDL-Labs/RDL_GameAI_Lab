using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

# Authored, nearby and well-fed classroom with a 300-second integration day.
# This exercises normal per-second observation and daily checkpoint plumbing;
# it is not a native-day survival run or a frequency claim about ordinary life.
const SPOILAGE_RUNTIME_CLOCK=merge(LW.native_clock(),(day_us=300_000_000,
    phase_boundaries_us=[0,180_000_000,240_000_000,300_000_000],
    quiet_night_us=270_000_000,sleep_rest_us=30_000_000))
const SPOILAGE_RUNTIME_KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    configured_observation_enabled=true,choice_seed=97)
spoilage_runtime_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
spoilage_runtime_path(directory,day)=joinpath(directory,"day-"*lpad(day,3,'0')*".jls")
spoilage_runtime_saved(directory,day)=deserialize(spoilage_runtime_path(directory,day)).state

function spoilage_runtime_scene(;enabled=nothing)
    ids=LW.IDS
    scene=merge(LW.native_scene(97),(
        name="food_spoilage_short_clock_check",typed_food=true,food_desire=false,
        configured_tasting_one_day=true,configured_processing_teaching=true,
        configured_camp_landmark=true,configured_camp_experience=true,
        food_processing=true,food_aroma=false,personal_house_idle=false,
        post_return_idle=false,sleep_external_gate=false,predictability_diagnostics=false,
        initial_inventory=fill(0,length(ids)),reserve=fill(100.,length(ids)),
        positions=[[.25*(index-2),4.] for index in eachindex(ids)],
        initial_personal_stock=fill(40,length(ids)),
        initial_personal_food_counts=NamedTuple{Tuple(Symbol.(ids))}(Tuple([40,0,0,0,0,0,0,0] for _ in ids)),
        food=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        obstacles=[(x=0.,z=8.,radius=.3,height=8.,color="ochre",solid=true)],
        food_facilities=[(id=1,x=0.,z=4.,work_radius=2.,height=1.,radius=.25,
            color="brown",processing_kinds=[3,5])]))
    enabled===nothing ? scene : merge(scene,(configured_food_spoilage_teaching=enabled,))
end

function spoilage_runtime_rng(state)
    Dict("$actor:$key"=>rand(deepcopy(loop.rng),UInt64,8)
        for actor in LW.IDS for (key,loop) in state[:loops][actor] if loop isa LW.BasicLoop)
end
function spoilage_runtime_equivalent(left,right,left_state,right_state)
    for key in ("counts","events","daily")
        @test left[key]==right[key]
    end
    @test spoilage_runtime_rng(left_state)==spoilage_runtime_rng(right_state)
    for key in (:w,:foods,:stores,:stock,:cargo,:yaw)
        @test spoilage_runtime_bytes(left_state[key])==spoilage_runtime_bytes(right_state[key])
    end
end

@testset "spoilage teaching normal LW flag and saved progress" begin
    @testset "explicit prerequisite and default OFF equivalence" begin
        scene=spoilage_runtime_scene(;enabled=true)
        @test_throws ErrorException LW.lw_day(merge(scene,(configured_processing_teaching=false,)),
            SPOILAGE_RUNTIME_CLOCK;SPOILAGE_RUNTIME_KWARGS...,days=1)
        @test_throws ErrorException LW.lw_day(spoilage_runtime_scene(;enabled=1),
            SPOILAGE_RUNTIME_CLOCK;SPOILAGE_RUNTIME_KWARGS...,days=1)
        mktempdir() do directory
            default_dir=joinpath(directory,"default");disabled_dir=joinpath(directory,"disabled")
            default=LW.lw_day(spoilage_runtime_scene(),SPOILAGE_RUNTIME_CLOCK;
                SPOILAGE_RUNTIME_KWARGS...,days=1,checkpoint_dir=default_dir)
            disabled=LW.lw_day(spoilage_runtime_scene(;enabled=false),SPOILAGE_RUNTIME_CLOCK;
                SPOILAGE_RUNTIME_KWARGS...,days=1,checkpoint_dir=disabled_dir)
            default_state=spoilage_runtime_saved(default_dir,1);disabled_state=spoilage_runtime_saved(disabled_dir,1)
            spoilage_runtime_equivalent(default,disabled,default_state,disabled_state)
            for state in (default_state,disabled_state)
                @test !haskey(state[:processing_teacher],"food_spoilage_display")
                @test all(!haskey(state[:mb_maps][actor],"food_spoilage_training") for actor in LW.IDS)
            end
            @test !haskey(default["daily"][1],"food_spoilage_training")
        end
    end
    @testset "nearby learners see all pairs and day two cannot retrain" begin
        mktempdir() do directory
            full_dir=joinpath(directory,"full");resumed_dir=joinpath(directory,"resumed")
            scene=spoilage_runtime_scene(;enabled=true)
            full=LW.lw_day(scene,SPOILAGE_RUNTIME_CLOCK;SPOILAGE_RUNTIME_KWARGS...,
                days=2,checkpoint_dir=full_dir)
            day1=spoilage_runtime_saved(full_dir,1);day2=spoilage_runtime_saved(full_dir,2)
            @test length(full["daily"])==2
            pair_count=count(!=(LW.RDLBody.SPOILED_FOOD),LW.RDLBody.FOOD_KIND_IDS)
            for actor in LW.IDS
                first_snapshot=LW.configured_food_spoilage_snapshot(day1[:mb_maps][actor])
                @test length(first_snapshot["seen"])==pair_count
                @test length(first_snapshot["records"])==pair_count
                @test first_snapshot["completed_us"]!==nothing
                @test 0<=first_snapshot["completed_us"]<SPOILAGE_RUNTIME_CLOCK.day_us
                @test first_snapshot==LW.configured_food_spoilage_snapshot(day2[:mb_maps][actor])
                @test first_snapshot==full["daily"][1]["food_spoilage_training"][actor]
                @test first_snapshot==full["daily"][2]["food_spoilage_training"][actor]
                @test all(record["elapsed_days"]===nothing for record in first_snapshot["records"])
                condition_records=filter(row->get(row,"evidence",nothing)=="teacher_rejection",
                    day2[:mb_maps][actor]["food_conditions"]["records"])
                @test length(condition_records)==pair_count
            end
            @test LW.food_audit!(day2[:foods],day2[:w],day2[:stock],day2[:shared],day2[:stores])===nothing
            @test LW.food_age_audit!(day2[:foods])===nothing
            resumed=LW.lw_day(scene,SPOILAGE_RUNTIME_CLOCK;SPOILAGE_RUNTIME_KWARGS...,days=2,
                resume_from=spoilage_runtime_path(full_dir,1),checkpoint_dir=resumed_dir)
            resumed_state=spoilage_runtime_saved(resumed_dir,2)
            spoilage_runtime_equivalent(full,resumed,day2,resumed_state)
            for actor in LW.IDS
                @test day2[:mb_maps][actor]["food_spoilage_training"]==
                    resumed_state[:mb_maps][actor]["food_spoilage_training"]
            end
        end
    end
end
