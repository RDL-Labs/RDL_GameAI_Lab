# Local perceptual categories. Wet and damp are still distinguishable in a
# fine ignition context; both can match one observed drying operation.
const DRY_WORK = "spread_branches" # Original MB channel, retained across local restarts.
const DRY_MOTION = (:spread, :turn)
const DRY_PLACE = "beside_visible_fire"
dry_input(cue) = cue in (:wet,:damp) ? "moist" : cue == :dry ? "dry" : nothing

# Keep existing branch keys. A different observed surface gets its own
# relation in the drying channel, even when moisture and setting look alike.
drying_action(surface) = surface == FIRE_STICKS ? DRY_WORK : "dry_material/$surface"

function drying_plan(scene, key, basis, relation)
    for example in get(relation,"craft_inputs",())
        motion = craft_motion(example)
        example.items == () && motion !== nothing || continue
        source = key != basis ? :transfer : get(example,:self_trial,false) ? :personal : :demonstration
        estimate = processing_relation_forecast(relation)
        return (;actor=scene.actor, source, motion, input=relation["input"], place=scene.place,
                output=relation["output"], surface=scene.surface, key, basis,
                expected=estimate.probability, seconds=estimate.seconds,
                H=source == :transfer ? 0. : estimate.H)
    end
    nothing
end

drying_value(plan) = plan.expected-plan.seconds/PROCESSING_OBSERVATION_RULES.cost_seconds

function remembered_drying(memory, scene)
    scene.actor == memory["actor"] || throw(ArgumentError("drying observer"))
    state = get(memory,processing_observation_key(DRY_WORK),nothing)
    state === nothing && return nothing
    input = dry_input(scene.moisture)
    (input != "moist" || scene.place === nothing || scene.surface === nothing) && return nothing
    key = processing_relation_key(input,scene.place,"dry",drying_action(scene.surface))
    relation = get(state["relations"],key,nothing)
    if relation !== nothing
        own = drying_plan(scene,key,key,relation)
        own === nothing || return own
    end
    # Only an actual gesture with the same observed change and place can
    # support a hypothesis. Multiple examples do not multiply the offer.
    rank(p) = (drying_value(p),p.basis)
    best = nothing
    for (basis,example) in state["relations"]
        example["input"] == input && example["output"] == "dry" &&
            example["place"] == scene.place || continue
        plan = drying_plan(scene,key,basis,example)
        plan === nothing && continue
        (best === nothing || rank(plan) > rank(best)) && (best = plan)
    end
    best
end

# The material trial is an opportunity to test a remembered change. The
# world supplies neither the score nor the applicability of a motion.
function drying_candidates(memory,scene)
    offers = Any[D("method"=>"dry:defer","action"=>"defer","priority"=>0.)]
    plan = remembered_drying(memory,scene)
    plan === nothing && return offers
    push!(offers,D("method"=>"dry:$(plan.key)","action"=>"spread","plan"=>plan,
        "priority"=>drying_value(plan),"forecast_H"=>plan.H))
    offers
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
    drying = memory[processing_observation_key(DRY_WORK)]["relations"][precursor.basis]
    offer = observed_processing_offer(precursor.key,drying,nothing,benefit)
    push!(offers,D("method"=>"fire:spread:$(precursor.key)","action"=>"spread",
        "priority"=>offer["priority"], "forecast_H"=>precursor.H,
        "drying"=>precursor, "ignition_probability"=>next_step.probability))
    offers
end
