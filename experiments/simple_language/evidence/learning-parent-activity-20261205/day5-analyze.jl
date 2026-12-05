using JSON3, Statistics
const OUT=@__DIR__
const RUNS=Dict("current"=>"C:/Users/ken_m/Documents/Codex/learning-parent-lw-10d-20261205",
    "baseline"=>"C:/Users/ken_m/Documents/Codex/teaching-course-lw-10d-20261205")
const DAY=5
getv(x,k,d=nothing)=x===nothing ? d : get(x,k,d)
loadjson(p)=JSON3.read(read(p,String),Dict{String,Any})
pick(x,ks)=Dict(k=>getv(x,k) for k in ks)
function delta(after,before)
    Dict(k=>get(after,k,0)-get(before,k,0) for k in union(keys(after),keys(before)))
end
function event_segments(events,actor,start_us,end_us)
    own=sort!([e for e in events if e["actor"]==actor && e["us"]<end_us];by=e->e["us"])
    segments=Any[]
    for (index,event) in enumerate(own)
        stop=index==length(own) ? end_us : own[index+1]["us"]
        stop<=start_us && continue
        begin_us=max(start_us,event["us"])
        stop>begin_us || continue
        push!(segments,merge(copy(event),Dict("start_second"=>(begin_us-start_us)/1e6,
            "end_second"=>(stop-start_us)/1e6,"duration_seconds"=>(stop-begin_us)/1e6)))
    end
    segments
end
function group_segments(segments,key_function)
    groups=Dict{String,Any}()
    for s in segments
        key=key_function(s)
        r=get!(() -> Dict("seconds"=>0.,"segments"=>0,"start"=>s["start_second"],"end"=>s["end_second"]),groups,key)
        r["seconds"]+=s["duration_seconds"];r["segments"]+=1;r["end"]=s["end_second"]
    end
    groups
end
function examine(run)
    result=loadjson(joinpath(run,"run/result.json"));input=loadjson(joinpath(run,"input.json"))
    day=result["daily"][DAY];prior=result["daily"][DAY-1]
    day_us=input["clock"]["day_us"];start_us=(DAY-1)*day_us;end_us=DAY*day_us
    actors=sort!(collect(keys(day["physical"])));rows=Dict{String,Any}()
    for actor in actors
        physical=day["physical"][actor];before=result["day_starts"][DAY][actor]
        segments=event_segments(result["events"],actor,start_us,end_us)
        counts=delta(day["counts"][actor],prior["counts"][actor])
        windows=[(0,120),(120,600),(600,2000),(2000,6000),(6000,11520),(11520,17280)]
        window_rows=Any[]
        for (lo,hi) in windows
            actions=Dict{String,Float64}()
            for s in segments
                sec=max(0,min(s["end_second"],hi)-max(s["start_second"],lo))
                sec>0 && (actions[s["action"]]=get(actions,s["action"],0.)+sec)
            end
            push!(window_rows,Dict("start"=>lo,"end"=>hi,"inferred_actions"=>actions))
        end
        rows[actor]=Dict("counts_delta"=>counts,
            "event_interval_action_totals"=>group_segments(segments,s->s["action"]),
            "move_scan_by_method"=>group_segments(filter(s->s["action"] in ("walk","scan","run"),segments),
                s->join([s["action"],string(s["purpose_family"]),string(s["method"]),string(s["configured_rule"])],"|")),
            "windows"=>window_rows,"night"=>getv(getv(day,"night_activity"),actor),
            "sleep_cycle"=>pick(day["sleep"][actor]["sleep"]["cycle"],("day","status","rest_us","completed_us","last_rest_executed_us")),
            "home_events"=>filter(e->e["actor"]==actor,getv(day["home_activity"],"events",Any[])),
            "home_day"=>getv(getv(day["home_activity"],"actors"),actor),
            "camp_events"=>filter(e->e["actor"]==actor,getv(getv(day,"camp_activity"),"events",Any[])),
            "body_before"=>before["body"],"body_after"=>physical["body"],
            "position_before"=>before["position"],"position_after"=>physical["position"],
            "inventory_before"=>before["inventory"],"inventory_after"=>physical["inventory"],
            "personal_stock_before"=>before["personal_stock"],"personal_stock_after"=>physical["personal_stock"],
            "house_delta"=>delta(pick(physical["house_attention"],("idle_ticks","sleep_ticks","travel_ticks","entries")),
                pick(before["house_attention"],("idle_ticks","sleep_ticks","travel_ticks","entries"))),
            "house_records_today"=>filter(r->start_us<=get(r,"us",-1)<=end_us,physical["house_attention"]["records"]),
            "capacity_records_today"=>filter(r->start_us<=get(r,"us",-1)<=end_us,physical["activity_capacity_plan"]["records"]),
            "predictability"=>getv(getv(day,"predictability"),actor),
            "event_segments"=>segments,
            "physical_keys"=>collect(keys(physical)),"routes"=>physical["routes"])
    end
    Dict("run"=>run,"day"=>DAY,"start_us"=>start_us,"day_seconds"=>day_us/1e6,
        "performance"=>getv(day,"performance"),"actors"=>rows,
        "classroom"=>getv(day,"social_teaching_course"),
        "food_resources_keys"=>collect(keys(day["food_resources"])),
        "world_checkpoint_keys"=>collect(keys(result["world_checkpoint"])),
        "sleep_keys"=>Dict(a=>collect(keys(day["sleep"][a])) for a in actors),
        "limitations"=>["Event durations are inferred from change records; verify against exact daily action counter deltas before interpreting them.",
            "No per-tick daytime position trace in events; night distance is the recorded per-tick displacement total."])
end
report=Dict(label=>examine(run) for (label,run) in RUNS)
write(joinpath(OUT,"day5-evidence.json"),JSON3.write(report))
println(JSON3.write(Dict(label=>Dict("performance"=>r["performance"],"actors"=>Dict(a=>pick(v,("counts_delta","house_delta","home_day","night")) for(a,v) in r["actors"]),
    "food_resources_keys"=>r["food_resources_keys"],"world_checkpoint_keys"=>r["world_checkpoint_keys"],"sleep_keys"=>r["sleep_keys"]) for(label,r) in report)))
