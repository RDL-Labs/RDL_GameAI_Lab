# 暫定固定（局所研修、通常LWは未接続、既定OFF）。
# 実演できる教官がまだいない段階の初回教材。シナリオが指名した一人だけ、
# 手持ちの道具の見本と目の前の枝束から火種を作る工程を参照できる。
# 読むのは工程と必要物。所在・乾燥度・着火結果は渡さない。参照元は記録し、
# 将来は教官自身の習得・伝承で置き換える。習得済みなら本人の経験を使う。
# concept_teacher と starter_appearance はシナリオ側で指定、未指定なら参照不可。
# 初見の所要時間は共通試行の最小１秒を仮置き。世界の着火時間を指定しない。
const CONCEPT_TEACHER_RULES = (first_trial_s=1., motions=(ignite=FIRE_START_MOTION,dry=DRY_MOTION))

function configured_fire_plans!(settings, memory, work_view, now)
    plans = fire_craft_plans(memory, work_view)
    isempty(plans) || return plans
    teacher = get(settings, :concept_teacher, nothing)
    teacher in IDS && memory["actor"] == teacher || return plans
    work_view.appearance == FIRE_STICKS || return plans
    sample = get(settings, :starter_appearance, nothing)
    any(item -> item.feature == sample, work_view.held) || return plans

    # The lesson covers the tool route only. Sharing embers is a distinct edge.
    routes = hearth_sources(:live_ember)
    state = processing_observation_state!(memory, FIRE_WORK)
    processing_observation_record!(state, D("event"=>"concept_lookup", "us"=>now,
        "actor"=>teacher, "source"=>"concept_network", "goal"=>"live_ember",
        "operations"=>[String(r.operation) for r in routes]))
    # The unlit bundle is only a hypothesis about usable wood. In particular
    # the planning side has no way to check the actual moisture.
    hypotheses = (:fire_starter, :dry_wood)
    for route in routes
        issubset(route.needs,hypotheses) || continue
        motion = get(CONCEPT_TEACHER_RULES.motions,route.operation,nothing)
        motion === nothing && continue
        for item in work_view.held
            item.feature == sample || continue
            # One local action frame. No success probability comes from the graph.
            push!(plans, (;actor=teacher, item..., motion, cue=get(work_view,:moisture,nothing), source=:concept_network,
                expected=nothing, seconds=CONCEPT_TEACHER_RULES.first_trial_s, H=0.))
        end
    end
    plans
end

# 暫定固定。上と同じ局所教官にだけ、見えている火のそばでの乾燥を教材に追加。
# 道具を使わない。乾燥時間と成否は概念表から渡さない。
function configured_drying_plan!(settings, memory, scene, now)
    learned = remembered_drying(memory,scene)
    learned === nothing || return learned
    scene.surface == FIRE_STICKS || return nothing
    teacher = get(settings,:concept_teacher,nothing)
    teacher in IDS && teacher == memory["actor"] || return nothing
    scene.place == DRY_PLACE && dry_input(scene.moisture) == "moist" || return nothing
    routes = hearth_sources(:dry_wood)
    state = processing_observation_state!(memory,DRY_WORK)
    processing_observation_record!(state,D("event"=>"concept_lookup","us"=>now,
        "actor"=>teacher,"source"=>"concept_network","goal"=>"dry_wood",
        "operations"=>[String(r.operation) for r in routes]))
    for route in routes
        issubset(route.needs,(:damp_branch,:heat)) || continue
        motion = get(CONCEPT_TEACHER_RULES.motions,route.operation,nothing)
        motion === nothing && continue
        return (;actor=teacher, source=:concept_network, motion, surface=scene.surface, input=dry_input(scene.moisture),
            place=scene.place, output="dry", expected=nothing, seconds=CONCEPT_TEACHER_RULES.first_trial_s)
    end
    nothing
end
