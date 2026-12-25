# Selection is retained until relevant evidence calls for another comparison.
# This helper neither selects an action nor updates H/rewards. Callers supply
# their own scope, forecast and observed evidence; visibility loss is not a reason.
include("time_forecast.jl")
if !isdefined(@__MODULE__, :execution_commitment)
function execution_commitment(key,now,seconds;context=nothing,pressure=0.,forecast=nothing)
    isfinite(seconds) && seconds>=0 || error("invalid execution forecast")
    band=forecast===nothing ? time_forecast(seconds) : copy(forecast)
    D("key"=>key,"started_us"=>now,"review_us"=>now+ceil(Int,max(1.,seconds)*1_000_000),
      "time_forecast"=>band,"reviewed_residual"=>0.,
      "context"=>deepcopy(context),"pressure"=>Float64(pressure))
end
function execution_time_forecast(c)
    # Old checkpoints contain a nominal timestamp only. This is a compatibility
    # forecast, not a new deadline; keep the original start when continuing.
    get!(() -> time_forecast(max(1.,(c["review_us"]-c["started_us"])/1e6)),c,"time_forecast")
end
function execution_reconsidered!(c,now;pressure=c["pressure"],elapsed_seconds=nothing)
    elapsed=elapsed_seconds===nothing ? max(0.,(now-c["started_us"])/1e6) : elapsed_seconds
    c["reviewed_residual"]=time_forecast_residual(execution_time_forecast(c),elapsed)
    c["pressure"]=Float64(pressure)
    c
end
function execution_pressure_increased(previous,pressure,margin)
    change=pressure-previous
    change>0 && change>=margin
end
function execution_review_reason(c,now;key=c===nothing ? nothing : c["key"],
        context=c===nothing ? nothing : c["context"],pressure=c===nothing ? 0. : c["pressure"],
        completed=false,interrupted=false,contradiction=false,elapsed_seconds=nothing,pressure_margin=0.)
    c===nothing && return "unselected"
    completed && return "completed"
    interrupted && return "interrupted"
    key!=c["key"] && return "scope_changed"
    contradiction && return "contradicted"
    context!=c["context"] && return "evidence_changed"
    # Small changes are absorbed, not a new lottery each tick. Crossing the
    # nominal time or the tolerance edge is neither failure nor cancellation.
    execution_pressure_increased(c["pressure"],pressure,pressure_margin) && return "pressure_increased"
    elapsed=elapsed_seconds===nothing ? max(0.,(now-c["started_us"])/1e6) : elapsed_seconds
    residual=time_forecast_residual(execution_time_forecast(c),elapsed)
    residual-get(c,"reviewed_residual",0.)>=TIME_FORECAST_RULES.review_residual_step && return "forecast_residual_changed"
    nothing
end
end
