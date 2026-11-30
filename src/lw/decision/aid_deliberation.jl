# Owner-local aid forecasts; this file never reads the recipient's body/store.
# The one-review execution budget is isolated in configured_paths.
const AID_DELIBERATION_RULES=(correction_prior=.5,thinking_cost=.05,delay_loss_scale=.02,
    history_limit=32)
# Initial subjective utility calibration, not measured biology or a learned
# review policy. One review occurs within the current tick, not a world-time wait.

aid_deliberation_state()=D("decisions"=>0,"reviewed"=>0,"changed"=>0,"unobserved"=>0,
    "evaluation_changed"=>0,"resampled"=>0,
    "committed"=>0,"held"=>0,"cost_total"=>0.,"seconds_total"=>0.,
    "records"=>Any[],"receipts"=>D())

function aid_deliberation_prior(relation,candidates,now,day_us)
    security=food_security(relation)
    security===nothing && return nothing
    estimate=get(security,"estimate",nothing)
    estimate===nothing && return nothing
    required=get(security,"required",nothing);supplied=get(security,"supplied",nothing)
    (required===nothing || supplied===nothing) && return nothing
    # Cheap prior from the already recalled provisioning forecast. Do not read
    # the finer nutrient table first and then pretend that review predicted it.
    margin=max(0.,supplied-required)
    possible_loss=log1p(max(0.,required))/(1+margin)
    distress=maximum((get(get(c,"context",D()),"distress",0.) for c in candidates);init=0.)
    urgency=max(0.,get(security,"body_shortfall",0.))+max(0.,distress)
    probability=AID_DELIBERATION_RULES.correction_prior
    horizon=get(estimate,"horizon_seconds",day_us/1e6)
    OutcomeForecast(relation["actor"],now,horizon,:aid_subjective_value,
        (OutcomeBranch(:useful_recall,probability;gains=(avoided_loss=possible_loss,)),
         OutcomeBranch(:no_useful_recall,1-probability));
        costs=(thinking=AID_DELIBERATION_RULES.thinking_cost,
            delay=AID_DELIBERATION_RULES.delay_loss_scale*urgency))
end

function aid_deliberation_refine(relation,candidates;map,body,gut,stock,kinds,at_home)
    (map===nothing || body===nothing) && return nothing
    check(map["actor"]==relation["actor"],"aid_deliberation_owner")
    security=food_security(relation)
    (security===nothing || get(security,"estimate",nothing)===nothing) && return nothing
    own=zeros(Int,length(RDLBody.FOOD_KIND_IDS))
    at_home && stock!==nothing && (own.+=stock)
    for kind in kinds;own[kind]+=1;end
    required=max(0.,security["required"]-(gut===nothing ? 0. : gut.gut))
    model=get(security,"stock_outlook",nothing)
    valuation=trade_valuation_context(body,gut,security,D(),nothing)
    coarse_units=model===nothing ? valuation["food_units"] : model["units"]
    fine_units=copy(coarse_units)
    evidence=Any[]
    for kind in eachindex(own)
        own[kind]>0 && RDLBody.food_edible(kind) || continue
        recalled=food_nutrient_trade_evidence(map,nothing,kind)
        recalled.samples>0 || continue # unknown is not zero nutrition
        # The coarse stock model treats an edible unit as one meal. Refine only
        # with this owner's tasted composition; do not add a second shortage term.
        nutrition=sum(recalled.composition)
        isfinite(nutrition) && nutrition>=0 || continue
        fine_units[kind]=nutrition
        push!(evidence,D("kind"=>kind,"samples"=>recalled.samples,
            "coarse_units"=>coarse_units[kind],"recalled_units"=>nutrition))
    end
    (isempty(evidence) || fine_units==coarse_units) && return nothing
    valuation["food_units"]=fine_units
    if model!==nothing
        refined_model=copy(model);refined_model["units"]=fine_units
        valuation["stock_outlook"]=refined_model
    end
    revised=Any[]
    for candidate in candidates
        out=copy(candidate)
        if get(candidate,"action","") in ("give","retrieve")
            kind=get(candidate,"food_kind",0)
            kind in eachindex(own) && own[kind]>0 || return nothing
            after=copy(own);after[kind]-=1
            # Preserve the existing horizon/shape: scalar shortage stays scalar;
            # an existing multi-day stock model keeps its own buckets/retention.
            fine_security=trade_compound_gradient(own,after,0.,valuation)["security"]
            probability=get(candidate,"visual_aid",false) ? candidate["expected"] : 1.
            coarse_security=get(candidate,"aid_coarse_security",0.)
            correction=probability*fine_security-coarse_security
            out["priority"]+=correction
            out["aid_security_revision"]=D("coarse"=>coarse_security,
                "refined"=>probability*fine_security,"correction"=>correction)
            if haskey(out,"compound_gradient")
                gradient=copy(out["compound_gradient"])
                gradient["total"]+=fine_security-gradient["security"]
                gradient["security"]=fine_security
                out["compound_gradient"]=gradient;out["components"]=gradient
                out["relational_field"]=relational_transition(0.,gradient["total"];probability)
            elseif haskey(out,"components")
                components=copy(out["components"])
                components["anxiety"]=0.;components["forecast_security"]=fine_security
                out["components"]=components
            end
        end
        push!(revised,out)
    end
    (candidates=revised,evidence=evidence,own_stock=own,required=required)
end

function aid_deliberation_evaluation(loop,candidates)
    [D("method"=>c["method"],"priority"=>c["priority"],
        "score"=>method_score_parts(loop,c).score) for c in candidates]
end
