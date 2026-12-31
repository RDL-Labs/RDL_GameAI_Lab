# Two comparisons: switch at the recorded mutual sight, or let each
# resident use personal space from the first second of the same outing.
include("pain.jl")
include("../../../src/lw/decision/personal_space.jl")

# Fixture only. Counts are successful prior receipts in the owner's MB,
# not distances, decisions, real transfers, or information sent to a peer.
const SPACE_CASES=(control=nothing,stranger=(0,0),middle=(2,2),close=(8,8),
    a_close=(8,0),b_close=(0,8))

function aid_history(actor,other,n)
    state=LW.social_relations_state(actor;relational=true)
    for i in 1:n
        @assert LW.social_relation_event!(state,other,"aid_received","prior-$i",i;outcome="given")
    end
    state
end

function space_observer(priors,from,rules,records)
    function current(t,owner)
        (rules===nothing || t<from) && return nothing
        actor=owner["actor"]
        function read_space(other)
            profile=LW.social_relation_profile(owner,other)
            prior=get(priors,actor,nothing)
            if prior!==nothing && haskey(prior["peers"],other)
                # Pool the two disjoint sources of success evidence before
                # applying social_relation_profile's existing aid normalization.
                # Never replace a new experience or modify the live relation.
                previous=LW.social_relation_profile(prior,other)
                successes=previous["predictions"]["aid"]["success_evidence"]+
                    profile["predictions"]["aid"]["success_evidence"]
                profile["aid_credit"]=successes/(2+successes)
            end
            field=personal_space_margin(profile,rules)
            push!(records,(;t,actor,other,field...))
            field.margin
        end
    end
end

function space_history(state,t,hit)
    row=contact_history(state,t)
    actors=map(row.actors) do a
        # Retain full candidate scores only at the target decision.
        t==hit && return a
        (;a.id,a.turn,a.pace,a.pain,a.paid)
    end
    (;row.t,row.before,row.after,row.closest,row.impact,row.paths,row.times,actors)
end

function space_trial(base,ref,mode,receipts,from)
    a,b=LW.IDS[1:2]
    priors=receipts===nothing ? D() : D(a=>aid_history(a,b,receipts[1]),b=>aid_history(b,a,receipts[2]))
    spacing=configured_personal_space(BODY_ACTION;enabled=receipts!==nothing)
    records=NamedTuple[]
    reset_gradient!()
    contact=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    state=outing[]=merge(contact_state(ref.seed,contact),
        (personal_space=space_observer(priors,from,spacing,records),))
    trial=village_trial(base,"four_houses","doors",ref.seed,ref.horizon+1)
    for t in 1:ref.horizon
        paths=state.resolved[t].paths
        for i in eachindex(LW.IDS)
            @assert first(paths[i])==trial[t].positions[i]
            @assert hypot((last(paths[i]).-trial[t+1].positions[i])...)<1e-10
            @assert all(j->closest_gap(paths,i,j)>=ref.diameter-1e-10,1:i-1)
        end
    end
    history=[space_history(state,t,ref.hit) for t in from:ref.horizon]
    pair_records=filter(r->r.actor in (a,b) && r.other in (a,b) && r.t<=ref.horizon,records)
    @assert all(r->r.t>=from && !iszero(trial[r.t].sight[1] & (r.actor==a ? 1 : 2)),pair_records)
    @assert allunique((r.t,r.actor,r.other) for r in pair_records)
    closest=minimum(r.closest for r in history)
    impacts=[r.t for r in history if r.impact>0]
    at_hit=only(r for r in history if r.t==ref.hit)
    println((;from,mode,closest,impacts,at_hit.after,choices=[(x.turn,x.pace) for x in at_hit.actors]))
    flush(stdout)
    run=(;from,mode,receipts,closest,impacts,history,profiles=pair_records)
    (;run,trial,early=filter(r->r.t<ref.hit,peer_steps))
end

function compare_space(source)
    ref=JSON3.read(read(joinpath(@__DIR__,"pain.json")))
    @assert bytes2hex(open(sha256,source))==ref.source_sha
    @assert ref.diameter==gradient_rules.diameter
    previous=only(r for r in ref.runs if r.mode=="pain")
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory)
    rules=configured_personal_space(BODY_ACTION;enabled=true)
    println((;ref.seed,ref.hit,ref.horizon,ref.diameter,actors=LW.IDS,doors=true,
        deer=false,trade=false,training=false,contact=true,pain=true,rules,
        cases=SPACE_CASES,start=(ref.hit,1)))
    flush(stdout)
    runs=NamedTuple[]
    local control
    for from in (ref.hit,1), (mode,receipts) in pairs(SPACE_CASES)
        sample=space_trial(base,ref,String(mode),receipts,from)
        run=sample.run
        if mode==:control
            control=sample
            for r in previous.history
                row=only(h for h in run.history if h.t==r.t)
                @assert row.closest==r.closest && row.after==r.after && row.impact==r.impact
                @assert all(x.turn==y.turn && x.pace==y.pace for (x,y) in zip(row.actors,r.actors))
            end
        end
        if from==ref.hit
            @assert sample.trial[1:from]==control.trial[1:from] && sample.early==control.early
            @assert sample.trial[from].sight[1]==3
            for (x,y) in zip(first(run.history).actors,first(control.run.history).actors)
                @assert (x.method,x.heading,x.yaw,x.samples)==(y.method,y.heading,y.yaw,y.samples)
                @assert length(x.options)==length(y.options)>0
                for (p,q) in zip(x.options,y.options)
                    @assert (p.turn,p.pace,p.extra,p.progress,p.pain)==(q.turn,q.pace,q.extra,q.progress,q.pain)
                    @assert isapprox(p.score-q.score,q.visual-p.visual;atol=1e-12)
                end
            end
        end
        push!(runs,run)
    end
    # Switching the other person's history alone must not alter one's own
    # choices at the identical decision point, before the world resolves it.
    focus(mode)=first(only(r for r in runs if r.from==ref.hit && r.mode==mode).history).actors
    for (k,actor) in enumerate(LW.IDS[1:2])
        own,other=k==1 ? ("a_close","b_close") : ("b_close","a_close")
        @assert focus(own)[k]==focus("close")[k] && focus(other)[k]==focus("stranger")[k]
    end
    mkpath(gradient_dir)
    report=(;ref.seed,ref.source_sha,ref.hit,ref.horizon,ref.diameter,rules,runs)
    write(joinpath(gradient_dir,"space.json"),JSON3.write(report)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_space(ARGS[1])
end
