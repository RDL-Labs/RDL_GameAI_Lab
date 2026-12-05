# Read-only activity diagnostic. Usage: julia --project=. THIS_FILE BASE FRESH_OUTPUT [DAY=5]
# Only the fresh copy's day.jl is instrumented. No decisions, RNG, or live state are changed.
using JSON3, Serialization, SHA
length(ARGS) in (2,3) || error("usage: activity_replay.jl BASE FRESH_OUTPUT [DAY=5]")
replay_base=abspath(ARGS[1]); replay_out=abspath(ARGS[2]); replay_day=length(ARGS)==3 ? parse(Int,ARGS[3]) : 5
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
# This observer-owned dictionary is never put into a map, checkpoint or plan.
# Each entry is replaced at the current actor's house-selection site. Consumers
# require the same tick, so focused/skipped decision paths cannot inherit a gate.
const ACTIVITY_HOUSE_DECISIONS=Dict{String,Any}()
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
function activity_probe_body(body)
    row=Dict{String,Any}("body_demand"=>body_demand(body),"energy"=>body_energy(body),
        "alive"=>body_alive(body),"strain"=>body.strain,"burst"=>body.burst,"damage"=>body.damage)
    if hasproperty(body,:nutrients)
        nutrients=body.nutrients
        for key in (:sugar,:fat,:tissue,:amino)
            row[string(key)]=getproperty(nutrients,key)
        end
        row["gut"]=collect(nutrients.gut)
    end
    row
end
function activity_probe_house(state)
    state isa AbstractDict || return nothing
    row=composition_probe_fields(state,("mode","day","demand","idle_ticks","sleep_ticks","travel_ticks","entries"))
    wakeups=get(state,"wakeups",nothing)
    row["wakeups"]=wakeups isa AbstractDict ? Dict(string(k)=>v for (k,v) in wakeups if v isa Number) : nothing
    records=get(state,"records",nothing)
    row["last_transition"]=records isa AbstractVector && !isempty(records) ?
        composition_probe_fields(last(records),("us","from","to","reason")) : nothing
    row
end
function activity_probe_focus(state)
    state isa AbstractDict || return nothing
    row=composition_probe_fields(state,("active","skipped","phase","energy","damage","strain","load","review_us","suppressed_motion"))
    row["plan"]=composition_probe_fields(get(state,"plan",nothing),
        ("action","method","configured_rule","learning_parent","parent_key","learning_stage","purpose_family"))
    row["wait"]=composition_probe_fields(get(state,"wait",nothing),("kind","message_id","target","deadline"))
    wakeups=get(state,"wakeups",nothing)
    row["wakeups"]=wakeups isa AbstractDict ? Dict(string(k)=>v for (k,v) in wakeups if v isa Number) : nothing
    row
end
function activity_house_probe_enter!(now,actor,body,map,plan;enabled,observing,phase,at_home,returning,
        provision_stay,inventory,woken,pending)
    allowed_plan=plan===nothing || get(plan,"configured_rule","")=="quiet_night" || get(plan,"method","")=="provision_stay"
    ACTIVITY_HOUSE_DECISIONS[actor]=Dict{String,Any}("us"=>now,"evaluated"=>false,"outer_gate_reached"=>true,
        "outer_gate"=>enabled && !observing && allowed_plan,"enabled"=>enabled,"observing"=>observing,
        "allowed_existing_plan"=>allowed_plan,"phase"=>phase,"at_home"=>at_home,"returning"=>returning,
        "provision_stay"=>provision_stay,"inventory"=>inventory,"woken"=>woken,"pending"=>pending,
        "plan_before"=>composition_probe_fields(plan,("action","method","configured_rule","purpose_family")),
        "body_at_gate"=>activity_probe_body(body),"house_before"=>activity_probe_house(get(map,"configured_house",nothing)))
    nothing
end
function activity_house_probe_result!(now,actor,body,map,house,position,rows;house_busy,woken,pending,
        at_home,returning,provision_stay,opportunity_home,inventory,house_trade_ready,phase,fire_plan,house_plan)
    row=ACTIVITY_HOUSE_DECISIONS[actor]
    row["us"]==now || error("house observer tick mismatch")
    eligible=at_home && (returning || provision_stay || phase=="night" || opportunity_home) && inventory==0 && house_trade_ready
    blocked=house_busy || woken || pending
    demand=body_demand(body)
    house_state=get(map,"configured_house",nothing)
    mode=house_state===nothing ? nothing : get(house_state,"mode",nothing)
    merge!(row,Dict{String,Any}("evaluated"=>true,"house_busy"=>house_busy,"woken"=>woken,"pending"=>pending,
        "at_home"=>at_home,"returning"=>returning,"provision_stay"=>provision_stay,
        "opportunity_home"=>opportunity_home,"inventory"=>inventory,"house_trade_ready"=>house_trade_ready,
        "phase"=>phase,"eligible"=>eligible,"blocked"=>blocked,
        "fire_eligible"=>at_home && (returning || provision_stay || opportunity_home) && inventory==0 && house_trade_ready,
        "house_function_called"=>fire_plan===nothing,"body_demand_at_gate"=>demand,
        "max_demand"=>HOUSE_IDLE_RULES.max_demand,"demand_allowed"=>demand<=HOUSE_IDLE_RULES.max_demand,
        "eligible_or_existing_mode"=>eligible || mode in ("travelling","idle"),
        "viable_movement_rows"=>count(candidate->candidate["cost"]!==nothing && candidate["clear"],rows),
        "house_distance"=>hypot(position[1]-house.x,position[2]-house.z),"house_radius"=>house.radius,
        "fire_plan"=>composition_probe_fields(fire_plan,("action","method","configured_rule","direction")),
        "house_plan"=>composition_probe_fields(house_plan,("action","method","configured_rule","direction")),
        "house_after"=>activity_probe_house(house_state)))
    nothing
end
function composition_movement_probe!(now,actor,before,after,before_yaw,after_yaw,action,status,plan,mb,actor_loops,body)
    row=Dict{String,Any}("us"=>now,"actor"=>actor,"before"=>before,"after"=>after,
        "before_yaw"=>before_yaw,"after_yaw"=>after_yaw,"action"=>action,"status"=>status,
        "distance"=>hypot(after[1]-before[1],after[2]-before[2]))
    row["plan"]=composition_probe_fields(plan,("method","purpose_family","target","direction","goal_arrival_target",
        "goal_arrival","food_ref","food_kind","approach_angle","approach_span","steering_angle","scan_angle",
        "forecast_H","goal_alignment","selection_mode","configured_rule","route","mb_place","mb_edge",
        "learning_parent","parent_key","learning_stage","social_teaching_course","social_vocabulary_training"))
    row["body"]=activity_probe_body(body)
    row["body_sample_stage"]="after_action_before_tick_end"
    row["configured_house"]=activity_probe_house(get(mb,"configured_house",nothing))
    row["task_focus"]=activity_probe_focus(get(mb,"task_focus",nothing))
    row["task_focus_sample_stage"]="before_this_action_task_focus_record"
    house_gate=get(ACTIVITY_HOUSE_DECISIONS,actor,nothing)
    row["house_decision"]=house_gate!==nothing && house_gate["us"]==now ? house_gate :
        Dict{String,Any}("us"=>now,"evaluated"=>false,"outer_gate_reached"=>false,
            "last_evaluated_us"=>house_gate===nothing ? nothing : house_gate["us"])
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
    JSON3.write(COMPOSITION_MOVEMENT_IO[],row);write(COMPOSITION_MOVEMENT_IO[],'\n')
    COMPOSITION_MOVEMENT_ROWS[]+=1
    nothing
end

"""
replay_code=replay_insert_once(replay_code,"            counts[a][action]=get(counts[a],action,0)+1",
    "\n            composition_movement_probe!(now,a,p,w.positions[a],before_yaw,yaw[a],action,status,plan,mb_maps[a],loops[a],w.bodies[a])")
replay_house_entry_anchor="            if house_idle_enabled && !observing && (plan===nothing || get(plan,\"configured_rule\",\"\")==\"quiet_night\" || get(plan,\"method\",\"\")==\"provision_stay\")"
length(findall(replay_house_entry_anchor,replay_code))==1 || error("house entry anchor is not unique")
replay_house_entry=raw"""
            activity_house_probe_enter!(now,a,w.bodies[a],mb_maps[a],plan;enabled=house_idle_enabled,observing=observing,
                phase=phase,at_home=at_home,returning=returning,provision_stay=provision_stay,inventory=w.inventory[a],
                woken=a in house_woken_ids,pending=haskey(pending,a))
"""
replay_code=replace(replay_code,replay_house_entry_anchor=>replay_house_entry*replay_house_entry_anchor;count=1)
replay_house_result_anchor="                    blocked=house_busy || a in house_woken_ids || haskey(pending,a),demand=body_demand(w.bodies[a])) : fire_plan"
replay_house_result=raw"""

                activity_house_probe_result!(now,a,w.bodies[a],mb_maps[a],house_by_actor[a],w.positions[a],moves[a]["energy"]["rows"];
                    house_busy=house_busy,woken=a in house_woken_ids,pending=haskey(pending,a),at_home=at_home,returning=returning,
                    provision_stay=provision_stay,opportunity_home=opportunity_home,inventory=w.inventory[a],house_trade_ready=house_trade_ready,
                    phase=phase,fire_plan=fire_plan,house_plan=house_plan)
"""
replay_code=replay_insert_once(replay_code,replay_house_result_anchor,replay_house_result)
replay_code=replay_insert_once(replay_code,"        for observer_actor in IDS\n",
    "            JSON3.write(COMPOSITION_POSITION_IO[],(us=now+1_000_000,actor=observer_actor,position=w.positions[observer_actor],yaw=yaw[observer_actor],gate=observer_actor in collapsed_ids ? \"collapsed\" : observer_actor in sleeping_ids ? \"sleeping\" : observer_actor in paused_ids ? \"paused\" : observer_actor in house_paused_ids ? \"house_idle\" : \"normal\"));write(COMPOSITION_POSITION_IO[],'\\n')\n            COMPOSITION_POSITION_ROWS[]+=1\n")
write(replay_day_path,replay_helpers*replay_code)
include(joinpath(replay_out,"source","integrations","lightweight_julia","native.jl"))
replay_checkpoint_name(day)="day-"*lpad(string(day),3,'0')*".jls"
replay_saved=checkpoint_load(joinpath(replay_base,"checkpoints",replay_checkpoint_name(replay_day-1)),replay_identity,replay_original_hash,replay_day)
replay_instrumented_hash=checkpoint_code_hash()
serialize(joinpath(replay_out,"resume.jls"),merge(replay_saved,(code=replay_instrumented_hash,)))
COMPOSITION_MOVEMENT_IO[]=open(joinpath(replay_out,"movement_actions.jsonl"),"w")
COMPOSITION_POSITION_IO[]=open(joinpath(replay_out,"positions.jsonl"),"w")
replay_timing=try
    @timed native_main([joinpath(replay_out,"run"),"--spec",joinpath(replay_out,"input.json"),
        "--resume-from",joinpath(replay_out,"resume.jls"),"--checkpoint-dir",joinpath(replay_out,"checkpoints")])
finally
    close(COMPOSITION_MOVEMENT_IO[]);close(COMPOSITION_POSITION_IO[])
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
    original_source_hash=replay_original_hash,instrumented_source_hash=replay_instrumented_hash,
    raw_full_daily_matches=replay_raw_full_daily_matches,
    excluded_aid_wall_clock_path_patterns=string.(replay_wall_clock_paths),
    behavioral_change=false,verification=replay_checks,verified=all(values(replay_checks)),
    activity_probe_fields=("body","configured_house","task_focus","house_decision"),
    note="Read-only observer in a fresh frozen-source copy. House gate probes use an observer-only dictionary and match the action tick by us; no extra decisions or RNG calls. Body snapshots are after the action and before tick-end metabolism; focus snapshots precede the current action's focus update. Daily comparisons exclude only the listed aid wall-clock timing fields; raw equality is reported separately. Timing includes observer IO and compilation; not a baseline speed measurement. No full internal-state/RNG equality claim.")
write(joinpath(replay_out,"verification.json"),JSON3.write(replay_report))
all(values(replay_checks)) || error("replay mismatch; inspect verification.json")
write(joinpath(replay_out,"completed.json"),JSON3.write(replay_report))
println(JSON3.write(replay_report))
