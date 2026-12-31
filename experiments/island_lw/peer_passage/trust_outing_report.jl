# Raw pair identities and trajectories are used only after the outings.
include("space_outing_report.jl")
const trust_modes=("neutral","clear_only","learned")
trust_path(seed,mode)=joinpath(space_out,"trust-outings","$seed-$mode")

function impact_views(raw,hits)
    ids=[p.actor for p in raw.people]
    actor_pairs=[(i,j) for i in eachindex(ids) for j in i+1:length(ids)]
    function perspective(t,actor)
        visible=String[]
        for ((i,j),mask) in zip(actor_pairs,raw.trial[t].sight)
            actor==ids[i] && !iszero(mask & 1) && push!(visible,ids[j])
            actor==ids[j] && !iszero(mask & 2) && push!(visible,ids[i])
        end
        (;actor,visible)
    end
    [(;h.t,first=perspective(h.t,h.a),second=perspective(h.t,h.b)) for h in hits]
end

function summarize_trust(raw,seed,mode)
    # Keep each changed recall and all bodily receipts. The source step for
    # new evidence must precede every movement query using that evidence.
    samples=Dict{Tuple{String,String},Int}()
    readings=NamedTuple[]
    for r in raw.readings
        key=(r.actor,r.other)
        n=Int(r.samples)
        n==get(samples,key,0) && continue
        prior=[e for e in raw.events if e.learned && (e.actor,e.other)==key && e.t<r.t]
        @assert n==length(prior) && r.margin==last(prior).after.margin
        push!(readings,(;r.t,r.actor,r.other,n,r.margin,r.turn,r.pace))
        samples[key]=n
    end
    row=summarize_passage(raw,trust_path(seed,mode),seed,mode,length(raw.readings),readings)
    receipt_audit=map(raw.events) do e
        @assert e.evidence in ("touch","sight")
        hit=e.evidence=="touch"
        if e.learned
            @assert e.after.samples==e.before.samples+1
            @assert hit ? e.after.estimated>e.before.estimated : e.after.estimated<e.before.estimated
            @assert !e.masked
        end
        peers=unique([h.a==e.actor ? h.b : h.a for h in row.collisions
            if h.t==e.t && e.actor in (h.a,h.b)])
        @assert hit==!isempty(peers)
        next_idx=findfirst(r->r.t>e.t && r.actor==e.actor && r.other==e.other,raw.readings)
        recall=next_idx===nothing ? nothing : raw.readings[next_idx]
        (;e.t,e.actor,e.other,e.evidence,e.learned,e.masked,e.before,e.after,peers,recall)
    end
    touched_pairs=length(Set((e.a,e.b) for e in row.episodes))
    (;row...,pairs=touched_pairs,recontacts=row.contacts-touched_pairs,receipt_audit,
        views=impact_views(raw,row.collisions))
end

function trust_totals(runs,mode)
    totals=outing_totals(runs,mode)
    evidence=[e for r in runs if r.mode==mode for e in r.receipt_audit if e.learned]
    touches=filter(e->e.evidence=="touch",evidence)
    (;totals...,recontacts=totals.contacts-totals.pairs_with_contact,
        clear=length(evidence)-length(touches),learned_touches=length(touches),
        matching=count(e->e.other in e.peers,touches),
        recalled=count(e->e.recall!==nothing,touches),
        widened=count(e->e.recall!==nothing && e.recall.margin>e.before.margin,touches))
end

function trust_report(seeds)
    runs=NamedTuple[]
    comparisons=NamedTuple[]
    for seed in seeds
        samples=[JSON3.read(read(trust_path(seed,m)*".json")) for m in trust_modes]
        for (mode,raw) in zip(trust_modes,samples)
            row=summarize_trust(raw,seed,mode)
            push!(runs,row)
            println((;seed,mode,row.contacts,row.recontacts,row.impacts,row.returns,row.departures))
        end
        _,separation,full=samples
        # Disabling only touch learning cannot affect the trial which
        # produced the first attributed touch, or any earlier move.
        first_touch=minimum((e.t for e in full.events if e.evidence=="touch" && e.learned);init=typemax(Int))
        changed=findfirst(t->full.resolved[t]!=separation.resolved[t] ||
            full.trial[t]!=separation.trial[t],1:full.seconds)
        @assert changed===nothing || changed>first_touch
        push!(comparisons,(;seed,first_touch=first_touch==typemax(Int) ? nothing : first_touch,changed))
    end
    totals=[trust_totals(runs,m) for m in trust_modes]
    foreach(println,totals)
    ref=reference_outing
    report=(;ref.source_sha,seeds,ref.seconds,ref.clearing,ref.deposit,ref.home,reference_space.diameter,
        margin=reference_space.rules.unfamiliar_margin,follow_seconds=1800,totals,comparisons,runs)
    if isempty(ARGS)
        write(joinpath(space_out,"trust_outings.json"),JSON3.write(report)*"\n")
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    trust_report(isempty(ARGS) ? [r.seed for r in reference_outing.runs if r.enabled] : parse.(Int,ARGS))
end
