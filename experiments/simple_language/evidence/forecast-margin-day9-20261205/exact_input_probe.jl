# Same captured D input, one implementation per process. This isolates candidate
# evaluation/feedback; it does not execute the world, the body, or a full day.
# julia --project=. exact_input_probe.jl SOURCE BASELINE_CAPTURE_DIR OUTPUT_JSON
using JSON3, Serialization, Random, SHA
length(ARGS)==3 || error("usage: exact_input_probe.jl SOURCE BASELINE_CAPTURE_DIR OUTPUT_JSON")
probe_source=abspath(ARGS[1]);probe_capture=abspath(ARGS[2]);probe_output=abspath(ARGS[3])
ispath(probe_output) && error("fresh output required")
include(joinpath(probe_source,"integrations","lightweight_julia","native.jl"))
probe_tmp=probe_output*".captures";mkpath(probe_tmp)
isdefined(@__MODULE__,:FORECAST_CAPTURE_DIR) && (FORECAST_CAPTURE_DIR[]=probe_tmp)
probe_day_start=138240000000
probe_snapshot(second)=deserialize(joinpath(probe_capture,"acquisition-input-"*string(probe_day_start+second*1_000_000)*".jls"))
probe_json(value)=JSON3.read(JSON3.write(value))
probe_rng_hash(rng)=begin
    buffer=IOBuffer();serialize(buffer,rng);bytes2hex(sha256(take!(buffer)))
end
function probe_state(map,loop)
    acquisition=map["acquisition"]
    choice=get(acquisition,"choice",nothing)
    Dict("choice"=>deepcopy(choice),"active"=>deepcopy(get(acquisition,"active",nothing)),
        "record"=>isempty(acquisition["records"]) ? nothing : deepcopy(last(acquisition["records"])),
        "trials"=>deepcopy(acquisition["trials"]),"sites"=>deepcopy(acquisition["sites"]),
        "time_models"=>deepcopy(get(acquisition,"time_models",nothing)),"rng_next"=>rand(copy(loop.rng)),
        "rng_sha256"=>probe_rng_hash(loop.rng))
end
probe_report=Dict{String,Any}("source"=>probe_source,"capture"=>probe_capture,
    "scope"=>"Exact call snapshots plus isolated acquisition-feedback replay; no world/body/geometry execution. Feedback replay uses the 2867s captured start and the actual 2879s visible observation at the next comparison. Elapsed feedback is 12 one-second operations with zero energy so only time response is isolated. It is not proof of eventual pickup.")
probe_independent=Any[]
for second in (2867,2879,2891)
    captured=probe_snapshot(second)
    before=probe_state(captured.map,captured.loop)
    result=acquisition_targets!(captured.map,captured.visible,captured.loop,captured.now;captured.kwargs...)
    push!(probe_independent,Dict("second"=>second,"before"=>before,"after"=>probe_state(captured.map,captured.loop),"targets"=>result))
end
probe_report["independent_exact_calls"]=probe_independent
probe_start=probe_snapshot(2867)
probe_next=probe_snapshot(2879)
probe_initial_targets=acquisition_targets!(probe_start.map,probe_start.visible,probe_start.loop,probe_start.now;probe_start.kwargs...)
probe_initial=probe_state(probe_start.map,probe_start.loop)
probe_feedback=Any[]
for operation in 1:12
    choice=probe_start.map["acquisition"]["choice"]
    choice===nothing && error("missing selected candidate")
    method=choice["technique"];site=get(choice,"ref",nothing)
    seconds=get(choice,"acquire_seconds",choice["seconds"])
    acquisition_result!(probe_start.map,method,site,seconds,1.,false;
        sensitivity=1.,now=probe_start.now+(operation-1)*1_000_000,energy=0.)
    active=probe_start.map["acquisition"]["active"]
    push!(probe_feedback,Dict("operation"=>operation,"active"=>deepcopy(active),
        "site"=>deepcopy(probe_start.map["acquisition"]["sites"][active["key"]])))
end
probe_before_review=probe_state(probe_start.map,probe_start.loop)
probe_retained_targets=acquisition_targets!(probe_start.map,probe_next.visible,probe_start.loop,probe_next.now;probe_next.kwargs...)
probe_report["twelve_operation_replay"]=Dict("initial"=>probe_initial,"initial_targets"=>probe_initial_targets,
    "feedback"=>probe_feedback,"before_review"=>probe_before_review,
    "after_review"=>probe_state(probe_start.map,probe_start.loop),"targets"=>probe_retained_targets)
probe_new_decision=probe_report["twelve_operation_replay"]["after_review"]["record"]["us"]==probe_next.now
probe_report["twelve_operation_replay"]["new_decision_at12"]=probe_new_decision
write(probe_output,JSON3.write(probe_report))
println(JSON3.write(Dict("output"=>probe_output,
    "initial_choice"=>probe_initial["choice"]["method"],
    "after12_choice"=>probe_report["twelve_operation_replay"]["after_review"]["choice"]["method"],
    "after12_H"=>probe_before_review["active"]["H"],
    "new_decision_at12"=>probe_new_decision,
    "review_reason"=>probe_new_decision ? probe_report["twelve_operation_replay"]["after_review"]["record"]["review_reason"] : nothing)))
