# Observer-only diagnostics. These world positions and exact camp crossings must
# never be read by the actor's forecast or learning adapter.
function predictability_activity_attach!(storage,positions,home,radius)
    get!(storage,"predictability_activity") do
        D("day"=>0,"previous"=>copy(positions),"inside"=>D(a=>hypot(p[1]-home[1],p[2]-home[2])<=radius for (a,p) in positions),
          "night"=>D(),"actors"=>D(),"events"=>Any[])
    end
end
function predictability_activity_tick!(state,positions,home,radius,inventory,plans,phase,now,day_us;
        collapsed=(),sleeping=(),paused=(),house_paused=(),focused=())
    day=div(now,day_us)+1
    if state["day"]!=day
        state["day"]=day;empty!(state["night"]);empty!(state["actors"]);empty!(state["events"])
        for actor in keys(positions)
            state["night"][actor]=D("counts"=>D(),"cognition"=>D(),"inside_ticks"=>0,"outside_ticks"=>0,"distance"=>0.)
            state["actors"][actor]=D("departures"=>0,"returns"=>0)
        end
    end
    for (actor,position) in positions
        inside=hypot(position[1]-home[1],position[2]-home[2])<=radius
        if inside!=state["inside"][actor]
            kind=inside ? "return" : "departure"
            state["actors"][actor][inside ? "returns" : "departures"]+=1
            push!(state["events"],D("actor"=>actor,"us"=>now+1_000_000,"kind"=>kind,
                "position"=>collect(position),"load"=>inventory[actor]))
            state["inside"][actor]=inside
        end
        if phase=="night"
            row=state["night"][actor]
            mode=actor in collapsed ? "collapsed" : actor in sleeping ? "sleep" :
                actor in paused ? "post_return_idle" : actor in house_paused ? "house_idle" :
                actor in focused ? "focused" : "normal"
            row["cognition"][mode]=get(row["cognition"],mode,0)+1
            action=mode in ("normal","focused") ? string(get(get(plans,actor,D()),"action","unrecorded")) : mode
            row["counts"][action]=get(row["counts"],action,0)+1
            row[inside ? "inside_ticks" : "outside_ticks"]+=1
            prior=state["previous"][actor]
            row["distance"]+=hypot(position[1]-prior[1],position[2]-prior[2])
        end
        state["previous"][actor]=position
    end
    nothing
end
function predictability_performance(started,gc_before,checkpoint_seconds)
    elapsed=(time_ns()-started)/1e9
    gc_diff=Base.GC_Diff(Base.gc_num(),gc_before)
    D("total_seconds"=>elapsed,"checkpoint_seconds"=>checkpoint_seconds,
      "simulation_seconds"=>elapsed-checkpoint_seconds,"allocated_bytes"=>gc_diff.allocd,
      "gc_seconds"=>gc_diff.total_time/1e9)
end
