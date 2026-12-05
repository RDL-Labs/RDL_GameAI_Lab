using JSON3, Dates

# Observer only: retain compact evidence from the completed normal-clock run.
# Saved action events are change records, not an action-duration counter.
function summarize_teaching_runtime_run(run)
    read_json(path)=JSON3.read(read(path,String),Dict{String,Any})
    result=read_json(joinpath(run,"run/result.json"))
    completed=read_json(joinpath(run,"completed.json"))
    conditions=read_json(joinpath(run,"conditions.json"))
    language=read_json(joinpath(run,"analysis/negotiation-normal-only.json"))
    input=read_json(joinpath(run,"input.json"))
    day_us=input["clock"]["day_us"]
    @assert completed["completed_days"]==length(result["daily"])==conditions["requested_days"]
    performance=[JSON3.read(line,Dict{String,Any}) for line in eachline(joinpath(run,"checkpoints/performance.jsonl"))]
    daily=Any[]; windows=Any[]
    for (day_number,day) in enumerate(result["daily"])
        training=day["social_vocabulary_training"]
        push!(daily,Dict("day"=>day_number,"course"=>day["social_teaching_course"],
            "vocabulary"=>training))
        day_number<=5 || continue
        start_us=(day_number-1)*day_us
        window_events=filter(event->start_us<=event["us"]<start_us+120_000_000,result["events"])
        for actor in conditions["actors"]
            own=filter(event->event["actor"]==actor,window_events)
            action_counts=Dict{String,Int}()
            for event in own
                action=event["action"]
                action_counts[action]=get(action_counts,action,0)+1
            end
            selected=filter(own) do event
                method=get(event,"method",nothing)
                (method!==nothing && startswith(method,"social_")) ||
                    event["action"] in ("eat","retrieve","process_food","pickup","deposit","fish")
            end
            push!(windows,Dict("day"=>day_number,"actor"=>actor,
                "saved_action_event_counts"=>action_counts,"selected_events"=>selected))
        end
    end
    totals=Dict(key=>sum(row["performance"][key] for row in performance)
        for key in ("simulation_seconds","checkpoint_seconds","total_seconds","allocated_bytes","gc_seconds"))
    final_body=Dict(actor=>result["daily"][end]["physical"][actor]["body"] for actor in conditions["actors"])
    report=Dict("schema"=>"teaching-runtime-outcome-v1","run"=>abspath(run),
        "source_head"=>conditions["source_head"],"completed"=>completed,
        "elapsed_seconds"=>Dates.value(DateTime(completed["ended_utc"])-DateTime(completed["started_utc"]))/1000,
        "performance_daily"=>performance,"performance_totals"=>totals,
        "daily_training"=>daily,"classroom_windows"=>windows,"final_body"=>final_body,
        "digestion_energy_residual"=>Dict(actor=>result["digestion"][actor]["energy_residual"] for actor in conditions["actors"]),
        "normal_negotiation_counts"=>language["normal_totals_from_saved_records"],
        "normal_negotiation_concepts"=>language["concept_totals_from_saved_records"],
        "trade"=>language["trade"],"scope"=>"saved daily training snapshots and saved action events; no inference of unrecorded eligibility reasons; no replay")
    output=joinpath(run,"analysis/teaching-runtime-outcome.json")
    write(output,JSON3.write(report))
    println(JSON3.write(Dict("output"=>output,"elapsed_seconds"=>report["elapsed_seconds"],
        "performance_totals"=>totals,"all_alive"=>all(body["alive"] for body in values(final_body)),
        "trade_counts"=>language["trade"]["cumulative_counts"])))
    report
end

abspath(PROGRAM_FILE)==abspath(@__FILE__) && summarize_teaching_runtime_run(only(ARGS))
