# 暫定固定: scene.aid_deliberation=false by default. When enabled, at most one
# owner-memory review per aid decision with a ranked review-value gate. Changed
# evaluations use common softmax; unchanged evaluations preserve the tentative.
# Replace with a learned review/time budget later. No hidden world-state shortcut.
# Costs are subjective forecast costs recorded once, not physical body debits or H.
function configured_aid_deliberation!(relation,loop,candidates,tentative,source,now;
        map=nothing,body=nothing,gut=nothing,stock=nothing,kinds=Int[],at_home=false,
        channel="aid",day_us=17_280_000_000,draw=nothing)
    (relation===nothing || !get(relation,"aid_deliberation_enabled",false)) && return tentative
    state=get!(aid_deliberation_state,relation,"aid_deliberation")
    receipt=get(state["receipts"],channel,nothing)
    receipt!==nothing && receipt["source"]==source && return copy(receipt["selected"])
    started=time_ns()
    evaluation_loop=loop===nothing ? BasicLoop(relation["actor"]*":provide-aid") : loop
    prior=aid_deliberation_prior(relation,candidates,now,day_us)
    # The review forecast is additional information value over the best coarse
    # choice, INCLUDING hold, never merely the loss of a bad random sample.
    review_score=prior===nothing ? nothing : outcome_value(prior).net
    reviewed=review_score!==nothing && review_score>0
    refinement=reviewed ? aid_deliberation_refine(relation,candidates;map,body,gut,stock,kinds,at_home) : nothing
    final=tentative
    choice=nothing
    if refinement!==nothing
        revised=refinement.candidates
        choice=draw===nothing ? reconsider_method_choice!(evaluation_loop,candidates,revised,tentative) :
            reconsider_method_choice!(evaluation_loop,candidates,revised,tentative;draw)
        final=choice.selected
    end
    changed=final["method"]!=tentative["method"]
    cost=reviewed ? outcome_value(prior).cost : 0.
    record=D("source"=>source,"channel"=>channel,"us"=>now,
        "tentative"=>tentative["method"],"final"=>final["method"],"changed"=>changed,
        "evaluation_changed"=>choice!==nothing && choice.evaluation_changed,
        "resampled"=>choice!==nothing && choice.resampled,
        "draw"=>choice===nothing ? nothing : choice.draw,
        "probabilities"=>choice===nothing ? nothing : choice.probabilities,
        "probability_methods"=>choice===nothing || !choice.resampled ? nothing : [c["method"] for c in refinement.candidates],
        "selected_probability"=>choice===nothing ? nothing : choice.selected_probability,
        "probability_scope"=>choice===nothing || !choice.resampled ? "tentative_preserved" : "conditional_on_refined_evaluation",
        "reviewed"=>reviewed,"observation"=>!reviewed ? "not_requested" : refinement===nothing ? "no_new_material" : "owner_taste_recalled",
        "prior"=>prior===nothing ? nothing : outcome_snapshot(prior),"cost"=>cost,
        "rough"=>aid_deliberation_evaluation(evaluation_loop,candidates),
        "refined"=>refinement===nothing ? nothing : aid_deliberation_evaluation(evaluation_loop,refinement.candidates),
        "evidence"=>refinement===nothing ? nothing : refinement.evidence,
        "seconds"=>Float64(time_ns()-started)/1e9,"configured_rule"=>"aid_deliberation_one_review")
    state["decisions"]+=1;state["reviewed"]+=Int(reviewed);state["changed"]+=Int(changed)
    for key in ("evaluation_changed","resampled");state[key]=get(state,key,0)+Int(record[key]);end
    state["unobserved"]+=Int(reviewed && refinement===nothing)
    state["committed"]+=Int(!reviewed);state["held"]+=Int(get(final,"action","") in ("continue","refuse"))
    state["cost_total"]+=cost;state["seconds_total"]+=record["seconds"]
    push!(state["records"],record)
    length(state["records"])>AID_DELIBERATION_RULES.history_limit && popfirst!(state["records"])
    result=copy(final);result["aid_deliberation_trace"]=record
    result["configured_rule"]="aid_deliberation_one_review"
    state["receipts"][channel]=D("source"=>source,"selected"=>copy(result))
    result
end
