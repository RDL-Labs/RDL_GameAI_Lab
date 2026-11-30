# Read-only analysis of saved LW results. Does not load LW or rerun a simulation.
# Usage: julia --project=. aid_deliberation_summary.jl RUN [BASELINE|-] [OUTPUT]
using JSON3, Dates, Statistics

function aid_summary_json(path)
    contents=read(path,String)
    # Windows PowerShell's worker JSON has a UTF-8 BOM.
    startswith(contents,'\ufeff') && (contents=chop(contents;head=1,tail=0))
    JSON3.read(contents,Dict{String,Any})
end
aid_summary_optional(path)=isfile(path) ? aid_summary_json(path) : nothing
aid_summary_get(value,key,default=nothing)=value===nothing ? default : get(value,key,default)
aid_summary_fields(value,keys)=value===nothing ? nothing : Dict(key=>get(value,key,nothing) for key in keys)
const AID_SUMMARY_COUNTERS=("decisions","reviewed","evaluation_changed","resampled","changed","unobserved","committed","held","cost_total","seconds_total")
const AID_SUMMARY_ACTIONS=("request","give","refuse","eat","retrieve","pickup","fish","process_food",
    "walk","rest","collapsed","item_offer","item_accept","item_decline")

function aid_summary_counters(state)
    state===nothing && return nothing
    aid_summary_fields(state,AID_SUMMARY_COUNTERS)
end

function aid_summary_add_counters(states,keys)
    present=filter(!isnothing,states)
    isempty(present) && return nothing
    Dict(key=>all(state->get(state,key,nothing) isa Number,present) ?
        sum(state[key] for state in present) : nothing for key in keys)
end

function aid_summary_checkpoint_gaps(run)
    directory=joinpath(run,"checkpoints")
    isdir(directory) || return Any[]
    checkpoints=sort(filter(path->occursin(r"^day-\d+\.jls$",basename(path)),readdir(directory;join=true)))
    [Dict("day"=>parse(Int,match(r"day-(\d+)",basename(checkpoints[index])).captures[1]),
        "seconds_between_saved_checkpoints"=>mtime(checkpoints[index])-mtime(checkpoints[index-1]))
        for index in 2:length(checkpoints)]
end

function aid_summary_worker(run)
    worker=aid_summary_optional(run*"-worker.exit.json")
    worker===nothing && return nothing
    # DateTime parses milliseconds; sub-ms precision is irrelevant to this wall interval.
    parse_utc(value)=DateTime(first(value,23),dateformat"yyyy-mm-ddTHH:MM:SS.sss")
    seconds=(Dates.value(parse_utc(worker["ended_utc"])-parse_utc(worker["started_utc"])))/1000
    merge(worker,Dict("wall_seconds"=>seconds))
end

function aid_summary_run(run)
    run=abspath(run)
    result=aid_summary_json(joinpath(run,"run/result.json"))
    completed=aid_summary_optional(joinpath(run,"completed.json"))
    native_summary=aid_summary_json(joinpath(run,"run/summary.json"))
    input=aid_summary_json(joinpath(run,"input.json"))
    daily=get(result,"daily",Any[])
    isempty(daily) && error("no saved daily results")
    actors=sort!(collect(keys(last(daily)["physical"])))
    relations=get(result,"social_relationships",nothing)
    actor_summaries=Any[]
    states=Any[]
    latest_records=Dict{String,Any}()
    captured=Dict{Tuple{String,String,String},Any}()
    for actor in actors
        relation=aid_summary_get(relations,actor)
        state=aid_summary_get(relation,"aid_deliberation")
        push!(states,aid_summary_counters(state))
        latest_records[actor]=aid_summary_get(state,"records",Any[])
        snapshots=[aid_summary_get(aid_summary_get(day,"social_relationships"),actor) for day in daily]
        push!(snapshots,relation)
        for snapshot in snapshots
            saved=aid_summary_get(snapshot,"aid_deliberation")
            for record in aid_summary_get(saved,"records",Any[])
                key=(actor,string(get(record,"channel","unknown")),string(record["source"]))
                captured[key]=merge(Dict("actor"=>actor),record)
            end
        end
        physical=last(daily)["physical"][actor]
        metabolism=aid_summary_get(get(result,"digestion",nothing),actor)
        macros=aid_summary_get(metabolism,"macronutrients")
        actor_counts=aid_summary_get(get(result,"counts",nothing),actor,Dict())
        outcomes=aid_summary_get(aid_summary_get(relation,"aid"),"outcome_counts",Dict())
        outcome_totals=Dict{String,Int}()
        for by_peer in values(outcomes), (status,count) in by_peer
            outcome_totals[status]=get(outcome_totals,status,0)+Int(count)
        end
        visual=aid_summary_get(relation,"visual_aid")
        push!(actor_summaries,Dict("actor"=>actor,
            "deliberation_enabled"=>get(input["scene"],"aid_deliberation",false),
            "deliberation_state_present"=>state!==nothing,
            "deliberation"=>aid_summary_counters(state),
            "body"=>get(physical,"body",nothing),
            "inventory"=>get(physical,"inventory",nothing),"personal_stock"=>get(physical,"personal_stock",nothing),
            "nutrition"=>aid_summary_fields(macros,("ingested","spent","conversion_loss","excreted","unmet","energy")),
            "eaten"=>aid_summary_get(metabolism,"eaten"),
            "energy_residual"=>aid_summary_get(metabolism,"energy_residual"),
            "actions"=>Dict(action=>get(actor_counts,action,0) for action in AID_SUMMARY_ACTIONS),
            "aid_request_outcomes"=>outcome_totals,
            "visual_aid"=>aid_summary_fields(visual,("decisions","candidates","selected","transferred","abandoned"))))
    end
    daily_summaries=Any[]
    previous_counts=Dict{String,Any}()
    for (index,day) in enumerate(daily)
        by_actor=Dict{String,Any}()
        for actor in actors
            cumulative=get(day["counts"],actor,Dict())
            previous=get(previous_counts,actor,Dict())
            # Daily counts are cumulative snapshots. Difference exactly once.
            counts=Dict(action=>get(cumulative,action,0)-get(previous,action,0) for action in AID_SUMMARY_ACTIONS)
            all(>=(0),values(counts)) || error("action counters moved backwards")
            by_actor[actor]=counts
            previous_counts[actor]=cumulative
        end
        stock=sum(get(physical,"inventory",0)+get(physical,"personal_stock",0) for physical in values(day["physical"]))
        food_balance=result["initial_food"]+get(day,"replenished_food",0)-
            (day["consumed"]+get(day,"discarded_food",0)+day["ground"]+get(day,"shared_stock",0)+stock)
        push!(daily_summaries,Dict("day"=>index,"actions"=>by_actor,"food_balance_residual"=>food_balance))
    end
    give_events=filter(event->get(event,"action",nothing)=="give",get(result,"events",Any[]))
    transfers=filter(event->get(event,"status",nothing)=="transferred",give_events)
    visual_transfers=count(event->startswith(string(get(event,"method","")),"visual_give:"),transfers)
    requested_transfers=sum(get(actor["aid_request_outcomes"],"given",0) for actor in actor_summaries)
    visual_counter=sum((get(actor["visual_aid"],"transferred",0) for actor in actor_summaries if actor["visual_aid"]!==nothing);init=0)
    items=get(result,"portable_items",nothing)
    negotiation=aid_summary_get(items,"negotiations")
    captured_records=sort!(collect(values(captured));by=record->(record["us"],record["actor"],record["channel"],record["source"]))
    total=aid_summary_add_counters(states,AID_SUMMARY_COUNTERS)
    checkpoint_gaps=aid_summary_checkpoint_gaps(run)
    Dict("run_directory"=>run,"days"=>length(daily),"requested_days"=>input["config"]["days"],
        "completed_days"=>aid_summary_get(completed,"days"),"worker"=>aid_summary_worker(run),
        "native_main_timing"=>completed===nothing ? nothing : Dict("seconds"=>completed["seconds"],
            "allocated_bytes"=>completed["bytes"],"gc_seconds"=>completed["gctime"]),
        "integrated_measurement"=>get(native_summary,"measurement",nothing),
        "checkpoint_gaps"=>checkpoint_gaps,
        "checkpoint_gap_mean_seconds"=>isempty(checkpoint_gaps) ? nothing : mean(row["seconds_between_saved_checkpoints"] for row in checkpoint_gaps),
        "timing_note"=>"Checkpoint gaps are saved-file wall-time intervals, including saving and scheduling, not per-day CPU time. Deliberation seconds_total is elapsed call time, not CPU time, and may include compilation.",
        "actors"=>actor_summaries,"daily"=>daily_summaries,
        "deliberation"=>Dict("state_actors"=>count(!isnothing,states),"totals"=>total,
            "missing_note"=>"Absent state means not recorded; it is not a measured zero.",
            "daily_snapshot_unique_records"=>length(captured_records),
            "record_coverage_of_decisions"=>total===nothing || total["decisions"]==0 ? nothing : length(captured_records)/total["decisions"],
            "latest_bounded_records"=>latest_records,
            "captured_changed_records"=>filter(record->get(record,"changed",false),captured_records)),
        "aid"=>Dict("requested_transfers_counter"=>requested_transfers,"visual_transfers_counter"=>visual_counter,
            "transfers_from_counters"=>requested_transfers+visual_counter,
            "give_action_count"=>sum(actor["actions"]["give"] for actor in actor_summaries),
            "give_transfer_events"=>length(transfers),"visual_transfer_events"=>visual_transfers,
            "other_transfer_events"=>length(transfers)-visual_transfers,
            "give_event_statuses"=>Dict(string(status)=>count(event->get(event,"status",nothing)==status,give_events)
                for status in unique(get(event,"status",nothing) for event in give_events)),
            "note"=>"Requested received and visual transferred are separate cumulative counters. Give actions/events are shown separately; events may be coalesced and are not a universal quantity ledger."),
        "trade"=>Dict("item_counts"=>aid_summary_get(items,"counts"),"negotiation_counts"=>aid_summary_get(negotiation,"counts")),
        "food"=>Dict("initial"=>result["initial_food"],"added"=>get(result,"replenished_food",0),
            "consumed"=>result["consumed"],"discarded"=>get(result,"discarded_food",0),
            "ground"=>result["ground"],"shared"=>get(result,"shared_stock",0),"expired_fish"=>get(result,"expired_fish",nothing)))
end

function aid_summary_main(arguments)
    length(arguments) in 1:3 || error("usage: aid_deliberation_summary.jl RUN [BASELINE|-] [OUTPUT]")
    summary=aid_summary_run(arguments[1])
    if length(arguments)>=2 && arguments[2]!="-"
        baseline=aid_summary_run(arguments[2])
        summary["baseline_reference"]=Dict(key=>baseline[key] for key in
            ("run_directory","days","native_main_timing","integrated_measurement","aid","trade","deliberation"))
        summary["comparison_note"]="Separate runs can differ in code, behavior, compilation and machine load. Timing differences are descriptive, not the isolated cost of deliberation."
    end
    destination=length(arguments)==3 ? abspath(arguments[3]) : joinpath(abspath(arguments[1]),"aid_deliberation_summary.json")
    mkpath(dirname(destination))
    open(destination,"w") do io
        JSON3.pretty(io,summary);println(io)
    end
    println(JSON3.write(Dict("summary"=>destination,"days"=>summary["days"],
        "native_main_timing"=>summary["native_main_timing"],"deliberation"=>summary["deliberation"]["totals"],
        "aid"=>summary["aid"],"trade"=>summary["trade"])))
    summary
end

if abspath(PROGRAM_FILE)==@__FILE__
    aid_summary_main(ARGS)
end
