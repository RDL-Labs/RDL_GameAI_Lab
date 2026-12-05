# Explicit experiment-only roster/source migration. Original checkpoints stay immutable.
using JSON3, SHA, Dates, Serialization, Test
include(joinpath(@__DIR__,"diary_lw_run.jl"))
include(joinpath(@__DIR__,"newcomer_checkpoint_join.jl"))
const NEWCOMER_RUN_OUTPUT=Ref("")
const NEWCOMER_RUN_PREFLIGHT=Ref(false)
struct NewcomerPrepared <: Exception end

function newcomer_source_hash(root)
    files=sort([joinpath(d,f) for (d,_,fs) in walkdir(root) for f in fs if endswith(f,".jl")])
    bytes2hex(sha256(join([relpath(f,root)*":"*bytes2hex(sha256(read(f))) for f in files],"\n")))
end

function newcomer_prepare(base,output,extra_days)
    ispath(output) && error("fresh output required")
    completed=diary_run_read(joinpath(base,"completed.json"))
    completed["completed"]===true || error("baseline must be completed")
    join_day=Int(completed["completed_days"])
    join_day==30 || error("this experiment expects the completed 30-day cohort")
    checkpoint=joinpath(base,"checkpoints/day-030.jls")
    isfile(checkpoint) || error("missing baseline checkpoint")
    diary_run_validate_freeze(base)
    diary_run_prepare(joinpath(base,"input.json"),output,join_day+extra_days;
        teacher_api=true,combinations=true,minutes=true)
    input=diary_run_read(joinpath(output,"input.json"));scene=input["scene"]
    scene["experimental_actor_ids"]==["npc_a","npc_b","npc_c","npc_d"] || error("unexpected baseline roster")
    push!(scene["experimental_actor_ids"],"npc_e")
    push!(scene["positions"],[.7,6.])
    for key in ("reserve","initial_inventory","initial_inventory_kinds","initial_personal_stock")
        push!(scene[key],deepcopy(first(scene[key])))
    end
    scene["initial_personal_food_counts"]["npc_e"]=[2,0,0,0,0,0,0,1]
    scene["peer_identity_roster"]["npc_e"]=Dict("name"=>"ソラ","features"=>[.21,.83,.52,.37,.68])
    input["config"]["mb_sensitivities"]["npc_e"]=deepcopy(input["config"]["mb_sensitivities"]["npc_d"])
    scene["negotiation_observation_learning"]=true
    scene["symbol_unseeded_actors"]=["npc_e"]
    write(joinpath(output,"input.json"),JSON3.write(input))
    write(joinpath(output,"source/src/data/lw_actor_ids.jl"),
        "# Frozen five-person experimental roster.\nconst IDS="*repr(Tuple(scene["experimental_actor_ids"]))*"\n")
    # Hooks exist only in this new frozen experiment; normal checkpoint validation
    # remains strict. Preflight serializes the joined graph before any tick runs.
    day_path=joinpath(output,"source/src/lw/simulation/day.jl")
    day_text=read(day_path,String)
    load_marker="saved=checkpoint_load(resume_from,checkpoint_identity,checkpoint_code,days)"
    loop_marker="    for sec in start_sec:days*div(clock.day_us,1_000_000)-1"
    count(load_marker,day_text)==1 && count(loop_marker,day_text)==1 || error("migration hook location changed")
    radius="maximum([1.25;[hypot(h.x-spec.home[1],h.z-spec.home[2])+h.radius for h in houses]])"
    day_text=replace(day_text,load_marker=>
        "saved=newcomer_load_checkpoint(resume_from,checkpoint_identity,checkpoint_code,days,@lw_capture();day_us=clock.day_us,home=spec.home,camp_radius=$radius)")
    day_text=replace(day_text,loop_marker=>
        "    newcomer_preflight_stop!(@lw_capture(),checkpoint_identity,checkpoint_code,start_sec,clock.day_us)\n"*loop_marker)
    write(day_path,day_text)
    for file in ("diary_lw_run.jl","newcomer_checkpoint_join.jl","analyze_newcomer_observation_run.jl")
        cp(joinpath(@__DIR__,file),joinpath(output,file);force=true)
    end
    cp(@__FILE__,joinpath(output,"runner.jl");force=true)
    conditions=diary_run_read(joinpath(output,"conditions.json"))
    conditions["join_day"]=join_day;conditions["additional_days"]=extra_days
    conditions["actors"]=scene["experimental_actor_ids"]
    conditions["baseline_run"]=abspath(base)
    conditions["baseline_checkpoint"]=checkpoint
    conditions["baseline_checkpoint_sha256"]=diary_run_sha(checkpoint)
    conditions["baseline_source_hash"]=newcomer_source_hash(joinpath(base,"source/src"))
    conditions["input_sha256"]=diary_run_sha(joinpath(output,"input.json"))
    conditions["scene_changes"]=Dict(key=>Dict("before"=>get(diary_run_read(joinpath(base,"input.json"))["scene"],key,nothing),"after"=>value)
        for (key,value) in scene if get(diary_run_read(joinpath(base,"input.json"))["scene"],key,nothing)!=value)
    conditions["scope"]="Retain day 30 ABCD/world/history/RNG; append fresh language-empty E; simulate days 31..60. E has no copied experience or late classroom; teacher diary meetings continue and are separate learning sources."
    conditions["newcomer"] = Dict("actor"=>"npc_e","starting_words"=>0,"copied_experience"=>false,
        "fruit"=>2,"salted_fish"=>1,"freshness_origin_day"=>join_day,
        "late_initial_course"=>false,"starter_words"=>false,"diary_component_words"=>false,
        "own_names_and_normal_learning"=>true,"automatic_restock"=>false)
    conditions["fixed_settings"]["symbol_unseeded_actors"]=["npc_e"]
    conditions["fixed_settings"]["negotiation_observation_learning"]=true
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    frozen=[joinpath(d,f) for (d,_,fs) in walkdir(joinpath(output,"source")) for f in fs]
    append!(frozen,[joinpath(output,f) for f in ("runner.jl","analyze.jl","diary_lw_run.jl",
        "newcomer_checkpoint_join.jl","analyze_newcomer_observation_run.jl")])
    write(joinpath(output,"source_sha256.json"),JSON3.write(Dict(
        replace(relpath(f,output),'\\'=>'/')=>diary_run_sha(f) for f in frozen)))
    println("Prepared newcomer continuation: $output")
end

function newcomer_load_checkpoint(path,identity,code,days,fresh;day_us,home,camp_radius)
    !NEWCOMER_RUN_PREFLIGHT[] && return checkpoint_load(path,identity,code,days)
    output=NEWCOMER_RUN_OUTPUT[];conditions=diary_run_validate_freeze(output)
    abspath(path)==abspath(conditions["baseline_checkpoint"]) || error("unexpected migration input")
    diary_run_sha(path)==conditions["baseline_checkpoint_sha256"] || error("baseline bytes changed")
    prior=deserialize(path)
    base_identity=diary_run_read(joinpath(output,"original_input.json"));pop!(base_identity["config"],"days")
    prior.format=="lw-daily-v1" && prior.julia==string(VERSION) || error("baseline format/Julia mismatch")
    prior.code==conditions["baseline_source_hash"] && prior.identity==base_identity || error("baseline source/input mismatch")
    prior.day==conditions["join_day"] && prior.day<days || error("baseline day mismatch")
    Set(keys(prior.state))==Set(LW_CHECKPOINT_FIELDS) || error("baseline fields mismatch")
    joined=newcomer_join_state(prior.state,fresh;join_day=prior.day,day_us,home,camp_radius,
        audit_path=joinpath(output,"join-audit.json"))
    (format=prior.format,julia=prior.julia,code,identity,day=prior.day,state=joined)
end

function newcomer_preflight_stop!(state,identity,code,start_sec,day_us)
    NEWCOMER_RUN_PREFLIGHT[] || return nothing
    output=NEWCOMER_RUN_OUTPUT[];conditions=diary_run_validate_freeze(output)
    @testset "joined cohort before first tick" begin
        @test Tuple(IDS)==Tuple(conditions["actors"])
        @test length(state[:daily])==conditions["join_day"]
        @test all(!haskey(day["physical"],"npc_e") for day in state[:daily])
        @test start_sec*1_000_000==conditions["join_day"]*day_us
        newcomer=state[:incidental_items]["npc_e"]
        memory=newcomer["symbol_mb_language"]["memory"]
        @test isempty(memory["words"])
        @test isempty(newcomer["alphabet_language"]["evidence"])
        @test isempty(newcomer["social_vocabulary_training"]["refs"])
        @test !configured_symbol_diary_combinations_enabled(newcomer)
        @test state[:w].bodies["npc_e"].nutrients === state[:guts]["npc_e"].macro_body.body
        @test all(get(state[:incidental_items][a]["negotiation_observation"],"enabled",false) for a in IDS)
    end
    checkpoint=checkpoint_save(joinpath(output,"joined"),conditions["join_day"],state,identity,code)
    restored=checkpoint_load(checkpoint,identity,code,conditions["requested_days"])
    @test all(restored.state[:w].bodies[a].nutrients === restored.state[:guts][a].macro_body.body for a in IDS)
    write(joinpath(output,"preflight.json"),JSON3.write((verified=true,checkpoint,
        checkpoint_sha256=diary_run_sha(checkpoint),e_initial_words=0,
        history_days=length(state[:daily]),actors=collect(IDS),checked_utc=string(Dates.now(Dates.UTC)))))
    println("Preflight complete: E has zero words; day 30 preserved.");flush(stdout)
    throw(NewcomerPrepared())
end

function newcomer_execute(output;preflight=false)
    conditions=diary_run_validate_freeze(output)
    NEWCOMER_RUN_OUTPUT[]=output;NEWCOMER_RUN_PREFLIGHT[]=preflight
    marker=joinpath(output,preflight ? "preflight.json" : "completed.json")
    isfile(marker) && error("requested stage already complete")
    checkpoint=preflight ? conditions["baseline_checkpoint"] : joinpath(output,"joined/day-030.jls")
    if !preflight
        ready=diary_run_read(joinpath(output,"preflight.json"))
        ready["verified"] && diary_run_sha(checkpoint)==ready["checkpoint_sha256"] || error("joined checkpoint changed")
        if conditions["teacher_api"]
            isempty(get(ENV,"OPENAI_API_KEY","")) && (ENV["OPENAI_API_KEY"]=strip(read(
                `powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String)))
            isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher API credential unavailable")
            ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"]=joinpath(output,"teacher_api")
            mkpath(ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"])
        end
    end
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    arguments=[joinpath(output,preflight ? "preflight-run" : "run"),"--spec",joinpath(output,"input.json"),
        "--checkpoint-dir",joinpath(output,"checkpoints"),"--resume-from",checkpoint]
    started=string(Dates.now(Dates.UTC))
    !preflight && write(joinpath(output,"started.json"),JSON3.write((started_utc=started,threads=Threads.nthreads(),checkpoint)))
    timing=try
        @timed Base.invokelatest(native_main,arguments)
    catch error
        preflight && error isa NewcomerPrepared && return nothing
        rethrow()
    end
    preflight && error("preflight failed to stop")
    result=diary_run_read(joinpath(output,"run/result.json"))
    @test length(result["daily"])==conditions["requested_days"]
    @test Set(keys(result["final_agents"]))==Set(conditions["actors"])
    @test all(haskey(day["physical"],"npc_e") for day in result["daily"][conditions["join_day"]+1:end])
    @test all(!haskey(day["physical"],"npc_e") for day in result["daily"][1:conditions["join_day"]])
    @test all(isfile(joinpath(output,"checkpoints/day-"*lpad(day,3,'0')*".jls"))
        for day in conditions["join_day"]+1:conditions["requested_days"])
    include(joinpath(output,"analyze_newcomer_observation_run.jl"))
    report=Base.invokelatest(NewcomerObservationAnalysis.main,[output])
    summary=diary_run_read(joinpath(output,"run/summary.json"))
    write(marker,JSON3.write((completed=true,requested_days=conditions["requested_days"],
        completed_days=length(result["daily"]),additional_days=conditions["additional_days"],
        started_utc=started,ended_utc=string(Dates.now(Dates.UTC)),
        wrapper_seconds=timing.time,wrapper_allocated_bytes=timing.bytes,wrapper_gc_seconds=timing.gctime,
        measurement=get(summary,"measurement",nothing))))
    println("Completed newcomer continuation: $output");flush(stdout)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("--prepare BASE OUTPUT [EXTRA_DAYS=30] | --preflight OUTPUT | --run OUTPUT")
    mode=ARGS[1]
    if mode=="--prepare"
        length(ARGS) in (3,4) || error("prepare arguments")
        newcomer_prepare(abspath(ARGS[2]),abspath(ARGS[3]),length(ARGS)==4 ? parse(Int,ARGS[4]) : 30)
    elseif mode in ("--preflight","--run")
        length(ARGS)==2 || error("run arguments")
        newcomer_execute(abspath(ARGS[2]);preflight=mode=="--preflight")
    else
        error("unknown mode")
    end
end
