using JSON3
loadjson(path)=JSON3.read(read(path,String),Dict{String,Any})
output=ARGS[1];reference=ARGS[2]
current=loadjson(joinpath(output,"run/result.json"))
prior=loadjson(joinpath(reference,"run/result.json"))
analysis=loadjson(joinpath(output,"analysis/report.json"))
actors=analysis["actors"]
fields=("physical","digestion","counts","home_activity","camp_activity","food_resources",
    "consumed","ground","shared_stock","discarded_food","replenished_food")
checks=Dict(field=>[day for day in eachindex(current["daily"]) if
    get(current["daily"][day],field,nothing)!=get(prior["daily"][day],field,nothing)] for field in fields)
trade_fields=Dict{String,Any}()
for key in ("counts","negotiations")
    trade_fields[key]=[day for day in eachindex(current["daily"]) if
        get(current["daily"][day]["portable_items"],key,nothing)!=
        get(prior["daily"][day]["portable_items"],key,nothing)]
end
final_day=last(current["daily"])
diaries=[day["symbol_diary"][actor] for day in current["daily"] for actor in actors]
summaries=Dict(actor=>Dict(
    "new_names"=>sum(length(day["symbol_diary"][actor]["created_names"]) for day in current["daily"]),
    "day1_words"=>length(first(current["daily"])["symbol_diary"][actor]["available_vocabulary"]),
    "day10_words"=>length(final_day["symbol_diary"][actor]["available_vocabulary"]),
    "day10_energy"=>final_day["digestion"][actor]["macronutrients"]["energy"],
    "alive"=>final_day["digestion"][actor]["macronutrients"]["alive"],
    "last_text"=>final_day["symbol_diary"][actor]["text"]) for actor in actors)
scope_counts=Dict{String,Int}()
for diary in diaries,entry in diary["entries"],annotation in entry["annotations"]
    key=annotation["scope"];scope_counts[key]=get(scope_counts,key,0)+1
end
comparison=Dict("different_days_by_field"=>checks,"different_days_trade"=>trade_fields,
    "diary_count"=>length(diaries),"written"=>count(d->d["status"]=="written",diaries),
    "created_names"=>sum(length(d["created_names"]) for d in diaries),
    "diary_seconds"=>sum(d["metrics"]["seconds"] for d in diaries),
    "diary_allocated_bytes"=>sum(d["metrics"]["bytes"] for d in diaries),
    "diary_gc_seconds"=>sum(d["metrics"]["gc_seconds"] for d in diaries),
    "diary_seconds_after_day1"=>sum(d["metrics"]["seconds"] for d in diaries if d["day"]>1),
    "diary_scopes"=>scope_counts,"actors"=>summaries,
    "trade_counts"=>final_day["portable_items"]["counts"],
    "negotiation_counts"=>final_day["portable_items"]["negotiations"]["counts"],
    "measurement"=>loadjson(joinpath(output,"completed.json"))["measurement"],
    "reference_measurement"=>loadjson(joinpath(reference,"completed.json"))["measurement"],
    "same_input_except_diary"=>analysis["same_input_except_days_and_diary_flags"],
    "limits"=>"Daily selected complete objects only; no full internal graph or RNG comparison. New lexical state is intentionally different.")
write(joinpath(output,"analysis/comparison.json"),JSON3.write(comparison))
println(JSON3.write(comparison))
