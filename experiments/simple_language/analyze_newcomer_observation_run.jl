module NewcomerObservationAnalysis
using JSON3, SHA

# Read saved JSON only. Never load simulation code, create refs, call the API,
# recalculate owner readouts, or interpret a missing diagnostic as a zero count.
const CONCEPTS=("exchange","accept","decline","wait")
const SPEECH_EVENTS=("spoken","received","unexpressed")
const OBSERVATION_EVENTS=("learned","already_learned","no_word","no_evidence",
    "unattended","unavailable","unheard","unobserved")
const NORMAL_PREFIXES=("negotiation:","negotiation-wait:","future-proposal:","future-consent:")
getv(value,key,default=nothing)=value===nothing ? default : get(value,key,default)
read_json(path)=JSON3.read(read(path,String))
increment!(counter,key,amount=1)=(counter[String(key)]=get(counter,String(key),0)+amount)
day_of(us,day_us)=div(Int(us),day_us)+1
owner(snapshot,actor)=getv(getv(snapshot,"incidental_items"),actor)
channel(snapshot,actor)=getv(owner(snapshot,actor),"negotiation_language")
observations(snapshot,actor)=getv(channel(snapshot,actor),"observational_learning")
memory(snapshot,actor)=getv(getv(getv(owner(snapshot,actor),"alphabet_language"),"symbol_mb"),"memory")
known(snapshot,actor)=getv(getv(getv(snapshot,"social_vocabulary_training"),actor),"known_words")
concept_ref(actor,concept)=String(actor)*":symbol-target:communication:"*bytes2hex(sha256(String(concept)))
normal_source(source)=any(prefix->startswith(String(source),prefix),NORMAL_PREFIXES)
concept_of_ref(actor,ref)=begin
    index=findfirst(concept->concept_ref(actor,concept)==ref,CONCEPTS)
    index===nothing ? nothing : CONCEPTS[index]
end

function save_unique!(records,key,record)
    if haskey(records,key)
        isequal(records[key],record) || error("conflicting saved receipt: $key")
    else
        records[key]=record
    end
end

function collect_records(result,actors)
    speech=Dict{Tuple,Any}();observation=Dict{Tuple,Any}();symbol=Dict{Tuple,Any}()
    symbol_first=Dict{Tuple,Int}();trades=Dict{Tuple,Any}()
    snapshots=getv(result,"daily",())
    for (saved_day,snapshot) in enumerate(Iterators.flatten((snapshots,(result,))))
        for actor in actors
            for record in getv(channel(snapshot,actor),"records",())
                event=getv(record,"event");event in SPEECH_EVENTS || continue
                source=getv(record,"source");source===nothing && continue
                getv(record,"us")===nothing && continue
                save_unique!(speech,(actor,event,String(source),getv(record,"peer")),record)
            end
            for record in getv(observations(snapshot,actor),"records",())
                source=getv(record,"source");source===nothing && continue
                getv(record,"us")===nothing && continue
                save_unique!(observation,(actor,String(source),getv(record,"peer")),record)
            end
            for record in getv(memory(snapshot,actor),"records",())
                source=getv(record,"source");source===nothing && continue
                key=(actor,getv(record,"event"),String(source),getv(record,"origin"),
                    getv(record,"role"),getv(record,"word"),getv(record,"ref"))
                save_unique!(symbol,key,record)
                get!(symbol_first,key,min(saved_day,length(snapshots)))
            end
        end
        for record in getv(getv(snapshot,"portable_items"),"records",())
            getv(record,"status")=="exchanged" || continue
            save_unique!(trades,(getv(record,"id"),getv(record,"us"),"exchanged"),record)
        end
    end
    (;speech,observation,symbol,symbol_first,trades)
end

sorted_records(records,actor)=sort!([record for (key,record) in records if key[1]==actor];
    by=record->(Int(getv(record,"us",0)),String(getv(record,"source","")),String(getv(record,"event",""))))
function event_counts(records)
    counter=Dict{String,Int}()
    for record in records;increment!(counter,getv(record,"event","<missing>"));end
    counter
end

function coverage(counters,records,events)
    saved=event_counts(records)
    Dict(event=>begin
        total=counters===nothing ? nothing : Int(getv(counters,event,0))
        captured=get(saved,event,0)
        Dict("cumulative"=>total,"saved_unique"=>captured,
            "missing_records"=>total===nothing ? nothing : max(0,total-captured),
            "complete"=>total===nothing ? nothing : total==captured)
    end for event in union(collect(events),collect(keys(saved)),counters===nothing ? String[] : String.(collect(keys(counters)))))
end
coverage_complete(rows)=all(row->row["complete"]===true,values(rows))

function counter_delta(current,previous;baseline_known=false)
    current===nothing && return nothing
    previous===nothing && !baseline_known && return nothing
    delta=Dict(String(event)=>Int(getv(current,event,0))-Int(getv(previous,event,0))
        for event in union(String.(collect(keys(current))),previous===nothing ? String[] : String.(collect(keys(previous)))))
    any(value->value<0,values(delta)) && error("cumulative diagnostic counters decreased")
    delta
end

function retention(snapshot,actor,concept;readout_snapshot=snapshot,readout_source="snapshot")
    readout=known(readout_snapshot,actor);lexical=memory(snapshot,actor)
    ref=concept_ref(actor,concept);present=lexical===nothing ? nothing : ref in getv(lexical,"target_refs",())
    links=Any[]
    if present===true
        for (word,node) in getv(lexical,"words",Dict())
            link=getv(getv(node,"links"),ref);link===nothing && continue
            push!(links,Dict("word"=>String(word),"support"=>getv(link,"support"),
                "active"=>getv(link,"active",true) && getv(link,"support",0)>0,
                "used_since_sleep"=>getv(link,"used_since_sleep",false)))
        end
    end
    sort!(links;by=row->row["word"])
    word=getv(readout,concept)
    Dict("readout_available"=>readout!==nothing,"readout_source"=>readout===nothing ? nothing : readout_source,
        "nameable"=>readout===nothing ? nothing : word!==nothing,
        "expression"=>word,"ref_present"=>present,"ref"=>present===true ? ref : nothing,"links"=>links)
end

function observation_context(record,actor,speech)
    source=getv(record,"source");speaker=getv(record,"peer")
    matches=[(key,receipt) for (key,receipt) in speech if key[1]==speaker &&
        receipt["event"]=="spoken" && getv(receipt,"source")==source &&
        getv(receipt,"us")==getv(record,"us") && getv(receipt,"text")==getv(record,"text")]
    if length(matches)==1
        peer=getv(only(matches)[2],"peer")
        peer===nothing || return (kind=peer==actor ? "direct_conversation" : "third_party_conversation",peer=peer,evidence="speaker_receipt")
    end
    direct=any(pair->pair.first[1]==actor && pair.second["event"]=="received" &&
        getv(pair.second,"source")==source && getv(pair.second,"peer")==speaker &&
        getv(pair.second,"us")==getv(record,"us"),speech)
    direct ? (kind="direct_conversation",peer=actor,evidence="listener_receipt") :
        (kind="unknown_missing_or_ambiguous_receipt",peer=nothing,evidence=nothing)
end

function source_class(record)
    source=String(getv(record,"source",""));role=getv(record,"role")
    startswith(source,"negotiation-observe:") && return "negotiation_observation"
    role=="written" && return "diary_written_use"
    (startswith(source,"diary:") || startswith(source,"diary-write:")) && return "diary"
    normal_source(source) && return "direct_negotiation_use"
    startswith(source,"social-vocabulary:") && return "social_vocabulary_interpretation"
    occursin("diary",source) && return "diary_or_diary_meeting"
    (occursin("meeting",source) || occursin("name-round",source) || occursin("proposal",source)) && return "meeting_or_teacher"
    (startswith(source,"social-training:") || startswith(source,"social-course-runtime:")) && return "configured_social_lesson"
    "other_or_unclassified"
end

function symbol_report(records,actor)
    rows=Any[];by_source=Dict{String,Any}()
    for (key,record) in records.symbol
        key[1]==actor || continue
        category=source_class(record)
        increment!(get!(() -> Dict{String,Int}(),by_source,category),getv(record,"event","<missing>"))
        push!(rows,Dict("source_class"=>category,"first_saved_day"=>records.symbol_first[key],"record"=>record))
    end
    sort!(rows;by=row->(row["first_saved_day"],String(getv(row["record"],"source","")),String(getv(row["record"],"event",""))))
    Dict("saved_unique_records_by_source_class_and_event"=>by_source,"records"=>rows,
        "coverage_complete"=>nothing,"counts_are_lower_bounds"=>true,
        "note"=>"Symbol records are bounded and have no event-specific cumulative counters. Many associations have no event timestamp; first_saved_day is a snapshot bound, not acquisition time. Source classification is descriptive, not causal attribution.")
end

function speech_report(result,actor,records)
    own=sorted_records(records.speech,actor)
    counters=getv(channel(result,actor),"counts")
    captured=coverage(counters,own,SPEECH_EVENTS)
    concepts=Dict{String,Any}()
    for concept in CONCEPTS
        concepts[concept]=Dict("saved_spoken"=>count(row->row["event"]=="spoken" && getv(row,"intent")==concept,own),
            "saved_interpreted_as_concept"=>count(row->row["event"]=="received" && getv(row,"interpreted_concept")==concept,own),
            "saved_unexpressed"=>count(row->row["event"]=="unexpressed" && getv(row,"intent")==concept,own))
    end
    Dict("channel_recorded"=>counters!==nothing,"cumulative_counts"=>counters,"coverage"=>captured,
        "concept_counts_are_lower_bounds"=>!coverage_complete(captured),"concepts"=>concepts,"records"=>own)
end

function trade_report(result,actor,records,day_us)
    all_trades=sort!(collect(values(records.trades));by=row->Int(getv(row,"us",0)))
    own=[row for row in all_trades if actor in (getv(row,"proposer"),getv(row,"target"))]
    counters=getv(getv(result,"portable_items"),"counts")
    total=counters===nothing ? nothing : Int(getv(counters,"exchanged",0))
    complete=total===nothing ? nothing : total==length(all_trades)
    Dict("world_exchanged_cumulative"=>total,"world_saved_unique_exchanges"=>length(all_trades),
        "world_exchange_coverage_complete"=>complete,"saved_exchanges_involving_actor"=>length(own),
        "actor_count_is_lower_bound"=>complete!==true,
        "records"=>[Dict("day"=>day_of(row["us"],day_us),"receipt"=>row) for row in own],
        "note"=>"Only authoritative portable-item exchanged receipts count as transfers. Speech, interpretation, assent and observation do not count as ownership transfer.")
end

function analyze_document(result,input;actor="npc_e",join_day=31,run="")
    day_us=Int(input["clock"]["day_us"]);day_us>0 || error("positive day_us required")
    join_day>0 || error("positive join_day required")
    snapshots=getv(result,"daily",());isempty(snapshots) && error("saved daily snapshots required")
    actors=sort!(unique(String(key) for snapshot in Iterators.flatten((snapshots,(result,)))
        for key in keys(getv(snapshot,"incidental_items",Dict()))))
    records=collect_records(result,actors)
    obs=sorted_records(records.observation,actor);speech=sorted_records(records.speech,actor)
    annotated=Any[]
    for record in obs
        context=observation_context(record,actor,records.speech)
        push!(annotated,Dict("day"=>day_of(record["us"],day_us),"context"=>context.kind,
            "addressed_peer"=>context.peer,"context_evidence"=>context.evidence,
            "concept"=>concept_of_ref(actor,getv(record,"ref")),"record"=>record))
    end
    daily=Any[];previous_obs=nothing;previous_speech=nothing;seen_actor=false
    for (day,snapshot) in enumerate(snapshots)
        present=owner(snapshot,actor)!==nothing
        obs_counters=getv(observations(snapshot,actor),"counts")
        speech_counters=getv(channel(snapshot,actor),"counts")
        # Before insertion the actor is absent, rather than a zero-language owner.
        # An actor first seen after a prior absent day has a new-counter baseline.
        new_actor=present && !seen_actor && day>1 && owner(snapshots[day-1],actor)===nothing
        obs_delta=counter_delta(obs_counters,previous_obs;baseline_known=new_actor)
        speech_delta=counter_delta(speech_counters,previous_speech;baseline_known=new_actor)
        obs_rows=[row for row in obs if day_of(row["us"],day_us)==day]
        speech_rows=[row for row in speech if day_of(row["us"],day_us)==day]
        push!(daily,Dict("day"=>day,"actor_present"=>present,
            "state"=>!present ? "actor_absent" : obs_counters===nothing ? "observation_unrecorded" : "recorded",
            "observation_cumulative_counts"=>obs_counters,"observation_count_delta"=>obs_delta,
            "observation_coverage"=>coverage(obs_delta,obs_rows,OBSERVATION_EVENTS),
            "speech_cumulative_counts"=>speech_counters,"speech_count_delta"=>speech_delta,
            "speech_coverage"=>coverage(speech_delta,speech_rows,SPEECH_EVENTS),
            "retention"=>Dict(concept=>retention(snapshot,actor,concept) for concept in CONCEPTS),
            "sleep_reviews"=>getv(getv(memory(snapshot,actor),"forgetting"),"reviews"),
            "teacher_lesson_accepted"=>getv(getv(getv(getv(snapshot,"social_vocabulary_training"),actor),"daily"),"accepted"),
            "diary"=>getv(getv(snapshot,"symbol_diary"),actor),
            "diary_meeting_record_available"=>getv(snapshot,"symbol_diary_meeting")!==nothing))
        present && (seen_actor=true)
        previous_obs=obs_counters
        previous_speech=speech_counters
    end
    obs_counters=getv(observations(result,actor),"counts")
    obs_coverage=coverage(obs_counters,obs,OBSERVATION_EVENTS)
    # Native result.json stores social-vocabulary known_words only in daily
    # snapshots. Read the final saved day-end view when the top-level readout is
    # absent. An explicitly empty top-level readout remains authoritative.
    final_readout_source=known(result,actor)===nothing ? "last_saved_day_end" : "result_top_level"
    final_readout_snapshot=final_readout_source=="last_saved_day_end" ? last(snapshots) : result
    concepts=Dict{String,Any}();followups=Any[]
    for concept in CONCEPTS
        learning=[row for row in annotated if row["concept"]==concept && row["record"]["event"]=="learned"]
        learning_days=sort!(unique(row["day"] for row in learning))
        nameable_days=[row["day"] for row in daily if row["retention"][concept]["nameable"]===true]
        loss_days=[day for day in 2:length(daily) if daily[day-1]["retention"][concept]["nameable"]===true &&
            daily[day]["retention"][concept]["nameable"]===false]
        final_retention=retention(result,actor,concept;readout_snapshot=final_readout_snapshot,
            readout_source=final_readout_source)
        final_retention["readout_day"]=final_retention["readout_available"] ? length(daily) : nothing
        final_retention["memory_source"]="result_top_level"
        concept_speech=[row for row in speech if (row["event"]=="received" ? getv(row,"interpreted_concept") : getv(row,"intent"))==concept]
        first_observation=isempty(learning) ? nothing : minimum(row["record"]["us"] for row in learning)
        context_counts=Dict{String,Int}();speaker_counts=Dict{String,Int}()
        for row in learning
            increment!(context_counts,row["context"])
            increment!(speaker_counts,getv(row["record"],"peer","<missing>"))
        end
        concepts[concept]=Dict("saved_successful_observations"=>length(learning),"observation_days"=>learning_days,
            "saved_learning_contexts"=>context_counts,"saved_learning_speakers"=>speaker_counts,
            "saved_successful_observation_sources"=>[row["record"]["source"] for row in learning],
            "first_saved_successful_observation_us"=>first_observation,
            "nameable_days"=>nameable_days,"first_nameable_day"=>isempty(nameable_days) ? nothing : first(nameable_days),
            "readout_loss_days"=>loss_days,"final_retention"=>final_retention,
            "days_since_last_saved_observation"=>isempty(learning_days) ? nothing : length(daily)-last(learning_days),
            "saved_spoken_after_first_saved_observation"=>first_observation===nothing ? nothing : count(row->row["event"]=="spoken" && row["us"]>first_observation,concept_speech),
            "saved_interpreted_after_first_saved_observation"=>first_observation===nothing ? nothing : count(row->row["event"]=="received" && row["us"]>first_observation,concept_speech),
            "observation_counts_are_lower_bounds"=>!coverage_complete(obs_coverage),
            "status"=>final_retention["nameable"]===nothing ? "readout_unavailable" : isempty(nameable_days) ?
                "never_nameable_in_saved_readouts" : final_retention["nameable"] ?
                (isempty(loss_days) ? "remains_nameable" : "nameable_again_after_loss") : "no_longer_nameable")
        for learning_row in learning
            day=learning_row["day"];1<=day<=length(daily) || continue
            reviews=daily[day]["sleep_reviews"]
            later=reviews===nothing ? nothing : findfirst(index->index>day && daily[index]["sleep_reviews"]!==nothing &&
                daily[index]["sleep_reviews"]>reviews,eachindex(daily))
            push!(followups,Dict("concept"=>concept,"source"=>learning_row["record"]["source"],"observation_day"=>day,
                "context"=>learning_row["context"],"next_review_day"=>later,
                "retention_at_next_review_day_end"=>later===nothing ? nothing : daily[later]["retention"][concept],
                "intervening_saved_successful_observations"=>later===nothing ? nothing : count(row->day<row["day"]<=later,learning)))
        end
    end
    saved_contexts=Dict{String,Any}()
    for row in annotated
        increment!(get!(() -> Dict{String,Int}(),saved_contexts,row["context"]),row["record"]["event"])
    end
    Dict("schema"=>"newcomer-negotiation-observation-v1","run"=>run,"actor"=>actor,"join_day"=>join_day,
        "days"=>length(daily),"day_us"=>day_us,"actors"=>actors,
        "actor_present_days"=>[row["day"] for row in daily if row["actor_present"]],
        "pre_join_actor_present_days"=>[row["day"] for row in daily if row["day"]<join_day && row["actor_present"]],
        "observation"=>Dict("channel_recorded"=>obs_counters!==nothing,
            "enabled_at_final_snapshot"=>getv(observations(result,actor),"enabled"),
            "cumulative_counts"=>obs_counters,"coverage"=>obs_coverage,
            "record_coverage_complete"=>coverage_complete(obs_coverage),
            "saved_unique_sources"=>length(unique(getv(row,"source") for row in obs)),
            "saved_contexts_by_status"=>saved_contexts,"records"=>annotated),
        "speech"=>speech_report(result,actor,records),"concepts"=>concepts,"daily"=>daily,
        "sleep_followups"=>followups,"symbol_sources"=>symbol_report(records,actor),
        "trade"=>trade_report(result,actor,records,day_us),
        "notes"=>[
            "Daily cumulative counters are differenced, never summed. Repeated receipts across snapshots are deduplicated; conflicts and counter decreases fail analysis.",
            "Absent actor, missing channel, unavailable readout, and recorded zero are separate states. Missing records cannot establish nonlearning or nonuse.",
            "Observation counts include direct interlocutors and third-party observers. Third-party status requires a matching saved speaker receipt; unmatched context remains unknown.",
            "Observed learned means one owner-local word association update, not successful later interpretation, acceptance, or transfer. Source IDs identify samples, not unique vocabulary items.",
            "Same-timestamp replay duplicates and stale observations are rejected before the runtime counters. Their absence is not a measured zero replay count.",
            "Concept refs are compared to the recorded owner communication-ref schema; no refs or meanings are injected. Owner known_words readouts determine nameability.",
            "Final nameability uses the top-level saved readout when available, otherwise the last saved day-end readout; readout_source/readout_day identify its provenance. Final relation links still come from the top-level saved memory, never a recalculated readout.",
            "The first saved observation may be later than actual first learning when bounded records were lost. Exact concept/context/use counts are lower bounds whenever coverage is incomplete.",
            "Teacher/diary source records and lesson counters are separate from negotiation observation; general source labels cannot prove an isolated causal learning route.",
            "Sleep followups use later daily reviews and can contain further observation, speaking, hearing, diary writing or teacher work; retention is observational, not a causal comparison."])
end

function main(args=ARGS)
    isempty(args) && error("usage: analyze_newcomer_observation_run.jl RUN_ROOT [--result SNAPSHOT_JSON] [--output JSON_PATH] [--actor npc_e] [--join-day 31]")
    run=abspath(args[1]);result_path=joinpath(run,"run","result.json")
    output=joinpath(run,"analysis","newcomer-observation.json");actor="npc_e";join_day=31;index=2
    while index<=length(args)
        flag=args[index];index+=1;index<=length(args) || error("$flag needs a value")
        flag=="--result" ? (result_path=abspath(args[index])) : flag=="--output" ? (output=abspath(args[index])) :
            flag=="--actor" ? (actor=args[index]) : flag=="--join-day" ? (join_day=parse(Int,args[index])) : error("unknown argument $flag")
        index+=1
    end
    report=analyze_document(read_json(result_path),read_json(joinpath(run,"input.json"));actor,join_day,run)
    report["result_path"]=result_path;report["completed_marker_present"]=isfile(joinpath(run,"completed.json"))
    mkpath(dirname(output));write(output,JSON3.write(report))
    println(JSON3.write(Dict("output"=>output,"days"=>report["days"],"actor"=>actor,
        "observation_counts"=>report["observation"]["cumulative_counts"],
        "observation_coverage_complete"=>report["observation"]["record_coverage_complete"],
        "speech_counts"=>report["speech"]["cumulative_counts"],
        "saved_exchanges"=>report["trade"]["saved_exchanges_involving_actor"])))
    report
end
end
abspath(PROGRAM_FILE)==abspath(@__FILE__) && NewcomerObservationAnalysis.main()
