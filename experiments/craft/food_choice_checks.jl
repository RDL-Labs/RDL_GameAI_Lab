include("food_tasting_checks.jl")

# 暫定固定は局所条件のみ。以前の教材と初回試食を終えたBの近くに有限の
# 貝場と設備を置く。経路探索の影響を分けるため昼間の視界と接触範囲を使用。
# 通常LWには接続しない。行動・食べたい品・成功は指定しない。各判断で
# 見送ったら終了し、成功するまで抽選を繰り返さない。観測と選択はtraceへ。
const CRAFT_DAY_SECONDS = 17_280
const CHOICE_BED = (x=.5, z=.5, stock=1, renewable=false, shellfish_bed=true,
    food_kind=CRAFT_SHELL, appearance=craft_appearance(CRAFT_SHELL))

function craft_after_first_meal()
    scene = tasting_scene(;sites=[CHOICE_BED])
    @test taste_own_product!(scene) == :ate
    @test isempty(scene.f.foods.inventory[scene.actor]) && scene.f.stock == [1]
    scene
end

function craft_rest!(scene, hours)
    (;actor, gut) = scene
    world = scene.f.world
    for _ in 1:round(Int, hours*CRAFT_DAY_SECONDS/24)
        body = LW.step(world.bodies[actor], "rest", world.inventory[actor])[1]
        world.bodies[actor] = LW.digest!(gut, body, 1.; action="rest")
        world.seconds += 1.
    end
    scene
end

function craft_observe_meal(scene, loop, now)
    (;actor, f, memory, gut) = scene
    world = f.world
    visible, depleted, _ = LW.visible_food_sites(world.positions[actor], 0., f.sites, f.stock,
        world.obstacles, LW.food_sighting_refs(memory), 1., nothing, nothing)
    LW.acquisition_observe!(memory, visible, now)
    for ref in depleted
        LW.mb_food_site_observe!(memory, ref, 0, now, "visible_empty")
    end
    LW.craft_meal_candidates(memory, loop, craft_view(f, actor), visible, gut, world.bodies[actor])
end

# Mirror LW pickup for this stationary scene. The observed zero-based ref
# becomes a world slot only when the individual attempts the chosen action.
function craft_collect!(scene, loop, picked, source, now)
    (;actor, f, memory, gut) = scene
    world = f.world
    ref = picked["food_ref"]
    loop.trial !== nothing && loop.trial.source == source && loop.trial.method == picked["method"] ||
        throw(ArgumentError("pickup choice binding"))
    position = world.positions[actor]
    j = ref+1
    site = f.sites[j]
    point = LW.food_point(site)
    available = !LW.fishing_site(site) && f.stock[j]>0 &&
        hypot(point[1]-position[1], point[2]-position[2]) <= LW.FOOD_AREA_RULES.reach_lw &&
        !any(o -> LW.segment_hit(position, point, o, 0.), world.obstacles)
    seconds = picked["pickup_seconds"]
    LW.acquisition_begin!(memory, "pickup", ref, seconds)
    energy = LW.body_energy(world.bodies[actor])
    body = LW.step(world.bodies[actor], "rest", world.inventory[actor])[1]
    if available
        f.stock[j] -= 1
        world.inventory[actor] += 1
        LW.food_pickup!(f.foods, actor, j, site)
    end
    world.bodies[actor] = LW.digest!(gut, body, 1.; action="rest")
    world.seconds += 1.
    used = max(0., energy-LW.body_energy(world.bodies[actor]))
    LW.acquisition_result!(memory, "pickup", ref, seconds, 1., available; now, energy=used)
    if available
        index = lastindex(f.foods.inventory[actor])
        appearance = craft_appearance(f.foods.inventory[actor][index])
        quality = LW.food_quality(f.foods, actor, index)
        last(memory["acquisition"]["trials"])["portion"] = (;actor, ref, index, appearance, quality)
        LW.mb_food_site_observe!(memory, ref, f.stock[j], now, "harvest_contact"; operation=source)
    else
        LW.acquisition_finish!(memory, "failed", "not_found")
    end
    LW.resolve_method!(loop, source, available, nothing; creditable=false, goal_H_increment=0.)
    available
end

function craft_repeat_work!(scene, loop, plan, source, now)
    (;f, memory, actor) = scene
    f.foods.progress[actor] == (0,0) || error("partial work at start")
    trial = LW.observed_processing_begin!(memory, loop, plan, source, now)
    # Same test guard as the first transfer. Duration is a forecast only.
    for tick in 1:600
        work_us = now + tick*TRANSFER_SECOND
        receipt = transfer_work!(scene, plan["craft_target"], work_us)
        f.world.seconds = work_us/TRANSFER_SECOND
        LW.action_trial_step!(trial, 1., receipt.energy; now=work_us)
        receipt.status == "processing" && continue
        LW.observed_processing_finish!(memory, loop, receipt.status, receipt.appearance, work_us)
        return trial
    end
    error("unclosed processing trial")
end

function craft_choose_ready_meal!(scene, loop, trial, trace)
    (;f, actor, memory, gut) = scene
    world = f.world
    now = trial["last_us"] + TRANSFER_SECOND
    memory["food_clock"] = (now=now, day_us=CRAFT_DAY_SECONDS*TRANSFER_SECOND)
    body = world.bodies[actor]
    plan = LW.food_desire_plan!(memory, loop, f.foods, actor, gut, body, false,
        f.foods.personal[actor], f.facilities, world.positions[actor], now;
        requested=LW.body_demand(body)>0, processing=false, items=f.items)
    history = memory["food_desire"]["records"]
    if isempty(history) || last(history)["us"] != now
        return :no_meal_request
    end
    choice = last(history)
    choice["kind"] == "choice" || error("unexpected meal selection")
    push!(trace, (;action=plan === nothing ? "defer" : plan["action"],
        selected=choice["selected"], options=choice["candidates"], probabilities=choice["probabilities"]))
    plan === nothing && return :meal_deferred
    direct = trial["goal"] == "acquired_food"
    output = direct ? trial["portion"].appearance : trial["evidence"]["output"]
    plan["action"] == "eat" && craft_appearance(plan["food_kind"]) == output ||
        error("meal choice does not match product")
    consume! = direct ? LW.craft_taste_pickup! : LW.craft_taste_product!
    consume!(memory, trial["id"], now, world, f.foods, f.items, gut) == :ate || error("selected meal not consumed")
    meal = last(f.foods.meals)
    LW.food_desire_result!(memory, plan, "ate", meal.kind, meal.liking, now)
    :ate
end

function craft_choice_episode!(scene, seed)
    (;actor, f, memory) = scene
    loop = LW.BasicLoop("food"; probabilistic=true, seed)
    trace = NamedTuple[]
    while true
        now = round(Int, f.world.seconds*TRANSFER_SECOND)
        choices = craft_observe_meal(scene, loop, now)
        source = "craft_meal:$actor:$now"
        probabilities = Float64[]
        picked = LW.choose_method!(loop, choices, source;
            observe_distribution=(_, _, p) -> append!(probabilities, p))
        push!(trace, (;action=picked["action"], selected=picked["method"],
            options=choices, probabilities))
        if picked["action"] == "defer"
            LW.resolve_method!(loop, source, nothing, nothing; creditable=false, goal_H_increment=0.)
            body = f.world.bodies[actor]
            requested = LW.food_meal_requested(scene.gut, body, LW.body_demand(body)>0)
            status = !requested ? :no_request : length(choices)==1 ? :no_route : :deferred
            return (;status, trace)
        elseif picked["action"] == "pickup"
            craft_collect!(scene, loop, picked, source, now) || return (;status=:not_found, trace)
            if picked["ready_on_pickup"]
                trial = last(memory["acquisition"]["trials"])
                trial["portion"].appearance == picked["expected_output"] || return (;status=:unexpected, trace)
                status = craft_choose_ready_meal!(scene, loop, trial, trace)
                return (;status, trace)
            end
            # The changed hand and contact supply fresh evidence. Rebuild the
            # options from that state, with no order to cook what was picked.
        elseif picked["action"] == "process_food"
            trial = craft_repeat_work!(scene, loop, picked, source, now)
            trial["status"] == "achieved" || return (;status=:work_failed, trace)
            status = craft_choose_ready_meal!(scene, loop, trial, trace)
            return (;status, trace)
        else
            error("unknown local meal action")
        end
    end
end

function neutralize_liking!(scene)
    experience = only(values(scene.memory["food_taste_experiences"]))
    experience["mean_liking"] = experience["liking_sum"] = 0.
    for record in experience["fresh_experience"]["records"]
        record["ordinary_liking"] = record["fresh_liking"] = record["liking"] = 0.
    end
    scene
end

function check_episode(scene, outcome)
    (;f, actor, memory, gut) = scene
    (;foods, world, items) = f
    actions = [s.action for s in outcome.trace]
    picked = "pickup" in actions
    cooked = "process_food" in actions
    ate = outcome.status == :ate
    product = CraftBody.COOKED_SHELLFISH
    @test actions == (ate ? ["pickup","process_food","eat"] :
        cooked ? ["pickup","process_food","defer"] : picked ? ["pickup","defer"] : ["defer"])
    @test f.stock == [1-Int(picked)]
    @test foods.inventory[actor] == (!picked || ate ? Int[] : [cooked ? product : CRAFT_SHELL])
    @test world.inventory[actor] == Int(picked)-Int(ate)
    @test foods.processed[CRAFT_SHELL] == 1+Int(cooked) && foods.consumed[CRAFT_SHELL] == 0
    @test foods.consumed[product] == world.consumed == gut.eaten == length(items["shell_meals"]) == 1+Int(ate)
    @test gut.macro_body.body.ingested ≈ (1+Int(ate))*CraftBody.MEAL_ENERGY
    @test sum(e["samples"] for e in values(memory["food_taste_experiences"])) == 1+Int(ate)
    @test length(memory["food_conditions"]["records"]) == 1+Int(ate)
    state = memory["processing_mb"]
    record = last(state["records"])
    @test state["relations"][record["relation"]]["self_successes"] == 1+Int(cooked)
    @test get(state,"trial",nothing) === nothing
    if picked
        @test memory["acquisition"]["active"] === nothing
        @test only(memory["acquisition"]["trials"])["status"] == "achieved"
    end
    if cooked
        @test record["event"] == "self_trial" && record["trial"]["status"] == "achieved"
        @test record["trial"]["elapsed"] == 120.
        @test haskey(record, "meal") == ate
        if ate
            @test taste_own_product!(scene; id=record["trial"]["id"], now=record["meal"].us) == :already_eaten
        end
    end
    check_craft_meal_audits(scene)
end

# Independent opportunities, not repeated redraws on a single day. Both groups
# start each seed with identical bodies, observations, stock and cooking skill.
function craft_replicates(base, label, seeds)
    counts = zeros(Int, 3)
    first_seen = Set{Tuple{Symbol,Int}}()
    example = nothing
    for seed in seeds
        scene = deepcopy(base)
        outcome = craft_choice_episode!(scene, seed)
        outcome.status in (:ate, :deferred, :meal_deferred) || error("unexpected stop: $(outcome.status)")
        for (i, step) in enumerate(outcome.trace)
            counts[i] += step.action != "defer"
        end
        branch = (outcome.status, length(outcome.trace))
        if !(branch in first_seen)
            check_episode(scene, outcome)
            push!(first_seen, branch)
        end
        if outcome.status == :ate && example === nothing
            p = [only(prob for (c,prob) in zip(step.options,step.probabilities)
                      if c["method"] == step.selected) for step in outcome.trace]
            example = (;seed, p, trace=outcome.trace, liking=last(scene.f.foods.meals).liking)
        end
    end
    @test length(seeds) > counts[1] > counts[2] > counts[3] > 0
    println((;label, trials=length(seeds), picked=counts[1], cooked=counts[2], ate=counts[3],
             example.seed, example.p, example.liking))
    (;counts, example)
end

@testset "B: use a personally tasted product to seek its ingredient, cook and eat" begin
    first_meal = craft_after_first_meal()
    immediate = craft_choice_episode!(deepcopy(first_meal), 1)
    @test immediate.status == :no_request
    @test only(immediate.trace).action == "defer" && only(immediate.trace).probabilities == [1.]
    hungry = craft_rest!(deepcopy(first_meal), 8)
    neutral = neutralize_liking!(deepcopy(hungry))
    @test hungry.memory["food_conditions"] == neutral.memory["food_conditions"]
    @test hungry.memory["processing_mb"] == neutral.memory["processing_mb"]
    @test LW.food_eating_demand(hungry.gut, LW.body_energy(hungry.f.world.bodies[hungry.actor])) > 0
    for missing in (:taste, :edibility, :method, :station, :sight, :reach)
        scene = deepcopy(hungry)
        state = scene.memory["processing_mb"]
        if missing == :taste
            empty!(scene.memory["food_taste_experiences"])
        elseif missing == :edibility
            empty!(scene.memory["food_conditions"]["conditions"])
        elseif missing == :method
            delete!(state["relations"], last(state["records"])["relation"])
        elseif missing == :station
            empty!(scene.f.facilities)
        elseif missing == :sight
            scene.f.sites[1] = merge(CHOICE_BED, (z=-.5,))
        else
            scene.f.sites[1] = merge(CHOICE_BED, (z=5.,))
        end
        result = craft_choice_episode!(scene, 1)
        @test result.status == :no_route
        @test scene.f.stock == [1] && scene.gut.eaten == 1
    end

    trials = 1:256
    remembered = craft_replicates(hungry, :experienced, trials)
    control = craft_replicates(neutral, :neutral, trials)
    @test all(remembered.example.p .> control.example.p)
    @test all(remembered.counts .> control.counts)
    @test remembered.example.liking == control.example.liking
    pickup, cook, _ = remembered.example.trace
    plans = [only(c for c in step.options if c["method"] == step.selected) for step in (pickup,cook)]
    @test plans[1]["relation"] == plans[2]["relation"]
    @test plans[1]["craft_target"] == plans[2]["craft_target"]
    @test plans[1]["craft_target"].food == craft_appearance(CRAFT_SHELL)
    @test plans[1]["expected_output"] == craft_appearance(CraftBody.COOKED_SHELLFISH)
    @test plans[1]["expected_liking"] == only(values(hungry.memory["food_taste_experiences"]))["mean_liking"]
    @test plans[1]["probability"] == .5 && plans[1]["forecast_seconds"] == 120.
    @test plans[1]["priority"] ≈ plans[1]["probability"] * plans[1]["benefit"] -
        plans[1]["cost"] + plans[1]["access"].score
    # The same recalled dish carries a lower outlook after failed preparation.
    failed = deepcopy(hungry)
    relation = failed.memory["processing_mb"]["relations"][plans[1]["relation"]]
    LW.forecast_difference!(relation["outcome_balance"], 2., 0.)
    after = first(craft_choice_episode!(failed, 1).trace)
    @test only(p for (c,p) in zip(after.options,after.probabilities) if c["action"]=="pickup") < remembered.example.p[1]

    timings = map(1:11) do _
        scene = deepcopy(hungry)
        stats = @timed craft_choice_episode!(scene, remembered.example.seed)
        @test stats.value.status == :ate
        (stats.time*1e6, stats.bytes)
    end
    println((;episodes=length(timings), median_us=sort(first.(timings))[6],
             range_us=extrema(first.(timings)), range_bytes=extrema(last.(timings))))
end
