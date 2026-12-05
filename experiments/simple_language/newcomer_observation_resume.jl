# Repair continuation: preserve the interrupted run and its exact day-end state.
# Only the declared agreement-membership files change in a new frozen source.
using JSON3, SHA, Serialization, Dates, Test
include(joinpath(@__DIR__,"diary_lw_run.jl"))
include(joinpath(@__DIR__,"newcomer_checkpoint_join.jl"))
const NEWCOMER_RESUME_CONTEXT=Ref{Any}(nothing)

function newcomer_resume_source_hash(root)
    files=sort([joinpath(d,f) for (d,_,fs) in walkdir(root) for f in fs if endswith(f,".jl")])
    bytes2hex(sha256(join([relpath(f,root)*":"*diary_run_sha(f) for f in files],"\n")))
end

function newcomer_resume_prepare(base,output,restored_day)
    ispath(output) && error("fresh repair output required")
    conditions=diary_run_validate_freeze(base)
    checkpoint=joinpath(base,"checkpoints/day-"*lpad(restored_day,3,'0')*".jls")
    isfile(checkpoint) || error("missing source checkpoint")
    restored_day<conditions["requested_days"] || error("no remaining days")
    mkpath(output);cp(joinpath(base,"source"),joinpath(output,"source"))
    repo=normpath(joinpath(@__DIR__,"../.."))
    changed_files=("src/lw/configured_paths/symbol_name_agreement.jl",
        "src/lw/configured_paths/symbol_diary_meeting.jl")
    for file in changed_files
        cp(joinpath(repo,file),joinpath(output,"source",file);force=true)
    end
    for file in ("input.json","original_input.json")
        cp(joinpath(base,file),joinpath(output,file))
    end
    for file in ("diary_lw_run.jl","newcomer_checkpoint_join.jl","analyze_newcomer_observation_run.jl")
        cp(joinpath(@__DIR__,file),joinpath(output,file))
    end
    cp(@__FILE__,joinpath(output,"resume.jl"))
    # All historical API outputs remain in the old run. The failed day is replayed
    # from the last completed checkpoint; it is not claimed to be identical API output.
    conditions["continuation_of"]=base
    conditions["restored_day"]=restored_day
    conditions["remaining_days"]=conditions["requested_days"]-restored_day
    conditions["resume_checkpoint"]=checkpoint
    conditions["resume_checkpoint_sha256"]=diary_run_sha(checkpoint)
    conditions["resume_source_hash"]=newcomer_resume_source_hash(joinpath(base,"source/src"))
    conditions["repair_files"]=collect(changed_files)
    conditions["repair_head"]=readchomp(`git -C $repo rev-parse HEAD`)
    conditions["repair_prepared_utc"]=string(Dates.now(Dates.UTC))
    conditions["repair_scope"]="Resume exact day-end graph; only explicitly permitted additive classroom membership changes; no new actor, no new supplies, no fabricated agreement or vocabulary."
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    frozen=[joinpath(d,f) for (d,_,fs) in walkdir(joinpath(output,"source")) for f in fs]
    append!(frozen,[joinpath(output,file) for file in ("resume.jl","diary_lw_run.jl",
        "newcomer_checkpoint_join.jl","analyze_newcomer_observation_run.jl")])
    write(joinpath(output,"source_sha256.json"),JSON3.write(Dict(
        replace(relpath(file,output),'\\'=>'/')=>diary_run_sha(file) for file in frozen)))
    println("Prepared repair continuation: $output")
end

# The original newcomer experiment has these hooks in its frozen day.jl.
# Joining is already complete; every subsequent load uses strict validation.
function newcomer_load_checkpoint(path,identity,code,days,fresh;kwargs...)
    conditions=NEWCOMER_RESUME_CONTEXT[]
    conditions===nothing && error("missing explicit repair context")
    abspath(path)==abspath(conditions["resume_checkpoint"]) || error("unexpected repair checkpoint")
    diary_run_sha(path)==conditions["resume_checkpoint_sha256"] || error("original checkpoint changed")
    # Validate against the declared OLD source; read the exact original bytes
    # once, just like an ordinary resume. No reserialization/reordering of Dicts.
    checkpoint_load(path,identity,conditions["resume_source_hash"],days)
end
newcomer_preflight_stop!(args...)=nothing

function newcomer_resume_validate(output)
    conditions=diary_run_validate_freeze(output)
    isfile(joinpath(output,"resume-validated.json")) && error("repair already validated")
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    input=diary_run_read(joinpath(output,"input.json"));pop!(input["config"],"days")
    checkpoint=conditions["resume_checkpoint"]
    diary_run_sha(checkpoint)==conditions["resume_checkpoint_sha256"] || error("source checkpoint changed")
    prior=Base.invokelatest(deserialize,checkpoint)
    @test prior.format=="lw-daily-v1"
    @test prior.julia==string(VERSION)
    @test prior.identity==input
    @test prior.code==conditions["resume_source_hash"]
    @test prior.day==conditions["restored_day"]
    @test Set(keys(prior.state))==Set(Base.invokelatest(getglobal,Main,:LW_CHECKPOINT_FIELDS))
    @test Set(keys(prior.state[:w].positions))==Set(conditions["actors"])
    before=newcomer_digest(prior.state)
    aliases=Base.invokelatest(newcomer_aliases,prior.state,conditions["actors"])
    code=Base.invokelatest(Base.invokelatest(getglobal,Main,:checkpoint_code_hash))
    @test before==newcomer_digest(prior.state)
    @test diary_run_sha(checkpoint)==conditions["resume_checkpoint_sha256"]
    write(joinpath(output,"resume-validated.json"),JSON3.write((verified=true,
        restored_day=prior.day,checkpoint,checkpoint_sha256=diary_run_sha(checkpoint),
        state_digest=before,state_unchanged=true,aliases,original_code=prior.code,new_code=code,
        loading="exact original checkpoint; explicit old-source validation; no reserialization")))
    println("Original repair checkpoint verified; no actor/resource/history/RNG changes.")
end

function newcomer_resume_run(output)
    conditions=diary_run_validate_freeze(output)
    NEWCOMER_RESUME_CONTEXT[]=conditions
    ready=diary_run_read(joinpath(output,"resume-validated.json"))
    ready["verified"] && diary_run_sha(ready["checkpoint"])==ready["checkpoint_sha256"] || error("repair checkpoint changed")
    ispath(joinpath(output,"run")) && error("fresh run output required")
    if conditions["teacher_api"]
        isempty(get(ENV,"OPENAI_API_KEY","")) && (ENV["OPENAI_API_KEY"]=strip(read(
            `powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String)))
        isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher API credential unavailable")
        ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"]=joinpath(output,"teacher_api")
        mkpath(ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"])
    end
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    started=string(Dates.now(Dates.UTC))
    write(joinpath(output,"started.json"),JSON3.write((started_utc=started,
        threads=Threads.nthreads(),restored_day=conditions["restored_day"],checkpoint=ready["checkpoint"])))
    arguments=[joinpath(output,"run"),"--spec",joinpath(output,"input.json"),
        "--checkpoint-dir",joinpath(output,"checkpoints"),"--resume-from",ready["checkpoint"]]
    timing=@timed Base.invokelatest(Base.invokelatest(getglobal,Main,:native_main),arguments)
    result=diary_run_read(joinpath(output,"run/result.json"))
    @test length(result["daily"])==conditions["requested_days"]
    @test Set(keys(result["final_agents"]))==Set(conditions["actors"])
    @test all(!haskey(day["physical"],"npc_e") for day in result["daily"][1:conditions["join_day"]])
    @test all(haskey(day["physical"],"npc_e") for day in result["daily"][conditions["join_day"]+1:end])
    @test all(isfile(joinpath(output,"checkpoints/day-"*lpad(day,3,'0')*".jls"))
        for day in conditions["restored_day"]+1:conditions["requested_days"])
    summary=diary_run_read(joinpath(output,"run/summary.json"))
    write(joinpath(output,"completed.json"),JSON3.write((completed=true,
        completed_days=length(result["daily"]),requested_days=conditions["requested_days"],
        additional_days=conditions["additional_days"],restored_day=conditions["restored_day"],
        started_utc=started,ended_utc=string(Dates.now(Dates.UTC)),
        wrapper_seconds=timing.time,wrapper_allocated_bytes=timing.bytes,wrapper_gc_seconds=timing.gctime,
        measurement=get(summary,"measurement",nothing))))
    include(joinpath(output,"analyze_newcomer_observation_run.jl"))
    analysis=Base.invokelatest(getglobal,Main,:NewcomerObservationAnalysis)
    Base.invokelatest(Base.invokelatest(getglobal,analysis,:main),[output])
    println("Completed repair continuation: $output");flush(stdout)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("--prepare BASE OUTPUT DAY | --validate OUTPUT | --run OUTPUT")
    if ARGS[1]=="--prepare"
        length(ARGS)==4 || error("prepare arguments")
        newcomer_resume_prepare(abspath(ARGS[2]),abspath(ARGS[3]),parse(Int,ARGS[4]))
    elseif ARGS[1]=="--validate"
        newcomer_resume_validate(abspath(ARGS[2]))
    elseif ARGS[1]=="--run"
        newcomer_resume_run(abspath(ARGS[2]))
    else
        error("unknown mode")
    end
end
