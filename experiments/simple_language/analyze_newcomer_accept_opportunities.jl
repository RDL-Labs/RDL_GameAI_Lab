# Read-only audit: match actual acceptance utterances to E's saved observation
# receipts. No replay, state mutation, API call, or invented perceptual evidence.
using JSON3, SHA

function audit_accept_opportunities(run_root, output_path)
    summary_path=joinpath(run_root,"run","summary.json")
    analysis_path=joinpath(run_root,"analysis","newcomer-observation.json")
    summary=JSON3.read(read(summary_path,String),Dict{String,Any})
    analysis=JSON3.read(read(analysis_path,String),Dict{String,Any})
    actor=String(analysis["actor"])
    join_day=Int(analysis["join_day"])
    input_path=joinpath(run_root,"input.json")
    input=JSON3.read(read(input_path,String),Dict{String,Any})
    day_us=Int(input["clock"]["day_us"])
    day_us>0 || error("positive day_us required")
    cutoff=(join_day-1)*day_us
    coverage=Dict{String,Any}()
    accepted=Any[]
    for (speaker,state) in summary["incidental_items"]
        channel=get(state,"negotiation_language",nothing)
        channel===nothing && continue
        receipts=get(channel,"records",Any[])
        counts=get(channel,"counts",Dict{String,Any}())
        saved_counts=Dict(event=>count(r->r["event"]==event,receipts) for event in keys(counts))
        all(saved_counts[event]==counts[event] for event in keys(counts)) ||
            error("Incomplete final speech receipts for $speaker; use daily snapshot collection")
        length(Set((r["event"],get(r,"source",nothing),get(r,"peer",nothing)) for r in receipts))==length(receipts) ||
            error("Duplicate speech receipts for $speaker")
        coverage[speaker]=Dict("counts"=>counts,"saved_counts"=>saved_counts,"complete"=>true)
        speaker==actor && continue
        for receipt in receipts
            receipt["event"]=="spoken" && get(receipt,"intent",nothing)=="accept" && receipt["us"]>=cutoff || continue
            matches=filter(row->row["record"]["source"]==receipt["source"],analysis["observation"]["records"])
            length(matches)==1 || error("Acceptance observation missing/ambiguous: $(receipt["source"])")
            observed=only(matches)
            observed["record"]["peer"]==speaker && observed["record"]["us"]==receipt["us"] &&
                observed["record"]["text"]==receipt["text"] || error("Observation mismatches speech")
            push!(accepted,Dict("day"=>div(receipt["us"],day_us)+1,
                "day_second"=>div(mod(receipt["us"],day_us),1_000_000),
                "speaker"=>speaker,"addressee"=>receipt["peer"],"speech"=>receipt,
                "observer_receipt"=>observed["record"],"context"=>observed["context"]))
        end
    end
    sort!(accepted;by=row->row["speech"]["us"])
    statuses=Dict{String,Int}()
    for row in accepted
        status=row["observer_receipt"]["event"]
        statuses[status]=get(statuses,status,0)+1
    end
    unexpressed=filter(r->r["event"]=="unexpressed" && get(r,"intent",nothing)=="accept" && r["us"]>=cutoff,
        summary["incidental_items"][actor]["negotiation_language"]["records"])
    output=Dict("run"=>run_root,"actor"=>actor,"join_day"=>join_day,"through_day"=>analysis["days"],
        "input_sha256"=>bytes2hex(sha256(read(input_path))),
        "summary_sha256"=>bytes2hex(sha256(read(summary_path))),
        "analysis_sha256"=>bytes2hex(sha256(read(analysis_path))),
        "day_us"=>day_us,"all_actor_speech_coverage"=>coverage,
        "e_observation_coverage_complete"=>analysis["observation"]["record_coverage_complete"],
        "other_accept_utterances"=>length(accepted),"e_status_counts"=>statuses,"acceptance_events"=>accepted,
        "e_accept_unexpressed"=>unexpressed,"e_accept_retention"=>analysis["concepts"]["accept"],
        "limitations"=>["unattended precedes audio and sight checks; it does not prove either sensory result.",
            "For these normal negotiation events the generated nod is present; unobserved follows successful hearing but failed social_sight.",
            "Observation receipts do not separate distance, direction, lighting, and occlusion failures.",
            "Six unexpressed acceptance ticks on day 40 belong to one response episode, not six independent offers."])
    mkpath(dirname(output_path));write(output_path,JSON3.write(output))
    println(JSON3.write(Dict("other_accept_utterances"=>length(accepted),"e_status_counts"=>statuses,
        "all_speech_coverage_complete"=>true,"output"=>output_path)))
    output
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("Usage: analyze_newcomer_accept_opportunities.jl RUN_ROOT OUTPUT_JSON")
    audit_accept_opportunities(ARGS...)
end
