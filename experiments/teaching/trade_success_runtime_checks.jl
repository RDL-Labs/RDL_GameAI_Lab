using Test, Serialization, Random, JSON3

# Short-clock normal LW integration, separate from the native 30-day trial.
# Classroom geometry/materials and a day-six practice window are test inputs;
# decisions, words, acceptance and learning remain ordinary runtime behavior.
module TradeSuccessRuntimeChecks
using Test, Serialization, Random, JSON3
include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
include("trade_success_fixture.jl")

const TSR_CLOCK=merge(LW.native_clock(),(day_us=300_000_000,
    phase_boundaries_us=[0,180_000_000,240_000_000,300_000_000],
    quiet_night_us=270_000_000,sleep_rest_us=30_000_000))
const TSR_KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    configured_observation_enabled=true,choice_seed=97)
const TSR_EVIDENCE=Dict{String,Any}()
tsr_bytes(value)=begin buffer=IOBuffer();serialize(buffer,value);take!(buffer) end
tsr_path(directory,day)=joinpath(directory,"day-"*lpad(day,3,'0')*".jls")
tsr_saved(directory,day)=deserialize(tsr_path(directory,day)).state

function tsr_scene(;enabled=nothing)
    actors=LW.IDS
    scene=merge(LW.native_scene(97),(
        name="trade_success_short_clock_check",typed_food=true,food_desire=false,
        food_batch_expiry=true,incidental_items=true,item_exchange=true,
        item_attention=true,portable_items=Any[],open_stores=false,
        camp_trade_calls=true,alphabet_trade_language=true,symbol_mb_language=true,
        symbol_starter_vocabulary=false,symbol_requested_meeting=false,
        symbol_meeting=false,symbol_consensus_meeting=false,symbol_diary=false,
        symbol_diary_teacher_api=false,configured_tasting_one_day=true,
        configured_processing_teaching=true,configured_camp_landmark=true,
        configured_camp_experience=true,food_processing=true,food_aroma=false,
        personal_house_idle=false,post_return_idle=false,sleep_external_gate=false,
        predictability_diagnostics=false,social_vocabulary_training=true,
        negotiation_observation_learning=true,social_teaching_course=true,
        social_vocabulary_training_days=5,social_vocabulary_camp_name="ひだまり",
        configured_trade_success_training_duration_seconds=120,
        initial_inventory=fill(0,length(actors)),reserve=fill(100.,length(actors)),
        positions=[[.25*(index-2),4.] for index in eachindex(actors)],
        initial_personal_stock=fill(40,length(actors)),
        initial_personal_food_counts=NamedTuple{Tuple(Symbol.(actors))}(
            Tuple([0,0,0,40,0,0,0,0] for _ in actors)),
        food=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        obstacles=[(x=0.,z=8.,radius=.3,height=8.,color="ochre",solid=true)],
        food_facilities=[(id=1,x=0.,z=4.,work_radius=2.,height=1.,radius=.25,
            color="brown",processing_kinds=[3,5])]))
    enabled===nothing ? scene : merge(scene,(configured_trade_success_training=enabled,))
end

function tsr_rng(saved)
    probes=Dict{String,Any}()
    for actor in LW.IDS
        for (key,loop) in saved[:loops][actor]
            loop isa LW.BasicLoop || continue
            probes["loop:$actor:$key"]=rand(deepcopy(loop.rng),UInt64,8)
        end
        channel=saved[:incidental_items][actor]
        probes["item:$actor"]=rand(deepcopy(channel["loop"].rng),UInt64,8)
        probes["symbol:$actor"]=rand(deepcopy(channel["symbol_mb_language"]["memory"]["rng"]),UInt64,8)
        social=get(channel,"social",nothing)
        if social!==nothing
            for role in ("offer","response")
                probes["trade:$actor:$role"]=rand(deepcopy(social[role].rng),UInt64,8)
            end
        end
    end
    probes
end

function tsr_equivalent(left,right,left_state,right_state)
    for key in ("counts","events","daily","incidental_items")
        @test left[key]==right[key]
    end
    @test tsr_rng(left_state)==tsr_rng(right_state)
    for key in (:w,:foods,:stores,:stock,:cargo,:yaw)
        @test tsr_bytes(left_state[key])==tsr_bytes(right_state[key])
    end
    for actor in LW.IDS
        for state in (left_state,right_state)
            LW.food_audit!(state[:foods],state[:w],state[:stock],state[:shared],state[:stores])
        end
        @test LW.symbol_snapshot(left_state[:incidental_items][actor]["symbol_mb_language"]["memory"])==
            LW.symbol_snapshot(right_state[:incidental_items][actor]["symbol_mb_language"]["memory"])
    end
end

const TSR_TEST_RESULT=@testset "trade success training in normal LW" begin
    @testset "default OFF preserves ordinary behavior and saved state" begin
        @test_throws ErrorException LW.lw_day(tsr_scene(;enabled=1),TSR_CLOCK;
            TSR_KWARGS...,days=1)
        @test_throws ErrorException LW.lw_day(merge(tsr_scene(;enabled=true),
            (social_vocabulary_training=false,negotiation_observation_learning=false,social_teaching_course=false)),
            TSR_CLOCK;TSR_KWARGS...,days=1)
        mktempdir() do directory
            default_dir=joinpath(directory,"default");disabled_dir=joinpath(directory,"disabled")
            default=LW.lw_day(tsr_scene(),TSR_CLOCK;TSR_KWARGS...,days=1,checkpoint_dir=default_dir)
            disabled=LW.lw_day(tsr_scene(;enabled=false),TSR_CLOCK;
                TSR_KWARGS...,days=1,checkpoint_dir=disabled_dir)
            default_state=tsr_saved(default_dir,1);disabled_state=tsr_saved(disabled_dir,1)
            tsr_equivalent(default,disabled,default_state,disabled_state)
            @test !haskey(default_state[:processing_teacher],"trade_success_runtime")
            @test !haskey(disabled_state[:processing_teacher],"trade_success_runtime")
            @test !haskey(default["daily"][1],"trade_success_training")
            TSR_EVIDENCE["off"]=Dict("days"=>1,"events_body_stock_words_and_rng_equal"=>true)
        end
    end

    @testset "finite owner supply is idempotent, bounded and attendance-gated" begin
        fixture=trade_success_fixture()
        station=LW.D("actor"=>fixture.classroom.teacher,"position"=>fixture.home,
            "world"=>fixture.world,"internal_actor"=>first(fixture.actors))
        spec=(configured_trade_success_training=true,social_vocabulary_training=true,
            typed_food=true,incidental_items=true,item_exchange=true,
            configured_trade_success_training_day=1,
            configured_trade_success_training_duration_seconds=120,
            configured_trade_success_training_stock=12)
        day_us=1_000_000_000
        LW.configured_trade_runtime_setup!(station,fixture.states,spec,day_us,fixture.home)
        added_before=copy(fixture.foods.added);stock_before=trade_success_stock_snapshot(fixture)
        prepared=LW.configured_trade_runtime_prepare!(station,fixture.states,fixture.world,
            fixture.foods,fixture.stores,fixture.now;eligible=actor->true,
            orientation_end_us=fixture.now,night_start_us=900_000_000)
        @test prepared.added==24
        @test sum(fixture.foods.added.-added_before)==24
        @test fixture.foods.personal[fixture.bystander]==stock_before[fixture.bystander]
        @test fixture.bystander ∉ prepared.participants
        @test trade_success_audit!(fixture)===nothing
        stocked=trade_success_stock_snapshot(fixture)
        for stamp in (fixture.now,fixture.now+1_000_000)
            again=LW.configured_trade_runtime_prepare!(station,fixture.states,fixture.world,
                fixture.foods,fixture.stores,stamp;eligible=actor->true,
                orientation_end_us=fixture.now,night_start_us=900_000_000)
            @test again.added==0
            @test trade_success_stock_snapshot(fixture)==stocked
        end
        asleep=LW.configured_trade_runtime_prepare!(station,fixture.states,fixture.world,
            fixture.foods,fixture.stores,fixture.now+2_000_000;eligible=actor->false,
            orientation_end_us=fixture.now,night_start_us=900_000_000)
        @test isempty(asleep.participants)
        @test asleep.added==0
        @test all(LW.configured_trade_runtime_plan!(station,fixture.states,fixture.items,
            fixture.foods,fixture.world,fixture.stores,fixture.home,fixture.yaw[actor],actor,
            fixture.now+2_000_000,Any[];map=fixture.maps[actor],gut=fixture.guts[actor],
            relation=fixture.relations[actor])===nothing for actor in fixture.actors)
        after=LW.configured_trade_runtime_prepare!(station,fixture.states,fixture.world,
            fixture.foods,fixture.stores,fixture.now+121_000_000;eligible=actor->true,
            orientation_end_us=fixture.now,night_start_us=900_000_000)
        @test isempty(after.participants) && after.added==0
        @test trade_success_stock_snapshot(fixture)==stocked
        @test trade_success_audit!(fixture)===nothing
        TSR_EVIDENCE["boundaries"]=Dict("added_units"=>24,"no_repeat_supply"=>true,
            "sleep_eligibility_and_window"=>true,"unpaired_actor_untouched"=>true)
    end

    @testset "normal executor and daily resume retain resources and learned state" begin
        mktempdir() do directory
            full_dir=joinpath(directory,"full");resumed_dir=joinpath(directory,"resumed")
            scene=tsr_scene(;enabled=true)
            full=LW.lw_day(scene,TSR_CLOCK;TSR_KWARGS...,days=7,checkpoint_dir=full_dir)
            @test length(full["daily"])==7
            day5=tsr_saved(full_dir,5);day6=tsr_saved(full_dir,6);day7=tsr_saved(full_dir,7)
            @test haskey(day6[:processing_teacher],"trade_success_runtime")
            @test all(haskey(row,"trade_success_training") for row in full["daily"])
            control5=day5[:processing_teacher]["trade_success_runtime"]
            control6=day6[:processing_teacher]["trade_success_runtime"]
            control7=day7[:processing_teacher]["trade_success_runtime"]
            @test isempty(control5["supplied"])
            @test control6["supplied"]==control7["supplied"]
            @test control7["status"]=="finished"
            @test all(actor in control7["settings"].actors for actor in keys(control7["supplied"]))
            @test all(row["quantity"]==12 for row in values(control7["supplied"]))
            @test get(control7["counts"],"window_ended",0)==1
            # Nonempty plumbing is required in this authored classroom. The
            # number of stochastic acceptances is reported, never prescribed.
            @test !isempty(control7["supplied"])
            selected=filter(row->row["event"]=="selected",control7["records"])
            executed=filter(row->row["event"]=="executed",control7["records"])
            @test !isempty(selected) && !isempty(executed)
            @test length(unique((row["actor"],row["us"]) for row in selected))==length(selected)
            @test length(unique(row["receipt"]["operation"] for row in executed))==length(executed)
            @test all(control7["start_us"]<=row["us"]<control7["finish_us"] for row in executed)
            outcomes=filter(row->row["event"]=="owner_result",control7["records"])
            exchanges=filter(row->row["receipt"]["status"]=="exchanged",executed)
            learning=Dict(actor=>Dict("exchange_successes"=>sum(
                (entry["successes"] for entry in get(day7[:incidental_items][actor],"exchange_relations",Any[]));init=0))
                for actor in control7["settings"].actors)
            for row in exchanges
                receipt=row["receipt"]
                @test receipt["action"]=="item_accept"
                @test receipt["own_before"]!=receipt["own_after"]
                # Each owner learns from their own result, including the
                # proposer notice on a later tick, not merely an offer/speech.
                owners=filter(result->result["outcome"]["status"]=="exchanged" &&
                    result["outcome"]["us"]==receipt["us"],outcomes)
                @test length(owners)==2
                @test length(unique(result["actor"] for result in owners))==2
                for result in owners
                    actor=result["actor"];parent=control7["parents"][actor]
                    history=parent["social_learning_parent"]["records"]
                    confirmations=filter(entry->entry["event"]=="confirmed",history)
                    closures=filter(entry->entry["event"]=="closed",history)
                    @test length(confirmations)==length(closures)==1
                    @test only(closures)["details"]["status"]=="achieved"
                    @test only(closures)["details"]["trial"]["evidence"]["reason"]=="personally_completed_exchange"
                    @test only(closures)["us"]==result["us"]
                    @test LW.learning_parent_active(parent)===nothing
                    @test actor in control7["withdrawn"]
                    @test actor ∉ control7["participants"]
                    @test learning[actor]["exchange_successes"]>0
                    @test all(entry["us"]<result["us"] for entry in selected if entry["actor"]==actor)
                end
            end
            # Reobserving already-settled own receipts cannot add confirmation,
            # reward or another owner result. Normal social learning is owned
            # by the executor/notice path, not this training bookkeeping hook.
            control_before=tsr_bytes(control7)
            learning_before=tsr_bytes(day7[:incidental_items])
            LW.configured_trade_runtime_results!(control7,day7[:incidental_items],7TSR_CLOCK.day_us)
            @test tsr_bytes(control7)==control_before
            @test tsr_bytes(day7[:incidental_items])==learning_before
            @test LW.food_audit!(day7[:foods],day7[:w],day7[:stock],day7[:shared],day7[:stores])===nothing
            @test LW.food_age_audit!(day7[:foods])===nothing
            resumed=LW.lw_day(scene,TSR_CLOCK;TSR_KWARGS...,days=7,
                resume_from=tsr_path(full_dir,5),checkpoint_dir=resumed_dir)
            restored=tsr_saved(resumed_dir,7)
            tsr_equivalent(full,resumed,day7,restored)
            @test tsr_bytes(day7[:processing_teacher]["trade_success_runtime"])==
                tsr_bytes(restored[:processing_teacher]["trade_success_runtime"])
            TSR_EVIDENCE["normal_run"]=Dict("days"=>7,"day_us"=>TSR_CLOCK.day_us,
                "selection"=>"ordinary probabilistic trade; no fixed success-count assertion",
                "training_days"=>[row["trade_success_training"] for row in full["daily"]],
                "activity"=>Dict("supplied"=>length(control7["supplied"]),
                    "selected"=>length(selected),"executed"=>length(executed),
                    "owner_results"=>length(outcomes),"actual_exchanges"=>length(exchanges),
                    "successful_owners"=>[row["actor"] for row in outcomes if row["outcome"]["status"]=="exchanged"],
                    "learning"=>learning),
                "counts"=>full["counts"],"restored_day5_to_day7_equal"=>true)
        end
    end
end

if !isempty(ARGS)
    evidence_path=abspath(first(ARGS));mkpath(dirname(evidence_path))
    totals=Test.get_test_counts(TSR_TEST_RESULT)
    TSR_EVIDENCE["tests"]=Dict("passed"=>totals.passes+totals.cumulative_passes,
        "failed"=>totals.fails+totals.cumulative_fails,"errors"=>totals.errors+totals.cumulative_errors)
    TSR_EVIDENCE["completed"]=true
    TSR_EVIDENCE["scope"]="short-clock normal LW/executor/checkpoint tests, separate from native thirty-day trial"
    write(evidence_path,JSON3.write(TSR_EVIDENCE))
end
end # module TradeSuccessRuntimeChecks
