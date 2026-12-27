# Local perceptual categories. Wet and damp are still distinguishable in a
# fine ignition context; both can match one observed drying operation.
const DRY_WORK = "spread_branches"
const DRY_MOTION = (:spread, :turn)
const DRY_PLACE = "beside_visible_fire"
dry_input(cue) = cue in (:wet,:damp) ? "moist" : cue == :dry ? "dry" : nothing

function remembered_drying(memory, scene)
    scene.actor == memory["actor"] || throw(ArgumentError("drying observer"))
    state = get(memory,processing_observation_key(DRY_WORK),nothing)
    state === nothing && return nothing
    input = dry_input(scene.moisture)
    (input === nothing || scene.place === nothing) && return nothing
    key = processing_relation_key(input,scene.place,"dry",DRY_WORK)
    relation = get(state["relations"],key,nothing)
    relation === nothing && return nothing
    for example in get(relation,"craft_inputs",())
        example.items == () && craft_motion(example) !== nothing || continue
        source = get(example,:self_trial,false) ? :personal : :demonstration
        estimate = processing_relation_forecast(relation)
        return (;actor=scene.actor, source, motion=craft_motion(example), input, place=scene.place,
                output=relation["output"], key, expected=estimate.probability,
                seconds=estimate.seconds, H=estimate.H)
    end
    nothing
end

# Score a direct attempt versus one remembered precursor. A dry-looking
# output must have been seen in the ignition context, not inferred from
# a hidden recipe. The two estimates are conditional steps in one path.
function branch_work_candidates(memory, scene)
    offers = Any[D("method"=>"fire:defer","action"=>"defer","priority"=>0.)]
    direct = fire_craft_plans(memory,scene)
    isempty(direct) && return offers
    cost_scale = PROCESSING_OBSERVATION_RULES.cost_seconds
    for plan in direct
        push!(offers,D("method"=>"fire:use:$(plan.ref)","action"=>"ignite","ref"=>plan.ref,
            "priority"=>plan.expected-plan.seconds/cost_scale,"forecast_H"=>plan.H))
    end
    precursor = remembered_drying(memory,scene)
    precursor === nothing && return offers
    state = memory[processing_observation_key(FIRE_WORK)]
    key = processing_relation_key(FIRE_STICKS,FIRE_PLACE,FIRE_GLOW,FIRE_WORK)
    route = state["relations"][key]
    context = fire_condition(route,Symbol(precursor.output))
    context === route && return offers
    next_step = processing_relation_forecast(context)
    benefit = next_step.probability-next_step.seconds/cost_scale
    drying = memory[processing_observation_key(DRY_WORK)]["relations"][precursor.key]
    offer = observed_processing_offer(precursor.key,drying,nothing,benefit)
    push!(offers,D("method"=>"fire:spread:$(precursor.key)","action"=>"spread",
        "priority"=>offer["priority"], "forecast_H"=>offer["forecast_H"],
        "drying"=>precursor, "ignition_probability"=>next_step.probability))
    offers
end
