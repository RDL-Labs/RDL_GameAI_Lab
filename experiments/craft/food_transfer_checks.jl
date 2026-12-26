# Stage B deliberately runs the stage A checks first and reuses their fixtures.
include("food_concept_checks.jl")

# 暫定固定は局所のみ。教官Cは焼き魚だけを実演。Bが手持ちの生貝で、
# 見た動作を副材料なしで試す場面を指定する。選択や実食は扱わない。
const TRANSFER_SECOND = 1_000_000
function transfer_scene(;lesson=CRAFT_FISH_DEMO, sites=NamedTuple[])
    actor = CRAFT_WATCHER
    f = craft_fixture(;held=[CRAFT_SHELL], lessons=(lesson,), batch_expiry=true, sites,
                       equipment=[CRAFT_FISH, CRAFT_SHELL, CRAFT_ACORN])
    gut = CraftBody.Digestion(;macronutrients=true, reserve=100., day_seconds=17_280.)
    f.world.bodies[actor] = CraftBody.HumanBody(gut.macro_body.body, gut.macro_body.hours_per_second)
    memory = craft_lesson!(f, LW.mb_map_state(actor))
    observed = craft_view(f, actor)
    material = only(keys(observed.foods))
    hypothesis = only(only(values(LW.craft_operations(memory, observed; trial_food=material))).hypotheses)
    start_us = memory["processing_mb"]["last_us"] + TRANSFER_SECOND
    (;f, memory, actor, gut, observed, hypothesis, start_us)
end

# World-side adapter. process_food alone does not check what motion was used.
# Use the same world operations as the demonstrations. The actor never sees
# this lookup, a processing timer, food IDs, ability table or completion label.
function transfer_work!(scene, target, now; see_result=true)
    (;f, actor, gut) = scene
    target.actor == actor || error("wrong worker")
    hand = f.foods.inventory[actor]
    slot = findfirst(k -> craft_appearance(k) == target.food, hand)
    slot === nothing && return (status="no_ingredient", appearance=nothing, energy=0.)
    raw = hand[slot]
    compatible = any(s -> s.raw == raw && s.motion == target.operation,
                     (CRAFT_FISH_DEMO, CRAFT_SHELL_DEMO, CRAFT_CRUSH_DEMO))
    facilities = filter(s -> "visible_facility:" * s.color == target.place, f.facilities)
    before = LW.body_energy(f.world.bodies[actor])
    status = compatible ? LW.configured_processing_work_tick!(f.foods, f.world,
        actor, raw, facilities, now).status : "preparation_unavailable"
    if status in ("processing", "processed")
        f.world.bodies[actor] = LW.digest!(gut, f.world.bodies[actor], 1.; action="process_food")
    end
    energy = max(0., before - LW.body_energy(f.world.bodies[actor]))
    appearance = see_result ? craft_appearance(hand[slot]) : nothing
    (;status, appearance, energy)
end

function transfer_step!(scene, trial, tick; see_result=true)
    now = scene.start_us + tick * TRANSFER_SECOND
    LW.craft_transfer_tick!(scene.memory, trial["id"], now) do target
        transfer_work!(scene, target, now; see_result)
    end
end
function transfer_begin!(scene)
    # A partial batch already under way cannot count as a full new work sample.
    scene.f.foods.progress[scene.actor] == (0,0) || throw(ArgumentError("unfinished batch"))
    LW.craft_transfer_begin!(scene.memory, scene.observed, scene.hypothesis, scene.start_us)
end
function transfer_run!(scene, trial; see_result=true)
    # Guard only against an endless test. Completion is determined by LW.
    for tick in 1:600
        transfer_step!(scene, trial, tick; see_result)
        trial["status"] == "active" || return trial
    end
    error("transfer test did not reach a terminal observation")
end

@testset "B: fish demonstration to a first personal trial with shellfish" begin
    scene = transfer_scene()
    (;f, memory, actor) = scene
    state = memory["processing_mb"]
    shell = craft_appearance(CraftBody.COOKED_SHELLFISH)
    source = deepcopy(only(values(state["relations"])))
    @test source["input"] == craft_appearance(CRAFT_FISH)
    @test (source["demonstrations"], source["self_successes"]) == (1,0)
    @test isempty(LW.craft_requirements(memory, shell, scene.observed).candidates)
    parent = deepcopy(memory["parent_mb"])
    @test f.foods.inventory[actor] == [CRAFT_SHELL]
    deadline = LW.food_inventory_deadline(f.foods, actor, 1)
    trial = transfer_begin!(scene)
    forecast = deepcopy(trial["time_forecast"])
    @test forecast["center_seconds"] == source["observed_seconds_sum"] == 120.
    @test (forecast["lower_seconds"], forecast["upper_seconds"]) == (60., 180.)
    @test trial["expected_change"] == .5
    @test trial["hypothesis"].output === trial["hypothesis"].items === trial["hypothesis"].feasible === nothing
    @test f.foods.inventory[actor] == [CRAFT_SHELL] && f.foods.work_ticks[actor] == 0
    @test !haskey(f.foods.game.skills, actor)
    @test_throws ArgumentError transfer_begin!(scene)
    @test transfer_step!(scene, trial, 1)
    @test !transfer_step!(scene, trial, 1)
    @test f.foods.work_ticks[actor] == 1
    for tick in 2:119
        transfer_step!(scene, trial, tick)
    end
    @test trial["status"] == "active" && trial["elapsed"] == 119.
    @test only(f.foods.inventory[actor]) == CRAFT_SHELL && f.foods.processed[CRAFT_SHELL] == 0
    @test LW.food_prepared_us(f.foods, actor, 1) === nothing
    @test length(state["relations"]) == 1
    saved = IOBuffer()
    serialize(saved, scene)
    resumed = deserialize(seekstart(saved))
    resumed_trial = resumed.memory["processing_mb"]["trial"]
    @test !transfer_step!(resumed, resumed_trial, 119)
    @test transfer_step!(resumed, resumed_trial, 120)
    @test transfer_step!(scene, trial, 120)
    @test !transfer_step!(scene, trial, 120) && !transfer_step!(scene, trial, 121)
    @test trial == resumed_trial && state == resumed.memory["processing_mb"]
    @test f.foods.inventory == resumed.f.foods.inventory
    @test trial["status"] == "achieved" && trial["evidence"].changed
    @test trial["change_delta"] == .5
    @test trial["evidence"].appearance == shell && trial["evidence"].output_match === nothing
    @test trial["time_forecast"] == forecast && trial["elapsed"] == 120.
    @test trial["H"] == trial["change_H"] == 0. && trial["energy"] > 0.
    @test f.foods.inventory[actor] == [CraftBody.COOKED_SHELLFISH]
    @test f.foods.processed[CRAFT_SHELL] == 1 && f.foods.work_ticks[actor] == 120
    @test f.foods.progress[actor] == (0,0)
    quality = LW.food_quality(f.foods, actor, 1)
    skill = f.foods.game.skills[actor][LW.game_food_skill(CRAFT_SHELL)]
    @test skill["completed"] == 1 && quality == skill["last_product_quality"]
    prepared = LW.food_prepared_us(f.foods, actor, 1)
    @test prepared == trial["last_us"]
    @test LW.food_fresh_context(CraftBody.COOKED_SHELLFISH, prepared, prepared).strength == 1.
    @test LW.food_inventory_deadline(f.foods, actor, 1) == deadline == 1
    @test LW.food_audit!(f.foods, f.world, Int[], 0, f.stores) === nothing
    @test LW.food_age_audit!(f.foods) === nothing && LW.item_audit!(f.items, f.world) === nothing
    @test source in values(state["relations"]) && length(state["relations"]) == 2
    learned = state["relations"][last(state["records"])["relation"]]
    @test learned["demonstrations"] == 0 && isempty(learned["teachers"])
    @test learned["self_successes"] == learned["self_duration_samples"] == 1
    @test LW.processing_relation_forecast(learned).seconds == 120.
    @test memory["parent_mb"] == parent && !haskey(memory, "food_taste_experiences")
    @test scene.gut.eaten == 0
    current = craft_view(f, actor)
    reverse_plan = LW.craft_requirements(memory, shell, current)
    @test reverse_plan.expanded == 1 && !only(reverse_plan.knowledge).tasted
    after = only(reverse_plan.candidates)
    @test !after.feasible && only(after.missing) == (kind=:food, appearance=scene.hypothesis.food, count=1)
    @test after.evidence.self_trial && after.operation == scene.hypothesis.operation && isempty(after.items)
    # Re-evaluate the same pre-trial observations with the changed MB only.
    @test only(LW.craft_requirements(memory, shell, scene.observed).candidates).feasible
    @test isempty(only(values(LW.craft_operations(memory, scene.observed; trial_food=after.food))).hypotheses)
    println((trial=trial["status"], change_estimate=trial["expected_change"], result=trial["evidence"],
             forecast, elapsed=trial["elapsed"], energy=trial["energy"], quality, deadline, prepared,
             time_H=trial["H"], change_H=trial["change_H"], after=after.missing))
end

@testset "B: unobserved, inapplicable and retried operations" begin
    hidden = transfer_scene()
    hidden_trial = transfer_run!(hidden, transfer_begin!(hidden); see_result=false)
    hidden_state = hidden.memory["processing_mb"]
    @test only(hidden.f.foods.inventory[hidden.actor]) == CraftBody.COOKED_SHELLFISH
    @test hidden_trial["status"] == "interrupted" && hidden_trial["evidence"].changed === nothing
    @test length(hidden_state["relations"]) == 1 && last(hidden_state["records"])["relation"] === nothing
    @test !haskey(hidden_state, "craft_transfer_balances") && !haskey(hidden_trial, "change_delta")

    for lesson in (CRAFT_FISH_DEMO, CRAFT_CRUSH_DEMO)
        scene = transfer_scene(;lesson)
        (;f, actor, memory, hypothesis) = scene
        state = memory["processing_mb"]
        before = deepcopy(state["relations"])
        # Counterfactuals: same appearance with different capabilities, or
        # same capable station with only the acorn gesture demonstrated.
        equipment = only(f.facilities).processing_kinds
        lesson == CRAFT_FISH_DEMO && empty!(equipment)
        @test craft_view(f, actor) == scene.observed
        trial = transfer_begin!(scene)
        @test_throws ArgumentError LW.craft_transfer_tick!(identity, memory, "unrelated", scene.start_us+1)
        transfer_run!(scene, trial)
        @test trial["status"] == "failed" && trial["evidence"].changed === false
        @test trial["change_H"] == .5 && trial["H"] == 0.
        @test trial["change_delta"] == -.5
        @test f.foods.work_ticks[actor] == 0 && only(f.foods.inventory[actor]) == CRAFT_SHELL
        @test before == state["relations"]
        @test isempty(LW.craft_requirements(memory, craft_appearance(CraftBody.COOKED_SHELLFISH),
                                            scene.observed).candidates)
        next_node = only(values(LW.craft_operations(memory, scene.observed; trial_food=hypothesis.food)))
        retry = only(next_node.hypotheses)
        @test retry.change_H == trial["change_H"] && retry.output === nothing
        @test_throws ArgumentError transfer_begin!(scene)
        println((operation=hypothesis.operation, compatible_station=CRAFT_SHELL in equipment,
                 result=trial["status"], change_H=retry.change_H))
        if lesson == CRAFT_FISH_DEMO
            push!(equipment, CRAFT_SHELL)
            restored = merge(scene, (hypothesis=retry, start_us=trial["last_us"] + TRANSFER_SECOND))
            success = transfer_run!(restored, transfer_begin!(restored))
            @test success["status"] == "achieved" && success["change_H"] == 0.
            @test only(values(state["craft_transfer_balances"])) == LW.D("expected"=>1., "observed"=>1., "H"=>0.)
            @test only(values(before)) in values(state["relations"])
        end
    end
end

@testset "B: time residual is independent of the observed change" begin
    scene = transfer_scene()
    state = scene.memory["processing_mb"]
    # Diagnostic only: perturb the observer's duration estimate. Neither
    # teacher nor learner acquires any extra skill or changes the world timer.
    fish = only(values(state["relations"]))
    fish["observed_seconds_sum"] /= 2
    trial = transfer_run!(scene, transfer_begin!(scene))
    @test trial["forecast"] == 60. && trial["time_forecast"]["upper_seconds"] == 90.
    @test trial["elapsed"] == 120. && trial["H"] == .5
    @test trial["status"] == "achieved" && trial["change_H"] == 0.
    shell = state["relations"][last(state["records"])["relation"]]
    @test LW.processing_relation_forecast(shell).seconds == 120.
    @test LW.processing_relation_forecast(fish).seconds == 60.
end

# Independent custody control from the stage B plan. Teach salted fish here
# only. Relinquishing the salt while working must invalidate the old forecast.
@testset "B: rock salt given away during work" begin
    actor = CRAFT_WATCHER
    f = craft_fixture(;held=[CRAFT_FISH], salt=true, lessons=(CRAFT_SALT_DEMO,), batch_expiry=true)
    memory = craft_lesson!(f, LW.mb_map_state(actor))
    goal = craft_appearance(CraftBody.SALTED_FISH)
    plan = only(LW.craft_requirements(memory, goal, craft_view(f, actor)).candidates)
    @test plan.feasible
    salt_id = only(plan.refs)
    start_us = memory["processing_mb"]["last_us"]
    for tick in 1:119
        status = LW.food_process!(f.foods, actor; kind=CRAFT_FISH, salt_id, items=f.items,
                                  now=start_us + tick * TRANSFER_SECOND)
        @assert status == "processing"
    end
    now = start_us + 120 * TRANSFER_SECOND
    gift = LW.item_execute!(f.items, f.foods, f.world, f.stores, (0.,0.), actor,
                            "gift", "item_give", now; item_id=salt_id, target=CRAFT_TASTER)
    @test gift["status"] == "given"
    @test LW.food_process!(f.foods, actor; kind=CRAFT_FISH, salt_id, items=f.items,
                           now=now+TRANSFER_SECOND) == "preparation_unavailable"
    @test f.foods.work_ticks[actor] == 119 && only(f.foods.inventory[actor]) == CRAFT_FISH
    @test f.items["items"][salt_id]["owner"] == CRAFT_TASTER
    @test f.items["items"][salt_id]["location"] == LW.ITEM_HELD
    later = only(LW.craft_requirements(memory, goal, craft_view(f, actor)).candidates)
    @test !later.feasible && only(later.missing).kind == :item
    @test LW.food_audit!(f.foods, f.world, Int[], 0, f.stores) === nothing
    @test LW.item_audit!(f.items, f.world) === nothing
end

function transfer_local_cost(scene)
    # Include proposal validation, working, observing and recording. Omit the
    # lesson, initial proposal generation, inventory observation and scene setup.
    measured = @timed transfer_run!(scene, transfer_begin!(scene))
    @assert measured.value["status"] == "achieved"
    (;us=measured.time*1e6, bytes=measured.bytes)
end
let
    transfer_local_cost(transfer_scene())
    samples = [transfer_local_cost(transfer_scene()) for _ in 1:11]
    timings = sort([s.us for s in samples])
    println((trials=length(samples), median_us=timings[6], range_us=extrema(timings),
             range_bytes=extrema(s.bytes for s in samples)))
end
