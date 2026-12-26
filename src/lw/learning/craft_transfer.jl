# Local test of an operation on an unfamiliar food. No recipe table or world
# references are available here. Try the motion alone, without extra items.
function craft_transfer_begin!(memory, observed, proposal, now)
    state = get(memory, "processing_mb", nothing)
    state === nothing && throw(ArgumentError("no observed craft operation"))
    get(state, "trial", nothing) === nothing || throw(ArgumentError("processing trial active"))
    now > max(get(state, "last_transfer_us", -1), something(state["last_us"], -1)) ||
        throw(ArgumentError("stale craft attempt"))
    nodes = craft_operations(memory, observed; trial_food=proposal.food)
    node = get(nodes, proposal.operation, nothing)
    node !== nothing && proposal.visible === true && proposal in node.hypotheses ||
        throw(ArgumentError("unavailable craft hypothesis"))

    # Each distinct transformation contributes once, even when several item
    # combinations can produce it. Borrow an estimate of CHANGE, not edibility.
    relation_keys = unique(processing_relation_key(e.food, e.place, e.output)
                           for e in node.examples if e.place == proposal.place)
    estimates = [processing_relation_forecast(state["relations"][k]) for k in relation_keys]
    seconds = sum(f.seconds for f in estimates) / length(estimates)
    probability = sum(f.probability for f in estimates) / length(estimates)
    target = craft_transfer_key(memory["actor"], proposal.operation, proposal.food, proposal.place)
    id = "craft:$(target.actor):$now"
    trial = action_trial(id, target, "observe_material_change", seconds)
    trial["started_us"] = now
    trial["hypothesis"] = deepcopy(proposal)
    trial["expected_change"] = probability
    state["trial"] = trial
    trial
end

# Commit one transformation only when the actor observed the result on the
# material they worked on. An unpredicted appearance is new evidence, not a
# failed match against a known product and not a taste or meal observation.
function craft_transfer_learn!(state, trial, appearance, now)
    target = trial["key"]
    key, relation = processing_relation!(state, target.food, target.place, appearance)
    processing_self_success!(relation, trial["elapsed"])
    source = trial["id"]
    craft_witness!(relation, (items=target.items, motion=target.operation, motion_source=source,
        peer=nothing, before=source, work=source, after="ob:$now:$(target.actor)", self_trial=true))
    key
end

"""
    craft_transfer_tick!(work!, memory, id, now)

Run at most one second of work for an active local trial. The world adapter
executes the selected target and returns status, energy and the observed
appearance (or nothing). Check replay before the adapter can consume anything.
"""
function craft_transfer_tick!(work!, memory, id, now)
    state = memory["processing_mb"]
    trial = get(state, "trial", nothing)
    trial === nothing && return false
    trial["id"] == id && trial["goal"] == "observe_material_change" &&
        trial["key"].actor == memory["actor"] || throw(ArgumentError("wrong craft trial"))
    trial["status"] == "active" || return false
    last_us = something(trial["last_us"], trial["started_us"])
    now < last_us && throw(ArgumentError("craft time rewind"))
    now == last_us && return false
    target = trial["key"]
    receipt = work!(target)
    action_trial_step!(trial, 1., receipt.energy; now)
    receipt.status == "processing" && return true

    seen = receipt.appearance
    known = seen !== nothing && receipt.status in ("processed", "preparation_unavailable")
    changed = known ? (receipt.status == "processed" && seen != target.food) : nothing
    terminal = !known ? "interrupted" : changed ? "achieved" : "failed"
    evidence = (;appearance=seen, changed, output_match=nothing)
    action_trial_close!(trial, terminal, evidence) || return false
    # The uncertainty of applying this gesture to a new material is separate
    # from both the original recipe and the timing residual of this trial.
    if known
        balances = get!(() -> Dict(), state, "craft_transfer_balances")
        balance = get!(forecast_difference_state, balances, target)
        forecast_difference!(balance, trial["expected_change"], Float64(changed))
        trial["change_delta"] = Float64(changed) - trial["expected_change"]
        trial["change_H"] = balance["H"]
    end
    relation = changed === true ? craft_transfer_learn!(state, trial, seen, now) : nothing
    processing_observation_record!(state, D("event"=>"craft_transfer", "us"=>now,
        "relation"=>relation, "trial"=>deepcopy(trial)))
    state["last_transfer_us"] = now
    state["trial"] = nothing
    true
end
