using Test, Serialization
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")

# 暫定固定の局所教材だけ。通常の研修・行動選択には接続しない。
# 同じ試食、実演順、注視、使った副材料を示す瞬間、確認する目的を指定。
# 世界側の３工程表は実演と独立な答え合わせ用。個体には渡さない。
const CraftBody = LW.RDLBody
const CRAFT_TASTER, CRAFT_WATCHER, CRAFT_TEACHER = LW.IDS[1:3]
const CRAFT_ACORN = CraftBody.RAW_ACORN
const CRAFT_FISH = CraftBody.FISH_FOOD
const CRAFT_STEPS = (
    (raw=CRAFT_ACORN, item=nothing, output=CraftBody.FOOD_PROCESS_OUTPUT[CRAFT_ACORN]),
    (raw=CRAFT_FISH, item=nothing, output=CraftBody.FOOD_PROCESS_OUTPUT[CRAFT_FISH]),
    (raw=CRAFT_FISH, item=LW.ROCK_SALT_ITEM, output=CraftBody.SALTED_FISH))
craft_appearance(kind) = CraftBody.FOOD_APPEARANCE[kind]
const CRAFT_GOALS = map(step -> craft_appearance(step.output), CRAFT_STEPS)

function craft_fixture(;held=[CRAFT_ACORN, CRAFT_FISH], salt=false, equipment=[CRAFT_ACORN, CRAFT_FISH])
    world = LW.world(true)
    inventories = [actor == CRAFT_TEACHER ? [s.raw for s in CRAFT_STEPS] : copy(held) for actor in LW.IDS]
    for (i, actor) in enumerate(LW.IDS)
        world.positions[actor] = actor == CRAFT_TEACHER ? (0., .75) : (0., 0.)
        world.inventory[actor] = length(inventories[i])
    end
    stores = Dict(actor=>0 for actor in LW.IDS)
    foods = LW.food_resources((typed_food=true, initial_inventory_kinds=inventories),
                               world, Any[], Int[], 0, stores)
    loose = [(id=90+i, kind=LW.ROCK_SALT_ITEM, x=0., z=0., owner=actor, location="held")
             for (i,actor) in enumerate(LW.IDS) if actor == CRAFT_TEACHER || salt]
    items = LW.portable_items((loose_items=loose,), world)
    site = (id=1, x=0., z=.5, work_radius=1.25, height=1., radius=.2,
            color="brown", processing_kinds=equipment)
    facilities = LW.food_facilities((food_facilities=isempty(equipment) ? [] : [site],))
    (;world, foods, items, stores, facilities)
end

# Structural requirements for one portion beside the station, with no remote stores.
# Reference side only. The demonstrated output is checked against food_process! below.
function craft_world_ready(f, actor, step)
    step.raw in f.foods.inventory[actor] || return false
    LW.food_facility_for(f.facilities, f.world.positions[actor], step.raw) === nothing && return false
    step.item === nothing && return true
    any(item -> item["owner"] == actor && item["location"] == LW.ITEM_HELD &&
                item["kind"] == step.item, values(f.items["items"]))
end

function craft_view(f, actor)
    foods = Dict{String,Int}()
    for kind in f.foods.inventory[actor]
        appearance = craft_appearance(kind)
        foods[appearance] = get(foods, appearance, 0) + 1
    end
    # The test subjects inspect the nearby station and their own hands fully.
    places = ["visible_facility:" * view.color for view in LW.food_facility_visuals(f.facilities)]
    items = [LW.D(k=>row[k] for k in ("ref","color","size","light_source"))
             for row in LW.item_inventory(f.items, actor)["held"]]
    (;actor, foods, items, places)
end

function craft_tasting(actor)
    memory = LW.mb_map_state(actor)
    for (i, step) in enumerate(CRAFT_STEPS)
        # Separate samples as in processing_taste_value_checks.jl.
        gut = CraftBody.Digestion(;reserve=80.)
        LW.food_fresh_ingest!(memory, gut, step.output, 2, 80., i)
        @test only(gut.records).kind == step.output
    end
    memory
end

function craft_lesson!(f, memory; show_salt=true, lose_sight=false, start_us=1_000_000)
    teacher = CRAFT_TEACHER
    observer = memory["actor"]
    now = start_us
    for (index, step) in enumerate(CRAFT_STEPS)
        @test craft_world_ready(f, teacher, step)
        salt_id = step.item === nothing ? nothing : only(LW.item_inventory(f.items, teacher)["held"])["ref"]
        for tick in 0:CraftBody.FOOD_PROCESS_TICKS[step.raw]
            status = tick == 0 ? "not_processing" : LW.food_process!(f.foods, teacher;
                kind=step.raw, salt_id, items=f.items, now)
            activities = Dict(teacher=>(nothing,nothing,"process_food",nothing,status))
            frame = LW.configured_processing_demonstration_view(f.world, f.foods,
                observer, teacher, 0., now, f.facilities; activities, display_index=index,
                visual_obstacles=[], illumination=1.)
            @assert frame !== nothing
            used = nothing
            if tick == 1 && (show_salt || salt_id === nothing)
                # The teacher shows what goes in, not every object they hold.
                visible = LW.item_visible(f.items, f.world, (0.,0.), observer, 0., now;
                                          visual_obstacles=[], illumination=1.)["visible"]
                used = filter(row -> row["ref"] == salt_id, visible)
                @test length(used) == Int(salt_id !== nothing)
            end
            LW.craft_observe!(memory, lose_sight && tick == 2 ? nothing : frame, now; used_items=used)
            now += 1_000_000
        end
        @test f.foods.inventory[teacher][index] == step.output
    end
    @test LW.food_audit!(f.foods, f.world, Int[], 0, f.stores) === nothing
    @test LW.item_audit!(f.items, f.world) === nothing
    memory
end

function craft_local_cost(memory, observed, goals; repetitions=10_000)
    result = LW.craft_requirements(memory, goals, observed)
    measured = @timed begin
        total = 0
        for _ in 1:repetitions
            total += length(LW.craft_requirements(memory, goals, observed).candidates)
        end
        total
    end
    @test measured.value == repetitions * length(result.candidates)
    println((actor=observed.actor, candidates=length(result.candidates), expanded=result.expanded,
             calls=repetitions, us_per_call=measured.time * 1e6 / repetitions,
             bytes_per_call=measured.bytes / repetitions))
end

@testset "Food concepts A: work backwards from personally observed transformations" begin
    scene = craft_fixture()
    taster = craft_tasting(CRAFT_TASTER)
    watcher = craft_lesson!(scene, craft_tasting(CRAFT_WATCHER))
    @test taster["food_taste_experiences"] == watcher["food_taste_experiences"]
    taster_view = craft_view(scene, CRAFT_TASTER)
    watcher_view = craft_view(scene, CRAFT_WATCHER)
    @test taster_view.foods == watcher_view.foods
    @test isempty(taster_view.items) && isempty(watcher_view.items)
    snapshots = deepcopy((taster, watcher, taster_view, watcher_view))
    unknown = LW.craft_requirements(taster, CRAFT_GOALS, taster_view)
    known = LW.craft_requirements(watcher, CRAFT_GOALS, watcher_view)
    @test all(k -> k.tasted && k.status == :method_unknown, unknown.knowledge)
    @test isempty(unknown.candidates) && unknown.expanded == 0
    @test all(k -> k.tasted && k.status == :observed, known.knowledge)
    @test length(known.candidates) == known.expanded == 3
    @test map(c -> c.output, Tuple(known.candidates)) == CRAFT_GOALS
    @test all(c -> c.evidence.peer == CRAFT_TEACHER, known.candidates)
    @test getproperty.(known.candidates, :feasible) == [true, true, false]
    @test getproperty.(known.candidates, :food) == [craft_appearance(s.raw) for s in CRAFT_STEPS]
    for (step, plan) in zip(CRAFT_STEPS, known.candidates)
        physical = craft_world_ready(scene, CRAFT_WATCHER, step)
        @test physical == craft_world_ready(scene, CRAFT_TASTER, step) == plan.feasible
        println((goal=plan.output, world=physical, taste_only=:method_unknown,
                 observed=plan.feasible, missing=plan.missing))
    end
    @test (taster, watcher, taster_view, watcher_view) == snapshots

    salted = last(CRAFT_GOALS)
    reported = only(LW.craft_requirements(watcher, salted, watcher_view).candidates)
    @test reported.output == salted && reported == last(known.candidates)
    @test !reported.feasible && isempty(reported.unknown)
    @test all(c -> isempty(c.items), known.candidates[1:2])
    # Only the observer's evidence identifies the additional ingredient.
    with_salt = craft_fixture(;salt=true)
    supplied = craft_view(with_salt, CRAFT_WATCHER)
    salt = only(supplied.items)
    @test only(reported.missing) == (kind=:item, appearance=LW.craft_item_appearance(salt), count=1)
    # A sample of salt plus a taste of salted fish still does not teach a process.
    LW.configured_observe_salt_sample!(taster, with_salt.items)
    @test LW.recognized_salt(taster, salt)
    @test isempty(LW.craft_requirements(taster, salted, craft_view(with_salt, CRAFT_TASTER)).candidates)
    @test_throws ArgumentError LW.craft_requirements(taster, salted, watcher_view)

    # Repeat the same demonstration for the taster, then vary resources only.
    craft_lesson!(craft_fixture(), taster)
    for memory in (taster, watcher)
        actor = memory["actor"]
        for (test_world, expected) in ((scene, [true,true,false]), (with_salt, [true,true,true]),
                (craft_fixture(;salt=true, equipment=Int[]), [false,false,false]),
                (craft_fixture(;held=Int[], salt=true), [false,false,false]))
            observed = craft_view(test_world, actor)
            before = deepcopy((test_world.foods.inventory, test_world.items["items"]))
            trials = LW.craft_requirements(memory, CRAFT_GOALS, observed).candidates
            @test getproperty.(trials, :feasible) == expected
            @test [craft_world_ready(test_world, actor, s) for s in CRAFT_STEPS] == expected
            @test (test_world.foods.inventory, test_world.items["items"]) == before
            if isempty(observed.places)
                @test all(c -> only(c.missing).kind == :facility, trials)
            elseif isempty(observed.foods)
                @test all(c -> only(c.missing).kind == :food, trials)
            elseif !isempty(observed.items)
                @test only(last(trials).refs) == only(observed.items)["ref"]
            end
        end
    end

    # One exact goal is not silently relaxed. Fish dishes may be alternatives.
    alternatives = LW.craft_requirements(watcher, CRAFT_GOALS[2:3], watcher_view)
    @test getproperty.(alternatives.candidates, :feasible) == [true,false]
    @test alternatives.expanded == 2
    duplicate = merge(supplied, (items=[salt, copy(salt)],))
    double = only(LW.craft_requirements(watcher, salted, duplicate; quantity=2).candidates)
    @test length(double.refs) == 1
    @test [(d.kind,d.count) for d in double.missing] == [(:food,1), (:item,1)]
    @test_throws ArgumentError LW.craft_requirements(watcher, salted, supplied; quantity=0)
    unseen = merge(supplied, (places=nothing, items=nothing, foods=nothing))
    incomplete = only(LW.craft_requirements(watcher, salted, unseen).candidates)
    @test !incomplete.feasible && isempty(incomplete.missing)
    @test incomplete.unknown == [:food, :item, :facility]

    # Same colour, wrong equipment. Identical percepts must allow a wrong guess.
    wrong = craft_fixture(;salt=true, equipment=[CRAFT_ACORN])
    @test !craft_world_ready(wrong, CRAFT_WATCHER, last(CRAFT_STEPS))
    @test only(LW.craft_requirements(watcher, salted, craft_view(wrong, CRAFT_WATCHER)).candidates).feasible
    partial = craft_lesson!(craft_fixture(), craft_tasting(CRAFT_WATCHER); show_salt=false)
    partial_result = LW.craft_requirements(partial, salted, watcher_view)
    @test only(partial_result.knowledge).status == :inputs_unobserved
    @test isempty(partial_result.candidates)
    @test only(LW.craft_requirements(partial, CRAFT_GOALS[2], watcher_view).candidates).feasible
    # Learning the missing display later creates one candidate. Repeating an
    # already observed demonstration does not multiply the cooking alternatives.
    craft_lesson!(craft_fixture(), partial; start_us=partial["processing_mb"]["last_us"]+1_000_000)
    repeated = LW.craft_requirements(partial, CRAFT_GOALS, watcher_view)
    @test length(repeated.candidates) == 3
    @test last(repeated.candidates).missing == reported.missing
    @test all(r -> r["demonstrations"] == 2, values(partial["processing_mb"]["relations"]))
    lost = craft_lesson!(craft_fixture(), craft_tasting(CRAFT_WATCHER); lose_sight=true)
    @test isempty(LW.craft_requirements(lost, CRAFT_GOALS, watcher_view).candidates)
    saved = IOBuffer()
    serialize(saved, watcher)
    seekstart(saved)
    @test LW.craft_requirements(deserialize(saved), CRAFT_GOALS, watcher_view) == known

    craft_local_cost(snapshots[1], taster_view, CRAFT_GOALS)
    craft_local_cost(watcher, watcher_view, CRAFT_GOALS)
end
