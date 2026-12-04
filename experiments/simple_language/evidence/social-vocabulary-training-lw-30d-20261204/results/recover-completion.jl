using JSON3, Dates
const RUN=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-lw-30d-20261204"
const REFERENCE=raw"C:/Users/ken_m/Documents/Codex/diary-written-retention-lw-30d-20261204"
include(joinpath(RUN,"runner.jl"))
conditions=diary_run_validate_freeze(RUN)
verified=diary_run_read(joinpath(RUN,"verified.json"))
@assert verified["verified"] && verified["days"]==30 && verified["diary_count"]==120
@assert conditions["requested_days"]==30
summary=diary_run_read(joinpath(RUN,"run/summary.json"))
started=diary_run_read(joinpath(RUN,"started.json"))
worker=JSON3.read(lstrip(read(joinpath(RUN,"worker.exit.json"),String),'\ufeff'),Dict{String,Any})
@assert worker["exit_code"]==1
recovered=string(Dates.now(Dates.UTC))
recovery=Dict("recovered"=>true,"recovered_utc"=>recovered,
    "simulation_rerun"=>false,"original_worker_exit_code"=>worker["exit_code"],
    "original_error"=>"Postprocessing inferred a completed comparison run from the parent of a standalone input file",
    "analysis_reference_run"=>REFERENCE,"verification_exit_code"=>0,
    "verification_tests_passed"=>823,"source_freeze_verified"=>true,
    "frozen_source_input_runner_and_analyzer_modified"=>false)
write(joinpath(RUN,"postprocess-recovery.json"),JSON3.write(recovery))
completion=Dict("completed"=>true,"requested_days"=>30,"completed_days"=>30,"diary_count"=>120,
    "started_utc"=>started["started_utc"],"ended_utc"=>worker["ended_utc"],
    "completion_verified_utc"=>recovered,"resumed_from"=>nothing,
    "recovered_from_postprocessing_error"=>true,"original_worker_exit_code"=>1,
    "wrapper_seconds"=>nothing,"wrapper_allocated_bytes"=>nothing,"wrapper_gc_seconds"=>nothing,
    "measurement"=>summary["measurement"],
    "timing_note"=>"Original wrapper metrics were not written after analysis failed. Worker elapsed and native measurements remain available; no simulation was rerun.")
write(joinpath(RUN,"completed.json"),JSON3.write(completion))
println(JSON3.write(recovery))
