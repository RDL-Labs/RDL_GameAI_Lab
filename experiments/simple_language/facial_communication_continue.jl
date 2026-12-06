# Prepare a byte-identical continuation of a completed facial/diary LW run.
# Only the final day changes. No source migration, vocabulary grant or RNG draw.
# Execute the copied facial_runner.jl --resume OUTPUT copied-checkpoint afterwards.
using JSON3, Dates
include(isfile(joinpath(@__DIR__,"diary_lw_run.jl")) ?
    joinpath(@__DIR__,"diary_lw_run.jl") : joinpath(@__DIR__,"runner.jl"))

function facial_continue_prepare(base,output,additional_days)
    base=abspath(base);output=abspath(output)
    ispath(output) && error("fresh continuation output required")
    additional_days>0 || error("positive additional days required")
    conditions=deepcopy(diary_run_validate_freeze(base))
    completion=diary_run_read(joinpath(base,"completed.json"))
    completion["completed"]===true || error("completed parent run required")
    start_day=Int(completion["completed_days"]);final_day=start_day+additional_days
    final_day<=180 || error("native runner supports at most 180 total days")
    original=diary_run_read(joinpath(base,"input.json"))
    original["scene"]["facial_communication_repair"]===true || error("parent facial repair must be enabled")
    conditions["teacher_api"]===false || error("this continuation does not enable API")
    input=deepcopy(original);input["config"]["days"]=final_day
    hashes=diary_run_read(joinpath(base,"source_sha256.json"))
    mkpath(output)
    for relative in keys(hashes)
        destination=joinpath(output,relative);mkpath(dirname(destination))
        cp(joinpath(base,relative),destination)
    end
    cp(joinpath(base,"input.json"),joinpath(output,"original_input.json"))
    write(joinpath(output,"input.json"),JSON3.write(input))
    mkpath(joinpath(output,"checkpoints"))
    checkpoint_hashes=Dict{String,String}()
    for day in 1:start_day
        relative="checkpoints/day-"*lpad(day,3,'0')*".jls"
        cp(joinpath(base,relative),joinpath(output,relative))
        checkpoint_hashes[relative]=diary_run_sha(joinpath(base,relative))
        diary_run_sha(joinpath(output,relative))==checkpoint_hashes[relative] || error("checkpoint copy mismatch")
    end
    cp(joinpath(base,"checkpoints/performance.jsonl"),joinpath(output,"checkpoints/performance.jsonl"))
    checkpoint=joinpath(output,"checkpoints/day-"*lpad(start_day,3,'0')*".jls")
    merge!(conditions,Dict("prepared_utc"=>string(Dates.now(Dates.UTC)),"parent_run"=>base,
        "baseline_run"=>base,"base_input"=>joinpath(base,"input.json"),
        "comparison_baseline_input"=>joinpath(base,"input.json"),"reference_run"=>nothing,
        "base_input_sha256"=>diary_run_sha(joinpath(output,"original_input.json")),
        "input_sha256"=>diary_run_sha(joinpath(output,"input.json")),"config"=>input["config"],
        "requested_days"=>final_day,"continued_from_day"=>start_day,"additional_days"=>additional_days,
        "fresh_initial_state"=>false,"resume_checkpoint"=>checkpoint,
        "inherited_checkpoints_sha256"=>checkpoint_hashes,
        "scene_changes"=>Dict(),"config_changes"=>Dict("days"=>Dict("before"=>start_day,"after"=>final_day)),
        "scope"=>"Continue the exact saved actors, body, world, MB, vocabulary and RNG. No repeated initial course. Only final day changes.",
        "timing"=>"Worker/native/wrapper cover additional days plus startup/final writes. Daily history and copied performance rows include inherited days; filter day > continued_from_day for this segment."))
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    cp(@__FILE__,joinpath(output,"continue_prepare.jl"))
    hashes["continue_prepare.jl"]=diary_run_sha(joinpath(output,"continue_prepare.jl"))
    write(joinpath(output,"source_sha256.json"),JSON3.write(hashes))
    diary_run_validate_freeze(output)
    # Native checkpoints serialize Main.BasicLoop and related concrete types;
    # load their original native namespace, not the separate Main.LW module.
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    frozen=@__MODULE__
    ids=Base.invokelatest(getglobal,frozen,:IDS)
    collect(ids)==conditions["actors"] || error("actor roster mismatch")
    identity=deepcopy(input);pop!(identity["config"],"days")
    code=Base.invokelatest(Base.invokelatest(getglobal,frozen,:checkpoint_code_hash))
    saved=Base.invokelatest(Base.invokelatest(getglobal,frozen,:checkpoint_load),checkpoint,identity,code,final_day)
    saved.day==start_day && length(saved.state[:daily])==start_day || error("wrong continuation day")
    report=(passed=true,checked_utc=string(Dates.now(Dates.UTC)),parent_run=base,
        source_head=conditions["source_head"],continued_from_day=start_day,
        additional_days=additional_days,requested_final_day=final_day,actors=collect(ids),
        checkpoint_sha256=diary_run_sha(checkpoint),source_and_identity_verified=true,
        copied_checkpoint_count=length(checkpoint_hashes),rng_and_state_bytes_unchanged=true,
        scene_unchanged=true,api_used=false,training_restarted=false)
    write(joinpath(output,"continuation-preflight.json"),JSON3.write(report))
    println(JSON3.write(report));flush(stdout)
    report
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("usage: facial_communication_continue.jl COMPLETED_RUN NEW_OUTPUT ADDITIONAL_DAYS")
    facial_continue_prepare(ARGS[1],ARGS[2],parse(Int,ARGS[3]))
end
