using Test, Serialization, Random, JSON3

# Normal lw_day/executor/checkpoint paths on a short authored classroom clock.
# This is not a ten-day survival or performance experiment. Learners start with
# no seeded vocabulary. Teacher selection remains probabilistic in the life run.
module TeachingCourseRuntimeChecks
using Test, Serialization, Random, JSON3
include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
include("social_vocabulary_training_fixture.jl")

const TCR_CLOCK=merge(LW.native_clock(),(day_us=300_000_000,
    phase_boundaries_us=[0,180_000_000,240_000_000,300_000_000],
    quiet_night_us=270_000_000,sleep_rest_us=30_000_000))
const TCR_KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    configured_observation_enabled=true,choice_seed=97)
const TCR_EVIDENCE=Dict{String,Any}()
tcr_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
tcr_path(directory,day)=joinpath(directory,"day-"*lpad(day,3,'0')*".jls")
tcr_saved(directory,day)=deserialize(tcr_path(directory,day)).state

function tcr_scene(;enabled=nothing)
    ids=LW.IDS
    scene=merge(LW.native_scene(97),(
        name="teaching_course_short_clock_check",typed_food=true,food_desire=false,
        incidental_items=true,item_exchange=true,item_attention=true,portable_items=Any[],
        open_stores=false,camp_trade_calls=true,alphabet_trade_language=true,
        symbol_mb_language=true,symbol_starter_vocabulary=false,
        symbol_requested_meeting=false,symbol_meeting=false,symbol_consensus_meeting=false,
        symbol_diary=false,symbol_diary_teacher_api=false,
        configured_tasting_one_day=true,configured_processing_teaching=true,
        configured_camp_landmark=true,configured_camp_experience=true,
        food_processing=true,food_aroma=false,personal_house_idle=false,
        post_return_idle=false,sleep_external_gate=false,predictability_diagnostics=false,
        social_vocabulary_training=true,negotiation_observation_learning=true,
        social_vocabulary_training_days=5,social_vocabulary_camp_name="ひだまり",
        initial_inventory=fill(0,length(ids)),reserve=fill(100.,length(ids)),
        positions=[[.25*(index-2),4.] for index in eachindex(ids)],
        initial_personal_stock=fill(40,length(ids)),
        initial_personal_food_counts=NamedTuple{Tuple(Symbol.(ids))}(Tuple([40,0,0,0,0,0,0,0] for _ in ids)),
        food=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        obstacles=[(x=0.,z=8.,radius=.3,height=8.,color="ochre",solid=true)],
        food_facilities=[(id=1,x=0.,z=4.,work_radius=2.,height=1.,radius=.25,
            color="brown",processing_kinds=[3,5])]))
    enabled===nothing ? scene : merge(scene,(social_teaching_course=enabled,))
end

function tcr_rng_probe(saved)
    result=Dict{String,Any}()
    for actor in LW.IDS
        for (key,loop) in saved[:loops][actor]
            loop isa LW.BasicLoop || continue
            result["loop:$actor:$key"]=rand(deepcopy(loop.rng),UInt64,8)
        end
        channel=saved[:incidental_items][actor]
        result["item:$actor"]=rand(deepcopy(channel["loop"].rng),UInt64,8)
        result["symbol:$actor"]=rand(deepcopy(channel["symbol_mb_language"]["memory"]["rng"]),UInt64,8)
        repair=get(channel,"negotiation_repair",nothing)
        repair===nothing || (result["teaching:$actor"]=rand(deepcopy(repair["loop"].rng),UInt64,8))
    end
    result
end

function tcr_equivalent(left,right,left_state,right_state)
    for key in ("counts","events","daily","incidental_items")
        @test left[key]==right[key]
    end
    @test tcr_rng_probe(left_state)==tcr_rng_probe(right_state)
    for key in (:w,:foods,:stores,:stock,:cargo,:yaw)
        @test tcr_bytes(left_state[key])==tcr_bytes(right_state[key])
    end
    for actor in LW.IDS
        left_memory=left_state[:incidental_items][actor]["symbol_mb_language"]["memory"]
        right_memory=right_state[:incidental_items][actor]["symbol_mb_language"]["memory"]
        @test LW.symbol_snapshot(left_memory)==LW.symbol_snapshot(right_memory)
    end
end

const TCR_TEST_RESULT=@testset "initial teaching course in normal LW" begin
    @testset "final plans, relative scan and expiry keep sensory boundaries" begin
        classroom=social_training_fixture(;seed=97)
        states=classroom.states;maps=classroom.maps;w=classroom.world;yaw=classroom.yaw
        for actor in LW.IDS
            w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        end
        station=LW.D("actor"=>classroom.teacher,"position"=>w.positions[classroom.teacher],
            "world"=>w,"internal_actor"=>first(LW.IDS))
        spec=(social_vocabulary_training=true,negotiation_observation_learning=true,
            social_teaching_course=true,social_vocabulary_training_days=5)
        LW.configured_social_runtime_setup!(states,station,spec,TCR_CLOCK.day_us)
        LW.configured_teaching_runtime_setup!(states,station,spec,TCR_CLOCK.day_us)
        now=2TCR_CLOCK.day_us+LW.SYMBOL_MEETING_RULES.slot_us
        frame=LW.configured_social_runtime_frame(station,now,TCR_CLOCK.day_us,5,"ひだまり")
        leader=first(LW.IDS);learner=LW.IDS[2]
        seeded=LW.configured_social_training_observe!(states[leader],maps[leader],w,yaw[leader],frame.event,frame.demo;
            illumination=1.,peer_ids=classroom.ids)
        @test seeded.learned
        participants=LW.configured_teaching_runtime_prepare!(station,states,w,frame,now;eligible=actor->false)
        @test isempty(participants)
        @test all(!LW.configured_negotiation_repair_enabled(state) for state in values(states))
        function actual_frame(stamp;excluded=nothing)
            current=LW.configured_social_runtime_frame(station,stamp,TCR_CLOCK.day_us,5,"ひだまり")
            LW.configured_teaching_runtime_prepare!(station,states,w,current,stamp)
            plans=LW.D(actor=>LW.configured_teaching_runtime_plan(station,actor,stamp) for actor in LW.IDS)
            excluded===nothing || (plans[excluded]=LW.D("action"=>"rest","method"=>"body_or_work"))
            current,plans
        end
        current,plans=actual_frame(now+1_000_000;excluded=learner)
        before=tcr_bytes(states)
        @test LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+1_000_000;illumination=1.)===nothing
        @test tcr_bytes(states)==before
        current,plans=actual_frame(now+2_000_000)
        result=LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+2_000_000;illumination=1.)
        @test result.status=="lesson_unknown"
        @test LW.configured_social_training_ref(states[learner],frame.concept)===nothing
        @test all(!LW.configured_negotiation_repair_enabled(state) for state in values(states))
        current,plans=actual_frame(now+3_000_000;excluded=leader)
        before=tcr_bytes(states)
        @test LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+3_000_000;illumination=1.)===nothing
        @test tcr_bytes(states)==before
        current,plans=actual_frame(now+4_000_000)
        result=LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+4_000_000;illumination=1.)
        @test result.status=="orienting"
        actor=result.plan["actor"]
        @test plans[actor]["scan_angle"]==LW.wrap_angle(result.plan["yaw"]-yaw[actor])
        @test plans[actor]["configured_observation"] && plans[actor]["social_vocabulary_training"]
        control=station["social_teaching_runtime"];course=control["courses"][control["active"]]
        question=states[learner]["negotiation_repair"]["pending"]
        @test question["status"]=="pending"
        # A different ordinary-conversation question is not owned by this course.
        unrelated=deepcopy(question)
        unrelated["reaction"]=merge(unrelated["reaction"],(reference="ordinary-conversation",))
        states[leader]["negotiation_repair"]["pending"]=unrelated
        expired=course["finish_us"]
        LW.configured_teaching_runtime_prepare!(station,states,w,nothing,expired)
        @test course["status"]=="expired" && question["status"]=="expired"
        @test unrelated["status"]=="pending"
        @test LW.configured_social_training_ref(states[learner],frame.concept)===nothing
        TCR_EVIDENCE["boundaries"]=Dict("final_plan_required"=>true,"relative_scan"=>true,
            "course_question_expired"=>true,"unrelated_question_preserved"=>true,"repair_scoped_to_classroom"=>true)
    end
    @testset "parent withdrawal closes only its current pair and owned question" begin
        classroom=social_training_fixture(;seed=97)
        states=classroom.states;maps=classroom.maps;w=classroom.world;yaw=classroom.yaw
        for actor in LW.IDS
            w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        end
        station=LW.D("actor"=>classroom.teacher,"position"=>w.positions[classroom.teacher],
            "world"=>w,"internal_actor"=>first(LW.IDS))
        spec=(social_vocabulary_training=true,negotiation_observation_learning=true,
            social_teaching_course=true,social_vocabulary_training_days=5)
        LW.configured_social_runtime_setup!(states,station,spec,TCR_CLOCK.day_us)
        LW.configured_teaching_runtime_setup!(states,station,spec,TCR_CLOCK.day_us)
        now=2TCR_CLOCK.day_us+LW.SYMBOL_MEETING_RULES.slot_us
        frame=LW.configured_social_runtime_frame(station,now,TCR_CLOCK.day_us,5,"ひだまり")
        leader,learner,other=LW.IDS[1:3]
        @test LW.configured_social_training_observe!(states[leader],maps[leader],w,yaw[leader],frame.event,frame.demo;
            illumination=1.,peer_ids=classroom.ids).learned
        function withdrawal_frame(stamp;excluded=nothing)
            current=LW.configured_social_runtime_frame(station,stamp,TCR_CLOCK.day_us,5,"ひだまり")
            LW.configured_teaching_runtime_prepare!(station,states,w,current,stamp)
            plans=LW.D(actor=>LW.configured_teaching_runtime_plan(station,actor,stamp) for actor in LW.IDS)
            excluded===nothing || (plans[excluded]=LW.D("action"=>"walk","method"=>"not_arrived"))
            current,plans
        end
        current,plans=withdrawal_frame(now+1_000_000;excluded=learner)
        control=station["social_teaching_runtime"];course=control["courses"][control["active"]]
        # Not enrolled or not arrived is not a withdrawal.
        LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+1_000_000;illumination=1.)
        @test course["status"]=="active"
        current,plans=withdrawal_frame(now+2_000_000)
        @test LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+2_000_000;illumination=1.).status=="lesson_unknown"
        question=states[learner]["negotiation_repair"]["pending"]
        unrelated=deepcopy(question)
        unrelated["reaction"]=merge(unrelated["reaction"],(reference="ordinary-conversation",))
        states[leader]["negotiation_repair"]["pending"]=unrelated

        for actor in (leader,learner)
            LW.learning_parent_begin!(maps[actor],"parent:$actor",now+2_000_000;forecast_seconds=1.,strength=1.)
        end
        LW.learning_parent_pause!(maps[learner],now+3_000_000,"body_sleep_work_or_obligation")
        current,plans=withdrawal_frame(now+3_000_000;excluded=learner)
        LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+3_000_000;illumination=1.)
        @test course["status"]=="active" && question["status"]=="pending"

        # A different, later learner closing a parent does not cancel this pair.
        # The forecast center is not a deadline: include its current margin,
        # then supply enough unresolved work to outweigh the parent's strength.
        function withdrawal_work(actor)
            parent=LW.learning_parent_active(maps[actor])
            forecast=parent["trial"]["time_forecast"]
            forecast["upper_seconds"]+(parent["strength"]+1.)*forecast["center_seconds"]-
                parent["trial"]["elapsed"]
        end
        LW.learning_parent_begin!(maps[other],"parent:$other",now+3_000_000;forecast_seconds=1.,strength=1.)
        LW.learning_parent_step!(maps[other],"parent:$other",now+4_000_000;elapsed=withdrawal_work(other))
        current,plans=withdrawal_frame(now+4_000_000;excluded=learner)
        @test LW.configured_teaching_runtime_plan(station,other,now+4_000_000;
            map=maps[other],w,yaw=yaw[other],rows=Any[],frame=current)===nothing
        LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+4_000_000;illumination=1.)
        @test course["status"]=="active" && question["status"]=="pending"

        LW.learning_parent_step!(maps[learner],"parent:$learner",now+5_000_000;elapsed=withdrawal_work(learner))
        current,plans=withdrawal_frame(now+5_000_000;excluded=learner)
        @test LW.configured_teaching_runtime_plan(station,learner,now+5_000_000;
            map=maps[learner],w,yaw=yaw[learner],rows=Any[],frame=current)===nothing
        @test LW.learning_parent_active(maps[learner])===nothing
        @test LW.learning_parent_active(maps[leader])!==nothing
        LW.configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,current,now+5_000_000;illumination=1.)
        @test course["status"]=="parent_reconsidered"
        @test question["status"]=="parent_reconsidered"
        @test unrelated["status"]=="pending"
        @test control["active"]===nothing
        @test LW.learning_parent_active(maps[leader])!==nothing
        @test course["parent_withdrawal"]["actor"]==learner
        @test LW.configured_social_training_ref(states[learner],frame.concept)===nothing
        TCR_EVIDENCE["parent_withdrawal"]=Dict("same_tick_course_closed"=>true,
            "course_question_closed"=>true,"unrelated_question_preserved"=>true,
            "other_parent_retained"=>true,"absence_pause_and_other_pair_do_not_cancel"=>true)
    end
    @testset "runtime setup is explicit and does not seed knowledge" begin
        actor=first(LW.IDS);state=LW.incidental_item_state(actor,97)
        states=Dict(actor=>state);station=LW.D()
        before=tcr_bytes((states,station))
        LW.configured_teaching_runtime_setup!(states,station,(social_teaching_course=false,),TCR_CLOCK.day_us)
        @test tcr_bytes((states,station))==before
        @test_throws ErrorException LW.configured_teaching_runtime_setup!(states,station,
            (social_teaching_course=true,social_vocabulary_training=false,negotiation_observation_learning=false),TCR_CLOCK.day_us)
        @test tcr_bytes((states,station))==before
    end
    @testset "omitted and explicit OFF preserve existing classroom and RNG" begin
        mktempdir() do directory
            implicit_directory=joinpath(directory,"implicit")
            explicit_directory=joinpath(directory,"explicit")
            implicit=LW.lw_day(tcr_scene(),TCR_CLOCK;TCR_KWARGS...,days=3,checkpoint_dir=implicit_directory)
            explicit=LW.lw_day(tcr_scene(;enabled=false),TCR_CLOCK;TCR_KWARGS...,days=3,checkpoint_dir=explicit_directory)
            implicit_state=tcr_saved(implicit_directory,3);explicit_state=tcr_saved(explicit_directory,3)
            tcr_equivalent(implicit,explicit,implicit_state,explicit_state)
            @test !haskey(explicit_state[:processing_teacher],"social_teaching_runtime")
            @test all(!haskey(state,"teaching_course_episodes") for state in values(explicit_state[:incidental_items]))
            TCR_EVIDENCE["off"]=Dict("days"=>3,"events_body_words_and_rng_equal"=>true)
        end
    end
    @testset "normal executor, staged teaching, course expiry and checkpoint restore" begin
        mktempdir() do directory
            full_directory=joinpath(directory,"full");resumed_directory=joinpath(directory,"resumed")
            scene=tcr_scene(;enabled=true)
            full=LW.lw_day(scene,TCR_CLOCK;TCR_KWARGS...,days=6,checkpoint_dir=full_directory)
            @test length(full["daily"])==6
            @test full["ended_us"]==6*TCR_CLOCK.day_us
            day3=tcr_saved(full_directory,3);day5=tcr_saved(full_directory,5);day6=tcr_saved(full_directory,6)
            control=day6[:processing_teacher]["social_teaching_runtime"]
            @test !isempty(control["courses"])
            @test Set(keys(day5[:processing_teacher]["social_teaching_runtime"]["courses"]))==Set(keys(control["courses"]))
            @test length(unique(course["source"] for course in values(control["courses"])))==length(control["courses"])
            for day in 1:6
                saved=tcr_saved(full_directory,day)
                snapshot=LW.configured_teaching_runtime_snapshot(saved[:processing_teacher],day)
                @test full["daily"][day]["social_teaching_course"]==snapshot
            end
            # Only the initial lead may directly receive the four demonstration
            # topics. Other learners must acquire them through peer observations.
            for actor in LW.IDS[2:end]
                training=day6[:incidental_items][actor]["social_vocabulary_training"]
                @test all(row.motion ∉ (:alternate,:nod,:shake,:palm) for row in values(training["seen"]))
            end
            for actor in LW.IDS
                learner=day6[:incidental_items][actor]
                for ref in values(learner["social_vocabulary_training"]["refs"])
                    @test learner["symbol_mb_language"]["memory"]["targets"][ref]["owner"]==actor
                end
            end
            resumed=LW.lw_day(scene,TCR_CLOCK;TCR_KWARGS...,days=6,
                resume_from=tcr_path(full_directory,3),checkpoint_dir=resumed_directory)
            resumed_state=tcr_saved(resumed_directory,6)
            tcr_equivalent(full,resumed,day6,resumed_state)
            @test control==resumed_state[:processing_teacher]["social_teaching_runtime"]
            TCR_EVIDENCE["normal_run"]=Dict("days"=>6,"day_us"=>TCR_CLOCK.day_us,
                "selection"=>"normal probabilistic teaching decisions; no required success count",
                "day3"=>LW.configured_teaching_runtime_snapshot(day3[:processing_teacher],3),
                "final"=>LW.configured_teaching_runtime_snapshot(day6[:processing_teacher]),
                "courses"=>control["courses"],"counts"=>full["counts"],
                "restored_day3_to_day6_equal"=>true)
        end
    end
end

if !isempty(ARGS)
    evidence_path=abspath(first(ARGS));mkpath(dirname(evidence_path))
    totals=Test.get_test_counts(TCR_TEST_RESULT)
    TCR_EVIDENCE["tests"]=Dict("passed"=>totals.passes+totals.cumulative_passes,
        "failed"=>totals.fails+totals.cumulative_fails,"errors"=>totals.errors+totals.cumulative_errors)
    TCR_EVIDENCE["completed"]=true
    TCR_EVIDENCE["scope"]="short-clock normal LW/executor/checkpoint tests, separate from native ten-day trial"
    write(evidence_path,JSON3.write(TCR_EVIDENCE))
end
end # module TeachingCourseRuntimeChecks
