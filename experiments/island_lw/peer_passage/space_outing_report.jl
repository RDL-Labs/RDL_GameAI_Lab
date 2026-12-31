# Post-run audit only. A body can touch then slide away within a second.
using JSON3, Statistics
include("encounter_metrics.jl")
const space_out=joinpath(@__DIR__,"../../../outputs/peer-passage")
const reference_outing=JSON3.read(read(joinpath(@__DIR__,"outing.json")))
const reference_space=JSON3.read(read(joinpath(@__DIR__,"space.json")))
const space_modes=("control","stranger","all_middle","all_close","middle","close","a_close","b_close")

function measured_contacts(resolved,trial,ids,diameter)
    # The solver clips at exactly one diameter, up to coordinate roundoff.
    tol=1e-10
    episodes=NamedTuple[]
    pair_seconds=0
    pair_index=0
    for i in eachindex(ids), j in i+1:length(ids)
        pair_index+=1
        attached=false
        for (t,frame) in enumerate(resolved)
            paths=frame.paths
            relative(k)=Tuple(paths[j][k]).-Tuple(paths[i][k])
            touched=false
            for k in 1:length(frame.times)-1
                p,q=relative(k),relative(k+1)
                gap=min(hypot(p...),hypot(q...),passage_gap(p,q))
                @assert gap>=diameter-tol
                if gap<=diameter+tol
                    touched=true
                    if attached
                        episodes[end]=merge(last(episodes),(stop=t,))
                    else
                        sight=trial[t].sight[pair_index]
                        push!(episodes,(a=ids[i],b=ids[j],start=t,stop=t,sight=sight))
                    end
                end
                # A gap at the joint separates successive approaches even
                # if a pair touched in two consecutive one-second bins.
                attached=hypot(q...)<=diameter+tol
            end
            pair_seconds+=touched
            @assert touched || !any(e->(e.i,e.j)==(i,j),frame.impacts)
        end
    end
    sort!(episodes;by=e->e.start)
    impacts=[(;t,a=ids[e.i],b=ids[e.j],e.at,e.speed) for (t,f) in enumerate(resolved) for e in f.impacts]
    (;episodes,pair_seconds,contacts=length(episodes),ab_contacts=count(e->(e.a,e.b)==(ids[1],ids[2]),episodes),
        impacts=length(impacts),collisions=impacts)
end

function summarize_outing(seed,mode)
    path=joinpath(space_out,"space-outings","$seed-$mode")
    raw=JSON3.read(read(path*".json"))
    # Store the first read and any change in recalled aid per direction.
    # This timestamp is a movement evaluation, not a transfer timestamp.
    credit=Dict{Tuple{String,String},Float64}()
    readings=NamedTuple[]
    for observation in raw.records
        (;actor,other,t,support,margin)=observation
        key=(actor,other)
        get(credit,key,nothing)==support && continue
        push!(readings,(;actor,other,t,support,margin))
        credit[key]=support
    end
    summarize_passage(raw,path,seed,mode,length(raw.records),readings)
end

# Use the same swept contacts, departure, delivery and extension checks
# for the earlier familiarity fixtures and the new live passage trials.
function summarize_passage(raw,path,seed,mode,profiles,readings)
    @assert raw.source_sha==reference_outing.source_sha==reference_space.source_sha
    @assert raw.seed==seed && raw.mode==mode
    @assert length(raw.trial)==length(raw.resolved)==raw.seconds==reference_outing.seconds
    actors=[p.actor for p in raw.people]
    @assert actors==["npc_a","npc_b","npc_c","npc_d"]
    contacts=measured_contacts(raw.resolved,raw.trial,actors,reference_space.diameter)
    people=map(raw.people) do p
        refs=[r for d in p.deposits for r in d.refs]
        @assert allunique(refs) && length(refs)==p.unloaded
        @assert all(d->all(r->any(k->k.op==r && k.t<d.t,p.pickups),d.refs),p.deposits)
        @assert all(t->t.arrival===nothing || t.depart<t.arrival<=raw.seconds,p.trips)
        (;p.actor,p.trips,p.pickups,p.deposits,p.unloaded)
    end
    trips=[t for p in people for t in p.trips]
    pending=[(p.actor,t.depart) for p in people for t in p.trips if t.arrival===nothing]
    follow=if isempty(pending)
        []
    else
        check=JSON3.read(read(path*"-follow.json"))
        @assert check.seed==seed && check.mode==mode && check.matched==raw.seconds && check.seconds==1800
        @assert [(x.actor,x.trip.depart) for x in check.follow]==pending
        @assert all(x->x.trip.arrival===nothing || raw.seconds<x.trip.arrival<=check.seconds,check.follow)
        check.follow
    end
    (;seed,mode,contacts...,departures=length(trips),returns=length(trips)-length(pending),
        loaded=count(t->t.arrival!==nothing && t.load>0,trips),
        pickups=sum(p->length(p.pickups),people),unloaded=sum(p->p.unloaded,people),
        profiles,readings,people,follow)
end

function outing_totals(runs,mode)
    group=filter(r->r.mode==mode,runs)
    trips=[t for r in group for p in r.people for t in p.trips if t.arrival!==nothing]
    episodes=[e for r in group for e in r.episodes]
    follows=[x for r in group for x in r.follow]
    (;mode,contacts=length(episodes),ab_contacts=sum(r->r.ab_contacts,group),
        pairs_with_contact=length(Set((r.seed,e.a,e.b) for r in group for e in r.episodes)),
        seeds_with_contact=count(r->r.contacts>0,group),
        pair_seconds=sum(r->r.pair_seconds,group),impacts=sum(r->r.impacts,group),
        sight_at_start=[count(e->count_ones(e.sight)==k,episodes) for k in 0:2],
        departures=sum(r->r.departures,group),returns=length(trips),loaded=count(t->t.load>0,trips),
        residents_returned=sum(r->count(p->any(t->t.arrival!==nothing,p.trips),r.people),group),
        median_duration=isempty(trips) ? nothing : median(t.arrival-t.depart for t in trips),
        pickups=sum(r->r.pickups,group),unloaded=sum(r->r.unloaded,group),
        later_returns=count(x->x.trip.arrival!==nothing,follows))
end

function space_outing_report()
    ref=reference_outing
    seeds=[r.seed for r in ref.runs if r.enabled]
    runs=[summarize_outing(s,m) for s in seeds for m in space_modes]
    totals=[outing_totals(runs,m) for m in space_modes]
    report=(;ref.source_sha,seeds,ref.seconds,ref.clearing,ref.deposit,ref.home,reference_space.diameter,
        rules=reference_space.rules,follow_seconds=1800,totals,runs)
    write(joinpath(space_out,"space_outings.json"),JSON3.write(report)*"\n")
    foreach(println,totals)
end

if abspath(PROGRAM_FILE)==@__FILE__
    space_outing_report()
end
