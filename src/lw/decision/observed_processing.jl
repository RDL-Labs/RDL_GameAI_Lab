# Local prototype; candidates come only from this actor's observed relations.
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
        forecast=processing_relation_forecast(relation)
        cost=forecast.seconds/PROCESSING_OBSERVATION_RULES.cost_seconds
        # Work is paid on failed attempts too: p*benefit-cost, not p*(benefit-cost).
        field=relational_transition(0.,Float64(benefit);probability=forecast.probability)
        expected_value=field.expected-cost
        push!(candidates,D("method"=>"observed_processing:$key","action"=>"process_food",
            "question"=>"observed_product_created","priority"=>expected_value,"forecast_H"=>forecast.H,
            "relation"=>key,"food_kind"=>owned_materials[material].kind,"expected_output"=>relation["output"],
            "forecast_seconds"=>forecast.seconds,"probability"=>forecast.probability,
            "benefit"=>Float64(benefit),"cost"=>cost,"expected_value"=>expected_value))
    end
    candidates
end
function observed_processing_begin!(map,loop,plan,source,now)
    plan["action"]=="process_food" || return nothing
    loop.trial!==nothing && loop.trial.source==source && loop.trial.method==plan["method"] || error("processing selection binding")
    state=processing_observation_state!(map)
    get(state,"trial",nothing)===nothing || error("processing trial already active")
    trial=action_trial(source,plan["relation"],plan["expected_output"],plan["forecast_seconds"])
    trial["plan"]=deepcopy(plan);trial["source"]=source;trial["started_us"]=now
    state["trial"]=trial
    trial
end
function observed_processing_finish!(map,loop,status,observed_output,now)
    state=processing_observation_state!(map);trial=get(state,"trial",nothing)
    trial===nothing && return false
    plan=trial["plan"];relation=state["relations"][trial["key"]]
    loop.trial!==nothing && loop.trial.source==trial["source"] && loop.trial.method==plan["method"] || error("processing result binding")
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
        relation["self_successes"]+=1;relation["self_seconds_sum"]+=trial["elapsed"]
    elseif known
        relation["self_failures"]+=1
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
