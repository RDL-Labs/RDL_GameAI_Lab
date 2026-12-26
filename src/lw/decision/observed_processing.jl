# Owner-local intent: personally try an observed relation and confirm its result.
# The configured caller supplies the task strength and confirmation prior; these
# are not learned instruction understanding, product success or food utility.
function processing_learning_goal_begin!(map;strength,confirmation_prior)
    strength isa Real && !(strength isa Bool) && isfinite(strength) && strength>=0 || error("processing learning strength")
    confirmation_prior isa Real && !(confirmation_prior isa Bool) && isfinite(confirmation_prior) && 0<=confirmation_prior<=1 || error("processing learning confirmation prior")
    existing=get(map,"processing_learning_goal",nothing)
    if existing!==nothing
        existing["strength"]==strength && existing["confirmation_prior"]==confirmation_prior || error("processing learning goal configuration changed")
        return existing
    end
    map["processing_learning_goal"]=D("strength"=>Float64(strength),
        "confirmation_prior"=>Float64(confirmation_prior),"targets"=>D(),"records"=>Any[])
end
function processing_learning_goal_enroll!(map,key)
    state=get(map,"processing_learning_goal",nothing)
    state!==nothing || error("processing learning goal not begun")
    relations=get(get(map,"processing_mb",D()),"relations",D())
    haskey(relations,key) && relations[key]["demonstrations"]>0 || error("processing learning requires an observed relation")
    get!(() -> D("confirmed"=>false,"confirmation_samples"=>0,"confirmations"=>0,
        "confirmation_balance"=>forecast_difference_state(),"trial"=>nothing),state["targets"],key)
end
function processing_learning_goal_confirmed(map,key)
    state=get(map,"processing_learning_goal",nothing)
    state!==nothing && haskey(state["targets"],key) && state["targets"][key]["confirmed"]
end
function processing_learning_goal_forecast(map,key)
    state=get(map,"processing_learning_goal",nothing)
    state===nothing && return nothing
    target=get(state["targets"],key,nothing)
    (target===nothing || target["confirmed"]) && return nothing
    # One prior observation's mass; only confirmed personal results add samples.
    # Product success/failure does not estimate the chance of confirming a trial.
    probability=(state["confirmation_prior"]+target["confirmations"])/(1+target["confirmation_samples"])
    benefit=state["strength"]
    expected=relational_transition(0.,benefit;probability).expected
    H=target["confirmation_balance"]["H"]
    # This residual reduces only its own component, never the food value or the
    # common choice temperature. The child retains its separate forecast_H.
    (;probability,benefit,expected,H,contribution=max(0.,expected-H))
end

# Price the same transformation before gathering a missing ingredient and
# when it is held. A projection alone does not open an execution trial.
function observed_processing_offer(key,relation,material,benefit)
    forecast=processing_relation_forecast(relation)
    cost=forecast.seconds/PROCESSING_OBSERVATION_RULES.cost_seconds
    # Work is paid on failed attempts too: p*benefit-cost, not p*(benefit-cost).
    field=relational_transition(0.,Float64(benefit);probability=forecast.probability)
    expected_value=field.expected-cost
    D("method"=>"observed_processing:$key","action"=>"process_food",
        "question"=>"observed_product_created","priority"=>expected_value,"forecast_H"=>forecast.H,
        "relation"=>key,"food_kind"=>material,"expected_output"=>relation["output"],
        "forecast_seconds"=>forecast.seconds,"probability"=>forecast.probability,
        "benefit"=>Float64(benefit),"cost"=>cost,"expected_value"=>expected_value)
end

# Teaching/local candidates come only from this actor's observed relations.
# Owned-material descriptors and currently observed place are supplied by the
# caller. No enumeration of world recipe outputs, durations or peer stock here.
# The teaching fixture supplies a goal (make the demonstrated appearance).
function observed_processing_candidates(map,owned_materials,place,wanted_output;benefit=1.,rest_value=0.)
    state=processing_observation_state!(map)
    candidates=Any[D("method"=>"defer_processing","action"=>"rest",
        "question"=>"observed_product_created","priority"=>Float64(rest_value))]
    place===nothing && return candidates
    for key in sort!(collect(keys(state["relations"])))
        relation=state["relations"][key]
        relation["place"]==place && relation["output"]==wanted_output || continue
        material=findfirst(m->m.appearance==relation["input"],owned_materials)
        material===nothing && continue
        candidate=observed_processing_offer(key,relation,owned_materials[material].kind,benefit)
        parent_forecast=processing_learning_goal_forecast(map,key)
        if parent_forecast!==nothing
            candidate["parent_relation"]=key
            candidate["parent_probability"]=parent_forecast.probability
            candidate["parent_benefit"]=parent_forecast.benefit
            candidate["parent_expected_value"]=parent_forecast.expected
            candidate["parent_forecast_H"]=parent_forecast.H
            candidate["parent_contribution"]=parent_forecast.contribution
            candidate["priority"]+=parent_forecast.contribution
        end
        push!(candidates,candidate)
    end
    candidates
end
function observed_processing_begin!(map,loop,plan,source,now)
    plan["action"]=="process_food" || return nothing
    loop.trial!==nothing && loop.trial.source==source && loop.trial.method==plan["method"] || error("processing selection binding")
    state=processing_observation_state!(map)
    get(state,"trial",nothing)===nothing || error("processing trial already active")
    get(plan,"duration_observed",true) isa Bool || error("processing duration evidence")
    parent_target=nothing
    if haskey(plan,"parent_relation")
        plan["parent_relation"]==plan["relation"] || error("processing learning target binding")
        parent_target=map["processing_learning_goal"]["targets"][plan["parent_relation"]]
        !parent_target["confirmed"] && parent_target["trial"]===nothing || error("processing learning trial already resolved or active")
    end
    trial=action_trial(source,plan["relation"],plan["expected_output"],plan["forecast_seconds"])
    trial["plan"]=deepcopy(plan);trial["source"]=source;trial["started_us"]=now
    if parent_target!==nothing
        parent_trial=action_trial(source,plan["parent_relation"],"personally_tested_and_result_confirmed",plan["forecast_seconds"])
        parent_trial["expected_value"]=plan["parent_expected_value"]
        parent_trial["benefit"]=plan["parent_benefit"]
        parent_trial["probability"]=plan["parent_probability"]
        parent_target["trial"]=parent_trial
    end
    state["trial"]=trial
    trial
end
function observed_processing_finish!(map,loop,status,observed_output,now)
    state=processing_observation_state!(map);trial=get(state,"trial",nothing)
    trial===nothing && return false
    plan=trial["plan"];relation=state["relations"][trial["key"]]
    loop.trial!==nothing && loop.trial.source==trial["source"] && loop.trial.method==plan["method"] || error("processing result binding")
    parent_target=nothing
    if haskey(plan,"parent_relation")
        parent_target=map["processing_learning_goal"]["targets"][plan["parent_relation"]]
        parent_trial=parent_target["trial"]
        parent_trial!==nothing && parent_trial["id"]==trial["source"] &&
            parent_trial["key"]==trial["key"] && parent_trial["status"]=="active" || error("processing learning result binding")
    end
    # Execution status alone cannot establish that the predicted product exists.
    # An interruption/missing observation does not fabricate a failed recipe.
    known=observed_output!==nothing && status in ("processed","no_ingredient","preparation_unavailable")
    matched=known && status=="processed" && observed_output==trial["goal"]
    terminal=!known ? "interrupted" : matched ? "achieved" : "failed"
    action_trial_close!(trial,terminal,D("status"=>status,"output"=>observed_output)) || return false
    expected=plan["expected_value"]
    actual=known ? (matched ? plan["benefit"] : 0.)-trial["elapsed"]/PROCESSING_OBSERVATION_RULES.cost_seconds : nothing
    known && forecast_difference!(relation["outcome_balance"],expected,actual)
    if matched
        processing_self_success!(relation,trial["elapsed"];duration_observed=get(plan,"duration_observed",true))
    elseif known
        relation["self_failures"]+=1
    end
    if parent_target!==nothing
        parent_state=map["processing_learning_goal"];parent_trial=parent_target["trial"]
        confirmed=known && trial["elapsed"]>0
        # Work duration/cost belongs to the child only. The parent evaluates the
        # distinct confirmation event, including a confirmed unsuccessful recipe.
        action_trial_close!(parent_trial,confirmed ? "achieved" : "interrupted",
            D("source"=>trial["source"],"status"=>status,"output"=>observed_output,"product_matched"=>matched))
        parent_actual=confirmed ? parent_trial["benefit"] : nothing
        if confirmed
            forecast_difference!(parent_target["confirmation_balance"],parent_trial["expected_value"],parent_actual)
            parent_target["confirmation_samples"]+=1;parent_target["confirmations"]+=1
            parent_target["confirmed"]=true
        end
        push!(parent_state["records"],D("event"=>"personal_confirmation","us"=>now,"relation"=>trial["key"],
            "source"=>trial["source"],"confirmed"=>confirmed,"product_matched"=>matched,
            "expected_value"=>parent_trial["expected_value"],"actual_value"=>parent_actual,
            "H"=>parent_target["confirmation_balance"]["H"],"trial"=>deepcopy(parent_trial)))
        length(parent_state["records"])>PROCESSING_OBSERVATION_RULES.history_limit && popfirst!(parent_state["records"])
        parent_target["trial"]=nothing
    end
    # The relation owns this residual. Do not also assign a parent food reward,
    # taste, nutrition or another MB's H for a local processing result.
    resolve_method!(loop,trial["source"],known ? matched : nothing,nothing;creditable=false,goal_H_increment=0.)
    processing_observation_record!(state,D("event"=>"self_trial","us"=>now,"relation"=>trial["key"],
        "status"=>terminal,"elapsed"=>trial["elapsed"],"energy"=>trial["energy"],
        "expected_value"=>expected,"actual_value"=>actual,"H"=>relation["outcome_balance"]["H"],
        "trial"=>deepcopy(trial)))
    state["trial"]=nothing
    true
end
