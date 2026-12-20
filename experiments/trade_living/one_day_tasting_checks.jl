using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

const ONE_DAY_CHECK_KINDS=(1,3,4,7,8)
const ONE_DAY_CHECK_SECONDS=17_280

function one_day_check_fixture(;begin_training=true)
    tasting_world=LW.world(true)
    for actor in LW.IDS;tasting_world.inventory[actor]=0;end
    tasting_stores=Dict(actor=>0 for actor in LW.IDS)
    tasting_food=LW.food_resources((typed_food=true,food_batch_expiry=true,),
        tasting_world,Any[],Int[],0,tasting_stores)
    tasting_maps=Dict(actor=>LW.D() for actor in LW.IDS)
    begin_training && foreach(actor->LW.configured_one_day_tasting_begin!(tasting_maps[actor],0),LW.IDS)
    (;world=tasting_world,stores=tasting_stores,food=tasting_food,maps=tasting_maps,ledger=Any[])
end

@testset "one-day tasting is explicit and needs successful eating" begin
    fixture=one_day_check_fixture(;begin_training=false)
    actor=first(LW.IDS);map=fixture.maps[actor]
    @test !LW.configured_one_day_tasting_active(map)
    @test LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,true,0)===nothing
    @test LW.configured_one_day_tasting_supply!(fixture.maps,fixture.food,fixture.stores,fixture.ledger,0)==0
    LW.configured_one_day_tasting_begin!(map,0)
    @test LW.configured_one_day_tasting_active(map)
    @test LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,false,0)===nothing
    @test LW.configured_one_day_tasting_supply!(fixture.maps,fixture.food,fixture.stores,fixture.ledger,0)==5
    retrieval=LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,true,0)
    @test retrieval["action"]=="retrieve" && retrieval["food_kind"]==1
    LW.configured_one_day_tasting_result!(map,retrieval,"unavailable",0,1_000_000)
    @test isempty(map["one_day_tasting"]["records"])
    @test !haskey(map,"food_taste_experiences")
    LW.food_retrieve!(fixture.food,actor,false,nothing,70.;kind=1,quality=2)
    fixture.stores[actor]-=1;fixture.world.inventory[actor]+=1
    @test LW.configured_one_day_tasting_plan(map,fixture.food,actor,false,true,1_000_000)===nothing
    @test LW.configured_one_day_tasting_active(map)
    # At the previous island run's first blocked taste, the normal tour can
    # use the turn. The lesson survives leaving storage reach and returning.
    camp=LW.configured_camp_landmark_state()
    tour=LW.configured_camp_landmark_tour!(camp,(0.,6.),(0.,6.85),0.,502,nothing,
        90.,0.,502_000_000,(quiet_night_us=14_400_000_000,);experience=true)
    @test tour["action"]=="walk"
    @test LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,false,503_000_000)===nothing
    @test isempty(map["one_day_tasting"]["records"])
    meal=LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,true,504_000_000)
    @test meal["action"]=="eat" && meal["food_kind"]==1 && meal["food_quality"]==2
    LW.configured_one_day_tasting_result!(map,meal,"gut_full",1,505_000_000)
    @test isempty(map["one_day_tasting"]["records"])
    @test !haskey(map,"food_taste_experiences")
    @test LW.food_audit!(fixture.food,fixture.world,Int[],0,fixture.stores)===nothing
end

@testset "one-day sample custody, quality, expiry and restart" begin
    fixture=one_day_check_fixture()
    actor=first(LW.IDS);food=fixture.food
    # Existing owned standard-quality food is reused. A Q3 raw acorn cannot
    # substitute for the standard-quality sample whose taste is being learned.
    LW.food_quality_store_add!(food,actor,1,2,1)
    food.personal[actor][1]+=1;fixture.stores[actor]+=1;food.added[1]+=1
    LW.food_push!(food,actor,7,2);fixture.world.inventory[actor]+=1;food.added[7]+=1
    LW.food_push!(food,actor,3,3);fixture.world.inventory[actor]+=1;food.added[3]+=1
    expected_added=length(LW.IDS)*length(ONE_DAY_CHECK_KINDS)-2
    @test LW.configured_one_day_tasting_supply!(fixture.maps,food,fixture.stores,fixture.ledger,0)==expected_added
    @test sum(row["added"] for row in fixture.ledger)==expected_added
    @test all(row["source"]=="one_day_tasting_sample" for row in fixture.ledger)
    for owner in LW.IDS, kind in ONE_DAY_CHECK_KINDS
        held=count(i->food.inventory[owner][i]==kind && LW.food_quality(food,owner,i)==2,eachindex(food.inventory[owner]))
        @test held+LW.food_stored_quality_count(food,owner,food.personal[owner],kind,2)==1
    end
    @test LW.food_held_quality(food,actor,3,3)
    @test !LW.food_held_quality(food,actor,3,2)
    @test all(LW.food_prepared_us(food,owner,i)===nothing for owner in LW.IDS for i in eachindex(food.inventory[owner]))
    @test LW.food_audit!(food,fixture.world,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(food)===nothing
    @test LW.configured_one_day_tasting_supply!(fixture.maps,food,fixture.stores,fixture.ledger,1_000_000)==0
    checkpoint=IOBuffer();serialize(checkpoint,fixture);seekstart(checkpoint)
    restored=deserialize(checkpoint)
    @test LW.configured_one_day_tasting_supply!(restored.maps,restored.food,restored.stores,restored.ledger,2_000_000)==0
    @test restored.food.added==food.added
    @test restored.ledger==fixture.ledger
    LW.food_expire_batches!(restored.food,Any[],Int[],0,1)
    @test all(restored.food.personal[owner][7]==0 && restored.food.personal[owner][8]==0 for owner in LW.IDS)
    @test restored.food.game.expired_by_kind[7]==length(LW.IDS)
    @test restored.food.game.expired_by_kind[8]==length(LW.IDS)
    @test LW.food_audit!(restored.food,restored.world,Int[],0,restored.stores)===nothing
    @test LW.food_age_audit!(restored.food)===nothing
    @test LW.configured_one_day_tasting_supply!(restored.maps,restored.food,restored.stores,restored.ledger,ONE_DAY_CHECK_SECONDS*1_000_000)==0
    @test_throws ErrorException LW.configured_one_day_tasting_supply!(fixture.maps,food,fixture.stores,fixture.ledger,0;shared_stores=true)
end

function one_day_check_physical_trial(macronutrients;any_quality=false,qualities=nothing)
    fixture=one_day_check_fixture(;begin_training=false)
    actor=first(LW.IDS);map=fixture.maps[actor]
    LW.configured_one_day_tasting_begin!(map,0;any_quality)
    if qualities!==nothing
        for (kind,quality) in zip(ONE_DAY_CHECK_KINDS,qualities)
            LW.food_quality_store_add!(fixture.food,actor,kind,quality,1)
            fixture.food.personal[actor][kind]+=1;fixture.stores[actor]+=1;fixture.food.added[kind]+=1
        end
    end
    LW.configured_one_day_tasting_supply!(fixture.maps,fixture.food,fixture.stores,fixture.ledger,0)
    gut=LW.RDLBody.Digestion(;macronutrients,reserve=70.,day_seconds=Float64(ONE_DAY_CHECK_SECONDS))
    fixture.world.bodies[actor]=macronutrients ?
        LW.RDLBody.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second) : LW.RDLBody.Body(10.,0.,70.,0.)
    waited_ticks=0;meal_kinds=Int[];finished_us=nothing
    for second in 0:ONE_DAY_CHECK_SECONDS-1
        now=second*1_000_000
        plan=LW.configured_one_day_tasting_plan(map,fixture.food,actor,LW.can_ingest(gut),true,now)
        if plan===nothing
            if !LW.configured_one_day_tasting_active(map)
                finished_us=now
                break
            end
            LW.can_ingest(gut) && error("tasting unexpectedly skipped an available turn")
            waited_ticks+=1
            # As in lw_day, a scan turns in place with the stationary body step.
            fixture.world.bodies[actor],_,_,_=LW.step(fixture.world.bodies[actor],"rest",fixture.world.inventory[actor])
            fixture.world.bodies[actor]=LW.digest!(gut,fixture.world.bodies[actor],1.;action="scan")
            continue
        end
        action=plan["action"];status="performed";meal_kind=0;meal_liking=nothing
        if action=="retrieve"
            LW.food_retrieve!(fixture.food,actor,false,gut,LW.body_energy(fixture.world.bodies[actor]);
                kind=plan["food_kind"],quality=plan["food_quality"])
            fixture.stores[actor]-=1;fixture.world.inventory[actor]+=1
        elseif action=="eat"
            @test LW.can_ingest(gut)
            premeal=fixture.world.bodies[actor]
            meal_index=LW.food_meal_index(fixture.food,actor,gut,LW.body_energy(premeal),plan["food_kind"];quality=plan["food_quality"])
            @test meal_index>0
            meal_kind=Int(fixture.food.inventory[actor][meal_index])
            quality=LW.food_quality(fixture.food,actor,meal_index)
            receipt=LW.communicate!(fixture.world,actor,"one-day-check:$second","eat",nothing,nothing)
            status=receipt["status"]
            @test status=="ate"
            fixture.world.bodies[actor]=premeal
            meal_liking=LW.food_fresh_ingest!(map,gut,meal_kind,quality,LW.body_energy(premeal),now;
                prepared_us=LW.food_prepared_us(fixture.food,actor,meal_index))
            LW.food_remove!(fixture.food,actor,meal_index)
            LW.food_record_meal!(fixture.food,actor,meal_kind,meal_liking,now;quality)
            push!(meal_kinds,meal_kind)
        else
            error("unexpected configured tasting action: $action")
        end
        LW.configured_one_day_tasting_result!(map,plan,status,meal_kind,now+1_000_000;liking=meal_liking)
        fixture.world.bodies[actor]=LW.digest!(gut,fixture.world.bodies[actor],1.;action)
    end
    (;fixture,actor,map,gut,waited_ticks,meal_kinds,finished_us)
end

@testset "any-quality tasting is opt-in and reuses owned materials" begin
    fixture=one_day_check_fixture(;begin_training=false)
    actor=first(LW.IDS);map=fixture.maps[actor];food=fixture.food
    @test_throws ErrorException LW.configured_one_day_tasting_begin!(map,0;any_quality=1)
    @test !haskey(map,"one_day_tasting")
    LW.configured_one_day_tasting_begin!(map,0;any_quality=true)
    @test map["one_day_tasting"]["any_quality"]
    LW.food_push!(food,actor,1,1);fixture.world.inventory[actor]+=1;food.added[1]+=1
    LW.food_quality_store_add!(food,actor,3,3,1)
    food.personal[actor][3]+=1;fixture.stores[actor]+=1;food.added[3]+=1
    @test LW.configured_one_day_tasting_supply!(fixture.maps,food,fixture.stores,fixture.ledger,0)==3
    @test LW.food_stored_quality_count(food,actor,food.personal[actor],1,2)==0
    @test LW.food_stored_quality_count(food,actor,food.personal[actor],3,2)==0
    @test LW.food_stored_quality_count(food,actor,food.personal[actor],3,3)==1
    @test sum(row["added"] for row in fixture.ledger)==3
    @test !LW.configured_one_day_tasting_tasted(map,1)
    meal=LW.configured_one_day_tasting_plan(map,food,actor,true,true,0)
    @test meal["action"]=="eat" && meal["food_quality"]==1
    @test LW.configured_one_day_tasting_plan(map,food,actor,false,true,0)===nothing
    LW.configured_one_day_tasting_result!(map,meal,"ate",1,1_000_000)
    @test isempty(map["one_day_tasting"]["records"])
    @test !haskey(map,"food_taste_experiences")
    @test LW.food_audit!(food,fixture.world,Int[],0,fixture.stores)===nothing
    @test LW.food_age_audit!(food)===nothing
    checkpoint=IOBuffer();serialize(checkpoint,fixture);seekstart(checkpoint)
    restored=deserialize(checkpoint)
    @test restored.maps[actor]["one_day_tasting"]["any_quality"]
    @test LW.configured_one_day_tasting_supply!(restored.maps,restored.food,restored.stores,restored.ledger,2_000_000)==0
    @test restored.food.added==food.added && restored.ledger==fixture.ledger
    @test LW.configured_one_day_tasting_plan(restored.maps[actor],restored.food,actor,true,true,2_000_000)==meal

    # A historical/default lesson still targets Q2 even with an owned Q1 item.
    default_map=LW.D();LW.configured_one_day_tasting_begin!(default_map,0)
    @test !default_map["one_day_tasting"]["any_quality"]
    default_plan=LW.configured_one_day_tasting_plan(default_map,food,actor,true,true,0)
    @test default_plan["action"]=="retrieve" && default_plan["food_quality"]==2
    delete!(default_map["one_day_tasting"],"any_quality")
    @test LW.configured_one_day_tasting_plan(default_map,food,actor,true,true,0)==default_plan
end

@testset "own-product qualities count only after actual meals" begin
    qualities=(1,3,1,4,1)
    trial=one_day_check_physical_trial(true;any_quality=true,qualities)
    @test trial.meal_kinds==collect(ONE_DAY_CHECK_KINDS)
    @test trial.finished_us!==nothing && trial.finished_us<ONE_DAY_CHECK_SECONDS*1_000_000
    @test !LW.configured_one_day_tasting_active(trial.map)
    @test length(trial.map["one_day_tasting"]["records"])==5
    @test all(row["added"]==0 for row in trial.fixture.ledger)
    @test trial.gut.eaten==5 && trial.fixture.world.consumed==5
    for (kind,quality) in zip(ONE_DAY_CHECK_KINDS,qualities)
        @test trial.map["food_taste_experiences"][LW.food_taste_key(kind,quality)]["samples"]==1
        @test LW.configured_one_day_tasting_tasted(trial.map,kind)
        @test !LW.configured_tasted(trial.map,kind)
        @test !haskey(trial.map["food_taste_experiences"],LW.food_taste_key(kind,2))
    end
    default_map=LW.D("food_taste_experiences"=>deepcopy(trial.map["food_taste_experiences"]))
    LW.configured_one_day_tasting_begin!(default_map,0)
    @test all(!LW.configured_one_day_tasting_tasted(default_map,kind) for kind in ONE_DAY_CHECK_KINDS)
    LW.configured_one_day_tasting_close!(default_map,ONE_DAY_CHECK_SECONDS*1_000_000)
    @test default_map["one_day_tasting"]["missing_kinds"]==collect(ONE_DAY_CHECK_KINDS)
    @test LW.food_audit!(trial.fixture.food,trial.fixture.world,Int[],0,trial.fixture.stores)===nothing
    @test LW.food_age_audit!(trial.fixture.food)===nothing
    @test abs(LW.digestion_snapshot(trial.gut)["energy_residual"])<1e-6
end

@testset "unfinished first-day training releases without invented knowledge" begin
    fixture=one_day_check_fixture(;begin_training=false)
    actor=first(LW.IDS);map=fixture.maps[actor]
    day_end=ONE_DAY_CHECK_SECONDS*1_000_000
    LW.configured_one_day_tasting_close!(map,day_end)
    @test !haskey(map,"one_day_tasting")
    LW.configured_one_day_tasting_begin!(map,0)
    @test LW.configured_one_day_tasting_active(map)
    LW.configured_one_day_tasting_close!(map,day_end)
    lesson=map["one_day_tasting"]
    @test !LW.configured_one_day_tasting_active(map)
    @test lesson["completed_us"]===nothing
    @test lesson["interrupted_us"]==day_end
    @test lesson["reason"]=="day_ended_before_all_tasted"
    @test lesson["missing_kinds"]==collect(ONE_DAY_CHECK_KINDS)
    @test isempty(lesson["records"])
    @test !haskey(map,"food_taste_experiences")
    @test LW.configured_one_day_tasting_plan(map,fixture.food,actor,true,true,day_end)===nothing
    interrupted_state=deepcopy(lesson)
    LW.configured_one_day_tasting_close!(map,2day_end)
    @test lesson==interrupted_state
    checkpoint=IOBuffer();serialize(checkpoint,fixture);seekstart(checkpoint)
    restored=deserialize(checkpoint);restored_map=restored.maps[actor]
    @test !LW.configured_one_day_tasting_active(restored_map)
    @test restored_map["one_day_tasting"]==interrupted_state
    @test !haskey(restored_map,"food_taste_experiences")
    @test LW.configured_one_day_tasting_plan(restored_map,restored.food,actor,true,true,day_end)===nothing
end

@testset "unfinished tasting permits normal house sleep at night" begin
    fixture=one_day_check_fixture()
    actor=first(LW.IDS);map=fixture.maps[actor]
    day_us=ONE_DAY_CHECK_SECONDS*1_000_000;night_us=3day_us÷4
    house_state=LW.configured_house_state!(map)
    learning=LW.sleeper(0)
    # Establish the normal current-day house state before testing the exact
    # day/night boundary; a new-day notice is a separate existing wake reason.
    LW.configured_house_wake!(house_state,0,day_us,0.;inside=true)
    @test LW.configured_one_day_tasting_house_busy(map,night_us-1,day_us,night_us)
    @test !LW.configured_one_day_tasting_house_busy(map,night_us-1,day_us,night_us;sleeping=true)
    @test !LW.configured_one_day_tasting_house_busy(map,night_us,day_us,night_us)
    daytime_wake=LW.configured_house_wake!(house_state,night_us-1,day_us,0.;inside=true,
        busy=LW.configured_one_day_tasting_house_busy(map,night_us-1,day_us,night_us))
    @test daytime_wake
    nighttime_wake=LW.configured_house_wake!(house_state,night_us,day_us,0.;inside=true,
        busy=LW.configured_one_day_tasting_house_busy(map,night_us,day_us,night_us))
    @test !nighttime_wake
    night_rest=LW.configured_routine_priority(false,false,false,true,0,"night",night_us,night_us,false,
        LW.configured_body_overrides(false,false))
    @test night_rest["action"]=="rest" && night_rest["configured_rule"]=="quiet_night"
    # Use the same wake exclusion as lw_day's post-action sleep entry.
    fixture.world.bodies[actor],_,_,_=LW.step(fixture.world.bodies[actor],night_rest["action"],fixture.world.inventory[actor])
    LW.configured_sleep_gate_enter!(learning,night_us,day_us;at_home=!nighttime_wake)
    @test LW.configured_sleep_gate_active(learning,night_us+1_000_000,day_us)
    sleeping_busy=LW.configured_one_day_tasting_house_busy(map,night_us+1_000_000,day_us,night_us;
        sleeping=LW.configured_sleep_gate_active(learning,night_us+1_000_000,day_us))
    @test !sleeping_busy
    @test !LW.configured_house_wake!(house_state,night_us+1_000_000,day_us,0.;inside=true,busy=sleeping_busy,sleeping=true)
    @test LW.configured_sleep_gate_active(learning,night_us+2_000_000,day_us)
    @test LW.configured_one_day_tasting_active(map)
    @test map["one_day_tasting"]["completed_us"]===nothing
    @test !haskey(map,"food_taste_experiences")
end

@testset "five ordinary meals fit one day with physiological waiting" begin
    for macronutrients in (false,true)
        trial=one_day_check_physical_trial(macronutrients)
        println((macronutrients=macronutrients,finished_us=trial.finished_us,waited_ticks=trial.waited_ticks,meal_kinds=trial.meal_kinds))
        @test trial.meal_kinds==collect(ONE_DAY_CHECK_KINDS)
        @test trial.waited_ticks>0
        @test trial.finished_us!==nothing && trial.finished_us<ONE_DAY_CHECK_SECONDS*1_000_000
        @test !LW.configured_one_day_tasting_active(trial.map)
        state=trial.map["one_day_tasting"]
        @test state["kinds"]==collect(ONE_DAY_CHECK_KINDS)
        @test state["started_us"]==0
        @test 0<state["completed_us"]<=trial.finished_us
        @test length(state["records"])==5
        completed_state=deepcopy(state)
        LW.configured_one_day_tasting_close!(trial.map,ONE_DAY_CHECK_SECONDS*1_000_000)
        @test state==completed_state
        @test trial.gut.eaten==5 && trial.fixture.world.consumed==5
        for kind in ONE_DAY_CHECK_KINDS
            experience=trial.map["food_taste_experiences"][LW.food_taste_key(kind,2)]
            @test experience["samples"]==1
            @test !haskey(experience,"fresh_experience")
        end
        @test trial.map["food_taste_experiences"][LW.food_taste_key(3,2)]["mean_liking"]<0
        @test LW.food_audit!(trial.fixture.food,trial.fixture.world,Int[],0,trial.fixture.stores)===nothing
        @test LW.food_age_audit!(trial.fixture.food)===nothing
        @test LW.configured_one_day_tasting_supply!(trial.fixture.maps,trial.fixture.food,trial.fixture.stores,trial.fixture.ledger,trial.finished_us)==0
        snapshot=LW.digestion_snapshot(trial.gut)
        @test snapshot["eaten"]==5
        macronutrients && @test abs(snapshot["energy_residual"])<1e-6
        checkpoint=IOBuffer();serialize(checkpoint,trial.fixture);seekstart(checkpoint)
        restored=deserialize(checkpoint)
        @test !LW.configured_one_day_tasting_active(restored.maps[trial.actor])
        @test restored.maps[trial.actor]["one_day_tasting"]["completed_us"]==state["completed_us"]
        @test LW.configured_one_day_tasting_plan(restored.maps[trial.actor],restored.food,trial.actor,true,true,trial.finished_us)===nothing
    end
end
