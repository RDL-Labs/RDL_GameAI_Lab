# Same saved day 4, two separate processes, normal day 5 only.
# Freeze and instrument experiment copies, never the original run or checkpoint.
# Classroom trace is observer-only; timings include tracing/compilation and are
# not a speed comparison. No API calls, vocabulary grants or participant moves.
using JSON3, Serialization, SHA, Dates

tp_read(path)=JSON3.read(read(path,String),Dict{String,Any})
tp_sha(path)=bytes2hex(sha256(read(path)))
function tp_source_hash(root)
    files=sort([joinpath(dir,file) for (dir,_,names) in walkdir(root) for file in names if endswith(file,".jl")])
    bytes2hex(sha256(join([relpath(file,root)*":"*tp_sha(file) for file in files],"\n")))
end

const TP_OBSERVER=raw"""
# Local observer, called after final plans and classroom step, before execution.
const TEACHING_PARENT_REPLAY_IO=Ref{IO}()
const TEACHING_PARENT_REPLAY_START=Ref{Int}(0)
const TEACHING_PARENT_REPLAY_WINDOW_US=120_000_000 # Existing authored classroom window.
function teaching_parent_probe_fields(value,fields)
    value isa AbstractDict || return nothing
    Dict{String,Any}(key=>value[key] for key in fields if haskey(value,key))
end
function teaching_parent_probe!(station,maps,w,plans,frame,participants,now,sleeping,collapsed,paused)
    in_window=now<TEACHING_PARENT_REPLAY_START[]+TEACHING_PARENT_REPLAY_WINDOW_US
    control=get(station,"social_teaching_runtime",D())
    for actor in IDS
        parent=get(maps[actor],"social_learning_parent",nothing)
        active=parent===nothing ? nothing : get(parent,"active",nothing)
        plan=get(plans,actor,nothing)
        parent_plan=plan!==nothing && get(plan,"learning_parent",false)
        (in_window || parent_plan) || continue
        body=w.bodies[actor]
        row=D("us"=>now,"actor"=>actor,"position"=>w.positions[actor],
            "participating"=>actor in participants,"sleeping"=>actor in sleeping,
            "collapsed"=>actor in collapsed,"paused"=>actor in paused,
            "body_alive"=>body_alive(body),"body_demand"=>body_demand(body),
            "topic"=>frame===nothing ? nothing : frame.concept,
            "course_mode"=>get(control,"mode",nothing),"course_active"=>get(control,"active",nothing),
            "parent"=>teaching_parent_probe_fields(active,("goal","status","topic","key","stage",
                "H","elapsed","elapsed_us","started_us","expected_us","reason","pause_reason","interrupted","trial","mode","confirmed")),
            "plan"=>teaching_parent_probe_fields(plan,("action","method","parent_goal","parent_key",
                "learning_parent","learning_stage","social_teaching_course","social_vocabulary_training","purpose_family",
                "configured_rule","configured_observation","target","approach_angle","approach_span","scan_angle")))
        JSON3.write(TEACHING_PARENT_REPLAY_IO[],row);write(TEACHING_PARENT_REPLAY_IO[],'\n')
    end
    nothing
end

"""

function tp_instrument(source)
    path=joinpath(source,"src/lw/simulation/day.jl")
    code=replace(read(path,String),"\r\n"=>"\n")
    needle="        # Capture actual held displays before ordered actions; only actors that"
    length(findall(needle,code))==1 || error("classroom probe anchor changed")
    call="        teaching_parent_probe!(processing_teacher,mb_maps,w,plans,social_training_frame,social_training_participants,now,sleeping_ids,collapsed_ids,paused_ids)\n"
    write(path,TP_OBSERVER*replace(code,needle=>call*needle;count=1))
end

function tp_prepare(base,output)
    base=abspath(base);output=abspath(output)
    ispath(output) && error("fresh output required: $output")
    baseline_completed=tp_read(joinpath(base,"completed.json"))
    baseline_completed["completed_days"]>=5 || error("completed baseline required")
    original=tp_read(joinpath(base,"input.json"))
    original["scene"]["experimental_actor_ids"]==["npc_a","npc_b","npc_c","npc_d"] || error("ABCD required")
    get(original["scene"],"symbol_diary_teacher_api",false) && error("API must be OFF")
    get(original["scene"],"social_teaching_course",false) || error("original course required")
    repository=normpath(joinpath(@__DIR__,"../.."))
    mkpath(output)
    cp(joinpath(base,"checkpoints/day-004.jls"),joinpath(output,"original-day-004.jls"))
    write(joinpath(output,"original-input.json"),JSON3.write(original))
    original_source_hash=tp_source_hash(joinpath(base,"source/src"))
    manifests=Dict{String,Any}()
    for variant in ("baseline","parent")
        directory=joinpath(output,variant);source=joinpath(directory,"source")
        mkpath(joinpath(source,"integrations"))
        source_root=variant=="baseline" ? joinpath(base,"source") : repository
        cp(joinpath(source_root,"src"),joinpath(source,"src"))
        cp(joinpath(source_root,"integrations/lightweight_julia"),joinpath(source,"integrations/lightweight_julia"))
        # Wire the real roster before includes, not only JSON input.
        write(joinpath(source,"src/data/lw_actor_ids.jl"),
            "# Frozen experimental roster, no change to source repository.\nconst IDS = (\"npc_a\", \"npc_b\", \"npc_c\", \"npc_d\")\n")
        uninstrumented_hash=tp_source_hash(joinpath(source,"src"))
        tp_instrument(source)
        input=deepcopy(original);input["config"]["days"]=5
        write(joinpath(directory,"input.json"),JSON3.write(input))
        hashes=Dict{String,String}()
        for (dir,_,files) in walkdir(source),file in files
            endswith(file,".jl") || continue
            path=joinpath(dir,file);hashes[replace(relpath(path,directory),'\\'=>'/')]=tp_sha(path)
        end
        hashes["input.json"]=tp_sha(joinpath(directory,"input.json"))
        write(joinpath(directory,"sha256.json"),JSON3.write(hashes))
        manifests[variant]=Dict("uninstrumented_source_sha256"=>uninstrumented_hash,
            "instrumented_source_sha256"=>tp_source_hash(joinpath(source,"src")))
    end
    conditions=Dict("baseline_run"=>base,"repository_head_at_prepare"=>strip(read(`git -C $repository rev-parse HEAD`,String)),
        "prepared_utc"=>string(Dates.now(Dates.UTC)),"original_source_sha256"=>original_source_hash,
        "original_checkpoint_sha256"=>tp_sha(joinpath(output,"original-day-004.jls")),
        "variants"=>manifests,"day"=>5,"threads"=>1,"scene_changes"=>Dict(),
        "scope"=>"same saved day4; baseline/current source; read-only final-plan probe; body/resources/time unchanged; original checkpoint untouched",
        "checkpoint_compatibility"=>"validate original identity and source hash, then retag code hash on experimental checkpoint copy only; no state edits")
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    cp(@__FILE__,joinpath(output,"replay_runner.jl"))
    println(JSON3.write(conditions))
end

function tp_analyze(directory)
    result=tp_read(joinpath(directory,"run/result.json"))
    summary=tp_read(joinpath(directory,"run/summary.json"))
    @assert length(result["daily"])==5
    daily=result["daily"][5]
    rows=[JSON3.read(line,Dict{String,Any}) for line in eachline(joinpath(directory,"classroom.jsonl"))]
    actors=sort!(collect(keys(daily["physical"])))
    report=Dict("day"=>5,"measurement"=>summary["measurement"],
        "course"=>get(daily,"social_teaching_course",nothing),
        "vocabulary"=>get(daily,"social_vocabulary_training",nothing),
        "parent_daily"=>get(daily,"social_learning_parent",nothing),
        "final_body"=>Dict(actor=>daily["physical"][actor]["body"] for actor in actors),
        "trace_rows"=>length(rows),"trace_summary"=>Dict{String,Any}())
    for actor in actors
        own=filter(row->row["actor"]==actor,rows)
        plans=filter(row->row["plan"]!==nothing,own)
        methods=Dict{String,Int}()
        for row in plans
            key=string(something(get(row["plan"],"method",nothing),"none"));methods[key]=get(methods,key,0)+1
        end
        report["trace_summary"][actor]=Dict("rows"=>length(own),
            "participating"=>count(row->row["participating"],own),
            "parent_plan"=>count(row->get(row["plan"],"learning_parent",false),plans),
            "course_plan"=>count(row->get(row["plan"],"social_teaching_course",false),plans),
            "sleeping"=>count(row->row["sleeping"],own),"collapsed"=>count(row->row["collapsed"],own),
            "methods"=>methods)
    end
    write(joinpath(directory,"analysis.json"),JSON3.write(report))
    println(JSON3.write(Dict("analysis"=>joinpath(directory,"analysis.json"),"trace_rows"=>length(rows),
        "course_counts"=>get(get(daily,"social_teaching_course",Dict()),"counts",Dict()))))
    report
end

function tp_run(output,variant)
    output=abspath(output);variant in ("baseline","parent") || error("variant must be baseline or parent")
    Threads.nthreads()==1 || error("use --threads=1 for paired replay")
    directory=joinpath(output,variant)
    ispath(joinpath(directory,"run")) && error("variant already started")
    conditions=tp_read(joinpath(output,"conditions.json"))
    for (file,digest) in tp_read(joinpath(directory,"sha256.json"))
        tp_sha(joinpath(directory,file))==digest || error("frozen file changed: $file")
    end
    checkpoint_path=joinpath(output,"original-day-004.jls")
    tp_sha(checkpoint_path)==conditions["original_checkpoint_sha256"] || error("copied checkpoint changed")
    input=tp_read(joinpath(directory,"input.json"));identity=deepcopy(input);delete!(identity["config"],"days")
    original_identity=tp_read(joinpath(output,"original-input.json"));delete!(original_identity["config"],"days")
    identity==original_identity || error("unexpected input changes")
    include(joinpath(directory,"source/integrations/lightweight_julia/native.jl"))
    # Julia 1.13 also versions global bindings. Enter the entire loaded phase in
    # the latest world before referring to IDS, checkpoint helpers or probe refs.
    # Keep native timing and all checkpoint/state operations in their old order.
    Base.invokelatest(tp_run_loaded,output,variant,directory,conditions,checkpoint_path,input,original_identity)
end

function tp_run_loaded(output,variant,directory,conditions,checkpoint_path,input,original_identity)
    saved=Base.invokelatest(checkpoint_load,checkpoint_path,original_identity,conditions["original_source_sha256"],5)
    saved.day==4 || error("day4 checkpoint required")
    @assert collect(IDS)==["npc_a","npc_b","npc_c","npc_d"]
    restored_path=joinpath(directory,"resume.jls")
    serialize(restored_path,merge(saved,(code=Base.invokelatest(checkpoint_code_hash),)))
    TEACHING_PARENT_REPLAY_START[]=4Int(input["clock"]["day_us"])
    TEACHING_PARENT_REPLAY_IO[]=open(joinpath(directory,"classroom.jsonl"),"w")
    started=string(Dates.now(Dates.UTC))
    timing=try
        @timed Base.invokelatest(native_main,[joinpath(directory,"run"),"--spec",joinpath(directory,"input.json"),
            "--resume-from",restored_path,"--checkpoint-dir",joinpath(directory,"checkpoints")])
    finally
        close(TEACHING_PARENT_REPLAY_IO[])
    end
    report=tp_analyze(directory)
    if variant=="baseline"
        original_result=tp_read(joinpath(conditions["baseline_run"],"run/result.json"))
        replay_result=tp_read(joinpath(directory,"run/result.json"))
        original_day=original_result["daily"][5];replay_day=replay_result["daily"][5]
        matches=Dict(key=>get(replay_day,key,nothing)==get(original_day,key,nothing)
            for key in ("counts","home_activity","social_teaching_course","social_vocabulary_training"))
        matches["body"]=all(replay_day["physical"][actor]["body"]==original_day["physical"][actor]["body"] for actor in IDS)
        day_us=input["clock"]["day_us"]
        day_events(document)=filter(event->4day_us<=event["us"]<5day_us,document["events"])
        matches["events"]=day_events(original_result)==day_events(replay_result)
        report["original_day5_matches"]=matches
        report["match_scope"]="saved events, cumulative action counts, body, home activity, classroom and vocabulary daily snapshot; not all MB keys or RNG state"
        write(joinpath(directory,"analysis.json"),JSON3.write(report))
        write(joinpath(directory,"baseline-validation.json"),JSON3.write(matches))
        all(values(matches)) || error("baseline replay differed in checked scope: $matches")
    end
    completed=Dict("completed"=>true,"day"=>5,"variant"=>variant,"started_utc"=>started,
        "ended_utc"=>string(Dates.now(Dates.UTC)),"seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime,
        "original_checkpoint_unchanged"=>tp_sha(checkpoint_path)==conditions["original_checkpoint_sha256"])
    write(joinpath(directory,"completed.json"),JSON3.write(completed));println(JSON3.write(completed))
end

function tp_main(args)
    isempty(args) && error("usage: --prepare BASE FRESH_OUTPUT | --run OUTPUT baseline|parent | --analyze VARIANT_DIRECTORY")
    mode=popfirst!(args)
    mode=="--prepare" && length(args)==2 && return tp_prepare(args...)
    mode=="--run" && length(args)==2 && return tp_run(args...)
    mode=="--analyze" && length(args)==1 && return tp_analyze(only(args))
    error("invalid replay arguments")
end
abspath(PROGRAM_FILE)==abspath(@__FILE__) && tp_main(copy(ARGS))
