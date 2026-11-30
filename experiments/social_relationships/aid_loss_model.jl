# Local prototype only, explicitly included by aid_loss_checks.jl, never by LW.
# One homogeneous known food pile, one offered unit, one future meal boundary.
# Independent equal retention probabilities are a controlled forecast hypothesis,
# not knowledge of hidden lot deadlines. Explicit branches retain nonlinear loss.
const AID_LOSS_PROBE_RULES=(max_units=32,shortage_scale=.5,attempt_cost=.002)
# Provisional local valuation: reuse trade_compound_gradient's shortage/cost scale.
# max_units bounds exact branch enumeration only; none of these change live LW.
function aid_survival_outcomes(quantity,survival)
    0<=quantity<=AID_LOSS_PROBE_RULES.max_units || throw(ArgumentError("local aid probe quantity limit"))
    0<=survival<=1 && isfinite(survival) || throw(ArgumentError("invalid retention hypothesis"))
    [(usable=usable,probability=binomial(quantity,usable)*survival^usable*(1-survival)^(quantity-usable))
        for usable in 0:quantity]
end

function aid_loss_forecasts(relation,map,body,gut,kind,own_count;
        now,horizon_seconds,day_seconds,attempt_cost,retention_probability=nothing,delivery_probability=nothing)
    relation["actor"]==map["actor"] || throw(ArgumentError("aid forecast owner mismatch"))
    # Some legacy forecast helpers initialize caches. Keep this probe's snapshot
    # isolated from the live owner's MBs, including the optional investment model.
    relation=deepcopy(relation);map=deepcopy(map)
    own_count isa Integer && !(own_count isa Bool) && 1<=own_count<=AID_LOSS_PROBE_RULES.max_units ||
        throw(ArgumentError("local homogeneous pile outside quantity limit"))
    isfinite(day_seconds) && day_seconds>0 || throw(ArgumentError("invalid day duration"))
    isfinite(horizon_seconds) && horizon_seconds>=0 || throw(ArgumentError("invalid horizon"))
    sight=get(relation,"social_view",nothing);sight===nothing && return nothing
    sight["actor"]==relation["actor"] && sight["capture_us"]==now || throw(ArgumentError("stale aid observation"))
    peers=filter(peer->peer["contact"] && peer["expression"]!==nothing,sight["peers"])
    length(peers)==1 || return nothing # probe scope: one observed interaction, no hidden target lookup
    peer=only(peers);other=peer["ref"]
    kind in LW.RDLBody.FOOD_KIND_IDS && LW.RDLBody.food_edible(kind) || return nothing
    asset=LW.food_storage_loss_forecast(map,kind);asset===nothing && return nothing
    security=LW.food_security(relation)
    security===nothing && return nothing # no estimate is not an estimate of zero need
    estimate=get(security,"estimate",nothing)
    estimate!==nothing && get(estimate,"horizon_seconds",nothing)==horizon_seconds ||
        throw(ArgumentError("food requirement must cover the same forecast horizon"))
    required=max(0.,security["required"]-(gut===nothing ? 0. : gut.gut))
    situation=LW.social_observed_context(relation,other,LW.D("need"=>LW.body_demand(body),
        "give_kind"=>Int(kind),"give_count"=>1))
    trace=LW.social_relation_bias(relation,other,"give";situation,H=0.)
    valuation=LW.trade_valuation_context(body,gut,security,situation,trace)
    prediction=LW.social_mb_predict(relation,other,"aid_given";situation,H=0.)
    delivery=delivery_probability===nothing ? prediction["probability"] : delivery_probability
    0<=delivery<=1 && isfinite(delivery) || throw(ArgumentError("invalid delivery hypothesis"))
    survival=retention_probability===nothing ? LW.food_storage_survival(map,kind,horizon_seconds/day_seconds) : retention_probability
    # Reuse recalled nutrition+effort as subjective asset-loss importance, once.
    # Historical acquisition is NOT another attempt cost or physical body debit.
    asset_value=(asset["energy"]+asset["effort"])/LW.RDLBody.MEAL_ENERGY
    unresolved=valuation["distress"]*(1-.5valuation["fear"])*valuation["affiliation"]*log1p(1.)
    # Relationship evidence already modulates care via affiliation. The legacy
    # future-return estimate has no aligned horizon or action-vs-hold causality;
    # do not invent an extra gain from it here. One unit's hypothesized relief
    # below is not a claim that all of the recipient's distress will disappear.
    branches=LW.OutcomeBranch[];hold_branches=LW.OutcomeBranch[];trajectories=Any[]
    function branch(label,probability,usable;transferred=false)
        missing=max(0.,required-usable)
        losses=(food_asset=asset_value*(log1p(own_count)-log1p(usable)),
            own_shortage=AID_LOSS_PROBE_RULES.shortage_scale*((1+missing)^2-1),
            unresolved_peer=transferred ? 0. : unresolved)
        LW.OutcomeBranch(label,probability;losses)
    end
    for outcome in aid_survival_outcomes(own_count,survival)
        push!(hold_branches,branch(Symbol("hold_$(outcome.usable)"),outcome.probability,outcome.usable))
        push!(branches,branch(Symbol("failed_$(outcome.usable)"),(1-delivery)*outcome.probability,outcome.usable))
        push!(trajectories,(mode="hold_or_failed",initial=own_count,transferred=0,
            spoiled=own_count-outcome.usable,usable=outcome.usable))
    end
    for outcome in aid_survival_outcomes(own_count-1,survival)
        push!(branches,branch(Symbol("given_$(outcome.usable)"),delivery*outcome.probability,outcome.usable;transferred=true))
        push!(trajectories,(mode="given",initial=own_count,transferred=1,
            spoiled=own_count-1-outcome.usable,usable=outcome.usable))
    end
    frame=(relation["actor"],now,horizon_seconds,:subjective_meal_value)
    hold=LW.OutcomeForecast(frame...,Tuple(hold_branches))
    give=LW.OutcomeForecast(frame...,Tuple(branches);costs=(attempt=attempt_cost,))
    comparison=LW.compare_outcomes(give,hold)
    candidates=[LW.D("method"=>"hold:$other","action"=>"continue","priority"=>comparison.hold.net,
                    "question"=>"forecast_value","expected"=>comparison.hold.net),
                LW.D("method"=>"aid:$other:$kind","action"=>"give","target"=>other,"food_kind"=>Int(kind),"priority"=>comparison.action.net,
                    "question"=>"forecast_value","expected"=>comparison.action.net)]
    loop=LW.BasicLoop(relation["actor"]*":aid-loss-probe";probabilistic=true)
    probabilities=LW.method_distribution(loop,candidates)
    (;hold,give,comparison,candidates,probabilities,trajectories,
      evidence=(target=other,food_kind=kind,own_count=own_count,required=required,
        asset_value=asset_value,remembered_nutrition=asset["energy"],remembered_effort=asset["effort"],
        effort_known=asset["effort_known"],distress=get(situation,"distress",nothing),
        unresolved_peer_hypothesis=unresolved,peer_recovery_confirmed=false,
        future_relationship_gain="deferred_without_horizon_aligned_counterfactual",
        retention_probability=survival,retention_source=retention_probability===nothing ? "owner_memory" : "controlled_local_hypothesis",
        delivery_probability=delivery,delivery_source=delivery_probability===nothing ? "owner_relation_MB" : "controlled_local_hypothesis"))
end
