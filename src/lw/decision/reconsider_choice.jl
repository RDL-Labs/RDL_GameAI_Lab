# Machine-rounding equivalence, not a perceptual deadband or personality setting.
# Relative/absolute allowances of eight Float64 eps tolerate short sums. Meaningful
# score changes still use the ordinary softmax; no parent-H temperature is added.
const RECONSIDERATION_SCORE_ROUNDING=(rtol=8eps(Float64),atol=8eps(Float64))

"Reconsider a tentative method; consume one draw only if effective evaluation changed."
function reconsider_method_choice!(loop::BasicLoop,original,revised,tentative;draw=()->rand(loop.rng))
    original_names=[c["method"] for c in original]
    revised_names=[c["method"] for c in revised]
    check(length(original_names)==length(unique(original_names)) &&
        length(revised_names)==length(unique(revised_names)) &&
        Set(original_names)==Set(revised_names),"reconsider_candidate_binding")
    tentative_index=findfirst(==(tentative["method"]),revised_names)
    check(tentative_index!==nothing,"reconsider_tentative_binding")
    original_by_name=Dict(c["method"]=>c for c in original)
    evaluation_changed=false
    for candidate in revised
        previous=original_by_name[candidate["method"]]
        check(get(previous,"question",nothing)==get(candidate,"question",nothing),"reconsider_question_binding")
        for row in (previous,candidate)
            check(isfinite(row["priority"]) && isfinite(get(row,"observation_log_prior",0.)),"reconsider_finite_input")
            check(!haskey(row,"forecast_H") || (row["forecast_H"] isa Real && !(row["forecast_H"] isa Bool) &&
                isfinite(row["forecast_H"]) && row["forecast_H"]>=0),"reconsider_forecast_H")
            check(get(row,"feasible",true) isa Bool,"reconsider_feasible_flag")
        end
        previous_score=method_score_parts(loop,previous).score
        revised_score=method_score_parts(loop,candidate).score
        check(isfinite(previous_score) && isfinite(revised_score),"reconsider_finite_score")
        evaluation_changed |= get(previous,"feasible",true)!=get(candidate,"feasible",true) ||
            !isapprox(previous_score,revised_score;RECONSIDERATION_SCORE_ROUNDING...)
    end
    feasible_indices=findall(c->get(c,"feasible",true),revised)
    check(!isempty(feasible_indices),"reconsider_no_feasible_method")
    if !evaluation_changed
        check(get(revised[tentative_index],"feasible",true),"reconsider_infeasible_tentative")
        return (;selected=revised[tentative_index],evaluation_changed=false,resampled=false,
            probabilities=nothing,draw=nothing,selected_probability=nothing)
    end
    # Do not call choose_method!: the enclosing decision alone registers a trial.
    feasible_probabilities=method_distribution(loop,revised[feasible_indices])
    probabilities=zeros(Float64,length(revised))
    probabilities[feasible_indices]=feasible_probabilities
    sampled_draw=draw()
    # Legacy hash-based response draws can round to 1.0; use the final positive
    # interval in that case, preserving its established endpoint convention.
    check(sampled_draw isa Real && isfinite(sampled_draw) && 0<=sampled_draw<=1,"reconsider_draw")
    selected_index=last(feasible_indices);cumulative=0.
    for index in feasible_indices
        cumulative+=probabilities[index]
        if sampled_draw<cumulative;selected_index=index;break;end
    end
    # Even when the second draw picks the same method, the enclosing choice must
    # not report its original probability as the final conditional probability.
    selected=copy(revised[selected_index])
    selected["reconsidered_selection"]=D("probability_scope"=>"conditional_on_refined_evaluation",
        "selected_probability"=>probabilities[selected_index],"draw"=>sampled_draw)
    (;selected,evaluation_changed=true,resampled=true,
        probabilities,draw=sampled_draw,selected_probability=probabilities[selected_index])
end
