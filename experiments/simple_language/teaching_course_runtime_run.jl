# Reproducible normal LW initial teaching/role-swap run, not the local classroom.
# Explicit experiment settings: authored training order/timetable; standard life
# clock, probabilistic teaching, no vocabulary grants and no API calls.
# Windows background execution uses scripts/run_julia_scheduled.ps1.
using JSON3, Dates
include(isfile(joinpath(@__DIR__,"diary_lw_run.jl")) ?
    joinpath(@__DIR__,"diary_lw_run.jl") : joinpath(@__DIR__,"runner.jl"))

const TEACHING_RUNTIME_FLAGS=Dict(
    "social_teaching_course"=>true,
    "negotiation_observation_learning"=>true,
    "symbol_diary_teacher_api"=>false,
    "symbol_diary_teacher_minutes"=>false,
    # Current LW explicitly requires the API teacher for this composition course.
    # Disable its initial action/stage vocabulary together with that API course.
    "symbol_diary_combinations"=>false)

function teaching_runtime_prepare(base,output,days=10;additional_scene=Dict{String,Any}())
    base=abspath(base);output=abspath(output)
    isfile(joinpath(base,"completed.json")) || error("completed reference run required")
    original=diary_run_read(joinpath(base,"input.json"))
    get(original["scene"],"social_vocabulary_training",false)===true || error("initial vocabulary training required")
    original["scene"]["social_vocabulary_training_days"]==5 || error("expected five-day initial course")
    original["scene"]["experimental_actor_ids"]==["npc_a","npc_b","npc_c","npc_d"] || error("expected initial ABCD roster")
    days>=5 || error("run must cover the five-day course")
    prepared=deepcopy(original)
    for (key,value) in TEACHING_RUNTIME_FLAGS
        prepared["scene"][key]=value
    end
    for (key,value) in additional_scene
        prepared["scene"][String(key)]=value
    end
    # The generic diary harness refuses inherited API settings unless explicitly
    # requested. Supply an API-free preparation input, then retain the REAL prior
    # input as provenance in the new run. Nothing in the completed run is edited.
    mktempdir() do directory
        preparation_input=joinpath(directory,"input.json")
        write(preparation_input,JSON3.write(prepared))
        diary_run_prepare(preparation_input,output,days)
    end
    input=diary_run_read(joinpath(output,"input.json"))
    expected=deepcopy(prepared);expected["config"]["days"]=days
    input==expected || error("unexpected preparation changes")
    cp(joinpath(base,"input.json"),joinpath(output,"original_input.json");force=true)
    conditions=diary_run_read(joinpath(output,"conditions.json"))
    conditions["base_input"]=joinpath(base,"input.json")
    conditions["base_input_sha256"]=diary_run_sha(joinpath(base,"input.json"))
    conditions["comparison_baseline_input"]=joinpath(base,"input.json")
    # Different requested durations are not a matched speed comparison.
    conditions["reference_run"]=nothing
    conditions["baseline_run"]=base
    conditions["config_changes"]=Dict("days"=>Dict("before"=>original["config"]["days"],"after"=>days))
    conditions["scene_changes"]=Dict(key=>Dict("before"=>get(original["scene"],key,nothing),"after"=>value)
        for (key,value) in input["scene"] if get(original["scene"],key,nothing)!=value)
    conditions["teacher_api"]=false
    conditions["teacher_combinations"]=false
    conditions["teacher_minutes"]=false
    conditions["fresh_initial_state"]=true
    conditions["checkpoint_interval_days"]=1
    conditions["normal_day_us"]=input["clock"]["day_us"]
    for (key,value) in TEACHING_RUNTIME_FLAGS
        conditions["fixed_settings"][key]=value
    end
    for key in ("social_vocabulary_training","social_vocabulary_training_days","social_vocabulary_camp_name")
        conditions["fixed_settings"][key]=input["scene"][key]
    end
    conditions["scope"]="Fresh initial ABCD normal LW, five-day observed course and teacher/learner role swap, followed by normal living. No newcomer, no carried MB, no API. Same world and body/resource input as reference except listed scene flags and duration."
    conditions["training_rule"]="Configured teacher timetable and actor order A/B/C/D. Initial public robot lesson for A; subsequent learners use the shared unknown-reaction teaching path. Teach/hold stays probabilistic. No repeated draw after a hold in the same daily topic episode; later scheduled review is a new opportunity."
    conditions["api_difference"]="Prior reference had API naming meetings/minutes and their action/stage composition course enabled. All three are explicitly OFF here; ordinary own-memory diary and naming remain ON."
    conditions["analysis_targets"]=["daily teacher/learner course episodes, observed learning, fresh use and role swap",
        "teach versus hold, missing sensory/participation opportunities, no forced acquisition",
        "normal negotiation speech/hearing and trade outcomes after training",
        "body/activity and daily wall time including daily checkpoint costs"]
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    cp(@__FILE__,joinpath(output,"teaching_runner.jl"))
    cp(joinpath(@__DIR__,"analyze_negotiation_language_run.jl"),joinpath(output,"negotiation_analyze.jl"))
    hashes=diary_run_read(joinpath(output,"source_sha256.json"))
    hashes["teaching_runner.jl"]=diary_run_sha(joinpath(output,"teaching_runner.jl"))
    hashes["negotiation_analyze.jl"]=diary_run_sha(joinpath(output,"negotiation_analyze.jl"))
    write(joinpath(output,"source_sha256.json"),JSON3.write(hashes))
    teaching_runtime_preflight(output)
end

function teaching_runtime_preflight(output)
    output=abspath(output)
    isfile(joinpath(output,"started.json")) && error("run has already started")
    conditions=diary_run_validate_freeze(output)
    input=diary_run_read(joinpath(output,"input.json"))
    all(get(input["scene"],key,nothing)==value for (key,value) in TEACHING_RUNTIME_FLAGS) || error("teaching runtime flags changed")
    @assert conditions["teacher_api"]===false
    @assert input["scene"]["social_vocabulary_training"]===true
    @assert input["scene"]["social_vocabulary_training_days"]==5
    include(joinpath(output,"source/src/lw/LW.jl"))
    frozen_lw=Base.invokelatest(getglobal,@__MODULE__,:LW)
    frozen_ids=Base.invokelatest(getglobal,frozen_lw,:IDS)
    @assert collect(frozen_ids)==["npc_a","npc_b","npc_c","npc_d"]
    @assert isdefined(frozen_lw,:configured_teaching_course_step!)
    @assert isdefined(frozen_lw,:configured_teaching_runtime_snapshot)
    @assert input["clock"]["day_us"]==Base.invokelatest(Base.invokelatest(getglobal,frozen_lw,:native_clock)).day_us
    preflight=(passed=true,checked_utc=string(Dates.now(Dates.UTC)),source_head=conditions["source_head"],
        requested_days=conditions["requested_days"],training_days=5,actors=collect(frozen_ids),
        fresh_initial_state=true,api_used=false,normal_day_us=input["clock"]["day_us"],
        checkpoint_interval_days=1,scene_changes=conditions["scene_changes"],
        frozen_source_verified=true,baseline_run=conditions["baseline_run"])
    write(joinpath(output,"preflight.json"),JSON3.write(preflight))
    println(JSON3.write(preflight));flush(stdout)
    preflight
end

# Observer-only saved-result analysis. Count each day/topic episode once rather
# than counting copies retained in successive checkpoints as additional lessons.
function teaching_runtime_analyze(output)
    output=abspath(output)
    conditions=diary_run_validate_freeze(output)
    result=diary_run_read(joinpath(output,"run/result.json"))
    length(result["daily"])==conditions["requested_days"] || error("incomplete life run")
    courses=Dict{String,Any}();daily=Any[];event_counts=Dict{String,Int}()
    for (day_number,day) in enumerate(result["daily"])
        snapshot=get(day,"social_teaching_course",nothing)
        snapshot!==nothing && get(snapshot,"enabled",false) || error("missing runtime course snapshot on day $day_number")
        summaries=Any[]
        for (course_key,course) in sort!(collect(get(snapshot,"courses",Dict()));by=first)
            haskey(courses,course_key) && error("course episode repeated across daily snapshots: $course_key")
            counts=Dict{String,Int}()
            for record in get(course,"records",Any[])
                event=record["event"];counts[event]=get(counts,event,0)+1
                event_counts[event]=get(event_counts,event,0)+1
            end
            summary=Dict("episode"=>course_key,"day"=>day_number,
                "status"=>get(course,"status",nothing),"stage"=>get(course,"stage",nothing),
                "pair_index"=>get(course,"pair_index",nothing),"concept"=>get(course,"concept",nothing),
                "actors"=>get(course,"actors",Any[]),"record_counts"=>counts,
                "records"=>get(course,"records",Any[]))
            courses[course_key]=summary;push!(summaries,summary)
        end
        known_words=Dict(actor=>get(get(get(day,"social_vocabulary_training",Dict()),actor,Dict()),"known_words",Dict())
            for actor in conditions["actors"])
        push!(daily,Dict("day"=>day_number,"courses"=>summaries,"known_words"=>known_words,
            "physical"=>get(day,"physical",nothing),"home_activity"=>get(day,"home_activity",nothing)))
    end
    report=Dict("completed"=>true,"days"=>length(daily),"source_head"=>conditions["source_head"],
        "episode_count"=>length(courses),"counts_from_bounded_course_records"=>event_counts,
        "daily"=>daily,"measurement"=>get(diary_run_read(joinpath(output,"run/summary.json")),"measurement",nothing),
        "scope"=>"normal LW saved daily records; course acts and ordinary negotiations are separate; bounded records may omit repeated blocked ticks")
    analysis=joinpath(output,"analysis");mkpath(analysis)
    write(joinpath(analysis,"teaching-course.json"),JSON3.write(report))
    if !isdefined(@__MODULE__,:NegotiationLanguageAnalysis)
        include(joinpath(output,"negotiation_analyze.jl"))
    end
    analyzer=Base.invokelatest(getglobal,@__MODULE__,:NegotiationLanguageAnalysis)
    Base.invokelatest(Base.invokelatest(getglobal,analyzer,:main),[output])
    println(JSON3.write((teaching_report=joinpath(analysis,"teaching-course.json"),
        days=length(daily),episodes=length(courses),record_counts=event_counts)))
    report
end

function teaching_runtime_main(arguments)
    isempty(arguments) && error("usage: --prepare BASE_RUN OUTPUT [DAYS=10] | --check-prepared OUTPUT | --run-prepared OUTPUT | --resume OUTPUT CHECKPOINT | --verify OUTPUT | --analyze OUTPUT")
    mode=popfirst!(arguments)
    if mode=="--prepare"
        length(arguments) in (2,3) || error("prepare needs base and output")
        teaching_runtime_prepare(arguments[1],arguments[2],length(arguments)==3 ? parse(Int,arguments[3]) : 10)
    elseif mode=="--check-prepared"
        length(arguments)==1 || error("check needs output")
        teaching_runtime_preflight(only(arguments))
    elseif mode=="--run-prepared"
        length(arguments)==1 || error("run needs output")
        diary_run_execute(abspath(only(arguments)))
        teaching_runtime_analyze(abspath(only(arguments)))
    elseif mode=="--resume"
        length(arguments)==2 || error("resume needs output and checkpoint")
        diary_run_execute(abspath(arguments[1]);checkpoint=abspath(arguments[2]))
        teaching_runtime_analyze(abspath(arguments[1]))
    elseif mode=="--verify"
        length(arguments)==1 || error("verify needs output")
        diary_run_verify(abspath(only(arguments)))
        teaching_runtime_analyze(abspath(only(arguments)))
    elseif mode=="--analyze"
        length(arguments)==1 || error("analysis needs output")
        teaching_runtime_analyze(abspath(only(arguments)))
    else
        error("unknown mode: $mode")
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    teaching_runtime_main(copy(ARGS))
end
