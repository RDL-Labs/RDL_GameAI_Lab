using Test, Serialization, Random, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Integration-only short calendar. The normal lw_day observation, planning,
# execution and checkpoint paths run every second. No learner names are seeded.
# A well-fed classroom and nearby teacher are authored test conditions; this is
# not a survival/performance test and does not shorten the native experiment day.
const SVR_CLOCK=merge(LW.native_clock(),(day_us=300_000_000,
    phase_boundaries_us=[0,180_000_000,240_000_000,300_000_000],
    quiet_night_us=270_000_000,sleep_rest_us=30_000_000))
const SVR_KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    configured_observation_enabled=true,choice_seed=97)
svr_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
svr_path(directory,day)=joinpath(directory,"day-"*lpad(day,3,'0')*".jls")
svr_saved(directory,day)=deserialize(svr_path(directory,day)).state

function svr_scene(;enabled=nothing,observation_enabled=nothing)
    ids=LW.IDS
    scene=merge(LW.native_scene(97),(
        name="social_vocabulary_short_clock_check",typed_food=true,food_desire=false,
        incidental_items=true,item_exchange=true,item_attention=true,portable_items=Any[],
        open_stores=false,camp_trade_calls=true,alphabet_trade_language=true,
        symbol_mb_language=true,symbol_starter_vocabulary=false,
        symbol_requested_meeting=false,symbol_meeting=false,symbol_consensus_meeting=false,
        symbol_diary=false,symbol_diary_teacher_api=false,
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
    scene=enabled===nothing ? scene : merge(scene,(social_vocabulary_training=enabled,
        social_vocabulary_training_days=5,social_vocabulary_camp_name="ひだまり"))
    observation_enabled===nothing ? scene : merge(scene,(negotiation_observation_learning=observation_enabled,))
end

function svr_rng_probe(state)
    result=Dict{String,Any}()
    for actor in LW.IDS
        for (key,loop) in state[:loops][actor]
            loop isa LW.BasicLoop || continue
            result["loop:$actor:$key"]=rand(deepcopy(loop.rng),UInt64,8)
        end
        channel=state[:incidental_items][actor]
        result["item:$actor"]=rand(deepcopy(channel["loop"].rng),UInt64,8)
        result["symbol:$actor"]=rand(deepcopy(channel["symbol_mb_language"]["memory"]["rng"]),UInt64,8)
    end
    result
end

function svr_equivalent(left,right,left_state,right_state)
    for key in ("counts","events","daily","incidental_items")
        @test left[key]==right[key]
    end
    @test svr_rng_probe(left_state)==svr_rng_probe(right_state)
    for key in (:w,:foods,:stores,:stock,:cargo,:yaw)
        @test svr_bytes(left_state[key])==svr_bytes(right_state[key])
    end
    for actor in LW.IDS
        left_memory=left_state[:incidental_items][actor]["symbol_mb_language"]["memory"]
        right_memory=right_state[:incidental_items][actor]["symbol_mb_language"]["memory"]
        @test LW.symbol_snapshot(left_memory)==LW.symbol_snapshot(right_memory)
    end
end

function svr_work_checks(saved)
    actor=first(LW.IDS);other=last(LW.IDS)
    foods=deepcopy(saved[:foods]);map=LW.mb_map_state(actor)
    map["task_focus"]=LW.D("active"=>false,"plan"=>LW.D("action"=>"fish"))
    foods.progress[actor]=(0,0)
    cast=LW.fishing_state!(foods,actor);cast["active"]=nothing
    @test !LW.configured_social_runtime_working(foods,map,actor)
    @test !LW.configured_social_runtime_working(nothing,map,actor)

    # The real cast remains busy when task-focus retention is disabled.
    cast["active"]=LW.D("site"=>1,"ticks"=>3,"started_us"=>300_000_000,"last_us"=>302_000_000)
    before=svr_bytes((foods,map))
    @test LW.configured_social_runtime_working(foods,map,actor)
    @test svr_bytes((foods,map))==before
    cast["active"]=nothing
    @test !LW.configured_social_runtime_working(foods,map,actor)

    # Actual processing progress also protects work without a retained plan.
    foods.progress[actor]=(3,1)
    before=svr_bytes((foods,map))
    @test LW.configured_social_runtime_working(foods,map,actor)
    @test svr_bytes((foods,map))==before
    foods.progress[actor]=(0,0)
    @test !LW.configured_social_runtime_working(foods,map,actor)

    # A different person's work cannot exclude this learner.
    LW.fishing_state!(foods,other)["active"]=LW.D("ticks"=>5)
    foods.progress[other]=(5,1)
    @test !LW.configured_social_runtime_working(foods,map,actor)
    for action in ("fish","process_food")
        map["task_focus"]=LW.D("active"=>true,"plan"=>LW.D("action"=>action))
        @test LW.configured_social_runtime_working(foods,map,actor)
        @test LW.configured_social_runtime_working(nothing,map,actor)
    end
    map["task_focus"]=LW.D("active"=>true,"plan"=>LW.D("action"=>"scan"))
    @test !LW.configured_social_runtime_working(foods,map,actor)
end

@testset "social vocabulary normal LW calendar and restart" begin
    @testset "negotiation observation setup is explicit and never seeds words" begin
        actor=first(LW.IDS);state=LW.incidental_item_state(actor,97)
        states=Dict(actor=>state)
        disabled=(social_vocabulary_training=false,negotiation_observation_learning=false)
        enabled=(social_vocabulary_training=true,negotiation_observation_learning=true)
        before=svr_bytes(state)
        @test LW.configured_social_runtime_setup!(states,nothing,disabled,SVR_CLOCK.day_us)===nothing
        @test svr_bytes(state)==before
        @test LW.configured_social_runtime_setup!(nothing,nothing,disabled,SVR_CLOCK.day_us)===nothing
        @test_throws ErrorException LW.configured_social_runtime_setup!(states,nothing,
            merge(disabled,(negotiation_observation_learning=true,)),SVR_CLOCK.day_us)
        @test_throws ErrorException LW.configured_social_runtime_setup!(states,nothing,
            merge(disabled,(negotiation_observation_learning=1,)),SVR_CLOCK.day_us)
        @test svr_bytes(state)==before
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=97)
        teacher=LW.D()
        @test LW.configured_social_runtime_setup!(states,teacher,enabled,SVR_CLOCK.day_us)===nothing
        @test LW.configured_negotiation_observation_enabled(state)
        @test isempty(state["symbol_mb_language"]["memory"]["words"])
        before=svr_bytes((state,teacher))
        @test LW.configured_social_runtime_setup!(states,teacher,enabled,SVR_CLOCK.day_us)===nothing
        @test svr_bytes((state,teacher))==before
        @test LW.configured_social_runtime_setup!(states,teacher,disabled,SVR_CLOCK.day_us)===nothing
        @test !LW.configured_negotiation_observation_enabled(state)
        @test !state["negotiation_observation"]["enabled"]
    end
    @testset "default OFF and explicit OFF preserve behavior and RNG" begin
        mktempdir() do directory
            implicit_directory=joinpath(directory,"implicit")
            explicit_directory=joinpath(directory,"explicit")
            implicit=LW.lw_day(svr_scene(),SVR_CLOCK;SVR_KWARGS...,days=1,checkpoint_dir=implicit_directory)
            explicit=LW.lw_day(svr_scene(;enabled=false,observation_enabled=false),SVR_CLOCK;SVR_KWARGS...,days=1,checkpoint_dir=explicit_directory)
            implicit_state=svr_saved(implicit_directory,1);explicit_state=svr_saved(explicit_directory,1)
            svr_equivalent(implicit,explicit,implicit_state,explicit_state)
            @test all(LW.configured_social_runtime_snapshot(explicit_state[:incidental_items][actor])===nothing for actor in LW.IDS)
            @test all(!haskey(explicit_state[:incidental_items][actor],"negotiation_observation") for actor in LW.IDS)
            @testset "real work remains protected with task focus OFF" begin
                svr_work_checks(explicit_state)
            end
        end
    end
    @testset "five days of opportunities, expiry and restart; observation=$observation_enabled" for observation_enabled in (false,true)
        mktempdir() do directory
            full_directory=joinpath(directory,"full")
            resume_directory=joinpath(directory,"resumed")
            scene=svr_scene(;enabled=true,observation_enabled)
            full=LW.lw_day(scene,SVR_CLOCK;SVR_KWARGS...,days=6,checkpoint_dir=full_directory)
            @test length(full["daily"])==6
            @test full["ended_us"]==6*SVR_CLOCK.day_us
            for day in 1:6
                saved=svr_saved(full_directory,day)
                @test Set(keys(saved[:incidental_items]))==Set(LW.IDS)
                for actor in LW.IDS
                    observation=get(saved[:incidental_items][actor],"negotiation_observation",nothing)
                    if observation_enabled
                        @test observation!==nothing && observation["enabled"]
                        @test LW.configured_negotiation_observation_enabled(saved[:incidental_items][actor])
                    else
                        @test observation===nothing
                    end
                    snapshot=LW.configured_social_runtime_snapshot(saved[:incidental_items][actor],day)
                    @test snapshot!==nothing
                    @test full["daily"][day]["social_vocabulary_training"][actor]==snapshot
                    @test all(count<=LW.SOCIAL_VOCABULARY_TRAINING_RULES.rounds
                        for count in values(get(snapshot["daily"],"accepted",LW.D())))
                    day==6 && @test isempty(snapshot["daily"])
                end
            end
            day5=svr_saved(full_directory,5);day6=svr_saved(full_directory,6)
            for actor in LW.IDS
                state=day5[:incidental_items][actor]
                @test Set(keys(state["social_vocabulary_training"]["refs"]))==
                    Set(term.concept for term in LW.SOCIAL_VOCABULARY_TRAINING_TERMS)
                for term in LW.SOCIAL_VOCABULARY_TRAINING_TERMS
                    @test LW.configured_social_training_emit!(state,term.concept,
                        "runtime-recall:$actor:$(term.concept)",5*SVR_CLOCK.day_us)!==nothing
                end
                # No new lesson evidence after the configured final day.
                @test state["social_vocabulary_training"]["seen"]==
                    day6[:incidental_items][actor]["social_vocabulary_training"]["seen"]
            end
            resumed=LW.lw_day(scene,SVR_CLOCK;SVR_KWARGS...,days=6,
                resume_from=svr_path(full_directory,3),checkpoint_dir=resume_directory)
            resumed_state=svr_saved(resume_directory,6)
            svr_equivalent(full,resumed,day6,resumed_state)
            for actor in LW.IDS
                @test get(day6[:incidental_items][actor],"negotiation_observation",nothing)==
                    get(resumed_state[:incidental_items][actor],"negotiation_observation",nothing)
            end
            if observation_enabled
                # The classroom is not an authored transaction scenario. Report
                # actual sensory receipts without a stochastic frequency gate.
                receipts=sum(sum(values(state["negotiation_observation"]["counts"]);init=0)
                    for state in values(day6[:incidental_items]);init=0)
                println("negotiation observation runtime receipts: ",receipts)
            end
        end
    end
end
