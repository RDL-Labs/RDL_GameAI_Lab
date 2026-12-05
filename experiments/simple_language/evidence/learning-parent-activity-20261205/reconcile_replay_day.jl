module ReplayDayReconciliation
using JSON3, SHA

# Read saved JSON only. No simulation source, policy, checkpoint resume or RNG.
# BASE and REPLAY are run directories containing run/result.json. Existing
# verification and reconciliation files are never overwritten.
const MAX_DETAILS = 100
const AID_MEASUREMENT_PATHS = (
    r"^/social_relationships/[^/]+/gradient_maps/records/\d+/deliberation/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/records/\d+/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/seconds_total$",
    r"^/social_relationships/[^/]+/aid_deliberation/receipts/[^/]+/selected/aid_deliberation_trace/seconds$")
readjson(path) = JSON3.read(read(path, String), Dict{String,Any})
short(value) = value isa AbstractDict ? Dict("type" => "object", "keys" => sort!(collect(keys(value)))) :
    value isa AbstractVector ? Dict("type" => "array", "length" => length(value)) :
    value isa AbstractString && length(value) > 200 ?
        Dict("type" => "string", "length" => length(value), "prefix" => first(value, 200)) : value

function reconcile(before, after, day)
    details = Any[]; total = Ref(0); top_counts = Dict{String,Int}()
    function record(path, previous, current, kind)
        total[] += 1
        top = first(split(path, '.'))
        top_counts[top] = get(top_counts, top, 0) + 1
        length(details) < MAX_DETAILS && push!(details, Dict("path" => "daily[$day]." * path, "kind" => kind,
            "original" => short(previous), "replay" => short(current)))
    end
    function walk(previous, current, path)
        isequal(previous, current) && return
        if previous isa AbstractDict && current isa AbstractDict
            for key in sort!(collect(union(keys(previous), keys(current))))
                child = isempty(path) ? key : path * "." * key
                if !haskey(previous, key) || !haskey(current, key)
                    record(child, get(previous, key, "<missing>"), get(current, key, "<missing>"), "missing_key")
                else
                    walk(previous[key], current[key], child)
                end
            end
        elseif previous isa AbstractVector && current isa AbstractVector
            length(previous) != length(current) && record(path * ".length", length(previous), length(current), "length")
            for index in 1:min(length(previous), length(current))
                walk(previous[index], current[index], path * "[$index]")
            end
        else
            record(path, previous, current, "value")
        end
    end
    walk(before, after, "")
    Dict("difference_count" => total[], "top_level_counts" => top_counts, "differences" => details,
        "details_truncated" => total[] > MAX_DETAILS)
end

function without_aid_measurement(value, path="")
    # The existing observer runner uses these same four anchored paths.
    # Never remove general seconds fields, simulated cost, H or decision counts.
    if value isa AbstractDict
        return Dict{String,Any}(String(key) => without_aid_measurement(item, path * "/" * String(key))
            for (key, item) in value
            if !any(pattern -> occursin(pattern, path * "/" * String(key)), AID_MEASUREMENT_PATHS))
    elseif value isa AbstractVector
        return [without_aid_measurement(item, path * "/" * string(index)) for (index, item) in enumerate(value)]
    end
    value
end

function semantic_day(day)
    row = without_aid_measurement(day)
    pop!(row, "performance", nothing)
    # Do not remove diary.metrics wholesale: new_names, active_words, sources,
    # materials and other semantic counters must still match.
    diaries = get(row, "symbol_diary", nothing)
    if diaries !== nothing
        for diary in values(diaries)
            diary === nothing && continue
            metrics = get(diary, "metrics", nothing)
            metrics === nothing && continue
            for key in ("seconds", "bytes", "gc_seconds")
                pop!(metrics, key, nothing)
            end
        end
    end
    row
end

function analyze(base, replay, day)
    day > 0 || error("DAY must be positive")
    original_path = joinpath(abspath(base), "run/result.json")
    replay_path = joinpath(abspath(replay), "run/result.json")
    original = readjson(original_path); repeated = readjson(replay_path)
    day <= length(original["daily"]) && day <= length(repeated["daily"]) || error("DAY is not saved in both runs")
    before = original["daily"][day]; after = repeated["daily"][day]
    comparison = reconcile(before, after, day)
    only_performance = isequal(Dict(k => v for (k, v) in before if k != "performance"),
        Dict(k => v for (k, v) in after if k != "performance"))
    semantic_comparison = reconcile(semantic_day(before), semantic_day(after), day)
    merge(comparison, Dict("original_path" => original_path, "replay_path" => replay_path, "day" => day,
        "original_sha256" => bytes2hex(sha256(read(original_path))),
        "replay_sha256" => bytes2hex(sha256(read(replay_path))),
        "all_daily_fields_except_performance_equal" => only_performance,
        "all_daily_fields_except_declared_measurement_metadata_equal" => semantic_comparison["difference_count"] == 0,
        "semantic_differences" => semantic_comparison,
        "excluded_measurement_paths" => ["daily[$day].performance", "daily[$day].symbol_diary.<actor>.metrics.seconds",
            "daily[$day].symbol_diary.<actor>.metrics.bytes", "daily[$day].symbol_diary.<actor>.metrics.gc_seconds"],
        "excluded_aid_measurement_path_patterns" => string.(AID_MEASUREMENT_PATHS),
        "exclusion_source" => "src/lw/observation/predictability_activity.jl:45-49; src/lw/configured_paths/symbol_diary_runtime.jl:215-220; src/lw/configured_paths/aid_deliberation.jl:45-50. Aid paths match experiments/simple_language/composition_movement_replay.jl:92-96. Elapsed time and Base.GC_Diff diagnostics only, not simulated costs, H or activity/language counters.",
        "original_top_keys" => sort!(collect(keys(before))), "replay_top_keys" => sort!(collect(keys(after))),
        "scope" => "Recursive semantic equality of saved JSON daily[$day], including all array elements; no tolerance, state mutation or reexecution. Existing verification is untouched."))
end

function main(arguments=ARGS)
    length(arguments) in (3, 4) || error("usage: reconcile_replay_day.jl BASE REPLAY DAY [OUTPUT_JSON]")
    base, replay = abspath.(arguments[1:2]); day = parse(Int, arguments[3])
    output = length(arguments) == 4 ? abspath(arguments[4]) : joinpath(replay, "daily-reconciliation-with-metric-scope.json")
    ispath(output) && error("refusing to overwrite existing reconciliation: $output")
    report = analyze(base, replay, day)
    mkpath(dirname(output)); write(output, JSON3.write(report))
    println(JSON3.write(Dict("output" => output, "day" => day,
        "only_performance" => report["all_daily_fields_except_performance_equal"],
        "only_declared_measurement_metadata" => report["all_daily_fields_except_declared_measurement_metadata_equal"],
        "difference_count" => report["difference_count"], "differences" => report["differences"])))
    report
end
end
abspath(PROGRAM_FILE) == abspath(@__FILE__) && ReplayDayReconciliation.main()
