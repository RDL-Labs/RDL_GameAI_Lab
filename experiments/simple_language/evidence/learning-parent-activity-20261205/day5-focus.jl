using JSON3
const ROOT=@__DIR__
report=JSON3.read(read(joinpath(ROOT,"day5-evidence.json"),String),Dict{String,Any})
function method_family(row)
    method=get(row,"method",nothing);method===nothing && return "<none>"
    startswith(method,"cue:") && return join(split(method,':')[1:2],":")
    startswith(method,"ground_") && return "ground"
    startswith(method,"step_") && return "step"
    startswith(method,"reposition_") && return "reposition"
    first(split(method,':'))
end
function group(rows,f)
    out=Dict{String,Float64}()
    for row in rows
        key=f(row);out[key]=get(out,key,0.)+row["duration_seconds"]
    end
    Dict(k=>v for(k,v) in sort!(collect(out);by=p->-p.second))
end
function small(row)
    Dict(k=>row[k] for k in ("start_second","end_second","duration_seconds","action","method","purpose_family","configured_rule","status"))
end
out=Dict{String,Any}()
for (label,run) in report
    actors=Dict{String,Any}()
    for(actor,row) in run["actors"]
        seg=row["event_segments"]
        inferred=Dict(k=>v["seconds"] for(k,v) in row["event_interval_action_totals"])
        counts=row["counts_delta"]
        diffs=Dict(k=>get(inferred,k,0)-get(counts,k,0) for k in union(keys(inferred),keys(counts)) if get(inferred,k,0)!=get(counts,k,0))
        moves=filter(s->s["action"] in ("walk","scan","run"),seg)
        houses=filter(s->occursin("house",string(s["method"])) || occursin("sleep",string(s["method"])),seg)
        markers=filter(s->!(s["action"] in ("walk","scan")) &&
            (s["duration_seconds"]>=30 || s["action"]!="rest"),seg)
        actors[actor]=Dict("counter_mismatches"=>diffs,"move_purpose_seconds"=>group(moves,s->string(s["purpose_family"])),
            "move_method_family_seconds"=>group(moves,method_family),
            "rest_method_seconds"=>group(filter(s->s["action"]=="rest",seg),s->string(s["method"])),
            "house_sleep_segments"=>small.(houses),"milestones"=>small.(markers),
            "first_300_seconds"=>small.(filter(s->s["start_second"]<300,seg)),
            "camp_events"=>row["camp_events"],"home_events"=>row["home_events"],
            "predictability"=>row["predictability"])
    end
    courses=run["classroom"]
    out[label]=Dict("actors"=>actors,"classroom"=>courses)
end
write(joinpath(ROOT,"day5-focus.json"),JSON3.write(out))
println(JSON3.write(Dict(l=>Dict("actors"=>Dict(a=>Dict(k=>v[k] for k in ("counter_mismatches","move_purpose_seconds","move_method_family_seconds","rest_method_seconds")) for(a,v) in r["actors"])) for(l,r) in out)))
