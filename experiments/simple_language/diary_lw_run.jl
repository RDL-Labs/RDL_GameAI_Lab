# Normal LW diary run. Reuse native_main and its daily checkpoint contract.
# Long Windows runs must use scripts/run_julia_scheduled.ps1.
using JSON3, SHA, Dates, Test

const DIARY_RUN_USAGE = """
diary_lw_run.jl BASE_INPUT FRESH_OUTPUT [DAYS=10]
diary_lw_run.jl --prepare BASE_INPUT FRESH_OUTPUT [DAYS=10]
diary_lw_run.jl --prepare-meeting BASE_INPUT FRESH_OUTPUT [DAYS=10]
diary_lw_run.jl --prepare-composed-meeting BASE_INPUT FRESH_OUTPUT [DAYS=30]
diary_lw_run.jl --run-prepared OUTPUT
diary_lw_run.jl --resume OUTPUT CHECKPOINT
diary_lw_run.jl --verify OUTPUT [REFERENCE_RUN]

Only config.days, scene.symbol_diary and scene.symbol_diary_naming change.
--prepare-meeting additionally enables the API teacher every 3 days (2 topics/owner).
--prepare-composed-meeting also enables configured action/stage vocabulary and observer API minutes.
--prepare freezes code, input and analysis without running the simulation.
--run-prepared and --resume verify those frozen bytes before execution.
"""

diary_run_read(path) = JSON3.read(read(path,String),Dict{String,Any})
diary_run_sha(path) = bytes2hex(sha256(read(path)))

# An input file is not itself a completed comparison run. Temporary/custom
# inputs can live beside unrelated runs (or no run at all); do not label their
# parent directory as a source of timing and behavior results.
function diary_run_reference_for_input(input_path)
    input=abspath(input_path)
    basename(input)=="input.json" || return nothing
    isfile(input) && isfile(joinpath(dirname(input),"run/result.json")) || return nothing
    dirname(input)
end

function diary_run_prepare(input_path, output, days;teacher_api=false,combinations=false,minutes=false)
    ispath(output) && error("fresh output required: $output")
    0 < days <= 180 || error("supported day range is 1..180")
    repo=normpath(joinpath(@__DIR__,"../.."))
    original=diary_run_read(input_path)
    (combinations || minutes) && !teacher_api && error("composition/minutes require explicit teacher API mode")
    input=deepcopy(original); scene=input["scene"]
    actors=String.(scene["experimental_actor_ids"])
    length(unique(actors))==length(actors)==4 || error("four unique actors required")
    for key in ("positions","reserve","initial_inventory","initial_inventory_kinds","initial_personal_stock")
        length(scene[key])==4 || error("actor input mismatch: $key")
    end
    get(get(scene,"wildlife",Dict()),"enabled",false) && error("human-only input required")
    get(scene,"symbol_mb_language",false) === true || error("owner symbol MB required")
    get(scene,"macronutrient_body",false) === true || error("current body model required")
    # An API-bearing scene requires a different harness; this one never enables it.
    any(startswith(String(key),"api_") && !(value in (nothing,false,"off"))
        for (key,value) in scene) && error("API-free input required")
    input["config"]["days"]=days
    scene["symbol_diary"]=true
    scene["symbol_diary_naming"]=true
    if teacher_api
        get(scene,"configured_processing_teaching",false)===true || error("meeting requires existing teacher")
        scene["symbol_diary_teacher_api"]=true
        scene["symbol_diary_meeting_period_days"]=3
        scene["symbol_diary_meeting_topics_per_actor"]=2
        scene["symbol_diary_teacher_model"]="gpt-4.1-2025-04-14"
    elseif get(scene,"symbol_diary_teacher_api",false)
        error("use --prepare-meeting to explicitly authorize teacher API")
    end
    for (flag,enabled) in (("symbol_diary_combinations",combinations),("symbol_diary_teacher_minutes",minutes))
        if enabled
            scene[flag]=true
        elseif get(scene,flag,false)
            error("use --prepare-composed-meeting for composition/minutes input")
        end
    end
    source=joinpath(output,"source")
    mkpath(joinpath(source,"integrations"))
    cp(joinpath(repo,"src"),joinpath(source,"src"))
    cp(joinpath(repo,"integrations/lightweight_julia"),joinpath(source,"integrations/lightweight_julia"))
    write(joinpath(source,"src/data/lw_actor_ids.jl"),
        "# Frozen experimental roster.\nconst IDS="*repr(Tuple(actors))*"\n")
    for file in ("Project.toml","Manifest.toml")
        isfile(joinpath(repo,file)) && cp(joinpath(repo,file),joinpath(source,file))
    end
    cp(@__FILE__,joinpath(output,"runner.jl"))
    cp(joinpath(@__DIR__,"diary_lw_analyze.jl"),joinpath(output,"analyze.jl"))
    write(joinpath(output,"input.json"),JSON3.write(input))
    cp(input_path,joinpath(output,"original_input.json"))
    frozen_files=sort!([joinpath(directory,file) for (directory,_,files) in walkdir(source) for file in files])
    append!(frozen_files,[joinpath(output,"runner.jl"),joinpath(output,"analyze.jl")])
    hashes=Dict(replace(relpath(file,output),'\\'=>'/')=>diary_run_sha(file) for file in frozen_files)
    write(joinpath(output,"source_sha256.json"),JSON3.write(hashes))
    source_head=try readchomp(`git -C $repo rev-parse HEAD`) catch; nothing end
    conditions=Dict("source_head"=>source_head,"prepared_utc"=>string(Dates.now(Dates.UTC)),
        "julia"=>string(VERSION),"requested_days"=>days,"actors"=>actors,
        "base_input"=>abspath(input_path),"base_input_sha256"=>diary_run_sha(input_path),
        "input_sha256"=>diary_run_sha(joinpath(output,"input.json")),
        "comparison_baseline_input"=>abspath(input_path),
        "reference_run"=>diary_run_reference_for_input(input_path),"config"=>input["config"],
        "config_changes"=>Dict("days"=>Dict("before"=>original["config"]["days"],"after"=>days)),
        "scene_changes"=>Dict{String,Any}(key=>Dict{String,Any}("before"=>get(original["scene"],key,nothing),"after"=>true)
            for key in ("symbol_diary","symbol_diary_naming")),
        "fixed_settings"=>Dict{String,Any}(key=>value for (key,value) in scene if startswith(key,"configured_") || key in
            ("symbol_diary","symbol_diary_naming","symbol_starter_vocabulary","symbol_requested_meeting",
             "symbol_meeting","symbol_consensus_meeting","sleep_external_gate","collapse_cognition_gate",
             "personal_houses","food_security_provision","post_return_idle")),
        "teacher_api"=>teacher_api,
        "teacher_combinations"=>combinations,"teacher_minutes"=>minutes,
        "scope"=>teacher_api ? "fresh four-human LW; API teacher naming proposals; fixed virtual day-end classroom every 3 days, 2 topics/owner; no API-controlled actors" : "fresh four-human normal LW; retained owner memories; no LLM/API; baseline life, teaching, food, language and sleep settings retained",
        "diary_rule"=>"temporary configured day-end readout and opt-in names for unnamed remembered owner MBs; no invented experiences or automatic group agreement",
        "timing"=>"native call includes compilation and daily checkpoints, excludes final result JSON; wrapper includes final writes; daily timings use checkpoints/performance.jsonl")
    if teacher_api
        for key in ("symbol_diary_teacher_api","symbol_diary_meeting_period_days","symbol_diary_meeting_topics_per_actor","symbol_diary_teacher_model")
            conditions["scene_changes"][key]=Dict("before"=>get(original["scene"],key,nothing),"after"=>scene[key])
            conditions["fixed_settings"][key]=scene[key]
        end
    end
    for flag in ("symbol_diary_combinations","symbol_diary_teacher_minutes")
        if get(scene,flag,false)
            conditions["scene_changes"][flag]=Dict("before"=>get(original["scene"],flag,nothing),"after"=>scene[flag])
            conditions["fixed_settings"][flag]=scene[flag]
        end
    end
    if combinations
        conditions["composition_rule"]="configured initial action/stage concepts and words; owner-retained episode evidence only; one composed owner category per action/outcome; no meaning invention by API"
    end
    minutes && (conditions["minutes_rule"]="observer-only API summary after actual meeting; public proposals and confirmations only; no feedback into owner MBs, H or RNG")
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    println(JSON3.write(conditions));flush(stdout)
    output
end

function diary_run_validate_freeze(output)
    conditions=diary_run_read(joinpath(output,"conditions.json"))
    conditions["julia"]==string(VERSION) || error("frozen Julia version mismatch")
    diary_run_sha(joinpath(output,"input.json"))==conditions["input_sha256"] || error("frozen input changed")
    diary_run_sha(joinpath(output,"original_input.json"))==conditions["base_input_sha256"] || error("original input changed")
    for (file,expected) in diary_run_read(joinpath(output,"source_sha256.json"))
        diary_run_sha(joinpath(output,file))==expected || error("frozen source changed: $file")
    end
    conditions
end

function diary_run_verify(output;reference=nothing)
    conditions=diary_run_validate_freeze(output)
    input=diary_run_read(joinpath(output,"input.json"))
    result=diary_run_read(joinpath(output,"run/result.json"))
    days=conditions["requested_days"];actors=String.(conditions["actors"])
    @testset "normal LW diary run completion and owner records" begin
        @test length(result["daily"])==days
        @test result["ended_us"]==days*input["clock"]["day_us"]
        @test Set(keys(result["final_agents"]))==Set(actors)
        for actor in actors
            digestion=result["digestion"][actor]
            @test abs(digestion["energy_residual"]) < 1e-6
            @test isfinite(digestion["macronutrients"]["energy"])
        end
        for (day_number,day) in enumerate(result["daily"])
            @test Set(keys(day["symbol_diary"]))==Set(actors)
            @test isfile(joinpath(output,"checkpoints/day-"*lpad(day_number,3,'0')*".jls"))
            for actor in actors
                diary=day["symbol_diary"][actor]
                @test diary["owner"]==actor
                @test diary["start_us"]==(day_number-1)*input["clock"]["day_us"]
                @test diary["end_us"]==day_number*input["clock"]["day_us"]
                @test diary["naming_enabled"]===true
                @test diary["experience_learning_applied"]===false
                @test all(word in diary["available_vocabulary"] for word in split(diary["text"]))
            end
        end
    end
    if !isdefined(@__MODULE__,:DiaryLWAnalysis)
        include(joinpath(output,"analyze.jl"))
    end
    # Input provenance is distinct from a completed run used for time/behavior
    # comparison. comparison_baseline_input must never be passed to collect_run.
    baseline=reference===nothing ? get(conditions,"reference_run",nothing) : abspath(reference)
    analysis_module=Base.invokelatest(getglobal,@__MODULE__,:DiaryLWAnalysis)
    report=Base.invokelatest(Base.invokelatest(getglobal,analysis_module,:analyze_run),output;reference=baseline)
    if get(conditions,"teacher_api",false)
        meetings=[day["symbol_diary_meeting"] for day in result["daily"] if haskey(day,"symbol_diary_meeting")]
        @testset "teacher meeting schedule and original diaries" begin
            @test [meeting["day"] for meeting in meetings]==collect(3:3:days)
            @test all(haskey(diary,"text") && haskey(diary,"entries") for day in result["daily"] for diary in values(day["symbol_diary"]))
            if get(conditions,"teacher_minutes",false)
                for meeting in meetings
                    @test haskey(meeting,"teacher_minutes")
                    minutes=meeting["teacher_minutes"]
                    @test minutes["status"] in ("validated","unavailable","no_topics")
                    if minutes["status"]=="validated"
                        @test isfile(joinpath(minutes["output_dir"],"minutes.md"))
                    end
                end
            end
        end
    end
    write(joinpath(output,"verified.json"),JSON3.write((verified=true,days=days,
        diary_count=report["diary_count"],verified_utc=string(Dates.now(Dates.UTC)))))
    report
end

function diary_run_execute(output;checkpoint=nothing)
    conditions=diary_run_validate_freeze(output)
    isfile(joinpath(output,"completed.json")) && error("run already completed")
    checkpoint===nothing && isdir(joinpath(output,"checkpoints")) && error("use --resume for an existing checkpoint run")
    if get(conditions,"teacher_api",false)
        if isempty(get(ENV,"OPENAI_API_KEY",""))
            # Capture directly into the child process; never serialize or print credentials.
            ENV["OPENAI_API_KEY"]=strip(read(`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String))
        end
        isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher API credential unavailable")
        ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"]=joinpath(output,"teacher_api")
        mkpath(ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"])
    end
    started=string(Dates.now(Dates.UTC))
    write(joinpath(output,checkpoint===nothing ? "started.json" : "resumed.json"),JSON3.write((
        started_utc=started,threads=Threads.nthreads(),checkpoint=checkpoint)))
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    Tuple(String.(conditions["actors"]))==Base.invokelatest(getglobal,@__MODULE__,:IDS) || error("frozen roster is not connected")
    arguments=[joinpath(output,"run"),"--spec",joinpath(output,"input.json"),
        "--checkpoint-dir",joinpath(output,"checkpoints")]
    checkpoint===nothing || append!(arguments,["--resume-from",abspath(checkpoint)])
    timing=@timed Base.invokelatest(Base.invokelatest(getglobal,@__MODULE__,:native_main),arguments)
    report=diary_run_verify(output)
    summary=diary_run_read(joinpath(output,"run/summary.json"))
    write(joinpath(output,"completed.json"),JSON3.write((completed=true,
        requested_days=conditions["requested_days"],completed_days=report["days"],diary_count=report["diary_count"],
        started_utc=started,ended_utc=string(Dates.now(Dates.UTC)),resumed_from=checkpoint,
        wrapper_seconds=timing.time,wrapper_allocated_bytes=timing.bytes,wrapper_gc_seconds=timing.gctime,
        measurement=get(summary,"measurement",nothing))))
    println("Completed normal LW diary run: ",output);flush(stdout)
end

function diary_run_main(arguments)
    isempty(arguments) && error(DIARY_RUN_USAGE)
    arguments[1] in ("--help","-h") && (println(DIARY_RUN_USAGE);return)
    mode=startswith(arguments[1],"--") ? popfirst!(arguments) : "--fresh"
    if mode in ("--prepare","--prepare-meeting","--prepare-composed-meeting","--fresh")
        length(arguments) in (2,3) || error(DIARY_RUN_USAGE)
        output=abspath(arguments[2])
        composed=mode=="--prepare-composed-meeting"
        diary_run_prepare(abspath(arguments[1]),output,length(arguments)==3 ? parse(Int,arguments[3]) : composed ? 30 : 10;
            teacher_api=mode in ("--prepare-meeting","--prepare-composed-meeting"),combinations=composed,minutes=composed)
        mode=="--fresh" && diary_run_execute(output)
    elseif mode=="--run-prepared"
        length(arguments)==1 || error(DIARY_RUN_USAGE)
        diary_run_execute(abspath(arguments[1]))
    elseif mode=="--resume"
        length(arguments)==2 || error(DIARY_RUN_USAGE)
        diary_run_execute(abspath(arguments[1]);checkpoint=abspath(arguments[2]))
    elseif mode=="--verify"
        length(arguments) in (1,2) || error(DIARY_RUN_USAGE)
        diary_run_verify(abspath(arguments[1]);reference=length(arguments)==2 ? arguments[2] : nothing)
    else
        error(DIARY_RUN_USAGE)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    diary_run_main(copy(ARGS))
end
