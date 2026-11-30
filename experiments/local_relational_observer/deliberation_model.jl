# Local experiment only; deliberately NOT included by LW.jl.
# 暫定固定: one reconsideration at most and ranked choices isolate the effect of
# added evidence. No recurring lottery, real-time scheduler, or learned review
# policy is claimed. Future integration must obtain review forecasts from the
# owner's MB and account for elapsed world time. See the 20261130 design report.

struct DeliberationChoice
    method::String
    forecast::LW.OutcomeForecast
end

function deliberation_validate_choices(choices::Tuple, reference::LW.OutcomeForecast)
    !isempty(choices) || throw(ArgumentError("choices required"))
    all(choice->choice isa DeliberationChoice && !isempty(choice.method),choices) ||
        throw(ArgumentError("named forecast choices required"))
    length(unique(choice.method for choice in choices))==length(choices) ||
        throw(ArgumentError("duplicate method"))
    for choice in choices
        LW.compare_outcomes(choice.forecast,reference) # same owner/time/endpoint/unit
    end
    choices
end

function deliberation_scores(loop,choices)
    candidates=[LW.D("method"=>choice.method,"question"=>"local_forecast",
        "priority"=>LW.outcome_value(choice.forecast).net) for choice in choices]
    parts=[LW.method_score_parts(loop,candidate) for candidate in candidates]
    all(part->isfinite(part.score),parts) || throw(ArgumentError("nonfinite score"))
    (methods=[choice.method for choice in choices],
     values=[LW.outcome_value(choice.forecast).net for choice in choices],
     scores=[part.score for part in parts],
     penalties=[part.penalty for part in parts],
     probabilities=LW.method_distribution(loop,candidates))
end

function deliberation_pick(evaluation;incumbent=nothing)
    # Same composed score as BasicLoop; ties retain the frozen tentative choice.
    # Initial ties use input order. Probabilities are diagnostics, never rerolled.
    best=incumbent===nothing ? 1 : findfirst(==(incumbent),evaluation.methods)
    best===nothing && throw(ArgumentError("incumbent missing"))
    for index in eachindex(evaluation.scores)
        evaluation.scores[index]>evaluation.scores[best] && (best=index)
    end
    best
end

mutable struct DeliberationEpisode
    choices::Tuple
    review_prior::LW.OutcomeForecast
    action_loop::LW.BasicLoop
    review_loop::LW.BasicLoop
    evidence_key::String
    phase::Symbol
    detail_calls::Int
    paid_cost::Float64
    record::Any
end

function DeliberationEpisode(choices::Tuple,review_prior::LW.OutcomeForecast;
        action_loop=LW.BasicLoop("local_action"),
        review_loop=LW.BasicLoop("local_review"),evidence_key="rough",hold_method="hold")
    deliberation_validate_choices(choices,review_prior)
    any(choice->choice.method==hold_method,choices) || throw(ArgumentError("hold forecast required"))
    evidence_key isa AbstractString && !isempty(evidence_key) ||
        throw(ArgumentError("evidence key required"))
    # Freeze the owner's candidate H/reward too. Only this local harness copies a
    # loop; no claim of production memory/performance efficiency is made.
    DeliberationEpisode(choices,review_prior,deepcopy(action_loop),deepcopy(review_loop),
        String(evidence_key),:ready,0,0.,nothing)
end

function deliberation_gate(episode::DeliberationEpisode)
    prior=episode.review_prior
    commit=LW.OutcomeForecast(prior.owner,prior.observed_us,prior.horizon_seconds,prior.unit,
        (LW.OutcomeBranch(:unchanged,1.),))
    # Prior is INCREMENTAL value of reviewing over the best rough option,
    # including hold. It is not added to the refined action a second time.
    choices=(DeliberationChoice("commit",commit),DeliberationChoice("review",prior))
    deliberation_scores(episode.review_loop,choices)
end

function run_deliberation!(episode::DeliberationEpisode,observe_detail)
    episode.phase==:done && return episode.record
    episode.phase==:ready || throw(ArgumentError("episode already started or failed; no automatic retry"))
    rough=deliberation_scores(episode.action_loop,episode.choices)
    tentative_index=deliberation_pick(rough)
    tentative=rough.methods[tentative_index]
    gate=deliberation_gate(episode)
    review_selected=gate.methods[deliberation_pick(gate)]=="review"
    refined_choices=episode.choices
    revised_key=episode.evidence_key
    observation_status="not_requested"
    episode.phase=:started
    if review_selected
        # Cost applies also to uninformative/wrong observations. It is sunk and
        # common to subsequent alternatives, so is not added to each H or score.
        episode.paid_cost=LW.outcome_value(episode.review_prior).cost
        episode.detail_calls+=1
        try
            revision=observe_detail() # no access to this result before the gate
            if revision===nothing
                observation_status="unobserved"
            else
                revision.key isa AbstractString && !isempty(revision.key) ||
                    throw(ArgumentError("revision evidence key required"))
                revision.key!=episode.evidence_key ||
                    throw(ArgumentError("same evidence must not masquerade as a new observation"))
                deliberation_validate_choices(revision.choices,episode.review_prior)
                Set(choice.method for choice in revision.choices)==Set(rough.methods) ||
                    throw(ArgumentError("local revision must keep the same action set"))
                refined_choices=revision.choices
                revised_key=String(revision.key)
                observation_status="observed"
            end
        catch
            episode.phase=:failed
            rethrow()
        end
    end
    refined=deliberation_scores(episode.action_loop,refined_choices)
    final_index=deliberation_pick(refined;incumbent=tentative)
    final_method=refined.methods[final_index]
    old_index=findfirst(==(tentative),refined.methods)
    episode.record=(tentative=tentative,gate=review_selected ? "review" : "commit",
        final_method=final_method,changed=tentative!=final_method,
        rough_evidence=episode.evidence_key,refined_evidence=revised_key,
        observation_status=observation_status,detail_calls=episode.detail_calls,
        review_prior=LW.outcome_snapshot(episode.review_prior),review_evaluation=gate,
        rough_evaluation=rough,refined_evaluation=refined,
        incumbent_forecast_revision=refined.values[old_index]-rough.values[tentative_index],
        estimated_switch_benefit=refined.values[final_index]-refined.values[old_index],
        paid_review_cost=episode.paid_cost,
        final_forecast_net=refined.values[final_index]-episode.paid_cost)
    episode.phase=:done
    episode.record
end
