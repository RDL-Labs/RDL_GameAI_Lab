# Optional read-only hooks on a disposable LW copy. The controller sees the
# same observations and makes the same draws. No time or actor filter in LW.
const DAY_SUBJECT=ARGS[6]
const DAY_TRACE_IO=Ref{IO}()
const DAY_ROW=Dict{String,Any}()

function install_far_decision_audit!(swap)
    anchor="capacity_mode=configured_capacity_request!(mb_maps[a],w.bodies[a],home,at_home,w.inventory[a],now,loops[a][\"home\"])"
    swap(anchor,chop(anchor)*";trace_capacity=a==Main.DAY_SUBJECT)")
    anchor="plan=choose_method!(s,candidates,source;observe_distribution=route_review)"
    swap(anchor,"""if a==Main.DAY_SUBJECT
                                route_review=Main.day_navigation_review(route_review,family,target)
                            end
                            $anchor
                            a==Main.DAY_SUBJECT && (Main.DAY_ROW["chosen"]=get(plan,"method",nothing))""")
    anchor="            plans[a]=plan"
    swap(anchor,"""            if a==Main.DAY_SUBJECT
                Main.day_trace_plan!(sec,w,a,plan,loops[a],returning,capacity_mode,mb_maps[a],at_home,phase,yaw[a])
            end
$anchor""")
end

function install_day_capacity_audit!(swap)
    anchor="function configured_capacity_request!(map,body,home,at_home,load,now,loop)"
    swap(anchor,chop(anchor)*";trace_capacity=false)")
    anchor="selection=choose_method!(choice_loop,choices,\"capacity:\$now\")"
    swap(anchor,chop(anchor)*";observe_distribution=trace_capacity ? Main.day_capacity_review! : nothing)")
end

include("day_recall.jl")

# Copy scalars only. No references to mutable decision state survive a tick.
function day_trace_fields(d,keys)
    d isa AbstractDict || return nothing
    Dict{String,Any}(k=>d[k] for k in keys if haskey(d,k) &&
        (d[k] isa AbstractString || (d[k] isa Real && isfinite(d[k]))))
end
day_trace_get(d,k)=d isa AbstractDict ? get(d,k,nothing) : nothing
function day_weights(loop,options,probabilities)
    [begin
        parts=LW.method_score_parts(loop,c)
        m=c["method"]
        node=loop.methods[m]
        (;method=m,action=get(c,"action",nothing),direction=get(c,"direction",nothing),
          priority=c["priority"],parts.learned,parts.penalty,prior=get(c,"observation_log_prior",0.),
          H=node.H,node.threshold,forecast_H=get(c,"forecast_H",nothing),parts.score,
          probability=probabilities===nothing ? nothing : probabilities[i])
    end for (i,c) in enumerate(options)]
end
function day_capacity_review!(loop,options,probabilities)
    DAY_ROW["capacity_choices"]=day_weights(loop,options,probabilities)
    nothing
end
function day_navigation_review(original,family,target)
    function observe(loop,options,probabilities)
        original===nothing || original(loop,options,probabilities)
        DAY_ROW["family"]=family
        DAY_ROW["H"]=loop.H
        DAY_ROW["threshold"]=loop.threshold
        DAY_ROW["target"]=day_trace_fields(target,("distance","right","forward","ref"))
        DAY_ROW["options"]=day_weights(loop,options,probabilities)
        nothing
    end
end

function day_trace_plan!(sec,w,a,plan,loops,returning,mode,memory,at_home,phase,yaw)
    row=DAY_ROW
    row["sec"]=sec
    row["position"]=w.positions[a]
    row["yaw"]=yaw
    row["load"]=w.inventory[a]
    row["home_H"]=loops["home"].H
    row["food_H"]=loops["food"].H
    row["returning"]=returning
    row["at_home"]=at_home
    row["phase"]=phase
    row["mode"]=mode
    row["plan"]=day_trace_fields(plan,("method","action","purpose_family","direction","configured_rule","status","scan_angle","selection_probability"))
    parent=day_trace_get(day_trace_get(memory,"parent_mb"),"active")
    row["home_parent"]=day_trace_fields(day_trace_get(parent,"home"),("applied_H","actions","started_us","deadline_us","stagnation","delay"))
    row["daily"]=day_trace_fields(day_trace_get(day_trace_get(memory,"daily_plan"),"active"),
        ("stage","choice","acquired","delivered","closed","deadline_us","started_us"))
    capacity=w.bodies[a].activity_capacity
    if capacity!==nothing
        row["wear"]=capacity.physical.wear
        row["fatigue"]=capacity.fatigue
        state=memory["activity_capacity_plan"]
        records=state["records"]
        if !isempty(records) && last(records)["us"]==sec*1_000_000
            row["capacity_review"]=last(records)
        end
        row["forced_sleep"]=get(state,"forced_sleep",0)
    end
    println(DAY_TRACE_IO[],JSON3.write(row))
    empty!(row)
end

if abspath(PROGRAM_FILE)==@__FILE__
    @assert DAY_SUBJECT in LW.IDS
    open(joinpath(ARGS[2],"decisions-"*DAY_SUBJECT*".jsonl"),"w") do io
        DAY_TRACE_IO[]=io
        run_village_day(ARGS[1],ARGS[2],ARGS[3]=="off" ? nothing : parse(Int,ARGS[3]),
            ARGS[4]=="off" ? nothing : parse(Int,ARGS[4]),parse(Int,ARGS[5]);
            fixed_night_wait=!("--allow-night-activity" in ARGS))
    end
end
