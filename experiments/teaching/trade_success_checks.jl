using Test
include("trade_success_run.jl")

# Structural comparison includes BasicLoop trials/methods and Xoshiro fields,
# body/gut aliases' contents, quality/age ledgers, words, receipts and course.
# Dictionary iteration order and object addresses are deliberately irrelevant.
function trade_check_tree(value)
    value===nothing && return nothing
    value isa Union{Number,AbstractString,Symbol,Char,Enum} && return value
    value isa AbstractDict && return Dict(key=>trade_check_tree(entry) for (key,entry) in value)
    value isa AbstractSet && return sort!(trade_check_tree.(collect(value));by=repr)
    value isa Union{Tuple,AbstractArray} && return map(trade_check_tree,value)
    names=fieldnames(typeof(value))
    (type=string(typeof(value)),fields=map(name->trade_check_tree(getfield(value,name)),names))
end

@testset "finite taste prerequisites, OFF and classroom privacy" begin
    fixture=trade_success_fixture()
    timetable=trade_success_timetable(fixture;rounds=1)
    @test length(fixture.meals)==4
    @test all(meal["samples_after"]==meal["samples_before"]+1 for meal in fixture.meals)
    @test sum(fixture.foods.consumed)==fixture.world.consumed==4
    @test fixture.foods.personal[first(fixture.actors)][LW.RDLBody.COOKED_FISH]==12
    @test fixture.foods.personal[last(fixture.actors)][LW.RDLBody.FRUIT_FOOD]==12
    @test !haskey(fixture.maps[fixture.bystander],"food_taste_experiences")
    frozen=trade_check_tree(fixture)
    course=LW.configured_trade_success_training_setup()
    @test trade_success_step!(fixture,course,first(timetable))["status"]=="disabled"
    @test trade_check_tree(fixture)==frozen
    course=trade_success_course(fixture,timetable)
    announcements=LW.configured_trade_success_training_announcements(course,fixture.foods,
        fixture.world,fixture.announced_terms,actor->true)
    actor,peer=fixture.actors
    observed=LW.configured_trade_success_training_view(course,fixture.items,fixture.foods,
        fixture.world,fixture.home,fixture.yaw,actor,fixture.now,announcements;illumination=1.)
    @test !haskey(observed,"observed_food_stocks")
    @test observed["announced_food_offers"][peer][Int(LW.RDLBody.FRUIT_FOOD)]==4
    @test LW.observed_food_count(observed,peer,Int(LW.RDLBody.COOKED_FISH))===nothing
    @test fixture.bystander ∉ observed["trade_partners"]
    @test trade_success_audit!(fixture)===nothing
    meal=first(fixture.meals)
    frozen=trade_check_tree(fixture)
    replay=trade_success_fixture_taste!(fixture.world,fixture.foods,fixture.stores,
        fixture.maps[meal["actor"]],fixture.guts[meal["actor"]],meal["actor"],meal["kind"],
        meal["us"],meal["operation"],fixture.meals;home=fixture.home)
    @test replay==meal
    @test trade_check_tree(fixture)==frozen
end

@testset "ordinary consent, two-owner learning, repeat safety and bounded course" begin
    experiment=run_trade_success_local()
    fixture=experiment.fixture;course=experiment.course
    before=experiment.before_stock
    # No fixed success-count requirement: the local result reports actual choices.
    for row in course["records"]
        receipt=row["receipt"]
        if receipt!==nothing && row["status"]=="exchanged"
            completed=filter(outcome->outcome["status"]=="exchanged",row["outcomes"])
            @test length(completed)==2
            @test Set(outcome["actor"] for outcome in completed)==Set(fixture.actors)
            @test all(isfinite(outcome["actual"]) for outcome in completed)
            @test receipt["action"]=="item_accept"
        end
        if receipt!==nothing && haskey(receipt,"own_before") && row["status"]!="exchanged"
            @test receipt["own_before"]==receipt["own_after"]
        end
        # Audit returned deltas, not promises or mere utterances.
        learned=sum(entry["exchange_successes"] for entry in values(row["learning_after"]))-
            sum(entry["exchange_successes"] for entry in values(row["learning_before"]))
        @test learned==(row["status"]=="exchanged" ? 2 : 0)
    end
    @test sum(values(trade_success_stock(fixture)))==sum(values(before))
    @test fixture.foods.personal[fixture.bystander]==before[fixture.bystander]
    @test course["steps"]==length(experiment.timetable)
    @test course["status"]=="step_limit"
    @test trade_success_audit!(fixture)===nothing
    frozen=trade_check_tree((fixture,course))
    @test trade_success_step!(fixture,course,last(experiment.timetable))==last(course["records"])
    @test trade_check_tree((fixture,course))==frozen
    next_row=(actor=first(fixture.actors),us=course["last_us"]+1)
    @test trade_success_step!(fixture,course,next_row)["status"]=="step_limit"
    @test trade_check_tree((fixture,course))==frozen
    @test_throws ErrorException trade_success_step!(fixture,course,last(experiment.timetable);attending=actor->false)
    # Replay settlement directly as well as replaying the classroom step.
    for actor in fixture.actors
        observed=LW.item_visible(fixture.items,fixture.world,fixture.home,actor,
            fixture.yaw[actor],course["last_us"];open_stores=false,foods=fixture.foods)
        LW.item_social_observe!(fixture.states[actor],observed;relation=fixture.relations[actor])
    end
    @test trade_check_tree((fixture,course))==frozen
    for memory_report in experiment.summary["recall"]
        for bundle in memory_report["bundles"]
            @test bundle["before"].successes==0
            @test bundle["after"].successes>0
        end
    end
end

@testset "save while negotiating and resume with the same states and RNG" begin
    fixture=trade_success_fixture()
    timetable=trade_success_timetable(fixture;rounds=2)
    course=trade_success_course(fixture,timetable)
    trade_success_step!(fixture,course,first(timetable))
    restored=svt_roundtrip((fixture=fixture,course=course))
    for row in timetable[2:end]
        trade_success_step!(fixture,course,row)
        trade_success_step!(restored.fixture,restored.course,row)
    end
    @test trade_check_tree((fixture,course))==trade_check_tree((restored.fixture,restored.course))
    for actor in fixture.actors
        @test restored.fixture.world.bodies[actor].nutrients===restored.fixture.guts[actor].macro_body.body
    end
    @test trade_success_audit!(restored.fixture)===nothing
end

@testset "unknown words, no resources, distance and unavailable attention do not create success" begin
    for condition in (:unknown,:empty,:distant,:not_attending)
        fixture=trade_success_fixture(;teach_language=condition!=:unknown,
            stock_units=condition==:empty ? 0 : 12)
        condition==:distant && (fixture.world.positions[last(fixture.actors)]=(100.,100.))
        timetable=trade_success_timetable(fixture;rounds=2)
        course=trade_success_course(fixture,timetable)
        before_stock=trade_success_stock(fixture)
        for row in timetable
            trade_success_step!(fixture,course,row;attending=actor->condition!=:not_attending)
        end
        @test get(fixture.items["counts"],"exchanged",0)==0
        @test all(entry["exchange_successes"]==0 for entry in values(
            LW.configured_trade_success_training_learning(fixture.states,fixture.relations,fixture.actors)))
        @test trade_success_stock(fixture)==before_stock
        @test trade_success_audit!(fixture)===nothing
        condition==:unknown && @test all(entry["exchange_failures"]==0 for entry in values(
            LW.configured_trade_success_training_learning(fixture.states,fixture.relations,fixture.actors)))
    end
end
