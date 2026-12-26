include("food_choice_checks.jl")

# 暫定固定は局所の比較条件。前回どおり８時間休ませ、接触可能な左右
# 等距離の地点に各１食を置く。通常LWには未接続。既知条件の事前試食は
# 初回実食前のBの消化器を複製して行い、現在の身体・在庫には加算しない。
const CHOICE_FRUIT = merge(CHOICE_BED, (x=-.5, shellfish_bed=false, food_kind=CraftBody.FRUIT_FOOD,
                                        appearance=craft_appearance(CraftBody.FRUIT_FOOD)))

function fruit_choice_scene(; tasted, reverse_sites=false)
    sites = [CHOICE_BED, CHOICE_FRUIT]
    reverse_sites && reverse!(sites)
    scene = tasting_scene(;sites)
    (;memory, gut, actor, f) = scene
    if tasted
        sample = deepcopy(gut)
        energy = LW.body_energy(f.world.bodies[actor])
        LW.food_fresh_ingest!(memory, sample, CraftBody.FRUIT_FOOD, 2, energy, 0)
        fruit = only(sample.records).kind
        @test fruit == CraftBody.FRUIT_FOOD && sample.eaten == 1 && gut.eaten == 0
        LW.food_condition_appearance_result!(memory, craft_appearance(fruit), true, 0; evidence="self_ingestion")
    end
    @test taste_own_product!(scene) == :ate
    @test isempty(f.foods.inventory[actor]) && f.stock == [1,1]
    craft_rest!(scene, 8)
end

function meal_path(outcome)
    map(outcome.trace) do step
        c = only(c for c in step.options if c["method"] == step.selected)
        step.action == "pickup" ? (c["ready_on_pickup"] ? :fruit : :shell) : Symbol(step.action)
    end
end

function check_fruit_branch(scene, outcome, path, prior_samples)
    (;memory, f, actor, gut) = scene
    (;foods, world, items) = f
    fruit, shell = :fruit in path, :shell in path
    cooked, ate = :process_food in path, :eat in path
    @test (ate && outcome.status == :ate) || (!ate && last(path) == :defer)
    @test !cooked || (shell && !fruit)
    @test f.stock == [1-Int(s.food_kind == CRAFT_SHELL ? shell : fruit) for s in f.sites]
    @test foods.processed[CRAFT_SHELL] == 1+Int(cooked)
    @test foods.consumed[CRAFT_SHELL] == 0
    @test foods.consumed[CraftBody.FRUIT_FOOD] == Int(ate && fruit)
    @test foods.consumed[CraftBody.COOKED_SHELLFISH] == 1+Int(ate && cooked)
    @test world.inventory[actor] == Int(shell)+Int(fruit)-Int(ate)
    @test (CRAFT_SHELL in foods.inventory[actor]) == (shell && !cooked)
    @test world.consumed == gut.eaten == length(items["shell_meals"]) + Int(ate && fruit) == 1+Int(ate)
    @test sum(t["samples"] for t in values(memory["food_taste_experiences"])) == prior_samples+Int(ate)
    @test length(memory["food_conditions"]["records"]) == prior_samples+Int(ate)
    @test memory["acquisition"]["active"] === nothing
    @test length(memory["acquisition"]["trials"]) == Int(fruit)+Int(shell)
    @test get(memory["processing_mb"], "trial", nothing) === nothing
    if fruit
        @test !any(r->r["event"] == "self_trial", memory["processing_mb"]["records"])
        if ate
            trial = last(memory["acquisition"]["trials"])
            @test last(memory["food_conditions"]["records"])["pickup_id"] == trial["id"]
            @test LW.craft_taste_pickup!(memory, trial["id"], trial["last_us"]+TRANSFER_SECOND,
                world, foods, items, gut) == :already_eaten
            @test last(foods.meals).kind == CraftBody.FRUIT_FOOD
        end
    end
    check_craft_meal_audits(scene)
end

# One opportunity ends at the first meal or deferral. A raw holding is
# reconsidered alongside other visible food. Never discard the unchosen one.
function compare_fruit_choices(base, seeds)
    samples = length(base.memory["food_conditions"]["records"])
    paths = Dict{Tuple,Int}()
    for seed in seeds
        scene = deepcopy(base)
        outcome = craft_choice_episode!(scene, seed)
        path = Tuple(meal_path(outcome))
        haskey(paths, path) || check_fruit_branch(scene, outcome, path, samples)
        paths[path] = get(paths, path, 0) + 1
    end
    countpaths(f) = sum((n for (path,n) in paths if f(path)); init=0)
    first_fruit = countpaths(p -> first(p)==:fruit)
    first_shell = countpaths(p -> first(p)==:shell)
    defer = countpaths(p -> first(p)==:defer)
    switched = countpaths(p -> first(p)==:shell && :fruit in p)
    cooked = countpaths(p -> :process_food in p)
    ate_fruit = countpaths(p -> :fruit in p && last(p)==:eat)
    ate_shell = countpaths(p -> :process_food in p && last(p)==:eat)
    @test first_fruit + first_shell + defer == length(seeds)
    @test ate_fruit + ate_shell == countpaths(p -> last(p)==:eat)
    summary = (;first_fruit, first_shell, defer, switched, cooked, ate_fruit, ate_shell)
    println((;prior_samples=samples, trials=length(seeds), summary, paths))
    summary
end

function fruit_offer_snapshot(scene)
    loop = LW.BasicLoop("food"; probabilistic=true, seed=1)
    now = round(Int, scene.f.world.seconds*TRANSFER_SECOND)
    options = craft_observe_meal(deepcopy(scene), loop, now)
    p = LW.method_distribution(loop, options)
    Dict(c["expected_output"]=>(;offer=c, p=prob) for (c,prob) in zip(options,p) if c["action"]=="pickup")
end

@testset "B: compete for one meal via direct fruit or a roast" begin
    familiar = fruit_choice_scene(tasted=true)
    unknown = fruit_choice_scene(tasted=false)
    @test CraftBody.digestion_snapshot(familiar.gut) == CraftBody.digestion_snapshot(unknown.gut)
    @test familiar.memory["processing_mb"] == unknown.memory["processing_mb"]
    @test familiar.f.world.seconds == unknown.f.world.seconds
    @test familiar.f.stock == unknown.f.stock == [1,1]

    fruit = CHOICE_FRUIT.appearance
    roast = craft_appearance(CraftBody.COOKED_SHELLFISH)
    offers = fruit_offer_snapshot(familiar)
    @test Set(keys(offers)) == Set((fruit,roast))
    @test only(keys(fruit_offer_snapshot(unknown))) == roast
    raw, direct = offers[roast].offer, offers[fruit].offer
    @test !raw["ready_on_pickup"] && direct["ready_on_pickup"]
    @test !haskey(direct, "craft_target") && !haskey(direct,"relation")
    @test direct["access"] == raw["access"]
    @test raw["forecast_seconds"] == 120. && raw["probability"] == .5
    @test direct["priority"] ≈ direct["benefit"] + direct["access"].score
    @test raw["priority"] ≈ raw["probability"]*raw["benefit"] - raw["cost"] + raw["access"].score
    @test raw["expected_liking"] > direct["expected_liking"]
    @test offers[fruit].p > offers[roast].p
    for (output, row) in sort!(collect(offers); by=first)
        c = row.offer
        println((;output, liking=c["expected_liking"], benefit=c["benefit"], access=c["access"].score,
                 work=get(c,"cost",0.), priority=c["priority"], row.p))
    end
    # Diagnostic only. Separate the effort and success discount in the logged
    # scores without changing any trial, drawing a choice or training the actor.
    @test raw["priority"] + raw["cost"] < direct["priority"]
    @test raw["priority"] + (1-raw["probability"])*raw["benefit"] > direct["priority"]

    backwards = fruit_offer_snapshot(fruit_choice_scene(tasted=true, reverse_sites=true))
    @test all(offers[k].p ≈ backwards[k].p for k in (fruit,roast))
    without_station = deepcopy(familiar)
    empty!(without_station.f.facilities)
    @test only(keys(fruit_offer_snapshot(without_station))) == fruit
    without_recipe = deepcopy(familiar)
    delete!(without_recipe.memory,"processing_mb")
    @test only(keys(fruit_offer_snapshot(without_recipe))) == fruit

    seeds = 1:256
    both = compare_fruit_choices(familiar, seeds)
    single = compare_fruit_choices(unknown, seeds)
    @test both.first_fruit > both.first_shell > both.switched > 0
    @test both.ate_fruit > both.ate_shell > 0
    @test single.first_fruit == single.switched == single.ate_fruit == 0
    @test single.first_shell > both.first_shell && single.ate_shell > both.ate_shell
end
