module LearningParentRunSummary
using JSON3, Dates, SHA
include("analyze_negotiation_language_run.jl")
const Language = NegotiationLanguageAnalysis
const PERFORMANCE_KEYS = ("simulation_seconds", "checkpoint_seconds", "total_seconds", "allocated_bytes", "gc_seconds")
getv(value, key, default=nothing) = value === nothing ? default : get(value, key, default)
read_json(path) = JSON3.read(read(path, String), Dict{String,Any})
increment!(counts, key) = (counts[String(key)] = get(counts, String(key), 0) + 1)

# Observer only. No simulation, vocabulary injection, RNG or checkpoint restore.
# Parent histories survive across day snapshots, whereas course snapshots are
# day-local. Deduplicate parent events before attributing them to their task key.
function parent_records(daily; final_maps=nothing)
    receipts_by_identity = Dict{Tuple,Any}()
    snapshots = [getv(getv(day, "social_teaching_course"), "learning_parents", Dict()) for day in daily]
    # Day-local snapshots omit yesterday's parent after its final-day close.
    # Merge the final owner state so a day-5 parent closed on day 6 is retained.
    if final_maps !== nothing
        push!(snapshots, Dict(actor => owner_map["social_learning_parent"] for (actor, owner_map) in final_maps
            if haskey(owner_map, "social_learning_parent")))
    end
    for snapshot in snapshots
        for (actor, state) in snapshot
            for record in getv(state, "records", ())
                key = getv(getv(record, "details"), "key")
                identity = (String(actor), getv(record, "event"), getv(record, "us"), key)
                if haskey(receipts_by_identity, identity)
                    isequal(receipts_by_identity[identity]["record"], record) || error("conflicting parent receipt: $identity")
                else
                    receipts_by_identity[identity] = Dict("actor" => String(actor), "key" => key, "record" => record)
                end
            end
        end
    end
    sort!(collect(values(receipts_by_identity)); by=row -> (row["record"]["us"], row["actor"], row["record"]["event"]))
end

function parent_episodes(daily; final_maps=nothing)
    episodes = Dict{Tuple,Any}()
    for row in parent_records(daily; final_maps)
        record = row["record"]; details = getv(record, "details", Dict())
        identity = (row["actor"], row["key"])
        episode = get!(() -> Dict("actor" => row["actor"], "key" => row["key"],
            "event_counts" => Dict{String,Int}(), "pause_reasons" => Dict{String,Int}(),
            "confirmation" => nothing, "closed" => nothing), episodes, identity)
        event = record["event"]; increment!(episode["event_counts"], event)
        event == "begun" && (episode["begun_us"] = record["us"])
        event == "paused" && increment!(episode["pause_reasons"], get(details, "reason", "<missing>"))
        event == "confirmed" && (episode["confirmation"] = details)
        if event == "closed"
            trial = getv(details, "trial", Dict())
            episode["closed"] = Dict("us" => record["us"], "status" => getv(details, "status"),
                "reason" => getv(getv(trial, "evidence"), "reason"),
                "confirmed" => getv(details, "confirmed"), "elapsed" => getv(trial, "elapsed"),
                "forecast" => getv(trial, "forecast"), "H" => getv(trial, "H"), "energy" => getv(trial, "energy"))
        end
    end
    sort!(collect(values(episodes)); by=row -> (get(row, "begun_us", typemax(Int)), row["actor"]))
end

function course_report(daily)
    courses = Dict{String,Any}(); practice = Any[]; event_counts = Dict{String,Int}()
    for (day_number, day) in enumerate(daily)
        for (key, course) in getv(getv(day, "social_teaching_course"), "courses", Dict())
            haskey(courses, key) && error("duplicate day-local course: $key")
            counts = Dict{String,Int}()
            for record in getv(course, "records", ())
                event = record["event"]; increment!(counts, event); increment!(event_counts, event)
                event in ("role_swapped", "completed") || continue
                pair_index = Int(record["pair_index"]); actors = course["actors"]
                details = record["details"]
                response = event == "role_swapped" ? details["practice"] : details
                push!(practice, Dict("day" => day_number, "episode" => key, "event" => event,
                    "us" => record["us"], "concept" => course["concept"],
                    "teacher" => actors[pair_index], "speaker" => actors[pair_index + 1],
                    "source" => course["source"] * ":pair:" * string(pair_index) * ":use",
                    "understood" => getv(response, "understood"),
                    "text" => getv(getv(response, "packet"), "text"),
                    "new_teacher" => event == "role_swapped" ? getv(details, "new_teacher") : nothing))
            end
            courses[key] = Dict("day" => day_number, "concept" => course["concept"],
                "status" => course["status"], "stage" => course["stage"],
                "pair_index" => course["pair_index"], "record_counts" => counts,
                "last_contact" => getv(course, "last_contact"), "parent_withdrawal" => getv(course, "parent_withdrawal"))
        end
    end
    Dict("episodes" => courses, "saved_event_counts" => event_counts, "successful_self_use" => practice,
        "scope" => "bounded course records; role_swapped/completed mean fresh learner speech understood by its peer, not a real trade")
end

function speech_category(source)
    Language.normal_source(source) && return "normal_negotiation"
    startswith(source, "initial-teaching-runtime:") &&
        return endswith(source, ":use") ? "classroom_practice" : "classroom_prompt"
    startswith(source, "negotiation-lesson:") && return "teaching_demonstration"
    "other_source" # Keep unknown source identities; do not assume ordinary negotiation.
end

function word_use(result, actors, day_us, training_days)
    rows = Dict{Tuple,Any}()
    for (identity, record) in Language.unique_records(result, actors; symbol=true)
        record["role"] == "spoken" || continue
        actor = identity[1]; word = record["word"]; source = String(record["source"])
        day = Language.day_of(record["us"], day_us); category = speech_category(source)
        key = (actor, word, record["ref"], day, category)
        row = get!(() -> Dict("actor" => actor, "word" => word, "ref" => record["ref"],
            "day" => day, "category" => category, "post_training" => day > training_days,
            "saved_uses" => 0, "sources" => String[]), rows, key)
        row["saved_uses"] += 1; push!(row["sources"], source)
    end
    sort!(collect(values(rows)); by=row -> (row["day"], row["actor"], row["word"], row["category"], row["ref"]))
end

function summarize(run)
    result = read_json(joinpath(run, "run/result.json")); input = read_json(joinpath(run, "input.json"))
    conditions = read_json(joinpath(run, "conditions.json")); completed = read_json(joinpath(run, "completed.json"))
    daily = result["daily"]; actors = String.(conditions["actors"])
    length(daily) == completed["completed_days"] == conditions["requested_days"] || error("run is incomplete")
    performance = [JSON3.read(line, Dict{String,Any}) for line in eachline(joinpath(run, "checkpoints/performance.jsonl")) if !isempty(strip(line))]
    sort!(performance; by=row -> row["day"])
    [row["day"] for row in performance] == collect(1:length(daily)) || error("daily timing missing or duplicated")
    language = Language.analyze_document(result, input; run=abspath(run))
    training_days = language["training_days"]
    readouts = [Dict("day" => index, "known_words" => Dict(actor =>
        getv(getv(getv(day, "social_vocabulary_training"), actor), "known_words", Dict()) for actor in actors),
        "active_learning_parents" => Dict(actor => getv(state, "active")
            for (actor, state) in getv(getv(day, "social_teaching_course"), "learning_parents", Dict())))
        for (index, day) in enumerate(daily)]
    body = Dict(actor => getv(getv(getv(daily[end], "physical"), actor), "body") for actor in actors)
    Dict("schema" => "learning-parent-run-summary-v1", "run" => abspath(run),
        "source_head" => conditions["source_head"], "input_sha256" => bytes2hex(sha256(read(joinpath(run, "input.json")))),
        "days" => length(daily), "training_days" => training_days,
        "elapsed_seconds" => Dates.value(DateTime(completed["ended_utc"]) - DateTime(completed["started_utc"])) / 1000,
        "wrapper_measurement" => Dict(key => getv(completed, key)
            for key in ("wrapper_seconds", "wrapper_allocated_bytes", "wrapper_gc_seconds")),
        "measurement" => getv(read_json(joinpath(run, "run/summary.json")), "measurement"),
        "performance_daily" => performance,
        "performance_totals" => Dict(key => sum(row["performance"][key] for row in performance) for key in PERFORMANCE_KEYS),
        "parent_state_recorded" => any(haskey(getv(day, "social_teaching_course", Dict()), "learning_parents") for day in daily),
        "learning_parents" => parent_episodes(daily; final_maps=getv(result, "mb_map")), "classroom" => course_report(daily),
        "daily_readouts" => readouts, "own_spoken_symbol_uses" => word_use(result, actors, language["day_us"], training_days),
        "normal_negotiation_counts" => language["normal_totals_from_saved_records"],
        "normal_negotiation_concepts" => language["concept_totals_from_saved_records"],
        "normal_negotiation_by_actor" => Dict(actor => Dict("concepts" => row["concepts"], "coverage" => row["coverage"],
            "daily" => [Dict("day" => day["day"], "normal_saved_records" => day["normal_saved_records"]) for day in row["daily"]])
            for (actor, row) in language["actors"]),
        "channel_record_coverage_complete" => language["all_record_coverage_complete"],
        "trade" => language["trade"], "final_body" => body,
        "notes" => ["Parent records are deduplicated across snapshots and grouped by parent key, including closes recorded on the following day.",
            "A confirmed daily learning parent proves one successful self-use receipt, not mastery of every daily topic.",
            "Classroom and symbol receipts are bounded; recorded counts are lower bounds unless independently covered by counters. Missing parent fields in baseline mean unrecorded, not zero behavior.",
            "Normal negotiation counts exclude classroom prompts/practice. Four action concepts are summarized separately; other spoken symbols retain exact sources and are not silently classed as negotiation.",
            "Known words are day-end owner readouts, not evidence of speech. Spoken symbol use excludes heard and written records.",
            "A spoken symbol receipt establishes the speaker's emission/use only; peer hearing, correct interpretation and physical transfer require separate receipts.",
            "name_used counts word-relation uses; a compound expression may mark several component words. These are not utterance counts, which come from the communication channel.",
            "Daily simulation seconds exclude checkpoint saving; daily allocations and GC cover the whole measured day including saving.",
            "Native call includes compilation; wrapper measurement includes final output. elapsed_seconds is start-to-completion wall time, also including source loading and verification.",
            "One run per version includes behavioral and machine variation; timing differences are whole-run comparisons, not an isolated microbenchmark."])
end

function compare(current, baseline, current_input, baseline_input)
    current["days"] == baseline["days"] || error("comparison day counts differ")
    rows = Any[]
    for (after, before) in zip(current["performance_daily"], baseline["performance_daily"])
        push!(rows, Dict("day" => after["day"], "baseline" => before["performance"], "current" => after["performance"],
            "delta" => Dict(key => after["performance"][key] - before["performance"][key] for key in PERFORMANCE_KEYS)))
    end
    Dict("baseline_run" => baseline["run"], "baseline_source_head" => baseline["source_head"],
        "input_values_identical" => isequal(current_input, baseline_input),
        "performance_daily" => rows, "baseline_performance_totals" => baseline["performance_totals"],
        "current_performance_totals" => current["performance_totals"],
        "baseline_classroom" => baseline["classroom"], "baseline_learning_parents" => baseline["learning_parents"],
        "baseline_parent_state_recorded" => baseline["parent_state_recorded"],
        "baseline_normal_negotiation_concepts" => baseline["normal_negotiation_concepts"],
        "baseline_trade" => baseline["trade"], "baseline_daily_readouts" => baseline["daily_readouts"])
end

function main(arguments=ARGS)
    length(arguments) in (2, 3) || error("usage: summarize_learning_parent_run.jl RUN OUTPUT_JSON [BASELINE_RUN]")
    run, output = abspath.(arguments[1:2]); report = summarize(run)
    if length(arguments) == 3
        baseline_run = abspath(arguments[3]); baseline = summarize(baseline_run)
        report["comparison"] = compare(report, baseline, read_json(joinpath(run, "input.json")), read_json(joinpath(baseline_run, "input.json")))
    end
    # Explicit output only: original result/source/checkpoints are never changed.
    isfile(output) && error("output already exists: $output")
    mkpath(dirname(output)); write(output, JSON3.write(report))
    println(JSON3.write(Dict("output" => output, "days" => report["days"],
        "parent_episodes" => length(report["learning_parents"]), "classroom_events" => report["classroom"]["saved_event_counts"],
        "normal_negotiation" => report["normal_negotiation_counts"], "performance_totals" => report["performance_totals"])))
    report
end
end
abspath(PROGRAM_FILE) == abspath(@__FILE__) && LearningParentRunSummary.main()
