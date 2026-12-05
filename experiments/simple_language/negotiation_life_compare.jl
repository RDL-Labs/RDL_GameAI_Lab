# Observer-only companion to the concept/ref speech and retention report.
using JSON3, Statistics
function negotiation_life_summary(run)
    completed=JSON3.read(read(joinpath(run,"completed.json"),String))
    completed.completed || error("completed experiment required")
    result=JSON3.read(read(joinpath(run,"run/result.json"),String))
    summary=JSON3.read(read(joinpath(run,"run/summary.json"),String))
    days=result.daily;actors=sort!(String.(collect(keys(result.final_agents))))
    length(days)==completed.requested_days || error("incomplete days")
    bodies=Dict(actor=>Dict(
        "alive_all_day_ends"=>all(day.physical[actor].body.alive for day in days),
        "incapacitated_day_ends"=>[d for (d,day) in enumerate(days) if day.physical[actor].body.incapacitated],
        "minimum_day_end_fat"=>minimum(day.physical[actor].body.fat for day in days),
        "final"=>Dict(key=>get(days[end].physical[actor].body,key,nothing)
            for key in ("alive","incapacitated","sugar","fat","tissue","amino","body_demand"))) for actor in actors)
    timings=[JSON3.read(line).performance for line in eachline(joinpath(run,"checkpoints/performance.jsonl")) if !isempty(strip(line))]
    length(timings)==length(days) || error("missing day timing")
    teacher=Dict{String,Int}()
    for day in days
        haskey(day,:symbol_diary_meeting) || continue
        status=String(day.symbol_diary_meeting.status)
        teacher[status]=get(teacher,status,0)+1
    end
    Dict("run"=>abspath(run),"days"=>length(days),"completed"=>completed,
        "measurement"=>get(summary,:measurement,nothing),"bodies"=>bodies,
        "trade_counts"=>result.portable_items.counts,
        "aid_transfers"=>count(e->e.action=="give" && e.status=="transferred",result.events),
        "diaries"=>sum(length(day.symbol_diary) for day in days),"teacher_meetings"=>teacher,
        "daily_performance"=>timings,
        "timing"=>Dict("day_total_seconds"=>sum(p.total_seconds for p in timings),
            "day_simulation_seconds"=>sum(p.simulation_seconds for p in timings),
            "day_checkpoint_seconds"=>sum(p.checkpoint_seconds for p in timings),
            "day_total_median_seconds"=>median([p.total_seconds for p in timings]),
            "day_total_max_seconds"=>maximum(p.total_seconds for p in timings),
            "slowest_day"=>argmax([p.total_seconds for p in timings])))
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("usage: negotiation_life_compare.jl COMPLETED_RUN COMPLETED_BASELINE")
    report=Dict("current"=>negotiation_life_summary(ARGS[1]),
        "baseline"=>negotiation_life_summary(ARGS[2]),
        "limits"=>["Body extrema are day-end only, not continuous minima.",
            "Single runs differ in behavior and teacher API output; elapsed difference is not isolated language overhead.",
            "Observer checkpoint extraction ran concurrently at selected days; no controlled performance benchmark."])
    output=joinpath(ARGS[1],"analysis","negotiation-life-comparison.json")
    mkpath(dirname(output));write(output,JSON3.write(report))
    for key in ("current","baseline")
        row=report[key]
        println(key," ",JSON3.write(Dict(k=>row[k] for k in
            ("days","measurement","trade_counts","bodies","aid_transfers","diaries","teacher_meetings","timing"))))
    end
    println("OUTPUT ",output)
end
