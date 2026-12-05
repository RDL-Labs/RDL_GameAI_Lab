module NegotiationLanguageAnalysis
using JSON3, SHA

# Observer-only analysis. No simulation source, API, RNG, naming or learning is
# loaded. Saved owner readouts remain authoritative even if current code changes.
const CONCEPTS=("exchange","accept","decline","wait")
const CHECKPOINT_DAYS=(5,10,20,30)
const EVENTS=("spoken","unexpressed","received")
const NORMAL_SOURCES=("negotiation:","negotiation-wait:","future-proposal:","future-consent:")
getv(value,key,default=nothing)=value===nothing ? default : get(value,key,default)
increment!(counter,key,amount=1)=(counter[String(key)]=get(counter,String(key),0)+amount)
day_of(us,day_us)=div(Int(us),day_us)+1
incidental(snapshot,actor)=getv(getv(snapshot,"incidental_items"),actor)
channel(snapshot,actor)=getv(incidental(snapshot,actor),"negotiation_language")
lexical(snapshot,actor)=getv(getv(getv(incidental(snapshot,actor),"alphabet_language"),"symbol_mb"),"memory")
known(snapshot,actor)=getv(getv(getv(snapshot,"social_vocabulary_training"),actor),"known_words")
normal_source(source)=any(prefix->startswith(String(source),prefix),NORMAL_SOURCES)
read_json(path)=JSON3.read(read(path,String))

# This ref serialization is the recorded configured social-experience binding
# schema. Never treat the derived name as a learned target unless the owner's
# saved target_refs contains it. Nameability comes from saved known_words.
concept_ref(actor,concept)=String(actor)*":symbol-target:communication:"*bytes2hex(sha256(String(concept)))
function concept_links(memory,actor,concept)
    ref=concept_ref(actor,concept)
    refs=getv(memory,"target_refs",())
    ref in refs || return Dict("ref"=>nothing,"ref_present"=>false,"links"=>Any[])
    rows=Any[]
    for (word,node) in getv(memory,"words",Dict())
        link=getv(getv(node,"links"),ref)
        link===nothing && continue
        push!(rows,Dict("word"=>String(word),"support"=>getv(link,"support"),
            "active"=>getv(link,"active",true) && getv(link,"support",0)>0,
            "used_since_sleep"=>getv(link,"used_since_sleep",false),
            "outcome_samples"=>getv(link,"outcome_samples",0)))
    end
    sort!(rows;by=row->row["word"])
    Dict("ref"=>ref,"ref_present"=>true,"links"=>rows)
end

function unique_records(result,actors;symbol=false)
    found=Dict{Tuple,Any}()
    for snapshot in Iterators.flatten((result["daily"],(result,))),actor in actors
        store=symbol ? lexical(snapshot,actor) : channel(snapshot,actor)
        for receipt in getv(store,"records",())
            event=String(getv(receipt,"event",""))
            if symbol
                event=="name_used" || continue
            else
                event in EVENTS || continue
            end
            source=getv(receipt,"source");us=getv(receipt,"us")
            (source===nothing || us===nothing) && continue
            key=symbol ? (actor,String(source),getv(receipt,"role"),getv(receipt,"word"),getv(receipt,"ref")) :
                (actor,event,String(source),getv(receipt,"peer"))
            if haskey(found,key)
                isequal(found[key],receipt) || error("conflicting saved receipt: $key")
            else
                found[key]=receipt
            end
        end
    end
    found
end

function receipt_concept(receipt)
    event=receipt["event"]
    value=event=="received" ? getv(receipt,"interpreted_concept") : getv(receipt,"intent")
    value===nothing ? "<uninterpreted>" : String(value)
end
function count_receipts(records)
    events=Dict{String,Int}();concepts=Dict{String,Any}();statuses=Dict{String,Any}()
    for receipt in records
        event=String(receipt["event"]);increment!(events,event)
        increment!(get!(() -> Dict{String,Int}(),concepts,event),receipt_concept(receipt))
        increment!(get!(() -> Dict{String,Int}(),statuses,event),getv(receipt,"status","<missing>"))
    end
    Dict("events"=>events,"by_event_and_concept"=>concepts,"by_event_and_status"=>statuses)
end
function counter_coverage(counters,records)
    Dict(event=>Dict("cumulative"=>Int(get(counters,event,0)),
        "saved_unique"=>count(row->row["event"]==event,records),
        "missing_records"=>max(0,Int(get(counters,event,0))-count(row->row["event"]==event,records)),
        "complete"=>Int(get(counters,event,0))==count(row->row["event"]==event,records)) for event in EVENTS)
end

function actor_report(result,actor,receipts,symbol_receipts,day_us,training_days)
    channel_own=sort!([receipt for (key,receipt) in receipts if key[1]==actor];
        by=row->(Int(row["us"]),String(row["event"]),String(row["source"])))
    own=filter(row->normal_source(row["source"]),channel_own)
    symbol_own=sort!([receipt for (key,receipt) in symbol_receipts if key[1]==actor];
        by=row->(Int(row["us"]),String(row["role"]),String(row["source"]),String(row["word"])))
    symbol_normal=[row for row in symbol_own if normal_source(row["source"])]
    symbol_written=[row for row in symbol_own if row["role"]=="written"]
    daily=Any[];previous=Dict{String,Int}();checkpoints=Dict{String,Any}()
    nameable_days=Dict(concept=>Int[] for concept in CONCEPTS)
    snapshots=result["daily"]
    reviews=[Int(getv(getv(lexical(snapshot,actor),"forgetting"),"reviews",0)) for snapshot in snapshots]
    for (day,snapshot) in enumerate(snapshots)
        current=getv(channel(snapshot,actor),"counts",Dict())
        delta=Dict(event=>Int(get(current,event,0))-get(previous,event,0) for event in EVENTS)
        any(value->value<0,values(delta)) && error("negotiation counters decreased: $actor day $day")
        previous=Dict(event=>Int(get(current,event,0)) for event in EVENTS)
        rows=filter(row->day_of(row["us"],day_us)==day,channel_own)
        readout=known(snapshot,actor);retention=Dict{String,Any}()
        for concept in CONCEPTS
            word=getv(readout,concept)
            word===nothing || push!(nameable_days[concept],day)
            retention[concept]=merge(concept_links(lexical(snapshot,actor),actor,concept),
                Dict("readout_available"=>readout!==nothing,"nameable"=>word!==nothing,"expression"=>word))
        end
        day in CHECKPOINT_DAYS && (checkpoints[string(day)]=retention)
        push!(daily,Dict("day"=>day,"cumulative_counts"=>previous,"count_delta"=>delta,
            "saved_records"=>count_receipts(rows),"coverage"=>counter_coverage(delta,rows),
            "normal_saved_records"=>count_receipts(filter(row->normal_source(row["source"]),rows)),
            "retention"=>retention,"sleep_reviews"=>reviews[day]))
    end
    final_counters=getv(channel(result,actor),"counts",isempty(daily) ? Dict() : daily[end]["cumulative_counts"])
    usage=Dict{String,Any}();examples=Any[];sleep_followups=Any[]
    for concept in CONCEPTS
        spoken=filter(row->row["event"]=="spoken" && receipt_concept(row)==concept,own)
        received=filter(row->row["event"]=="received" && receipt_concept(row)==concept,own)
        unexpressed=filter(row->row["event"]=="unexpressed" && receipt_concept(row)==concept,own)
        taught_days=Int[]
        for (day,snapshot) in enumerate(snapshots)
            day>training_days && break
            training=getv(getv(snapshot,"social_vocabulary_training"),actor)
            getv(getv(getv(training,"daily"),"accepted"),concept,0)>0 && push!(taught_days,day)
        end
        at_training_end=length(daily)>=training_days ? daily[training_days]["retention"][concept]["nameable"] : nothing
        at_end=isempty(daily) ? nothing : daily[end]["retention"][concept]["nameable"]
        loss_days=Int[]
        for day in 2:length(daily)
            daily[day-1]["retention"][concept]["nameable"] && !daily[day]["retention"][concept]["nameable"] && push!(loss_days,day)
        end
        classification=isempty(nameable_days[concept]) ? "never_nameable_in_saved_readouts" :
            at_end ? isempty(loss_days) ? "remains_nameable" : "nameable_again_after_loss" : "no_longer_nameable"
        matched_spoken=count(row->any(use->use["source"]==row["source"] && use["role"]=="spoken",symbol_normal),spoken)
        matched_heard=count(row->any(use->use["source"]==row["source"] && use["role"]=="heard",symbol_normal),received)
        usage[concept]=Dict("saved_spoken"=>length(spoken),"saved_interpreted_as_concept"=>length(received),
            "saved_unexpressed"=>length(unexpressed),
            "post_training_spoken"=>count(row->day_of(row["us"],day_us)>training_days,spoken),
            "post_training_interpreted"=>count(row->day_of(row["us"],day_us)>training_days,received),
            "spoken_words"=>foldl((counts,row)->(increment!(counts,row["text"]);counts),spoken;init=Dict{String,Int}()),
            "spoken_days"=>sort!(unique(day_of(row["us"],day_us) for row in spoken)),
            "interpreted_days"=>sort!(unique(day_of(row["us"],day_us) for row in received)),
            "taught_on_days"=>taught_days,"nameable_on_days"=>nameable_days[concept],
            "nameable_at_training_end"=>at_training_end,"nameable_at_final_day"=>at_end,
            "readout_loss_days"=>loss_days,"retention_status"=>classification,
            "symbol_receipt_matches_spoken"=>matched_spoken,"symbol_receipt_matches_heard"=>matched_heard,
            "symbol_missing_is_not_nonuse"=>true)
        for event in ("spoken","received","unexpressed")
            choices=filter(row->row["event"]==event && receipt_concept(row)==concept,own)
            for row in Iterators.take(choices,4)
                push!(examples,Dict("actor"=>actor,"day"=>day_of(row["us"],day_us),"record"=>row))
            end
        end
    end
    # A bounded name_used record is stronger evidence for the exact word/ref.
    # Examine the first later day-end with a completed additional sleep review;
    # no causal claim is made because other use or relearning can intervene.
    for use in symbol_normal
        ref=String(use["ref"]);concept=findfirst(c->concept_ref(actor,c)==ref,CONCEPTS)
        concept===nothing && continue
        day=day_of(use["us"],day_us);1<=day<=length(daily) || continue
        next_day=findfirst(index->index>day && reviews[index]>reviews[day],eachindex(daily))
        word=String(use["word"])
        later=next_day===nothing ? nothing :
            getv(getv(getv(getv(lexical(snapshots[next_day],actor),"words"),word),"links"),ref)
        push!(sleep_followups,Dict("source"=>use["source"],"role"=>use["role"],
            "concept"=>CONCEPTS[concept],"word"=>word,"ref"=>ref,"day"=>day,
            "next_review_day"=>next_day,"active_at_next_review_day_end"=>next_day===nothing ? nothing :
                later!==nothing && getv(later,"active",true) && getv(later,"support",0)>0))
    end
    Dict("channel_present"=>channel(result,actor)!==nothing,
        "cumulative_counts"=>final_counters,"coverage"=>counter_coverage(final_counters,channel_own),
        "saved_record_counts"=>count_receipts(channel_own),"normal_saved_record_counts"=>count_receipts(own),
        "excluded_non_negotiation_records"=>filter(row->!normal_source(row["source"]),channel_own),
        "concepts"=>usage,"checkpoints"=>checkpoints,
        "daily"=>daily,"examples"=>examples,"normal_symbol_usage_receipts"=>symbol_normal,
        "written_symbol_receipts_saved"=>length(symbol_written),"sleep_followups"=>sleep_followups,
        "saved_negotiation_records"=>own)
end

function trade_report(result,day_us)
    counts=getv(getv(result,"portable_items"),"counts",Dict())
    records=Dict{Tuple,Any}()
    for snapshot in Iterators.flatten((result["daily"],(result,)))
        for receipt in getv(getv(snapshot,"portable_items"),"records",())
            getv(receipt,"status")=="exchanged" || continue
            key=(getv(receipt,"id"),getv(receipt,"us"),getv(receipt,"status"))
            records[key]=receipt
        end
    end
    completed=sort!(collect(values(records));by=row->Int(row["us"]))
    Dict("cumulative_counts"=>counts,"saved_exchanges"=>length(completed),
        "exchange_coverage_complete"=>length(completed)==get(counts,"exchanged",0),
        "examples"=>[Dict("day"=>day_of(row["us"],day_us),"receipt"=>row) for row in completed])
end

function analyze_document(result,input;run="")
    day_us=Int(input["clock"]["day_us"]);day_us>0 || error("positive day_us required")
    training_days=Int(get(input["scene"],"social_vocabulary_training_days",5))
    actors=sort!(String.(collect(keys(result["incidental_items"]))))
    records=unique_records(result,actors);symbol_records=unique_records(result,actors;symbol=true)
    actor_rows=Dict(actor=>actor_report(result,actor,records,symbol_records,day_us,training_days) for actor in actors)
    totals=Dict(event=>sum(Int(get(row["cumulative_counts"],event,0)) for row in values(actor_rows)) for event in EVENTS)
    concept_totals=Dict(concept=>Dict(key=>sum(row["concepts"][concept][key] for row in values(actor_rows))
        for key in ("saved_spoken","saved_interpreted_as_concept","saved_unexpressed","post_training_spoken","post_training_interpreted")) for concept in CONCEPTS)
    complete=all(row["coverage"][event]["complete"] for row in values(actor_rows) for event in EVENTS)
    recorded_actors=[actor for actor in actors if actor_rows[actor]["channel_present"]]
    normal_totals=Dict(event=>sum(Int(get(row["normal_saved_record_counts"]["events"],event,0)) for row in values(actor_rows)) for event in EVENTS)
    Dict("schema"=>"negotiation-language-use-retention-v2","run"=>run,"days"=>length(result["daily"]),
        "day_us"=>day_us,"training_days"=>training_days,"totals"=>totals,
        "totals_scope"=>"all communication channel sources, including classroom practice",
        "normal_totals_from_saved_records"=>normal_totals,
        "actors_with_negotiation_channel"=>recorded_actors,
        "concept_totals_from_saved_records"=>concept_totals,"all_record_coverage_complete"=>complete,
        "concept_counts_are_lower_bounds"=>!complete,"actors"=>actor_rows,"trade"=>trade_report(result,day_us),
        "notes"=>[
            "Channel counters/coverage include classroom practice and use cumulative deltas, not snapshot sums. Concept usage and normal saved counts filter ordinary/future negotiation sources, excluding lessons, diaries and teacher meetings.",
            "Records are deduplicated by owner/event/source/peer. Coverage is checked against cumulative and daily counters; incomplete concept-specific counts are lower bounds.",
            "Received/interpretation is not acceptance or transfer. Speaker intent and listener interpretation are reported separately; a wrong interpretation is possible.",
            "Nameability is the saved owner-local known_words readout. Missing names do not prove deletion of every relation or unknownness of every word form.",
            "Detailed links use the saved configured owner communication-ref serialization and only refs actually present in target_refs. No target is created by analysis.",
            "Symbol name_used receipts have their own bounded window; absence does not negate a saved negotiation utterance. Written use is counted separately.",
            "Sleep followups use the first later day-end with additional completed reviews; intervening speech, writing and relearning are not isolated.",
            "Missing negotiation_language in a legacy run means the feature was not recorded, not proof that no negotiation occurred.",
            "Single-run retention/usage is observational and does not isolate the causal effect of speaking from slower forgetting or other use."])
end

function write_markdown(path,report)
    open(path,"w") do io
        println(io,"# 交渉語の実使用と保持\n\n保存済み ",report["days"]," 日を集計。日別・最終状態の重複を除去。")
        if isempty(report["actors_with_negotiation_channel"])
            println(io,"\n**専用交渉記録は全個体で未生成です。以下の0は記録上の件数であり、交渉がなかったことの証明ではありません。**")
        end
        println(io,"\n通常交渉記録の収録一致: **",report["all_record_coverage_complete"],"**。不一致なら語別件数は下限。")
        println(io,"\n| 語の意味 | 発話 | その意味で解釈 | 発話不能 | 研修後の発話 |\n| --- | ---: | ---: | ---: | ---: |")
        for concept in CONCEPTS
            row=report["concept_totals_from_saved_records"][concept]
            println(io,"| ",concept," | ",row["saved_spoken"]," | ",row["saved_interpreted_as_concept"]," | ",row["saved_unexpressed"]," | ",row["post_training_spoken"]," |")
        end
        println(io,"\n| 個体 | 意味 | 5日末 | 10日末 | 20日末 | 30日末 | 発話/解釈 |\n| --- | --- | --- | --- | --- | --- | --- |")
        for actor in sort!(collect(keys(report["actors"]))),concept in CONCEPTS
            row=report["actors"][actor];cells=String[]
            for day in CHECKPOINT_DAYS
                entry=getv(getv(row["checkpoints"],string(day)),concept)
                push!(cells,entry===nothing ? "未到達" : entry["nameable"] ? String(entry["expression"]) : "読出し不可")
            end
            use=row["concepts"][concept]
            println(io,"| ",actor," | ",concept," | ",join(cells," | ")," | ",use["saved_spoken"]," / ",use["saved_interpreted_as_concept"]," |")
        end
        println(io,"\n交換成立の累積: ",get(report["trade"]["cumulative_counts"],"exchanged",0),"。発話・理解件数とは別。")
        println(io,"\n解釈成功は同意を意味しない。『読出し不可』は未習得・忘却・参照の差を含み、詳細はJSONの概念別履歴で分ける。")
        println(io,"\n語の使用後に保持されていても、使用だけが保持の原因だったという比較結果ではない。")
    end
end

function main(args=ARGS)
    isempty(args) && error("usage: analyze_negotiation_language_run.jl RUN_ROOT [--output JSON_PATH] [--reference RUN_ROOT] [--result SNAPSHOT_JSON]")
    run=abspath(args[1]);output=joinpath(run,"analysis","negotiation-language.json");reference=nothing;index=2
    result_path=joinpath(run,"run","result.json")
    while index<=length(args)
        flag=args[index];index+=1;index<=length(args) || error("$flag needs a value")
        flag=="--output" ? (output=abspath(args[index])) : flag=="--reference" ? (reference=abspath(args[index])) :
            flag=="--result" ? (result_path=abspath(args[index])) : error("unknown argument $flag")
        index+=1
    end
    report=analyze_document(read_json(result_path),read_json(joinpath(run,"input.json"));run)
    report["result_path"]=result_path
    if reference!==nothing
        previous=analyze_document(read_json(joinpath(reference,"run","result.json")),read_json(joinpath(reference,"input.json"));run=reference)
        report["reference"]=Dict("run"=>reference,"days"=>previous["days"],"totals"=>previous["totals"],
            "trade"=>previous["trade"],"actors"=>Dict(actor=>Dict("channel_present"=>row["channel_present"],
                "concepts"=>row["concepts"],"checkpoints"=>row["checkpoints"]) for (actor,row) in previous["actors"]))
    end
    mkpath(dirname(output));write(output,JSON3.write(report));write_markdown(splitext(output)[1]*".md",report)
    println(JSON3.write(Dict("output"=>output,"days"=>report["days"],"totals"=>report["totals"],
        "concept_totals"=>report["concept_totals_from_saved_records"],"complete"=>report["all_record_coverage_complete"])))
    report
end
end
abspath(PROGRAM_FILE)==abspath(@__FILE__) && NegotiationLanguageAnalysis.main()
