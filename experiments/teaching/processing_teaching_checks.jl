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

function course_check_plan!(fixture,now)
    LW.configured_processing_teaching_plan!(fixture.map,fixture.loop,fixture.foods,
        COURSE_CHECK_ACTOR,fixture.packet,fixture.world.positions[COURSE_CHECK_ACTOR],0.,
        fixture.teacher["position"],now;gut=fixture.gut,
        energy=LW.body_energy(fixture.world.bodies[COURSE_CHECK_ACTOR]),can_eat=LW.can_ingest(fixture.gut))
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

# Independent seeded worlds identify both first-choice branches. No single
# learner retries a deferred choice, and each returned fixture chose only once.
function course_check_selected(base,action)
    for seed in 1:64
        fixture=deepcopy(base)
        seeded_loop=LW.BasicLoop(COURSE_CHECK_ACTOR*":observed_processing";probabilistic=true,seed)
        fixture=merge(fixture,(loop=seeded_loop,))
        plan=course_check_plan!(fixture,COURSE_CHECK_START_US)
        plan["action"]==action && return fixture,plan
    end
    error("independent course fixtures did not produce $action")
end

# Match the normal action/body order: one body step, real food work, then one
# common physiological second before the course records the measured outcome.
function course_check_execute!(fixture,plan,now)
    actor=COURSE_CHECK_ACTOR
    selected_index=findfirst(==(plan["food_kind"]),fixture.foods.inventory[actor])
    selected_index===nothing && error("course check material missing")
    before_energy=LW.body_energy(fixture.world.bodies[actor])
    receipt=LW.configured_processing_work_tick!(fixture.foods,fixture.world,actor,
        plan["food_kind"],COURSE_CHECK_FACILITIES,now)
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
    else
        finished_us+=1_000_000
    end
    @test course_check_plan!(fixture,finished_us)["action"]=="rest"
    @test !LW.configured_processing_teaching_active(fixture.map)
    @test fixture.map["processing_teaching"]["stage"]=="complete"
    @test course_check_plan!(fixture,finished_us+1_000_000)===nothing
    @test fixture.loop.sequence==2 && fixture.loop.trial===nothing
    @test fixture.map["food_taste_experiences"]==second_tasted_before
    @test all(memory["samples"]==1 for memory in values(second_tasted_before))
    @test LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(fixture.foods)===nothing
end

@testset "deferral advances once and unseen demonstrations create no recipe" begin
    base=course_check_fixture();fixture,plan=course_check_selected(base,"rest")
    first_relation=fixture.map["processing_teaching"]["lessons"][1]
    @test plan["action"]=="rest"
    @test fixture.map["processing_teaching"]["lesson_index"]==2
    @test fixture.loop.trial===nothing && get(fixture.map["processing_mb"],"trial",nothing)===nothing
    @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==0
    @test fixture.map["processing_mb"]["relations"][first_relation]["self_successes"]==0
    @test fixture.map["processing_mb"]["relations"][first_relation]["self_failures"]==0
    second_choice_us=course_check_taste_current!(fixture,COURSE_CHECK_START_US+1_000_000)
    course_check_plan!(fixture,second_choice_us)
    @test fixture.loop.sequence==2
    @test [row["relation"] for row in fixture.map["processing_teaching"]["choices"]]==fixture.map["processing_teaching"]["lessons"]

    unseen=course_check_fixture(;observe_demonstration=false)
    next_random=course_check_next_random(unseen.loop)
    LW.configured_processing_teaching_observe!(unseen.map,nothing,0)
    LW.configured_processing_teaching_observe!(unseen.map,nothing,COURSE_CHECK_START_US;finished=true)
    @test course_check_plan!(unseen,COURSE_CHECK_START_US)["action"]=="rest"
    @test isempty(unseen.map["processing_mb"]["relations"])
    @test isempty(unseen.map["processing_teaching"]["choices"])
    @test !LW.configured_processing_teaching_active(unseen.map)
    @test unseen.loop.sequence==0 && unseen.loop.trial===nothing
    @test course_check_next_random(unseen.loop)==next_random
    @test unseen.foods.work_ticks[COURSE_CHECK_ACTOR]==0
end

@testset "sleep, replacement and day end close the selected trial" begin
    base=course_check_fixture()
    for reason in ("sleep","other_action","day_ended")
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
        @test fixture.map["processing_teaching"]["lesson_index"]==2
        recorded=fixture.map["processing_mb"]["records"][end]
        @test recorded["status"]=="interrupted" && recorded["trial"]["elapsed"]==1.
        @test recorded["actual_value"]===nothing && recorded["H"]==0
        relation=fixture.map["processing_mb"]["relations"][relation_key]
        @test relation["self_successes"]==relation["self_failures"]==0
        before_replay=deepcopy(fixture.map);next_random=course_check_next_random(fixture.loop)
        LW.configured_processing_teaching_interrupt!(fixture.map,fixture.loop,interruption_us+1_000_000,reason;close=reason!="other_action")
        LW.configured_processing_teaching_result!(fixture.map,fixture.loop,plan,"processed",plan["expected_output"],1.,interruption_us+1_000_000)
        @test fixture.map==before_replay
        @test fixture.foods.work_ticks[COURSE_CHECK_ACTOR]==1
        @test course_check_next_random(fixture.loop)==next_random
        if reason=="other_action"
            second_choice_us=course_check_taste_current!(fixture,interruption_us+2_000_000)
            course_check_plan!(fixture,second_choice_us)
            @test fixture.loop.sequence==2
            @test fixture.map["processing_teaching"]["choices"][end]["relation"]!=relation_key
        else
            @test !LW.configured_processing_teaching_active(fixture.map)
            @test course_check_plan!(fixture,interruption_us+2_000_000)===nothing
            @test fixture.loop.sequence==1
        end
    end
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
