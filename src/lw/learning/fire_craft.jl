# Local sensory vocabulary for the same before / work / after contract as food.
# A wet bundle can look exactly like a dry one. A flash is not proof of fuel life.
const FIRE_WORK = "fire_work"
const FIRE_PLACE = "branch_pile"
const FIRE_STICKS = "unlit_branches"
const FIRE_GLOW = "luminous_branches"
const FIRE_START_MOTION = (:apply_tool, :stroke)

# A context is an index into the same experience, not another independent
# success. Score either the matching condition or the pooled estimate once.
function fire_condition!(relation, cue)
    cue === nothing && return relation
    contexts = get!(D,relation,"by_moisture")
    get!(contexts,String(cue)) do
        D("demonstrations"=>0,"observed_seconds_sum"=>0.,"self_successes"=>0,
          "self_failures"=>0,"self_seconds_sum"=>0.,"self_duration_samples"=>0,
          "outcome_balance"=>forecast_difference_state())
    end
end

function fire_condition(relation, cue)
    cue === nothing && return relation
    contexts = get(relation,"by_moisture",nothing)
    contexts === nothing ? relation : get(contexts,String(cue),relation)
end

# Only personal evidence and current appearances. Bind a fresh handle to the
# matching held object here; never reuse a demonstrator's object reference.
function fire_craft_plans(memory, work_view)
    work_view.actor == memory["actor"] || throw(ArgumentError("fire view owner"))
    plans = NamedTuple[]
    work_view.appearance == FIRE_STICKS || return plans
    state = get(memory, processing_observation_key(FIRE_WORK), nothing)
    state === nothing && return plans
    key = processing_relation_key(work_view.appearance, FIRE_PLACE, FIRE_GLOW, FIRE_WORK)
    relation = get(state["relations"], key, nothing)
    relation === nothing && return plans
    cue = get(work_view,:moisture,nothing)
    estimate = processing_relation_forecast(fire_condition(relation,cue))
    for example in get(relation, "craft_inputs", ())
        motion = craft_motion(example)
        (motion === nothing || example.items === nothing) && continue
        source = get(example, :self_trial, false) ? :personal : :demonstration
        for item in work_view.held
            example.items == (item.feature,) || continue
            push!(plans, (;actor=work_view.actor, item..., motion, source, cue,
                expected=estimate.probability, seconds=estimate.seconds, H=estimate.H))
        end
    end
    plans
end

function fire_trial!(memory, plan, now)
    plan.actor == memory["actor"] || throw(ArgumentError("fire trial owner"))
    state = processing_observation_state!(memory, FIRE_WORK)
    now > get(state, "last_trial_us", -1) || throw(ArgumentError("repeated fire trial"))
    state["last_trial_us"] = now
    key = (;actor=plan.actor, place=FIRE_PLACE, feature=plan.feature, motion=plan.motion,
           cue=get(plan,:cue,nothing))
    trial = action_trial("fire:$(plan.actor):$now", key, FIRE_GLOW, plan.seconds)
    trial["source"] = String(plan.source)
    trial["expected"] = plan.expected
    trial
end

# No world return code in the evidence. Missing sight cannot confirm or refute
# a change. Record the source used to start this trial even after self-learning.
function finish_fire_trial!(memory, trial, after, now)
    key = trial["key"]
    key.actor == memory["actor"] || throw(ArgumentError("fire trial owner"))
    state = processing_observation_state!(memory, FIRE_WORK)
    start = state["last_trial_us"]
    trial["id"] == "fire:$(key.actor):$start" && now > start ||
        throw(ArgumentError("fire trial time"))
    action_trial_step!(trial, (now-start)/1e6, 0.; now) || return nothing
    status = after === nothing ? "interrupted" : after == trial["goal"] ? "achieved" : "failed"
    action_trial_close!(trial, status, after)
    if after !== nothing
        _, relation = processing_relation!(state, FIRE_STICKS, FIRE_PLACE, FIRE_GLOW, FIRE_WORK)
        success = status == "achieved"
        context = fire_condition!(relation,key.cue)
        forecast_difference!(context["outcome_balance"], trial["expected"], Float64(success))
        for sample in (context === relation ? (relation,) : (relation,context))
            if success
                # The observation interval is not an estimate of motor work time.
                processing_self_success!(sample, trial["elapsed"]; duration_observed=false)
            else
                sample["self_failures"] += 1
            end
        end
        if success
            craft_witness!(relation, (;items=(key.feature,), motion=key.motion,
                motion_source=trial["id"], self_trial=true, peer=nothing,
                before=start, work=trial["id"], after=now))
        end
    end
    processing_observation_record!(state, D("event"=>"fire_trial", "us"=>now,
        "source"=>trial["source"], "trial"=>trial))
    trial
end
