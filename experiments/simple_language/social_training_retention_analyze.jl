using JSON3

# Read-only analysis of completed run/result.json snapshots. No LW code is
# loaded: an old run is interpreted from its own saved readouts and counters,
# never by applying today's vocabulary rules to yesterday's memory.
const STR_ANALYSIS_CONCEPTS=("camp","request","offer","exchange","accept","decline","wait")
const STR_ANALYSIS_DAYS=(5,10,20,30)
const STR_ANALYSIS_EVENTS=("call_spoken","expression_unavailable","call_unknown")
str_get(value,key,default=nothing)=value===nothing ? default : get(value,key,default)
str_increment!(counts,key)=counts[String(key)]=get(counts,String(key),0)+1
str_day(us,day_us)=div(Int(us),day_us)+1

function str_language(snapshot,actor)
    str_get(str_get(str_get(snapshot,"incidental_items"),actor),"alphabet_language")
end

function str_collect_events(result,actors)
    records=Dict{Tuple,Any}()
    # Both daily and final snapshots may repeat the same bounded record buffer.
    # Deduplicate receipts before counting; do not sum cumulative snapshots.
    for snapshot in Iterators.flatten((result["daily"],(result,))),actor in actors
        for record in str_get(str_language(snapshot,actor),"records",())
            event=String(str_get(record,"event",""))
            event in STR_ANALYSIS_EVENTS || continue
            key=(actor,event,str_get(record,"us"),str_get(record,"call_id"),
                str_get(record,"peer"),str_get(record,"word"),str_get(record,"role"),
                str_get(record,"stage"),str_get(record,"reason"))
            records[key]=record
        end
    end
    records
end

function str_training(result,actor)
    known_by_day=Dict{String,Any}()
    known_days=Dict(concept=>Int[] for concept in STR_ANALYSIS_CONCEPTS)
    training_days=Any[]
    for (day,snapshot) in enumerate(result["daily"])
        training=str_get(str_get(snapshot,"social_vocabulary_training"),actor)
        known=str_get(training,"known_words")
        known===nothing && continue
        for concept in STR_ANALYSIS_CONCEPTS
            haskey(known,concept) && push!(known_days[concept],day)
        end
        if day in STR_ANALYSIS_DAYS
            known_by_day[string(day)]=Dict("readable_count"=>length(known),
                "concepts"=>Dict(concept=>Dict("readable"=>haskey(known,concept),
                    "word"=>get(known,concept,nothing)) for concept in STR_ANALYSIS_CONCEPTS))
        end
        day<=5 && push!(training_days,Dict("day"=>day,
            "accepted"=>str_get(str_get(training,"daily"),"accepted",Dict()),
            "missed"=>str_get(str_get(training,"daily"),"missed",Dict()),
            "known_words"=>known))
    end
    Dict("checkpoints"=>known_by_day,"known_on_days"=>known_days,
        "last_readable_day"=>Dict(concept=>isempty(days) ? nothing : last(days)
            for (concept,days) in known_days),"training_days"=>training_days)
end

function str_actor(result,actor,records,day_us)
    own=[record for (key,record) in records if key[1]==actor]
    sort!(own;by=record->(Int(record["us"]),String(record["event"]),String(str_get(record,"call_id",""))))
    calls=filter(record->record["event"]=="call_spoken",own)
    unavailable=filter(record->record["event"]=="expression_unavailable",own)
    unknown=filter(record->record["event"]=="call_unknown",own)
    final_counters=str_get(str_language(result,actor),"counters",Dict())
    role_counts=Dict{String,Int}();item_counts=Dict{String,Int}()
    stage_counts=Dict{String,Int}();role_fail_days=Dict{String,Int}()
    calls_by_day=Dict{String,Any}();call_examples=Any[]
    for record in calls
        packet=str_get(record,"packet",Dict())
        role_word=String(str_get(packet,"role_word","<legacy-or-absent>"))
        item_word=String(str_get(record,"word","<absent>"))
        str_increment!(role_counts,role_word);str_increment!(item_counts,item_word)
        daily=get!(() -> Dict{String,Int}(),calls_by_day,string(str_day(record["us"],day_us)))
        str_increment!(daily,role_word)
        # Bounded examples, separate from complete saved-record counts.
        length(call_examples)<8 && push!(call_examples,Dict("day"=>str_day(record["us"],day_us),
            "us"=>record["us"],"id"=>str_get(record,"call_id"),"role"=>str_get(record,"role"),
            "role_word"=>role_word,"item_word"=>item_word))
    end
    for record in unavailable
        stage=String(str_get(record,"stage","<absent>"));str_increment!(stage_counts,stage)
        stage=="call_role" && str_increment!(role_fail_days,string(str_day(record["us"],day_us)))
    end
    unknown_reasons=Dict{String,Int}()
    for record in unknown
        str_increment!(unknown_reasons,String(str_get(record,"reason","<absent>")))
    end
    coverage=Dict(event=>Dict("saved_unique"=>count(record->record["event"]==event,own),
        "cumulative"=>Int(get(final_counters,event,0)),
        "counts_match"=>count(record->record["event"]==event,own)==Int(get(final_counters,event,0)))
        for event in STR_ANALYSIS_EVENTS)
    Dict("training"=>str_training(result,actor),"coverage"=>coverage,
        "normal_call_role_words"=>role_counts,"normal_call_item_words"=>item_counts,
        "normal_calls_by_day_and_role_word"=>calls_by_day,"call_examples"=>call_examples,
        "expression_unavailable_by_stage"=>stage_counts,"call_role_unavailable_by_day"=>role_fail_days,
        "call_unknown_by_reason"=>unknown_reasons)
end

function str_trades(result,day_us)
    portable=str_get(result,"portable_items",Dict())
    counters=str_get(portable,"counts",Dict())
    receipts=Dict{Tuple,Any}()
    for record in str_get(portable,"records",())
        str_get(record,"status")=="exchanged" || continue
        key=(str_get(record,"id"),str_get(record,"us"),str_get(record,"status"))
        receipts[key]=record
    end
    completed=sort!(collect(values(receipts));by=record->Int(record["us"]))
    days=Dict{String,Int}()
    for record in completed;str_increment!(days,string(str_day(record["us"],day_us)));end
    Dict("cumulative_counts"=>counters,"saved_unique_exchanges"=>length(completed),
        "exchange_count_matches"=>length(completed)==Int(get(counters,"exchanged",0)),
        "saved_exchanges_by_day"=>days,
        "examples"=>[Dict("day"=>str_day(record["us"],day_us),
            (key=>str_get(record,key) for key in ("id","us","proposer","target",
                "give_food","want_food","give_items","want_items"))...) for record in Iterators.take(completed,12)])
end

function social_training_retention_analyze(run_root)
    result_path=joinpath(abspath(run_root),"run","result.json")
    input_path=joinpath(abspath(run_root),"input.json")
    result=JSON3.read(read(result_path,String));input=JSON3.read(read(input_path,String))
    day_us=Int(input["clock"]["day_us"]);day_us>0 || error("positive input clock.day_us required")
    actors=sort!(String.(collect(keys(result["incidental_items"]))))
    records=str_collect_events(result,actors)
    actor_rows=Dict(actor=>str_actor(result,actor,records,day_us) for actor in actors)
    totals=Dict{String,Any}("saved_unique_calls"=>sum(row["coverage"]["call_spoken"]["saved_unique"] for row in values(actor_rows)),
        "cumulative_calls"=>sum(row["coverage"]["call_spoken"]["cumulative"] for row in values(actor_rows)),
        "saved_unique_expression_unavailable"=>sum(row["coverage"]["expression_unavailable"]["saved_unique"] for row in values(actor_rows)),
        "cumulative_expression_unavailable"=>sum(row["coverage"]["expression_unavailable"]["cumulative"] for row in values(actor_rows)),
        "saved_unique_call_role_unavailable"=>sum(get(row["expression_unavailable_by_stage"],"call_role",0) for row in values(actor_rows)),
        "all_call_and_unavailable_counts_match"=>all(row["coverage"][event]["counts_match"]
            for row in values(actor_rows) for event in ("call_spoken","expression_unavailable")))
    role_totals=Dict{String,Int}()
    for row in values(actor_rows),(word,n) in row["normal_call_role_words"]
        role_totals[word]=get(role_totals,word,0)+n
    end
    totals["normal_call_role_words"]=role_totals
    Dict("schema"=>"social-training-retention-v1","result_path"=>result_path,
        "input_path"=>input_path,"days"=>length(result["daily"]),"day_us"=>day_us,
        "requested_checkpoints"=>collect(STR_ANALYSIS_DAYS),"totals"=>totals,
        "actors"=>actor_rows,"trade"=>str_trades(result,day_us),
        "notes"=>[
            "Training retention uses saved owner-local known_words, not today's code or a shared word catalogue.",
            "Missing readout means that training concept cannot currently be named; it does not prove deletion of the word or other meanings.",
            "Normal call_spoken excludes teacher lessons, meetings and diaries; an utterance is not a completed transaction.",
            "Daily/final event buffers are bounded. Deduplicated saved receipts are checked against final cumulative counts; mismatches are incomplete coverage, not zero activity.",
            "Cumulative counts are read once from the final snapshot, never added across days.",
            "Role-unavailable failures before teaching are included and separated by day; absent stages are reported explicitly.",
            "Trade totals use portable_items counts. Exchange examples/day counts use saved completed receipts, with their coverage checked separately.",
            "A single-seed run comparison includes changed behavior and is not an isolated causal estimate of forgetting rate."])
end

function str_verify_baseline(report)
    report["days"]==30 || error("baseline must contain 30 days")
    totals=report["totals"]
    totals["saved_unique_calls"]==totals["cumulative_calls"]==83 || error("baseline call count mismatch")
    totals["saved_unique_expression_unavailable"]==totals["cumulative_expression_unavailable"]==65 || error("baseline unavailable count mismatch")
    totals["saved_unique_call_role_unavailable"]==65 || error("baseline role-stage count mismatch")
    totals["normal_call_role_words"]==Dict("ほしい"=>12,"わたせる"=>71) || error("baseline role word counts mismatch")
    totals["all_call_and_unavailable_counts_match"] || error("baseline actor coverage mismatch")
    report["trade"]["saved_unique_exchanges"]==report["trade"]["cumulative_counts"]["exchanged"]==4 || error("baseline exchange count mismatch")
    for (actor,learned,remaining) in (("npc_a",7,0),("npc_b",7,0),("npc_c",7,1),("npc_d",3,0))
        checkpoints=report["actors"][actor]["training"]["checkpoints"]
        checkpoints["5"]["readable_count"]==learned || error("baseline day5 mismatch: $actor")
        checkpoints["30"]["readable_count"]==remaining || error("baseline day30 mismatch: $actor")
    end
    report["baseline_verification"]="passed: 30-day social-vocabulary-training-lw-20261204 saved results"
    report
end

function str_main(args=ARGS)
    isempty(args) && error("usage: social_training_retention_analyze.jl RUN_ROOT [--output PATH] [--verify-baseline]")
    run_root=abspath(args[1]);output=joinpath(run_root,"run","social-training-retention-summary.json")
    verify=false;index=2
    while index<=length(args)
        if args[index]=="--verify-baseline"
            verify=true
        elseif args[index]=="--output"
            index+=1;index<=length(args) || error("--output needs a path")
            output=abspath(args[index])
        else
            error("unknown argument: $(args[index])")
        end
        index+=1
    end
    report=social_training_retention_analyze(run_root)
    verify && str_verify_baseline(report)
    mkpath(dirname(output));write(output,JSON3.write(report))
    println(JSON3.write(Dict("output"=>output,"days"=>report["days"],"totals"=>report["totals"],
        "trade_counts"=>report["trade"]["cumulative_counts"],
        "baseline_verification"=>get(report,"baseline_verification",nothing))))
    report
end

abspath(PROGRAM_FILE)==abspath(@__FILE__) && str_main()
