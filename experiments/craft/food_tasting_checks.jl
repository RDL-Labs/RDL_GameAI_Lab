# 暫定固定・局所試験のみ。魚の実演後に自分で焼いた貝を、完成の次の秒に
# 試す機会を指定する。食材の補充、食べられたという証拠、味の値は与えない。
# 将来は本人の食事候補から試すかを選択する。通常LWの生活には接続しない。
include("food_transfer_checks.jl")

function tasting_scene(;see_result=true, sites=NamedTuple[])
    scene = transfer_scene(;sites)
    trial = transfer_run!(scene, transfer_begin!(scene); see_result)
    merge(scene, (trial_id=trial["id"], meal_us=trial["last_us"] + TRANSFER_SECOND))
end
taste_own_product!(scene; now=scene.meal_us, id=scene.trial_id) =
    LW.craft_taste_product!(scene.memory, id, now, scene.f.world, scene.f.foods, scene.f.items, scene.gut)

function check_craft_meal_audits(scene)
    (;f, gut) = scene
    @test LW.food_audit!(f.foods, f.world, f.stock, 0, f.stores) === nothing
    @test LW.food_age_audit!(f.foods) === nothing
    @test LW.item_audit!(f.items, f.world; foods=f.foods) === nothing
    @test abs(CraftBody.digestion_snapshot(gut)["energy_residual"]) <= 1e-6
end

@testset "B: eat the product and recall the personally experienced result" begin
    scene = tasting_scene()
    (;f, memory, actor, gut, trial_id, meal_us) = scene
    (;world, foods, items) = f
    cooked = CraftBody.COOKED_SHELLFISH
    record = last(memory["processing_mb"]["records"])
    output = record["trial"]["evidence"].appearance
    @test output == craft_appearance(cooked)
    @test foods.inventory[actor] == [cooked] && world.inventory[actor] == 1
    quality = LW.food_quality(foods, actor, 1)
    taste_key = LW.food_taste_key(cooked, quality)
    known = only(LW.craft_requirements(memory, output, craft_view(f, actor)).knowledge)
    @test known.status == :observed && !known.tasted && known.edibility === nothing
    @test LW.food_experienced_product_value(memory, output, gut, LW.body_energy(world.bodies[actor])) === nothing
    @test LW.food_condition_usable(memory, cooked) == .5
    @test isempty(LW.trade_request_recall(memory))
    @test gut.eaten == 0 && isempty(foods.meals)
    @test !haskey(items, "shell_meals")
    before = deepcopy((memory["processing_mb"]["relations"], record["trial"], memory["parent_mb"]))
    @test taste_own_product!(scene) == :ate
    @test isempty(foods.inventory[actor]) && world.inventory[actor] == 0
    @test foods.consumed[cooked] == world.consumed == gut.eaten == 1
    @test foods.processed[CRAFT_SHELL] == 1 && foods.consumed[CRAFT_SHELL] == 0
    @test before == (memory["processing_mb"]["relations"], record["trial"], memory["parent_mb"])
    @test record["meal"] == (us=meal_us, taste_key=taste_key)
    shell = items["items"][only(values(items["shell_meals"]))]
    @test shell["kind"] == LW.SHELL_ITEM && shell["location"] == LW.ITEM_GROUND
    @test shell["origin"]["actor"] == actor && shell["position"] == world.positions[actor]

    physical = only(gut.records)
    @test physical.kind == cooked && physical.composition == CraftBody.FOOD_COMPOSITION[cooked]
    @test physical.fresh_context.age_us == TRANSFER_SECOND
    @test gut.absorbed > 0 && gut.gut * CraftBody.MEAL_ENERGY + gut.absorbed ≈ CraftBody.MEAL_ENERGY
    @test gut.macro_body.body.ingested == CraftBody.MEAL_ENERGY
    @test only(foods.meals).liking == physical.liking == foods.pleasure[actor]
    taste = only(values(memory["food_taste_experiences"]))
    @test taste["samples"] == 1 && taste["appearance"] == output && taste["quality"] == quality
    @test taste["last_us"] == meal_us
    fresh = only(taste["fresh_experience"]["records"])
    @test fresh["fresh_liking"] == physical.fresh_liking > 0
    @test fresh["liking"] == physical.liking ≈ taste["mean_liking"] + physical.fresh_liking
    condition = only(memory["food_conditions"]["records"])
    @test condition["trial_id"] == trial_id && condition["evidence"] == "self_ingestion"
    @test condition["appearance"] == output && condition["usable"] && condition["us"] == meal_us
    @test LW.food_condition_usable(memory, cooked) == 1.
    @test LW.trade_request_recall(memory) == [cooked]

    after = LW.craft_requirements(memory, output, craft_view(f, actor))
    learned = only(after.knowledge)
    @test learned.tasted && learned.edibility == (usable=1, samples=1)
    @test only(only(after.candidates).missing).appearance == craft_appearance(CRAFT_SHELL)
    energy = LW.body_energy(world.bodies[actor])
    recalled = LW.food_experienced_product_value(memory, output, gut, energy)
    @test recalled.keys == [taste_key] && recalled.samples == 1
    @test recalled.expected_liking ≈ taste["mean_liking"]
    @test LW.food_expected_taste(memory, cooked, gut, energy; quality, fresh_strength=fresh["strength"]) ≈ physical.liking
    for kind in (CRAFT_SHELL, CRAFT_FISH, CraftBody.COOKED_FISH)
        other = only(LW.craft_requirements(memory, craft_appearance(kind), craft_view(f, actor)).knowledge)
        @test !other.tasted && other.edibility === nothing
    end
    check_craft_meal_audits(scene)
    saved = IOBuffer()
    serialize(saved, scene)
    restored = deserialize(seekstart(saved))
    @test taste_own_product!(restored) == :already_eaten
    @test taste_own_product!(restored; now=meal_us+TRANSFER_SECOND) == :already_eaten
    @test restored.memory["food_conditions"] == memory["food_conditions"]
    @test restored.memory["food_taste_experiences"] == memory["food_taste_experiences"]
    @test restored.gut.eaten == length(restored.f.items["shell_meals"]) == 1
    check_craft_meal_audits(restored)
    println((;actor, output, quality, experienced=physical.liking, fresh=physical.fresh_liking,
             remembered=recalled.expected_liking, edibility=learned.edibility,
             nutrient_energy=CraftBody.FOOD_NUTRIENT_ENERGY[cooked], absorbed=gut.absorbed,
             shells=length(items["shell_meals"])))
end

@testset "B: no credit for missed, spoiled, replaced or unconsumed meals" begin
    hidden = tasting_scene(;see_result=false)
    @test taste_own_product!(hidden) == :unobserved
    @test hidden.f.foods.inventory[hidden.actor] == [CraftBody.COOKED_SHELLFISH]
    base = tasting_scene()
    @test taste_own_product!(base; id="unrelated") == :unobserved
    @test_throws ArgumentError taste_own_product!(base; now=base.meal_us-TRANSFER_SECOND)
    @test_throws ArgumentError taste_own_product!(merge(base, (gut=deepcopy(base.gut),)))

    expired = deepcopy(base)
    (;foods, world, stores) = expired.f
    LW.food_expire_fish!(foods, world, nothing, Any[], Int[], stores, 0, 1)
    @test only(foods.inventory[expired.actor]) == CraftBody.SPOILED_FOOD
    @test taste_own_product!(expired; now=17_280 * TRANSFER_SECOND) == :unavailable

    # A different cooked shellfish arrives after B stores their own. It
    # cannot serve as evidence about the product B has just made.
    replaced = deepcopy(base)
    (;foods, world, stores) = replaced.f
    actor = replaced.actor
    LW.food_deposit!(foods, actor, false)
    world.inventory[actor] -= 1
    stores[actor] += 1
    for tick in 1:120
        LW.food_process!(foods, CRAFT_TASTER; kind=CRAFT_SHELL, now=tick*TRANSFER_SECOND)
    end
    gift = LW.communicate!(world, CRAFT_TASTER, "other-serving", "give", actor;
                           food_kind=CraftBody.COOKED_SHELLFISH, unsolicited=true)
    @test gift["status"] == "transferred"
    LW.food_give!(foods, CRAFT_TASTER, actor)
    @test only(foods.inventory[actor]) == CraftBody.COOKED_SHELLFISH
    @test taste_own_product!(replaced) == :unavailable

    # Separate pre-fed body control. These prior meals have no craft provenance.
    full = deepcopy(base)
    while LW.can_ingest(full.gut)
        CraftBody.ingest!(full.gut, CraftBody.FRUIT_FOOD, LW.body_energy(full.f.world.bodies[actor]), 0)
    end
    previous_meals = full.gut.eaten
    @test taste_own_product!(full) == :cannot_ingest
    @test full.gut.eaten == previous_meals
    for scene in (base, hidden, expired, replaced, full)
        @test !haskey(scene.memory, "food_taste_experiences")
        @test LW.food_condition_usable(scene.memory, CraftBody.COOKED_SHELLFISH) == .5
        @test !haskey(last(scene.memory["processing_mb"]["records"]), "meal")
        @test isempty(scene.f.foods.meals) && scene.f.world.consumed == 0
        @test !haskey(scene.f.items, "shell_meals")
        check_craft_meal_audits(scene)
    end
end

function craft_tasting_cost(scene)
    measured = @timed taste_own_product!(scene)
    @assert measured.value == :ate
    (;us=measured.time*1e6, bytes=measured.bytes)
end
let
    craft_tasting_cost(tasting_scene())
    samples = [craft_tasting_cost(tasting_scene()) for _ in 1:11]
    timings = sort([s.us for s in samples])
    println((meals=length(samples), median_us=timings[6], range_us=extrema(timings),
             range_bytes=extrema(s.bytes for s in samples)))
end
