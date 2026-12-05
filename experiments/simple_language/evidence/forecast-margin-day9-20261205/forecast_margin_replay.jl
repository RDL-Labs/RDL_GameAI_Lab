# Behavior-change replay with read-only diagnostics, from an unchanged checkpoint.
# Usage: julia --project=. THIS_FILE BASE FRESH_OUTPUT PATCH_MANIFEST [DAY=9]
# Manifest: {"repository":"absolute path","files":["src/relative_file.jl",...]}
# Only listed source files in the fresh copy are changed. Observers consume no RNG.
using JSON3, Serialization, SHA
length(ARGS) in (3,4) || error("usage: forecast_margin_replay.jl BASE FRESH_OUTPUT PATCH_MANIFEST [DAY=9]")
replay_base=abspath(ARGS[1]); replay_out=abspath(ARGS[2]); replay_day=length(ARGS)==4 ? parse(Int,ARGS[4]) : 9
replay_manifest=JSON3.read(read(ARGS[3],String),Dict{String,Any})
ispath(replay_out) && error("fresh output required: $replay_out")
replay_day>1 || error("day must follow a checkpoint")
mkpath(replay_out)
cp(joinpath(replay_base,"source"),joinpath(replay_out,"source"))
replay_input=JSON3.read(read(joinpath(replay_base,"input.json"),String),Dict{String,Any})
replay_input["config"]["days"]=replay_day
write(joinpath(replay_out,"input.json"),JSON3.write(replay_input))
replay_identity=deepcopy(replay_input);delete!(replay_identity["config"],"days")
replay_root=joinpath(replay_out,"source","src")
function replay_source_hash(root)
    files=sort([joinpath(dir,file) for (dir,_,names) in walkdir(root) for file in names if endswith(file,".jl")])
    bytes2hex(sha256(join([relpath(file,root)*":"*bytes2hex(sha256(read(file))) for file in files],"\n")))
end
replay_original_hash=replay_source_hash(replay_root)
replay_patch_files=Dict{String,Any}()
for replay_relative in replay_manifest["files"]
    isabspath(replay_relative) && error("patch paths must be relative")
    startswith(replace(replay_relative,'\\'=>'/'),"src/") || error("only src files may be patched")
    occursin("..",replay_relative) && error("patch path traversal")
    replay_patch_source=joinpath(replay_manifest["repository"],replay_relative)
    replay_patch_target=joinpath(replay_out,"source",replay_relative)
    mkpath(dirname(replay_patch_target))
    replay_patch_files[replay_relative]=Dict("before"=>isfile(replay_patch_target) ? bytes2hex(sha256(read(replay_patch_target))) : nothing,
        "after"=>bytes2hex(sha256(read(replay_patch_source))))
    cp(replay_patch_source,replay_patch_target;force=true)
end
write(joinpath(replay_out,"patch-manifest.json"),JSON3.write(Dict("manifest"=>replay_manifest,"files"=>replay_patch_files)))
replay_variant_hash=replay_source_hash(replay_root)
replay_day_path=joinpath(replay_root,"lw","simulation","day.jl")
replay_code=replace(read(replay_day_path,String),"\r\n"=>"\n")
function replay_insert_once(code,needle,insertion)
    length(findall(needle,code))==1 || error("instrumentation anchor is not unique: $needle")
    replace(code,needle=>needle*insertion;count=1)
end
replay_helpers=raw"""
# Experiment-only observer: selects bounded fields, writes immediately, never mutates simulation objects.
const COMPOSITION_MOVEMENT_IO=Ref{IO}()
const COMPOSITION_POSITION_IO=Ref{IO}()
const COMPOSITION_MOVEMENT_ROWS=Ref(0)
const COMPOSITION_POSITION_ROWS=Ref(0)
const FORECAST_DECISION_IO=Ref{IO}()
const FORECAST_LAST_DECISION=Ref{Any}(nothing)
const FORECAST_LAST_TRIAL=Ref(0)
const FORECAST_CAPTURE_DIR=Ref{String}()
function composition_probe_fields(value,fields)
    value isa AbstractDict || return nothing
    Dict{String,Any}(key=>value[key] for key in fields if haskey(value,key) &&
        (value[key]===nothing || value[key] isa Union{Number,AbstractString,Bool}))
end
function composition_probe_goal(state)
    state isa AbstractDict || return nothing
    row=composition_probe_fields(state,("mode","target","H","ticks","budget","residual","cooldown","confidence"))
    row["estimate"]=composition_probe_fields(get(state,"estimate",nothing),("forward","right","uncertainty","distance","observed_us"))
    row
end
function composition_movement_probe!(now,actor,before,after,before_yaw,after_yaw,action,status,plan,mb,actor_loops)
    row=Dict{String,Any}("us"=>now,"actor"=>actor,"before"=>before,"after"=>after,
        "before_yaw"=>before_yaw,"after_yaw"=>after_yaw,"action"=>action,"status"=>status,
        "distance"=>hypot(after[1]-before[1],after[2]-before[2]))
    row["plan"]=composition_probe_fields(plan,("method","purpose_family","target","direction","goal_arrival_target",
        "goal_arrival","food_ref","food_kind","approach_angle","approach_span","steering_angle","scan_angle",
        "forecast_H","goal_alignment","selection_mode","configured_rule","route","mb_place","mb_edge"))
    goals=get(mb,"goal_arrival",nothing)
    row["goal_food"]=goals===nothing ? nothing : composition_probe_goal(get(goals,"food",nothing))
    row["goal_home"]=goals===nothing ? nothing : composition_probe_goal(get(goals,"home",nothing))
    daily_state=get(mb,"daily_plan",nothing)
    row["daily_active"]=daily_state===nothing ? nothing : composition_probe_fields(get(daily_state,"active",nothing),
        ("stage","strategy","mode","initial_mode","closed","departed","acquired","delivered","operations",
         "energy","deadline_us","goal_deadline_us","plan_started_us","stage_us","next_us"))
    family=get(plan,"purpose_family",nothing); actor_loop=get(actor_loops,family,nothing)
    if actor_loop!==nothing
        row["parent_H"]=actor_loop.H
        method=get(actor_loop.methods,get(plan,"method",nothing),nothing)
        row["method_H"]=method===nothing ? nothing : method.H
    end
    if actor=="npc_d"
        acquisition=get(mb,"acquisition",nothing)
        if acquisition!==nothing
            row["acquisition_active"]=get(acquisition,"active",nothing)
            row["acquisition_choice"]=get(acquisition,"choice",nothing)
            row["acquisition_next_us"]=get(acquisition,"next_us",nothing)
            decision_records=get(acquisition,"records",Any[])
            if !isempty(decision_records)
                decision=last(decision_records)
                decision_key=get(decision,"us",nothing)
                if decision_key!=FORECAST_LAST_DECISION[]
                    JSON3.write(FORECAST_DECISION_IO[],(kind="decision",us=now,record=decision));write(FORECAST_DECISION_IO[],'\n')
                    FORECAST_LAST_DECISION[]=decision_key
                end
            end
            for trial in get(acquisition,"trials",Any[])
                if trial["id"]>FORECAST_LAST_TRIAL[]
                    JSON3.write(FORECAST_DECISION_IO[],(kind="trial_closed",us=now,record=trial));write(FORECAST_DECISION_IO[],'\n')
                    FORECAST_LAST_TRIAL[]=trial["id"]
                end
            end
        end
        parent=get(mb,"parent_mb",nothing)
        row["parent_active_food"]=parent===nothing ? nothing : get(get(parent,"active",Dict()),"food",nothing)
    end
    JSON3.write(COMPOSITION_MOVEMENT_IO[],row);write(COMPOSITION_MOVEMENT_IO[],'\n')
    COMPOSITION_MOVEMENT_ROWS[]+=1
    nothing
end

"""
replay_code=replay_insert_once(replay_code,"            counts[a][action]=get(counts[a],action,0)+1",
    "\n            composition_movement_probe!(now,a,p,w.positions[a],before_yaw,yaw[a],action,status,plan,mb_maps[a],loops[a])")
replay_code=replay_insert_once(replay_code,"        for observer_actor in IDS\n",
    "            JSON3.write(COMPOSITION_POSITION_IO[],(us=now+1_000_000,actor=observer_actor,position=w.positions[observer_actor],yaw=yaw[observer_actor],gate=observer_actor in collapsed_ids ? \"collapsed\" : observer_actor in sleeping_ids ? \"sleeping\" : observer_actor in paused_ids ? \"paused\" : observer_actor in house_paused_ids ? \"house_idle\" : \"normal\"));write(COMPOSITION_POSITION_IO[],'\\n')\n            COMPOSITION_POSITION_ROWS[]+=1\n")
write(replay_day_path,replay_helpers*replay_code)
replay_acquisition_path=joinpath(replay_root,"lw","decision","acquisition.jl")
replay_acquisition_code=replace(read(replay_acquisition_path,String),"\r\n"=>"\n")
replay_acquisition_headers=collect(eachmatch(r"function acquisition_targets!\([^\n]+\)\n",replay_acquisition_code))
length(replay_acquisition_headers)==1 || error("acquisition diagnostic anchor is not unique")
replay_capture_times=Dict((replay_day-1)*Int(replay_input["clock"]["day_us"])+second*1_000_000=>second for second in (2867,2879,2891))
replay_capture_code=" if get(map,\"actor\",nothing)==\"npc_d\" && haskey($(repr(replay_capture_times)),now)\n"*
    "  serialize(joinpath(FORECAST_CAPTURE_DIR[],\"acquisition-input-\"*string(now)*\".jls\"),"*
    "(map=map,visible=visible,loop=loop,now=now,kwargs=(home=home,anxiety=anxiety,committed_ref=committed_ref,body=body,gut=gut,owned=owned,own_stock=own_stock,held=held)))\n end\n"
replay_acquisition_code=replay_insert_once(replay_acquisition_code,replay_acquisition_headers[1].match,replay_capture_code)
write(replay_acquisition_path,replay_acquisition_code)
include(joinpath(replay_out,"source","integrations","lightweight_julia","native.jl"))
FORECAST_CAPTURE_DIR[]=replay_out
replay_checkpoint_name(day)="day-"*lpad(string(day),3,'0')*".jls"
replay_saved=checkpoint_load(joinpath(replay_base,"checkpoints",replay_checkpoint_name(replay_day-1)),replay_identity,replay_original_hash,replay_day)
replay_instrumented_hash=checkpoint_code_hash()
serialize(joinpath(replay_out,"resume.jls"),merge(replay_saved,(code=replay_instrumented_hash,)))
COMPOSITION_MOVEMENT_IO[]=open(joinpath(replay_out,"movement_actions.jsonl"),"w")
COMPOSITION_POSITION_IO[]=open(joinpath(replay_out,"positions.jsonl"),"w")
FORECAST_DECISION_IO[]=open(joinpath(replay_out,"acquisition_decisions.jsonl"),"w")
replay_timing=try
    @timed native_main([joinpath(replay_out,"run"),"--spec",joinpath(replay_out,"input.json"),
        "--resume-from",joinpath(replay_out,"resume.jls"),"--checkpoint-dir",joinpath(replay_out,"checkpoints")])
finally
    close(COMPOSITION_MOVEMENT_IO[]);close(COMPOSITION_POSITION_IO[]);close(FORECAST_DECISION_IO[])
end
replay_result=JSON3.read(read(joinpath(replay_out,"run","result.json"),String))
replay_baseline=JSON3.read(read(joinpath(replay_base,"run","result.json"),String))
replay_day_us=Int(replay_input["clock"]["day_us"])
# Aid deliberation records host time_ns() timings, including compilation; these
# four explicit field paths are measurement metadata, not simulated time/cost.
replay_wall_clock_paths=(
    r"^/social_relationships/[^/]+/gradient_maps/records/\d+/deliberation/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/records/\d+/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/seconds_total$",
    r"^/social_relationships/[^/]+/aid_deliberation/receipts/[^/]+/selected/aid_deliberation_trace/seconds$")
function replay_comparable_daily(value,path="")
    if value isa AbstractDict
        return Dict{String,Any}(string(key)=>replay_comparable_daily(item,path*"/"*string(key))
            for (key,item) in pairs(value)
            if !any(pattern->occursin(pattern,path*"/"*string(key)),replay_wall_clock_paths))
    elseif value isa AbstractVector
        return [replay_comparable_daily(item,path*"/"*string(index)) for (index,item) in enumerate(value)]
    end
    value
end
replay_raw_full_daily_matches=replay_result["daily"][replay_day]==replay_baseline["daily"][replay_day]
replay_comparable_result=replay_comparable_daily(replay_result["daily"][replay_day])
replay_comparable_baseline=replay_comparable_daily(replay_baseline["daily"][replay_day])
replay_checks=Dict{String,Bool}()
replay_checks["days_completed"]=length(replay_result["daily"])==replay_day
replay_checks["full_daily"]=replay_comparable_result==replay_comparable_baseline
for key in ("counts","physical","home_activity","sleep","incidental_items","social_relationships")
    if haskey(replay_baseline["daily"][replay_day],key)
        replay_checks["daily_"*key]=replay_comparable_result[key]==replay_comparable_baseline[key]
    end
end
replay_day_events(rows)=[row for row in rows if (replay_day-1)*replay_day_us<=row["us"]<replay_day*replay_day_us]
replay_checks["day_events"]=replay_day_events(replay_result["events"])==replay_day_events(replay_baseline["events"])
replay_checks["all_events_through_day"]=replay_result["events"]==[row for row in replay_baseline["events"] if row["us"]<replay_day*replay_day_us]
replay_final=checkpoint_load(joinpath(replay_out,"checkpoints",replay_checkpoint_name(replay_day)),replay_identity,replay_instrumented_hash,replay_day+1)
replay_expected=checkpoint_load(joinpath(replay_base,"checkpoints",replay_checkpoint_name(replay_day)),replay_identity,replay_original_hash,replay_day+1)
# Compare JSON-visible cognitive records without serializing huge internal MB maps or private RNGs.
for key in (:counts,:learning,:purposes,:events)
    replay_checks["checkpoint_"*string(key)]=JSON3.read(JSON3.write(replay_final.state[key]))==JSON3.read(JSON3.write(replay_expected.state[key]))
end
replay_checks["position_rows"]=COMPOSITION_POSITION_ROWS[]==length(IDS)*div(replay_day_us,1_000_000)
replay_report=(day=replay_day,checkpoint_day=replay_saved.day,seconds=replay_timing.time,bytes=replay_timing.bytes,
    gc_seconds=replay_timing.gctime,actions=COMPOSITION_MOVEMENT_ROWS[],positions=COMPOSITION_POSITION_ROWS[],
    original_source_hash=replay_original_hash,variant_source_hash=replay_variant_hash,instrumented_source_hash=replay_instrumented_hash,
    raw_full_daily_matches=replay_raw_full_daily_matches,
    excluded_aid_wall_clock_path_patterns=string.(replay_wall_clock_paths),
    behavioral_change=!isempty(replay_manifest["files"]),verification=replay_checks,
    completed=replay_checks["days_completed"] && replay_checks["position_rows"],
    note="Explicit patch replay from unchanged checkpoint. Equality fields describe expected behavioral differences, not pass/fail. Diagnostic CPU timing includes compilation and observer IO and is not a speed comparison. No full internal-state/RNG equality claim.")
write(joinpath(replay_out,"verification.json"),JSON3.write(replay_report))
replay_report.completed || error("incomplete replay; inspect verification.json")
write(joinpath(replay_out,"completed.json"),JSON3.write(replay_report))
println(JSON3.write(replay_report))
