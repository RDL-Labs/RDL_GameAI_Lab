# Pure, owner-local forecast accounting. Domain adapters provide observed/recalled
# evidence and a common utility scale. No world lookup, random draw, or H update.
function forecast_terms(terms::NamedTuple)
    all(value->value isa Real && !(value isa Bool) && isfinite(value) && value>=0,values(terms)) ||
        throw(ArgumentError("forecast terms must be finite nonnegative magnitudes"))
    converted=map(Float64,terms)
    all(isfinite,values(converted)) || throw(ArgumentError("forecast conversion overflow"))
    converted
end

struct OutcomeBranch{G<:NamedTuple,L<:NamedTuple}
    label::Symbol
    probability::Float64
    gains::G
    losses::L
    function OutcomeBranch(label::Symbol,probability;gains=NamedTuple(),losses=NamedTuple())
        probability isa Real && !(probability isa Bool) && isfinite(probability) && 0<=probability<=1 ||
            throw(ArgumentError("invalid outcome probability"))
        gain_terms=forecast_terms(gains);loss_terms=forecast_terms(losses)
        new{typeof(gain_terms),typeof(loss_terms)}(label,Float64(probability),gain_terms,loss_terms)
    end
end

struct OutcomeForecast{B<:Tuple,C<:NamedTuple}
    owner::String
    observed_us::Int
    horizon_seconds::Float64
    unit::Symbol
    branches::B
    costs::C
    function OutcomeForecast(owner,observed_us,horizon_seconds,unit::Symbol,branches::Tuple;
            costs=NamedTuple())
        owner isa AbstractString && !isempty(owner) || throw(ArgumentError("forecast owner required"))
        observed_us isa Integer && !(observed_us isa Bool) && 0<=observed_us<=typemax(Int) ||
            throw(ArgumentError("invalid observation time"))
        horizon_seconds isa Real && !(horizon_seconds isa Bool) && isfinite(horizon_seconds) &&
            horizon_seconds>=0 && isfinite(Float64(horizon_seconds)) || throw(ArgumentError("invalid forecast horizon"))
        !isempty(branches) && all(branch->branch isa OutcomeBranch,branches) ||
            throw(ArgumentError("explicit outcome branches required"))
        length(unique(branch.label for branch in branches))==length(branches) ||
            throw(ArgumentError("duplicate outcome label"))
        isapprox(sum(branch.probability for branch in branches),1.;atol=1e-12,rtol=0.) ||
            throw(ArgumentError("outcome probabilities must sum to one"))
        cost_terms=forecast_terms(costs)
        forecast=new{typeof(branches),typeof(cost_terms)}(String(owner),Int(observed_us),
            Float64(horizon_seconds),unit,branches,cost_terms)
        isfinite(outcome_value(forecast).net) || throw(ArgumentError("forecast total overflow"))
        forecast
    end
end

function outcome_value(forecast::OutcomeForecast)
    gain=sum(branch.probability*sum(values(branch.gains);init=0.) for branch in forecast.branches)
    loss=sum(branch.probability*sum(values(branch.losses);init=0.) for branch in forecast.branches)
    cost=sum(values(forecast.costs);init=0.)
    (gain=gain,loss=loss,cost=cost,net=gain-loss-cost)
end

function compare_outcomes(action::OutcomeForecast,hold::OutcomeForecast)
    all(getfield(action,key)==getfield(hold,key) for key in (:owner,:observed_us,:horizon_seconds,:unit)) ||
        throw(ArgumentError("comparison requires the same owner, time, horizon and unit"))
    action_value=outcome_value(action);hold_value=outcome_value(hold)
    differences=(gain_difference=action_value.gain-hold_value.gain,
        avoided_loss=hold_value.loss-action_value.loss,
        additional_cost=action_value.cost-hold_value.cost,advantage=action_value.net-hold_value.net)
    all(isfinite,values(differences)) || throw(ArgumentError("forecast comparison overflow"))
    (action=action_value,hold=hold_value,differences...)
end

function outcome_snapshot(forecast::OutcomeForecast)
    (owner=forecast.owner,observed_us=forecast.observed_us,horizon_seconds=forecast.horizon_seconds,
     unit=string(forecast.unit),costs=forecast.costs,expected=outcome_value(forecast),
     branches=[(label=string(branch.label),probability=branch.probability,
        gains=branch.gains,losses=branch.losses) for branch in forecast.branches])
end
