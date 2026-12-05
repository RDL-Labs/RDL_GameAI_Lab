# A frozen, owner-side duration belief. Seconds remain the simulation/logging
# unit; the center is not a deadline. No world state, RNG or goal evidence is read.
include("../parameters.jl")
if !isdefined(@__MODULE__, :time_forecast)
function time_forecast_number(value,label;positive=false)
    value isa Real && !(value isa Bool) && isfinite(value) &&
        (positive ? value>0 : value>=0) || throw(ArgumentError(label))
    numeric_value=Float64(value)
    isfinite(numeric_value) || throw(ArgumentError(label))
    numeric_value
end

# Fixed-size learning state. Completed durations update the ratio and spread;
# an interrupted duration only says that arrival had not occurred by that point.
time_forecast_model()=Dict{String,Any}("center_ratio"=>1.,
    "spread_ratio"=>TIME_FORECAST_RULES.initial_spread_ratio,
    "lower_bound_ratio"=>0.,"completed"=>0,"censored"=>0)

function time_forecast(seconds;model=nothing,upper=nothing)
    nominal_seconds=max(TIME_FORECAST_RULES.minimum_seconds,
        time_forecast_number(seconds,"invalid nominal duration"))
    center_ratio=model===nothing ? 1. : time_forecast_number(model["center_ratio"],"invalid duration ratio";positive=true)
    spread_ratio=model===nothing ? TIME_FORECAST_RULES.initial_spread_ratio :
        time_forecast_number(model["spread_ratio"],"invalid duration spread")
    lower_bound_ratio=model===nothing ? 0. :
        time_forecast_number(get(model,"lower_bound_ratio",0.),"invalid censored duration bound")
    center_seconds=max(TIME_FORECAST_RULES.minimum_seconds,nominal_seconds*center_ratio)
    nominal_margin=max(TIME_FORECAST_RULES.minimum_margin_seconds,nominal_seconds*spread_ratio)
    upper_seconds=max(center_seconds+nominal_margin,nominal_seconds*lower_bound_ratio)
    upper!==nothing && (upper_seconds=max(upper_seconds,time_forecast_number(upper,"invalid duration upper bound")))
    all(isfinite,(center_seconds,nominal_margin,upper_seconds)) || throw(ArgumentError("duration forecast overflow"))
    # A censored observation widens only the upper side. It is not a completed
    # duration and must not move the center or imply a symmetric early arrival.
    Dict{String,Any}("nominal_seconds"=>nominal_seconds,"center_seconds"=>center_seconds,
        "margin_seconds"=>upper_seconds-center_seconds,
        "lower_seconds"=>max(0.,center_seconds-nominal_margin),"upper_seconds"=>upper_seconds)
end

function time_forecast_residual(forecast,elapsed)
    elapsed_seconds=time_forecast_number(elapsed,"invalid elapsed duration")
    center_seconds=time_forecast_number(forecast["center_seconds"],"invalid forecast center";positive=true)
    upper_seconds=time_forecast_number(forecast["upper_seconds"],"invalid forecast upper bound")
    upper_seconds>=center_seconds || throw(ArgumentError("forecast upper bound below center"))
    max(0.,elapsed_seconds-upper_seconds)/max(TIME_FORECAST_RULES.minimum_seconds,center_seconds)
end

# Call once per terminal receipt; its owner's trial lifecycle owns deduplication.
# The snapshot is read-only, so updating this model cannot revise an active trial.
function time_forecast_learn!(model,forecast,elapsed;completed)
    completed isa Bool || throw(ArgumentError("duration completion flag"))
    elapsed_seconds=time_forecast_number(elapsed,"invalid observed duration")
    nominal_seconds=time_forecast_number(forecast["nominal_seconds"],"invalid frozen nominal duration";positive=true)
    frozen_center=time_forecast_number(forecast["center_seconds"],"invalid frozen duration center";positive=true)
    center_ratio=time_forecast_number(model["center_ratio"],"invalid duration ratio";positive=true)
    spread_ratio=time_forecast_number(model["spread_ratio"],"invalid duration spread")
    lower_bound_ratio=time_forecast_number(get(model,"lower_bound_ratio",0.),"invalid censored duration bound")
    for count_key in ("completed","censored")
        count_value=model[count_key]
        count_value isa Integer && !(count_value isa Bool) && count_value>=0 ||
            throw(ArgumentError("invalid duration observation count"))
        count_value<typemax(Int) || throw(ArgumentError("duration observation count overflow"))
    end
    observed_ratio=max(TIME_FORECAST_RULES.minimum_seconds,elapsed_seconds)/nominal_seconds
    all(isfinite,(observed_ratio,frozen_center/nominal_seconds)) || throw(ArgumentError("duration learning overflow"))
    if completed
        learning_rate=TIME_FORECAST_RULES.learning_rate
        next_center=(1-learning_rate)*center_ratio+learning_rate*observed_ratio
        next_spread=(1-learning_rate)*spread_ratio+
            learning_rate*abs(observed_ratio-frozen_center/nominal_seconds)
        isfinite(next_center) && isfinite(next_spread) && next_center>0 ||
            throw(ArgumentError("duration learning overflow"))
        model["center_ratio"]=next_center;model["spread_ratio"]=next_spread
        # The unresolved bound is provisional, not a permanent forecast floor.
        # A new completed outcome supersedes it without erasing the audit count.
        model["lower_bound_ratio"]=0.
        model["completed"]+=1
    else
        model["lower_bound_ratio"]=max(lower_bound_ratio,elapsed_seconds/nominal_seconds)
        model["censored"]+=1
    end
    true
end
end
