using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

const COURSE_CHECK_DAY_US=17_280_000_000
const COURSE_CHECK_START_US=300_000_000
const COURSE_CHECK_ACTOR=first(LW.IDS)
const COURSE_CHECK_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]

function course_check_fixture(;observe_demonstration=true,taste_first=true)
    course_world=LW.world(true)
    for actor in LW.IDS
        course_world.inventory[actor]=0
        course_world.positions[actor]=(20.,20.)
    end
    course_world.positions[COURSE_CHECK_ACTOR]=(0.,0.)
    course_stores=Dict(actor=>0 for actor in LW.IDS)
    course_foods=LW.food_resources((typed_food=true,food_batch_expiry=true),course_world,
        Any[],Int[],0,course_stores)
    course_cargo=Dict(actor=>Any[] for actor in LW.IDS);course_ledger=Any[]
    for kind in (3,5)
        LW.configured_processing_sample!(course_foods,course_world,course_cargo,course_ledger,
            COURSE_CHECK_ACTOR,kind,0;lesson="course-check:$kind")
    end
    course_gut=LW.RDLBody.Digestion(;macronutrients=true,reserve=100.,day_seconds=COURSE_CHECK_DAY_US/1e6)
    course_world.bodies[COURSE_CHECK_ACTOR]=LW.RDLBody.HumanBody(course_gut.macro_body.body,course_gut.macro_body.hours_per_second)
    course_map=LW.mb_map_state(COURSE_CHECK_ACTOR)
    LW.configured_processing_teaching_begin!(course_map,0)
    course_teacher=LW.configured_processing_teacher_station((food_batch_expiry=true,),
        COURSE_CHECK_FACILITIES,(0.,.75);day_us=COURSE_CHECK_DAY_US)
    course_packet=nothing
    if observe_demonstration
        LW.configured_processing_teacher_start!(course_teacher,0)
        for second in 0:246
            now=second*1_000_000
            LW.configured_processing_teacher_tick!(course_teacher,now)
            course_packet=LW.configured_processing_teacher_view(course_teacher,course_world,
                COURSE_CHECK_ACTOR,0.,now;illumination=1.)
            LW.configured_processing_teaching_observe!(course_map,course_packet,now;
                finished=course_teacher["status"]=="complete")
        end
    end
    course_loop=LW.BasicLoop(COURSE_CHECK_ACTOR*":observed_processing";probabilistic=true,seed=0)
    fixture=(;world=course_world,foods=course_foods,stores=course_stores,cargo=course_cargo,ledger=course_ledger,
        gut=course_gut,map=course_map,teacher=course_teacher,packet=course_packet,loop=course_loop)
    observe_demonstration && taste_first && course_check_taste_current!(fixture,COURSE_CHECK_START_US-2_000_000)
    fixture
end

function course_check_plan!(fixture,now;rest_value=0.,packet=fixture.packet)
    LW.configured_processing_teaching_plan!(fixture.map,fixture.loop,fixture.foods,
        COURSE_CHECK_ACTOR,packet,fixture.world.positions[COURSE_CHECK_ACTOR],0.,
        fixture.teacher["position"],now;gut=fixture.gut,
        energy=LW.body_energy(fixture.world.bodies[COURSE_CHECK_ACTOR]),can_eat=LW.can_ingest(fixture.gut),rest_value)
end
course_check_next_random(loop)=rand(deepcopy(loop.rng),UInt64)
function course_check_roundtrip(fixture)
    checkpoint=IOBuffer();serialize(checkpoint,fixture);seekstart(checkpoint);deserialize(checkpoint)
end

function course_check_taste_current!(fixture,started_us)
    actor=COURSE_CHECK_ACTOR
    LW.configured_processing_teaching_taste_supply!(fixture.map,fixture.foods,fixture.world,
        fixture.cargo,fixture.ledger,fixture.teacher,actor,started_us)
    for second in 0:17_279
        now=started_us+second*1_000_000
        plan=course_check_plan!(fixture,now)
        if plan===nothing
            LW.can_ingest(fixture.gut) && error("missing teaching taste plan")
            # The body step for a stationary scan is the same as in lw_day.
            fixture.world.bodies[actor],_,_,_=LW.step(fixture.world.bodies[actor],"rest",fixture.world.inventory[actor])
            fixture.world.bodies[actor]=LW.digest!(fixture.gut,fixture.world.bodies[actor],1.;action="scan")
            continue
        end
        if plan["action"]=="eat"
            premeal=fixture.world.bodies[actor]
            meal_index=LW.food_meal_index(fixture.foods,actor,fixture.gut,LW.body_energy(premeal),
                plan["food_kind"];quality=plan["food_quality"])
            meal_index>0 || error("teaching taste material missing")
            receipt=LW.communicate!(fixture.world,actor,"course-check-taste:$now","eat",nothing,nothing)
            receipt["status"]=="ate" || error("teaching taste did not execute")
            fixture.world.bodies[actor]=premeal
            liking=LW.food_fresh_ingest!(fixture.map,fixture.gut,plan["food_kind"],plan["food_quality"],
                LW.body_energy(premeal),now;prepared_us=LW.food_prepared_us(fixture.foods,actor,meal_index))
            LW.food_aroma_learn!(fixture.map,plan["food_kind"],plan["food_quality"])
            deleteat!(fixture.cargo[actor],meal_index)
            LW.food_remove!(fixture.foods,actor,meal_index)
            LW.food_record_meal!(fixture.foods,actor,plan["food_kind"],liking,now;quality=plan["food_quality"])
            LW.configured_processing_teaching_taste_result!(fixture.map,plan,"ate",plan["food_kind"],now+1_000_000;liking)
            fixture.world.bodies[actor]=LW.digest!(fixture.gut,fixture.world.bodies[actor],1.;action="eat")
            return now+1_000_000
        end
        plan["action"]=="rest" || error("unexpected taste preparation action")
        fixture.world.bodies[actor],_,_,_=LW.step(fixture.world.bodies[actor],"rest",fixture.world.inventory[actor])
        fixture.world.bodies[actor]=LW.digest!(fixture.gut,fixture.world.bodies[actor],1.;action="rest")
    end
    error("course check could not ingest the teaching sample")
end

@testset "A full learner can leave the teacher's sample pending" begin
    fixture=course_check_fixture(;taste_first=false)
    actor=COURSE_CHECK_ACTOR
    now=COURSE_CHECK_START_US
    @test LW.configured_processing_teaching_taste_supply!(fixture.map,fixture.foods,fixture.world,
        fixture.cargo,fixture.ledger,fixture.teacher,actor,now)==1
    held=copy(fixture.foods.inventory[actor])
    @test LW.configured_processing_teaching_plan!(fixture.map,fixture.loop,fixture.foods,
        actor,fixture.packet,fixture.world.positions[actor],0.,fixture.teacher["position"],now;
        gut=fixture.gut,can_eat=false)===nothing
    @test fixture.map["processing_teaching"]["stage"]=="taste"
    @test fixture.foods.inventory[actor]==held
    @test course_check_plan!(fixture,now+1_000_000)["action"]=="eat"
end

# Independent seeded worlds identify a requested branch. Retain all prior loop
# receipts/sequence and replace only the private RNG in each independent copy.
# A hold without new evidence must not become a draw merely by changing seeds.
function course_check_selected(base,action;now=COURSE_CHECK_START_US,rest_value=0.)
    for seed in 1:64
        fixture=deepcopy(base)
        fixture.loop.rng=LW.BasicLoop(COURSE_CHECK_ACTOR*":observed_processing";probabilistic=true,seed).rng
        previous_choices=length(fixture.map["processing_teaching"]["choices"])
        plan=course_check_plan!(fixture,now;rest_value)
        choices=fixture.map["processing_teaching"]["choices"]
        length(choices)==previous_choices+1 && choices[end]["action"]==action && return fixture,plan
    end
    error("independent course fixtures did not produce $action")
end

# Match the normal action/body order: one body step, real food work, then one
# common physiological second before the course records the measured outcome.
function course_check_execute!(fixture,plan,now;facilities=COURSE_CHECK_FACILITIES)
    actor=COURSE_CHECK_ACTOR
    selected_index=findfirst(==(plan["food_kind"]),fixture.foods.inventory[actor])
    selected_index===nothing && error("course check material missing")
    before_energy=LW.body_energy(fixture.world.bodies[actor])
    receipt=LW.configured_processing_work_tick!(fixture.foods,fixture.world,actor,
        plan["food_kind"],facilities,now)
    fixture.world.bodies[actor]=LW.digest!(fixture.gut,fixture.world.bodies[actor],1.;action="process_food")
    observed_output=receipt.status=="processed" ? LW.RDLBody.FOOD_APPEARANCE[fixture.foods.inventory[actor][selected_index]] : nothing
    LW.configured_processing_teaching_result!(fixture.map,fixture.loop,plan,receipt.status,observed_output,
        before_energy-LW.body_energy(fixture.world.bodies[actor]),now+1_000_000)
    receipt.status
end

@testset "one selection persists through real work and save/resume" begin
    base=course_check_fixture()
    @test base.teacher["status"]=="complete"
    @test base.map["processing_teaching"]["stage"]=="practice"
    @test length(base.map["processing_teaching"]["lessons"])==2
    fixture,selected_plan=course_check_selected(base,"process_food")
    tasted_before=deepcopy(fixture.map["food_taste_experiences"])
    selected_relation=selected_plan["relation"]
    trial=fixture.map["processing_mb"]["trial"]
    fixed_source=trial["source"];fixed_forecast=trial["forecast"]
    next_random=course_check_next_random(fixture.loop)
    @test fixture.loop.sequence==1 && length(fixture.map["processing_teaching"]["choices"])==1
    @test fixed_forecast==120.
    @test selected_plan["parent_contribution"]>0
    @test selected_plan["priority"]≈selected_plan["expected_value"]+selected_plan["parent_contribution"]
    repeated_plans=true;frozen_forecasts=true;unchanged_random=true;statuses=String[]
    restored=nothing
    for second in 1:120
        now=COURSE_CHECK_START_US+(second-1)*1_000_000
        plan=course_check_plan!(fixture,now)
        repeated_plans&=plan==selected_plan
        active_trial=fixture.map["processing_mb"]["trial"]
        frozen_forecasts&=active_trial["source"]==fixed_source && active_trial["forecast"]==fixed_forecast
        unchanged_random&=course_check_next_random(fixture.loop)==next_random && fixture.loop.sequence==1
        push!(statuses,course_check_execute!(fixture,plan,now))
        if second==60
            restored=course_check_roundtrip(fixture)
            @test restored.map==fixture.map
            @test LW.loop_snapshot(restored.loop)==LW.loop_snapshot(fixture.loop)
            @test restored.loop.trial.source==restored.map["processing_mb"]["trial"]["source"]
        elseif second>60
            restored_plan=course_check_plan!(restored,now)
            repeated_plans&=restored_plan==selected_plan
            course_check_execute!(restored,restored_plan,now)==statuses[end] || error("restored processing diverged")
        end
    end
    @test repeated_plans && frozen_forecasts && unchanged_random
    @test count(==("processing"),statuses)==119 && last(statuses)=="processed"
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==120
    @test fixture.map["processing_mb"]["trial"]===nothing && fixture.loop.trial===nothing
    @test fixture.map["processing_teaching"]["lesson_index"]==2
    @test fixture.map["processing_mb"]["relations"][selected_relation]["self_successes"]==1
    @test fixture.map["processing_mb"]["relations"][selected_relation]["self_failures"]==0
    @test LW.processing_learning_goal_confirmed(fixture.map,selected_relation)
    @test fixture.map["processing_mb"]["relations"][selected_relation]["self_duration_samples"]==1
    @test fixture.map["processing_mb"]["records"][end]["trial"]["elapsed"]==120.
    # Digestion of the preceding taste may offset work's energy loss entirely.
    recorded_energy=fixture.map["processing_mb"]["records"][end]["trial"]["energy"]
    @test isfinite(recorded_energy) && recorded_energy>=0
    @test fixture.map==restored.map && LW.loop_snapshot(fixture.loop)==LW.loop_snapshot(restored.loop)
    @test LW.food_snapshot(fixture.foods)==LW.food_snapshot(restored.foods)
    @test course_check_next_random(fixture.loop)==course_check_next_random(restored.loop)==next_random
    @test fixture.map["food_taste_experiences"]==tasted_before
    @test fixture.loop.H==0 && all(node.reward==0 for node in values(fixture.loop.methods))
    finished_us=COURSE_CHECK_START_US+120_000_000
    finished_us=course_check_taste_current!(fixture,finished_us)
    second_plan=course_check_plan!(fixture,finished_us)
    @test fixture.loop.sequence==2 && length(fixture.map["processing_teaching"]["choices"])==2
    @test fixture.map["processing_teaching"]["choices"][end]["relation"]!=selected_relation
    second_tasted_before=deepcopy(fixture.map["food_taste_experiences"])
    if second_plan["action"]=="process_food"
        for second in 1:120
            now=finished_us+(second-1)*1_000_000
            course_check_execute!(fixture,course_check_plan!(fixture,now),now)
        end
        finished_us+=120_000_000
        @test course_check_plan!(fixture,finished_us)["action"]=="rest"
        @test !LW.configured_processing_teaching_active(fixture.map)
        @test fixture.map["processing_teaching"]["stage"]=="complete"
        @test all(key->LW.processing_learning_goal_confirmed(fixture.map,key),fixture.map["processing_teaching"]["lessons"])
    else
        finished_us+=1_000_000
        @test LW.configured_processing_teaching_active(fixture.map)
        @test !LW.configured_processing_teaching_engaged(fixture.map)
        @test fixture.map["processing_teaching"]["stage"]=="hold"
        @test fixture.map["processing_teaching"]["completed_us"]===nothing
    end
    @test course_check_plan!(fixture,finished_us+1_000_000)===nothing
    @test fixture.loop.sequence==2 && fixture.loop.trial===nothing
    @test fixture.map["food_taste_experiences"]==second_tasted_before
    @test all(memory["samples"]==1 for memory in values(second_tasted_before))
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(fixture.foods)===nothing
end

@testset "deferral holds its relation without time-only lottery retries" begin
    base=course_check_fixture();fixture,plan=course_check_selected(base,"rest";rest_value=20.)
    first_relation=fixture.map["processing_teaching"]["lessons"][1]
    @test plan["action"]=="rest"
    @test fixture.map["processing_teaching"]["lesson_index"]==1
    @test fixture.map["processing_teaching"]["stage"]=="hold"
    @test LW.configured_processing_teaching_active(fixture.map)
    @test !LW.configured_processing_teaching_engaged(fixture.map)
    @test !LW.processing_learning_goal_confirmed(fixture.map,first_relation)
    @test fixture.loop.trial===nothing && get(fixture.map["processing_mb"],"trial",nothing)===nothing
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==0
    @test fixture.map["processing_mb"]["relations"][first_relation]["self_successes"]==0
    @test fixture.map["processing_mb"]["relations"][first_relation]["self_failures"]==0
    original_learning=deepcopy((fixture.map["processing_mb"],fixture.map["processing_learning_goal"],fixture.map["food_taste_experiences"]))
    original_food=LW.food_snapshot(fixture.foods)
    next_random=course_check_next_random(fixture.loop)
    initial_choices=deepcopy(fixture.map["processing_teaching"]["choices"])
    restored=course_check_roundtrip(fixture)
    review_us=ceil(Int,LW.PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
    for now in (COURSE_CHECK_START_US,COURSE_CHECK_START_US+1_000_000,
            COURSE_CHECK_START_US+review_us-1_000_000,COURSE_CHECK_START_US+review_us,
            COURSE_CHECK_START_US+2review_us,COURSE_CHECK_START_US+3_600_000_000,COURSE_CHECK_DAY_US-1_000_000)
        @test course_check_plan!(fixture,now;rest_value=20.)===nothing
        @test course_check_plan!(restored,now;rest_value=20.)===nothing
    end
    @test fixture.loop.sequence==restored.loop.sequence==1
    @test fixture.map["processing_teaching"]["choices"]==initial_choices
    @test course_check_next_random(fixture.loop)==course_check_next_random(restored.loop)==next_random
    @test (fixture.map["processing_mb"],fixture.map["processing_learning_goal"],fixture.map["food_taste_experiences"])==original_learning
    @test LW.food_snapshot(fixture.foods)==original_food
    @test fixture.map==restored.map && LW.loop_snapshot(fixture.loop)==LW.loop_snapshot(restored.loop)
    @test fixture.map["processing_teaching"]["completed_us"]===nothing && fixture.loop.H==0
end

@testset "held choices reconsider only changed evidence or material valuation" begin
    base=course_check_fixture();fixture,_=course_check_selected(base,"rest";rest_value=20.)
    review_us=ceil(Int,LW.PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
    next_random=course_check_next_random(fixture.loop)
    # Even an improved valuation waits for the observation/review boundary.
    @test course_check_plan!(fixture,COURSE_CHECK_START_US+review_us-1;rest_value=0.)===nothing
    @test course_check_next_random(fixture.loop)==next_random && fixture.loop.sequence==1
    threshold=LW.PROCESSING_TEACHING_RULES.hold_value_change
    @test course_check_plan!(fixture,COURSE_CHECK_START_US+review_us;rest_value=20.0 - threshold/2)===nothing
    @test fixture.loop.sequence==1 && course_check_next_random(fixture.loop)==next_random
    @test course_check_plan!(fixture,COURSE_CHECK_START_US+2review_us;rest_value=20.0 - 2threshold)["action"]=="rest"
    @test fixture.loop.sequence==2 && length(fixture.map["processing_teaching"]["choices"])==2
    @test fixture.map["processing_teaching"]["lesson_index"]==1
    @test any(row->get(row,"event",nothing)=="practice_reconsidered" && row["reason"]=="valuation_changed",fixture.map["processing_teaching"]["records"])
    next_random=course_check_next_random(fixture.loop)
    @test course_check_plan!(fixture,COURSE_CHECK_START_US+2review_us;rest_value=20.0 - 2threshold)===nothing
    @test course_check_plan!(fixture,COURSE_CHECK_START_US+10review_us;rest_value=20.0 - 2threshold)===nothing
    @test fixture.loop.sequence==2 && course_check_next_random(fixture.loop)==next_random

    # A newly observed usable place changes context; unseen/unchanged packets
    # do not fabricate that opportunity or cause another draw.
    without_place=merge(base,(packet=nothing,))
    held,_=course_check_selected(without_place,"rest")
    @test course_check_plan!(held,COURSE_CHECK_START_US+review_us-1;packet=base.packet)===nothing
    newly_visible=merge(held,(packet=base.packet,))
    resumed,resume_plan=course_check_selected(newly_visible,"process_food";now=COURSE_CHECK_START_US+review_us)
    @test resumed.loop.sequence==2 && resume_plan["action"]=="process_food"
    @test resumed.map["processing_teaching"]["lesson_index"]==1
    @test LW.configured_processing_teaching_engaged(resumed.map)
    @test any(row->get(row,"event",nothing)=="practice_reconsidered" && row["reason"]=="evidence_changed",resumed.map["processing_teaching"]["records"])
    next_random=course_check_next_random(resumed.loop)
    @test course_check_plan!(resumed,COURSE_CHECK_START_US+review_us)==resume_plan
    @test course_check_next_random(resumed.loop)==next_random && resumed.loop.sequence==2
end

@testset "unconfirmed execution results need new evidence before reconsideration" begin
    fixture,plan=course_check_selected(course_check_fixture(),"process_food")
    key=plan["relation"]
    @test course_check_execute!(fixture,plan,COURSE_CHECK_START_US;facilities=Any[])=="preparation_unavailable"
    @test fixture.map["processing_teaching"]["stage"]=="hold"
    @test fixture.map["processing_teaching"]["lesson_index"]==1
    @test !LW.processing_learning_goal_confirmed(fixture.map,key)
    @test fixture.map["processing_mb"]["relations"][key]["self_failures"]==0
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==0
    @test fixture.loop.trial===nothing && fixture.map["processing_mb"]["trial"]===nothing
    before_learning=deepcopy((fixture.map["processing_mb"],fixture.map["processing_learning_goal"],fixture.map["food_taste_experiences"]))
    next_random=course_check_next_random(fixture.loop)
    restored=course_check_roundtrip(fixture)
    review_us=ceil(Int,LW.PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
    for now in (COURSE_CHECK_START_US+1_000_000+review_us,COURSE_CHECK_START_US+3_600_000_000)
        @test course_check_plan!(fixture,now)===nothing
        @test course_check_plan!(restored,now)===nothing
    end
    @test fixture.loop.sequence==restored.loop.sequence==1
    @test length(fixture.map["processing_teaching"]["choices"])==1
    @test course_check_next_random(fixture.loop)==course_check_next_random(restored.loop)==next_random
    @test (fixture.map["processing_mb"],fixture.map["processing_learning_goal"],fixture.map["food_taste_experiences"])==before_learning
    @test fixture.map==restored.map && LW.loop_snapshot(fixture.loop)==LW.loop_snapshot(restored.loop)
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
end

@testset "unseen demonstrations remain unfulfilled without inventing knowledge" begin
    unseen=course_check_fixture(;observe_demonstration=false)
    next_random=course_check_next_random(unseen.loop)
    LW.configured_processing_teaching_observe!(unseen.map,nothing,0)
    LW.configured_processing_teaching_observe!(unseen.map,nothing,COURSE_CHECK_START_US;finished=true)
    @test course_check_plan!(unseen,COURSE_CHECK_START_US)===nothing
    @test isempty(unseen.map["processing_mb"]["relations"])
    @test isempty(unseen.map["processing_teaching"]["choices"])
    @test LW.configured_processing_teaching_active(unseen.map)
    @test !LW.configured_processing_teaching_engaged(unseen.map)
    @test unseen.map["processing_teaching"]["stage"]=="hold"
    @test unseen.map["processing_teaching"]["completed_us"]===nothing
    @test isempty(unseen.map["processing_learning_goal"]["targets"])
    @test unseen.loop.sequence==0 && unseen.loop.trial===nothing
    @test course_check_next_random(unseen.loop)==next_random
    @test unseen.foods.work_ticks[COURSE_CHECK_ACTOR]==0
    @test course_check_plan!(unseen,COURSE_CHECK_DAY_US-1_000_000)===nothing
    @test unseen.loop.sequence==0 && course_check_next_random(unseen.loop)==next_random
    LW.configured_processing_teaching_interrupt!(unseen.map,unseen.loop,COURSE_CHECK_DAY_US,"day_ended";close=true)
    @test !LW.configured_processing_teaching_active(unseen.map)
    @test unseen.map["processing_teaching"]["completed_us"]===nothing
    @test course_check_plan!(course_check_roundtrip(unseen),COURSE_CHECK_DAY_US+1_000_000)===nothing
end

@testset "sleep, safety and night hold the lesson; day end closes only its window" begin
    base=course_check_fixture()
    for reason in ("sleep","other_action","night","day_ended")
        fixture,plan=course_check_selected(base,"process_food")
        relation_key=plan["relation"]
        interruption_us=reason=="day_ended" ? COURSE_CHECK_DAY_US : COURSE_CHECK_START_US+2_000_000
        @test course_check_execute!(fixture,plan,COURSE_CHECK_START_US)=="processing"
        if reason=="other_action"
            replacement=LW.D("action"=>"rest","configured_rule"=>"safety")
            LW.configured_processing_teaching_result!(fixture.map,fixture.loop,replacement,"performed",nothing,0.,interruption_us)
        else
            LW.configured_processing_teaching_interrupt!(fixture.map,fixture.loop,interruption_us,reason;close=true)
        end
        @test fixture.loop.trial===nothing && fixture.map["processing_mb"]["trial"]===nothing
        @test fixture.map["processing_teaching"]["lesson_index"]==1
        @test fixture.map["processing_teaching"]["stage"]=="hold"
        @test !LW.configured_processing_teaching_engaged(fixture.map)
        recorded=fixture.map["processing_mb"]["records"][end]
        @test recorded["status"]=="interrupted" && recorded["trial"]["elapsed"]==1.
        @test recorded["actual_value"]===nothing && recorded["H"]==0
        relation=fixture.map["processing_mb"]["relations"][relation_key]
        @test relation["self_successes"]==relation["self_failures"]==0
        @test !LW.processing_learning_goal_confirmed(fixture.map,relation_key)
        @test fixture.map["processing_teaching"]["completed_us"]===nothing
        @test fixture.map["processing_teaching"]["handoff"]["elapsed"]==1.
        before_replay=deepcopy(fixture.map);next_random=course_check_next_random(fixture.loop)
        LW.configured_processing_teaching_interrupt!(fixture.map,fixture.loop,interruption_us+1_000_000,reason;close=reason!="other_action")
        LW.configured_processing_teaching_result!(fixture.map,fixture.loop,plan,"processed",plan["expected_output"],1.,interruption_us+1_000_000)
        @test fixture.map==before_replay
        @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==1
        @test course_check_next_random(fixture.loop)==next_random
        if reason=="day_ended"
            @test !LW.configured_processing_teaching_active(fixture.map)
            @test course_check_plan!(fixture,interruption_us+2_000_000)===nothing
            @test fixture.loop.sequence==1
            restored=course_check_roundtrip(fixture)
            @test course_check_plan!(restored,interruption_us+1_000_000_000)===nothing
            @test restored.map["processing_teaching"]["completed_us"]===nothing
        else
            @test LW.configured_processing_teaching_active(fixture.map)
            @test course_check_plan!(fixture,interruption_us+2_000_000)===nothing
            @test fixture.loop.sequence==1
        end
    end
end

@testset "interrupted physical work keeps full duration and cost when resumed" begin
    fixture,plan=course_check_selected(course_check_fixture(),"process_food")
    key=plan["relation"]
    for second in 0:59
        @test course_check_execute!(fixture,course_check_plan!(fixture,COURSE_CHECK_START_US+second*1_000_000),
            COURSE_CHECK_START_US+second*1_000_000)=="processing"
    end
    trial=fixture.map["processing_mb"]["trial"]
    original_source=trial["source"];spent_energy=trial["energy"]
    interruption_us=COURSE_CHECK_START_US+60_000_000
    LW.configured_processing_teaching_interrupt!(fixture.map,fixture.loop,interruption_us,"sleep";close=true)
    handoff=fixture.map["processing_teaching"]["handoff"]
    @test handoff["elapsed"]==60. && handoff["energy"]==spent_energy
    @test fixture.foods.progress[COURSE_CHECK_ACTOR]==(UInt8(plan["food_kind"]),60)
    @test !LW.processing_learning_goal_confirmed(fixture.map,key)
    review_us=ceil(Int,LW.PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
    resume_us=interruption_us+review_us
    @test course_check_plan!(fixture,resume_us-1)===nothing
    fixture,resumed_plan=course_check_selected(course_check_roundtrip(fixture),"process_food";now=resume_us)
    resumed_trial=fixture.map["processing_mb"]["trial"]
    @test resumed_trial["elapsed"]==60. && resumed_trial["energy"]==spent_energy
    @test resumed_trial["handoff_source"]==original_source && resumed_trial["source"]!=original_source
    @test resumed_trial["plan"]["duration_observed"]
    @test fixture.map["processing_teaching"]["handoff"]===nothing
    restored=course_check_roundtrip(fixture)
    for second in 0:59
        now=resume_us+second*1_000_000
        expected=second==59 ? "processed" : "processing"
        @test course_check_execute!(fixture,course_check_plan!(fixture,now),now)==expected
        @test course_check_execute!(restored,course_check_plan!(restored,now),now)==expected
    end
    completed=last(fixture.map["processing_mb"]["records"])
    @test completed["status"]=="achieved" && completed["elapsed"]==120.
    @test completed["energy"]>=spent_energy
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==120
    relation=fixture.map["processing_mb"]["relations"][key]
    @test relation["self_successes"]==relation["self_duration_samples"]==1
    @test relation["self_seconds_sum"]==120. && LW.processing_relation_forecast(relation).seconds==120.
    @test LW.processing_learning_goal_confirmed(fixture.map,key)
    @test fixture.map["processing_teaching"]["lesson_index"]==2
    @test fixture.map==restored.map && LW.loop_snapshot(fixture.loop)==LW.loop_snapshot(restored.loop)
    @test LW.food_snapshot(fixture.foods)==LW.food_snapshot(restored.foods)
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
end

@testset "changed physical progress cannot masquerade as a complete timed attempt" begin
    fixture,plan=course_check_selected(course_check_fixture(),"process_food")
    key=plan["relation"]
    for second in 0:9
        course_check_execute!(fixture,course_check_plan!(fixture,COURSE_CHECK_START_US+second*1_000_000),
            COURSE_CHECK_START_US+second*1_000_000)
    end
    interruption_us=COURSE_CHECK_START_US+10_000_000
    LW.configured_processing_teaching_interrupt!(fixture.map,fixture.loop,interruption_us,"other_action")
    # One real physical work tick happens outside the course receipt stream.
    # Its elapsed duration is consequently not evidence owned by this trial.
    receipt=LW.configured_processing_work_tick!(fixture.foods,fixture.world,COURSE_CHECK_ACTOR,
        plan["food_kind"],COURSE_CHECK_FACILITIES,interruption_us)
    @test receipt.status=="processing" && fixture.foods.progress[COURSE_CHECK_ACTOR][2]==11
    fixture.world.bodies[COURSE_CHECK_ACTOR]=LW.digest!(fixture.gut,fixture.world.bodies[COURSE_CHECK_ACTOR],1.;action="process_food")
    resume_us=interruption_us+ceil(Int,LW.PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
    fixture,resumed_plan=course_check_selected(fixture,"process_food";now=resume_us)
    resumed_trial=fixture.map["processing_mb"]["trial"]
    @test resumed_trial["elapsed"]==0. && !haskey(resumed_trial,"handoff_source")
    @test !resumed_plan["duration_observed"]
    for second in 0:108
        now=resume_us+second*1_000_000
        course_check_execute!(fixture,course_check_plan!(fixture,now),now)
    end
    relation=fixture.map["processing_mb"]["relations"][key]
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==120
    @test relation["self_successes"]==1 && relation["self_duration_samples"]==0
    @test relation["self_seconds_sum"]==0. && LW.processing_relation_forecast(relation).seconds==120.
    @test last(fixture.map["processing_mb"]["records"])["elapsed"]==109.
    @test LW.processing_learning_goal_confirmed(fixture.map,key)
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
end

@testset "teaching obligation releases houses during holds, sleep and night" begin
    fixture=course_check_fixture();map=fixture.map
    day_us=COURSE_CHECK_DAY_US;night_us=3day_us÷4
    @test LW.configured_processing_teaching_house_busy(map,night_us-1,day_us,night_us)
    @test !LW.configured_processing_teaching_house_busy(map,night_us-1,day_us,night_us;sleeping=true)
    @test !LW.configured_processing_teaching_house_busy(map,night_us,day_us,night_us)
    @test !LW.configured_processing_teaching_house_busy(map,day_us,day_us,night_us)
    @test !LW.configured_processing_teaching_house_busy(map,day_us+1_000_000,day_us,night_us)
    house_state=LW.configured_house_state!(map);learning=LW.sleeper(0)
    LW.configured_house_wake!(house_state,0,day_us,0.;inside=true)
    @test LW.configured_house_wake!(house_state,night_us-1,day_us,0.;inside=true,
        busy=LW.configured_processing_teaching_house_busy(map,night_us-1,day_us,night_us))
    nighttime_wake=LW.configured_house_wake!(house_state,night_us,day_us,0.;inside=true,
        busy=LW.configured_processing_teaching_house_busy(map,night_us,day_us,night_us))
    @test !nighttime_wake
    night_rest=LW.configured_routine_priority(false,false,false,true,0,"night",night_us,night_us,false,
        LW.configured_body_overrides(false,false))
    @test night_rest["action"]=="rest" && night_rest["configured_rule"]=="quiet_night"
    fixture.world.bodies[COURSE_CHECK_ACTOR],_,_,_=LW.step(fixture.world.bodies[COURSE_CHECK_ACTOR],
        night_rest["action"],fixture.world.inventory[COURSE_CHECK_ACTOR])
    LW.configured_sleep_gate_enter!(learning,night_us,day_us;at_home=!nighttime_wake)
    @test LW.configured_sleep_gate_active(learning,night_us+1_000_000,day_us)
    sleeping_busy=LW.configured_processing_teaching_house_busy(map,night_us+1_000_000,day_us,night_us;
        sleeping=LW.configured_sleep_gate_active(learning,night_us+1_000_000,day_us))
    @test !LW.configured_house_wake!(house_state,night_us+1_000_000,day_us,0.;inside=true,busy=sleeping_busy,sleeping=true)
    @test LW.configured_sleep_gate_active(learning,night_us+2_000_000,day_us)
    held,_=course_check_selected(course_check_fixture(),"rest";rest_value=20.)
    @test LW.configured_processing_teaching_active(held.map) && !LW.configured_processing_teaching_engaged(held.map)
    @test !LW.configured_processing_teaching_house_busy(held.map,COURSE_CHECK_START_US+1_000_000,day_us,night_us)
    @test held.map["processing_teaching"]["completed_us"]===nothing
end

@testset "resuming teaching cannot credit an interrupted ordinary meal" begin
    fixture=course_check_fixture();map=fixture.map
    map["meal_goal_enabled"]=true
    ordinary_intent=LW.D("method"=>"ordinary-meal-check","food_kind"=>1,
        "meal_forecast"=>(fulfillment=2.,pressure=.5,nutrition=.5,taste_scale=1.))
    map["food_desire"]=LW.food_desire_state()
    map["food_desire"]["intent"]=deepcopy(ordinary_intent)
    LW.meal_goal_begin!(map,ordinary_intent,COURSE_CHECK_START_US)
    map["meal_goal"]["H"]=2.25
    original_tastes=deepcopy(map["food_taste_experiences"])
    original_parent=deepcopy(map["processing_learning_goal"])
    next_random=course_check_next_random(fixture.loop)
    @test map["meal_goal"]["pending"]!==nothing
    LW.configured_processing_teaching_displace_meal!(map,COURSE_CHECK_START_US+1_000_000)
    @test map["meal_goal"]["pending"]===nothing && map["food_desire"]["intent"]===nothing
    @test map["meal_goal"]["H"]==2.25
    @test only(map["meal_goal"]["records"])["event"]=="interrupted"
    @test only(map["meal_goal"]["records"])["reason"]=="teaching_resumed"
    @test only(map["food_desire"]["records"])["kind"]=="interrupted"
    @test only(map["food_desire"]["records"])["reason"]=="teaching_resumed"
    @test map["food_taste_experiences"]==original_tastes && map["processing_learning_goal"]==original_parent
    before_replay=deepcopy(map)
    LW.configured_processing_teaching_displace_meal!(map,COURSE_CHECK_START_US+2_000_000)
    @test map==before_replay
    # A later teaching meal cannot settle the displaced meal's old forecast.
    LW.meal_goal_finish!(map,"ate",9.,COURSE_CHECK_START_US+3_000_000)
    @test map==before_replay
    @test course_check_next_random(fixture.loop)==next_random && fixture.loop.sequence==0
end

@testset "demonstration requires a supplied real taste before practice" begin
    fixture=course_check_fixture(;taste_first=false)
    actor=COURSE_CHECK_ACTOR;lesson=fixture.map["processing_teaching"]
    @test lesson["stage"]=="taste" && !haskey(fixture.map,"food_taste_experiences")
    before_random=course_check_next_random(fixture.loop)
    @test course_check_plan!(fixture,COURSE_CHECK_START_US)["action"]=="rest"
    @test isempty(lesson["choices"]) && fixture.loop.sequence==0
    @test course_check_next_random(fixture.loop)==before_random
    teacher_before=LW.configured_processing_teacher_snapshot(fixture.teacher)
    @test LW.configured_processing_teaching_taste_supply!(fixture.map,fixture.foods,fixture.world,
        fixture.cargo,fixture.ledger,fixture.teacher,actor,COURSE_CHECK_START_US)==1
    @test LW.configured_processing_teaching_taste_supply!(fixture.map,fixture.foods,fixture.world,
        fixture.cargo,fixture.ledger,fixture.teacher,actor,COURSE_CHECK_START_US)==0
    sample=only(values(lesson["taste_samples"]))
    @test sample["quality"]==1 && sample["tasted_us"]===nothing
    sample_index=findfirst(==(sample["kind"]),fixture.foods.inventory[actor])
    @test LW.food_prepared_us(fixture.foods,actor,sample_index)===nothing
    meal=course_check_plan!(fixture,COURSE_CHECK_START_US)
    @test meal["action"]=="eat" && meal["configured_rule"]=="processing_teaching_taste"
    @test_throws ErrorException LW.configured_processing_teaching_taste_result!(fixture.map,meal,"ate",sample["kind"],COURSE_CHECK_START_US+1_000_000)
    @test lesson["stage"]=="taste" && sample["tasted_us"]===nothing
    course_check_taste_current!(fixture,COURSE_CHECK_START_US+1_000_000)
    @test lesson["stage"]=="practice" && sample["tasted_us"]!==nothing
    @test fixture.map["food_taste_experiences"][sample["taste_key"]]["samples"]==1
    @test isempty(lesson["choices"]) && fixture.loop.sequence==0
    @test course_check_next_random(fixture.loop)==before_random
    @test LW.configured_processing_teacher_snapshot(fixture.teacher)==teacher_before
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(fixture.foods)===nothing
end
