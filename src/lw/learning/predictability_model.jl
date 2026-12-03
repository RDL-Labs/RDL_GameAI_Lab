module PredictabilityProbe
# Shared owner-local forecast learning. The module name is retained for the
# existing local probe/serialized fixtures. Runtime adapters supply the owner's
# recalled MBs and observations; this module never queries world truth.
const D=Dict{String,Any}
check(ok,message)=ok || throw(ArgumentError(message))
include("../decision/outcome_forecast.jl")
include("../decision/basic_loop.jl")
include("action_trial.jl")

# Provisional local parameters, not biological constants or forced behavior.
# Loss/H: subjective utility; time_cost: utility / simulated second.
const PREDICTABILITY_RULES=(learning_rate=.2,fear_learning_gain=2.,max_learning_rate=.8,
    spread_rate=.2,loss_scale=1.,time_cost=.002,deadline_cost=.005)

mutable struct ContextModel
    origin::String
    destination::String
    condition::Symbol
    source::Symbol
    nominal_seconds::Float64
    time_ratio::Float64
    spread_ratio::Float64
    expected_loss::Float64
    completed::Int
    loss_observations::Int
    censored::Int
    lower_bound_seconds::Float64
    balance::D
end
mutable struct ContextTrial
    key::String
    frozen::NamedTuple
    lifecycle::D
    receipts::Dict{String,Any}
end
mutable struct Mind
    owner::String
    rules::NamedTuple
    contexts::Dict{String,ContextModel}
    trials::Dict{String,ContextTrial}
    receipts::Dict{String,Any}
end
function Mind(owner;rules=PREDICTABILITY_RULES)
    check(owner isa AbstractString && !isempty(owner),"owner")
    check(keys(rules)==keys(PREDICTABILITY_RULES),"rule_keys")
    check(all(x->x isa Real && !(x isa Bool) && isfinite(x) && x>=0,values(rules)),"rules")
    check(0<rules.learning_rate<=rules.max_learning_rate<=1 && 0<rules.spread_rate<=1 && rules.loss_scale>0,"learning_rules")
    Mind(String(owner),rules,Dict{String,ContextModel}(),Dict{String,ContextTrial}(),Dict{String,Any}())
end
function nonnegative(number,label)
    check(number isa Real && !(number isa Bool) && isfinite(number) && number>=0 &&
        isfinite(Float64(number)),label)
    Float64(number)
end
function fraction(number,label)
    result=nonnegative(number,label);check(result<=1,label);result
end
function add_context!(mind,key;origin,destination,condition,nominal_seconds,
        time_ratio=1.,spread_ratio=.5,expected_loss=.8,source=:declared_prior)
    check(key isa String && !isempty(key) && !haskey(mind.contexts,key),"context_key")
    check(origin isa String && destination isa String && !isempty(origin) && !isempty(destination),"endpoints")
    check(condition isa Symbol && source isa Symbol,"context_tags")
    nominal=nonnegative(nominal_seconds,"nominal_seconds")
    ratio=nonnegative(time_ratio,"time_ratio")
    spread=nonnegative(spread_ratio,"spread_ratio");loss=nonnegative(expected_loss,"expected_loss")
    check(nominal>=1 && ratio>0 && isfinite(nominal*ratio),"duration")
    mind.contexts[key]=ContextModel(origin,destination,condition,source,nominal,ratio,spread,loss,0,0,0,0.,forecast_difference_state())
end
function context_snapshot(mind,key)
    model=mind.contexts[key]
    # Weighted learning is not extra independent evidence. Missing loss evidence
    # remains uncertain even when travel-time measurements are plentiful.
    uncertainty=max(1/(1+model.completed),1/(1+model.loss_observations),min(1.,model.spread_ratio))
    (owner=mind.owner,key=key,origin=model.origin,destination=model.destination,
     condition=model.condition,source=model.source,nominal_seconds=model.nominal_seconds,
     seconds=model.nominal_seconds*model.time_ratio,time_ratio=model.time_ratio,
     spread_ratio=model.spread_ratio,loss=model.expected_loss,uncertainty=uncertainty,
     completed=model.completed,loss_observations=model.loss_observations,
     censored=model.censored,lower_bound_seconds=model.lower_bound_seconds,H=model.balance["H"])
end
function fear_assessment(uncertainty,possible_loss,coping;rules=PREDICTABILITY_RULES)
    uncertainty=fraction(uncertainty,"uncertainty");coping=fraction(coping,"coping")
    possible_loss=nonnegative(possible_loss,"possible_loss")
    fear=uncertainty*(possible_loss/(rules.loss_scale+possible_loss))*(1-coping)
    alpha=min(rules.max_learning_rate,rules.learning_rate*(1+rules.fear_learning_gain*fear))
    (fear=fear,learning_rate=alpha)
end
function start_trial!(mind,id,key;coping=0.,possible_loss=nothing,uncertainty=nothing,forecast_seconds=nothing)
    check(id isa String && !isempty(id) && !haskey(mind.trials,id),"trial_id")
    snapshot=context_snapshot(mind,key)
    if forecast_seconds!==nothing
        seconds=nonnegative(forecast_seconds,"forecast_seconds");check(seconds>0,"forecast_seconds")
        snapshot=(snapshot...,seconds=seconds,time_ratio=seconds/snapshot.nominal_seconds)
    end
    assessment=fear_assessment(uncertainty===nothing ? snapshot.uncertainty : uncertainty,
        possible_loss===nothing ? snapshot.loss : possible_loss,coping;rules=mind.rules)
    frozen=(snapshot...,assessment...,rules=mind.rules)
    trial=ContextTrial(key,frozen,action_trial(id,key,snapshot.destination,snapshot.seconds),Dict{String,Any}())
    mind.trials[id]=trial
end

"One owner-observed segment outcome; completion is not a parent roundtrip success."
function observe!(mind,id,receipt;owner,context_key,status,seconds=nothing,loss=nothing,loss_observed=false)
    trial=mind.trials[id]
    check(owner==mind.owner==trial.frozen.owner && context_key==trial.key,"evidence_binding")
    check(receipt isa String && !isempty(receipt),"receipt")
    check(status in (:achieved,:failed,:interrupted,:handed_off),"status")
    check(loss_observed isa Bool && (loss_observed || loss===nothing),"loss_coverage")
    seconds===nothing || nonnegative(seconds,"observed_seconds")
    loss===nothing || nonnegative(loss,"observed_loss")
    check(!loss_observed || loss!==nothing,"missing_loss")
    evidence=(owner=owner,context_key=context_key,status=status,seconds=seconds,loss=loss,loss_observed=loss_observed)
    if haskey(mind.receipts,receipt)
        check(isequal(mind.receipts[receipt],(trial=id,evidence=evidence)),"conflicting_receipt")
        return false
    end
    check(trial.lifecycle["status"]=="active","closed_trial")
    # Missing observations do not become zero-cost safe experiences.
    seconds===nothing && !loss_observed && return false
    check(status!=:achieved || seconds!==nothing,"completion_duration_missing")
    model=mind.contexts[trial.key];frozen=trial.frozen;rules=frozen.rules
    completed=status==:achieved
    elapsed=seconds===nothing ? 0. : Float64(seconds)
    time_delta=seconds===nothing ? 0. : rules.time_cost*(completed ? elapsed-frozen.seconds : max(0.,elapsed-frozen.seconds))
    loss_delta=loss_observed ? (completed ? Float64(loss)-frozen.loss : max(0.,Float64(loss)-frozen.loss)) : 0.
    # Only measured residual, not fear-weighted evidence. A short interrupted
    # journey is censored, not a fast successful route or a time saving reward.
    balance=copy(model.balance)
    forecast_difference!(balance,0.,-(time_delta+loss_delta))
    next_ratio=model.time_ratio;next_spread=model.spread_ratio
    if completed
        observed_ratio=elapsed/frozen.nominal_seconds
        next_ratio=(1-frozen.learning_rate)*model.time_ratio+frozen.learning_rate*observed_ratio
        next_spread=(1-rules.spread_rate)*model.spread_ratio+
            rules.spread_rate*abs(observed_ratio-frozen.time_ratio)
    end
    # Partial losses are lower bounds: surviving the first part safely does not
    # prove that the full journey would have been safe.
    loss_target=loss_observed ? (completed ? Float64(loss) : max(model.expected_loss,Float64(loss))) : model.expected_loss
    next_loss=(1-frozen.learning_rate)*model.expected_loss+frozen.learning_rate*loss_target
    check(all(isfinite,(next_ratio,next_spread,next_loss)) && next_ratio>0,"learning_overflow")
    model.time_ratio=next_ratio;model.spread_ratio=next_spread;model.expected_loss=next_loss;model.balance=balance
    completed && (model.completed+=1)
    completed && loss_observed && (model.loss_observations+=1)
    if !completed && seconds!==nothing
        model.censored+=1;model.lower_bound_seconds=max(model.lower_bound_seconds,elapsed)
    end
    trial.lifecycle["elapsed"]=elapsed
    # Do not also call action_trial_step!: that would create a second delay-H.
    action_trial_close!(trial.lifecycle,string(status),evidence)
    trial.receipts[receipt]=evidence
    mind.receipts[receipt]=(trial=id,evidence=evidence)
    true
end

"Read-only roundtrip estimate from explicitly directed, owned MB leg forecasts."
function departure_forecast(mind,legs;observed_us=0,until_night_seconds,
        horizon_seconds,food_gain=2.,hold_loss=.2,coping=0.)
    daylight=nonnegative(until_night_seconds,"until_night_seconds")
    horizon=nonnegative(horizon_seconds,"horizon_seconds")
    food_gain=nonnegative(food_gain,"food_gain");hold_loss=nonnegative(hold_loss,"hold_loss")
    coping=fraction(coping,"coping");check(!isempty(legs),"legs")
    rows=NamedTuple[];total_seconds=0.;margin_seconds=0.;loss=0.;fear=0.
    previous_destination=nothing;first_origin=nothing
    for leg in legs
        day=context_snapshot(mind,leg.day);night=context_snapshot(mind,leg.night)
        check(day.origin==night.origin && day.destination==night.destination && day.nominal_seconds==night.nominal_seconds,"leg_context_binding")
        check(previous_destination===nothing || previous_destination==day.origin,"disconnected_plan")
        first_origin===nothing && (first_origin=day.origin)
        previous_destination=day.destination
        # Integrate remaining nominal work across sunset once; no feedback loop
        # from a fear multiplier into duration and then into more fear.
        day_work=min(day.nominal_seconds,max(0.,daylight-total_seconds)/day.time_ratio)
        night_work=day.nominal_seconds-day_work
        for (snapshot,work) in ((day,day_work),(night,night_work))
            work>0 || continue
            portion=work/snapshot.nominal_seconds
            elapsed=work*snapshot.time_ratio
            uncertainty_margin=work*snapshot.spread_ratio
            # A censored attempt is a lower bound, never a completed sample.
            uncertainty_margin=max(uncertainty_margin,portion*max(0.,snapshot.lower_bound_seconds-snapshot.seconds))
            assessment=fear_assessment(snapshot.uncertainty,snapshot.loss,coping;rules=mind.rules)
            push!(rows,(snapshot...,fraction=portion,segment_seconds=elapsed,margin_seconds=uncertainty_margin,assessment...))
            total_seconds+=elapsed;margin_seconds+=uncertainty_margin
            loss+=portion*snapshot.loss
            fear=max(fear,assessment.fear)
        end
    end
    check(previous_destination==first_origin,"return_leg_required")
    # Deadline overrun is valued once, after the uncertainty margin. The margin
    # is not also charged as time actually spent. Fear adds no second penalty.
    cautious_seconds=total_seconds+margin_seconds
    delay_loss=mind.rules.deadline_cost*max(0.,cautious_seconds-horizon)*(1-coping)
    action=OutcomeForecast(mind.owner,observed_us,horizon,:subjective_utility,
        (OutcomeBranch(:planned_outcome,1.;gains=(food=food_gain,),losses=(route=loss,deadline=delay_loss)),);
        costs=(elapsed=mind.rules.time_cost*total_seconds,))
    hold=OutcomeForecast(mind.owner,observed_us,horizon,:subjective_utility,
        (OutcomeBranch(:stay,1.;losses=(shortage=hold_loss,)),))
    comparison=compare_outcomes(action,hold)
    # This local harness has segment evidence, not a parent roundtrip outcome.
    # Do not copy segment H into the parent's ledger. Learned predictions above
    # inform the parent; parent H requires its own frozen forecast and evidence.
    candidates=[D("method"=>"depart","priority"=>comparison.action.net,"forecast_H"=>0.),
        D("method"=>"stay","priority"=>comparison.hold.net,"forecast_H"=>0.)]
    # Common read-only softmax: no selection draw, no new temperature mechanism.
    probabilities=method_distribution(BasicLoop(mind.owner*":departure";probabilistic=true),candidates)
    (owner=mind.owner,seconds=total_seconds,cautious_seconds=cautious_seconds,
     margin_seconds=margin_seconds,night_seconds=sum(row.segment_seconds for row in rows if row.key in (leg.night for leg in legs);init=0.),
     fear=fear,H=0.,depart_probability=probabilities[1],stay_probability=probabilities[2],
     comparison=comparison,action=outcome_snapshot(action),hold=outcome_snapshot(hold),legs=rows)
end
end
