using JSON3, Statistics, Dates
const CURRENT=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-lw-30d-20261204"
const PREVIOUS=raw"C:/Users/ken_m/Documents/Codex/diary-written-retention-lw-30d-20261204"
function timing_review(path)
    summary=JSON3.read(read(joinpath(path,"run/summary.json"),String))
    rows=[JSON3.read(line) for line in eachline(joinpath(path,"checkpoints/performance.jsonl")) if !isempty(strip(line))]
    totals=[Float64(row.performance.total_seconds) for row in rows]
    groups=Dict(string(first(r))*"-"*string(last(r))=>Dict(
        "total_seconds"=>sum(totals[r]),"mean_seconds"=>mean(totals[r]),
        "simulation_seconds"=>sum(Float64(rows[i].performance.simulation_seconds) for i in r),
        "checkpoint_seconds"=>sum(Float64(rows[i].performance.checkpoint_seconds) for i in r))
        for r in (1:5,6:10,11:20,21:30))
    exit=JSON3.read(lstrip(read(joinpath(path,"worker.exit.json"),String),'\ufeff'))
    start=DateTime(String(exit.started_utc)[1:23]);finish=DateTime(String(exit.ended_utc)[1:23])
    Dict("measurement"=>summary.measurement,"worker_elapsed_seconds"=>Dates.value(finish-start)/1000,
        "worker_exit_code"=>exit.exit_code,"days"=>length(rows),"daily_total_seconds"=>sum(totals),
        "median_day_seconds"=>median(totals),"slowest_day"=>argmax(totals),"slowest_day_seconds"=>maximum(totals),
        "fastest_day"=>argmin(totals),"fastest_day_seconds"=>minimum(totals),"groups"=>groups)
end
current=timing_review(CURRENT);prior=timing_review(PREVIOUS)
review=Dict("current"=>current,"previous"=>prior,
    "native_time_change_percent"=>100*(current["measurement"].call_seconds/prior["measurement"].call_seconds-1),
    "scope"=>"single full-run comparison; includes activity and code differences; not isolated training overhead")
write(joinpath(CURRENT,"review-timing.json"),JSON3.write(review))
println(JSON3.write(review))
