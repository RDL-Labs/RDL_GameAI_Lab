# Replay a real separation. Times and IDs here belong to the observer only.
using Random
include("ten_days.jl")
const CASE=(seed=20261215,day=8,branch=136234,split=136815)
const TIMBRES=(.10,.25,.75,.50,.30,.60)

function day8_snapshots(baseline)
    # This exact separation was observed on the original bounded map.
    herd=family(CASE.seed;side=ORIGINAL_SIDE)
    snapshots=Dict{Int,typeof(herd)}()
    function capture(h,groups)
        if h.tick in (CASE.branch,CASE.split)
            snapshots[h.tick]=deepcopy(h)
        end
    end
    reference=continuous_trial(herd,CASE.day;observe_groups=capture)
    @assert any(c->c.tick==CASE.split && c.groups==(1,1,1,1,5,5),reference.changes)
    if baseline!==nothing
        old=JSON3.read(read(baseline))
        replay=JSON3.read(JSON3.write(reference))
        @assert old.seed==CASE.seed && old.condition=="mixed"
        @assert old.daily[1:CASE.day]==replay.daily
        @assert filter(c->c.tick<=CASE.day*DAY,old.changes)==replay.changes
    end
    snapshots
end

function contact_run(snapshot,arm)
    herd=deepcopy(snapshot)
    if arm!=:silent
        Deer.enable_contact_calls!(herd,TIMBRES;familiar=arm!=:unfamiliar)
    end
    a=herd.animals
    calls=herd.calls
    pair_gap(k)=Deer.distance(Deer.position(a,YOUNG[k]),Deer.position(a,MOTHERS[YOUNG[k]]))
    gaps()=ntuple(pair_gap,length(YOUNG))
    labels=zeros(Int,length(START))
    split_seconds=0
    first_split=all(==(1),components!(labels,herd)) ? nothing : herd.tick
    at_split=nothing
    events=NamedTuple[]
    reidentified=zeros(Int,length(YOUNG))
    emitted=zeros(Int,length(YOUNG))
    audible=zeros(Int,length(YOUNG))
    recognized=zeros(Int,length(YOUNG))
    trajectory=typeof((Tuple(a.x),Tuple(a.z),Tuple(a.state),Tuple(herd.gaze)))[]
    while herd.tick<CASE.day*DAY
        t=herd.tick
        before=gaps()
        observations=Deer.step!(herd)
        groups=components!(labels,herd)
        if !all(==(1),groups)
            # As in continuous_trial, groups are measured after moving.
            first_split===nothing && (first_split=herd.tick)
            split_seconds+=1
        end
        herd.tick==CASE.split && (at_split=(;after=gaps(),groups))
        push!(trajectory,(Tuple(a.x),Tuple(a.z),Tuple(a.state),Tuple(herd.gaze)))
        for (k,child) in enumerate(YOUNG)
            mother=MOTHERS[child]
            obs=observations[child]
            # The observer can identify the source. Only B and C can emit
            # here and the two signatures have disjoint recognition ranges.
            sent=calls!==nothing && calls.emitted[mother]==t
            heard=obs.voice_level>0
            matched=obs.voice_cue!=(0.,0.)
            seen=only(herd.attention[mother].young).seen_tick==t
            reunited=emitted[k]>0 && seen && reidentified[k]==0
            reunited && (reidentified[k]=t)
            emitted[k]+=sent
            audible[k]+=heard
            recognized[k]+=matched
            if sent || heard || reunited
                push!(events,(;t,child,mother,sent,heard,matched,seen,reunited,
                    level=obs.voice_level,cue=obs.voice_cue,child_sees_mother=obs.contact!==nothing,
                    moved=herd.moved[child],before=before[k],after=pair_gap(k)))
            end
        end
    end
    @assert all(herd.alive)
    w=herd.world
    @assert w.initial+w.grown≈sum(w.grass)+w.eaten && w.eaten≈sum(a.consumed)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    summary=(;arm,start=snapshot.tick,emitted,audible,recognized,reidentified,first_split,
             split_seconds,at_split,final=gaps(),groups=Tuple(labels))
    println(summary)
    (;summary,events,trajectory,herd)
end

function contact_day8(out;baseline=nothing)
    println("6 deer, original map, bonds, gaze and synchrony, ",CASE,
            ", calls off / no familiar sample / familiar / after split, features ",TIMBRES,
            ", voice ",Deer.CONTACT,", range ",Deer.SENSE.call_range,", memory ",Deer.HERD.memory_seconds,
            ", baseline ",baseline)
    snapshots=day8_snapshots(baseline)
    silent,unfamiliar,familiar=map(arm->contact_run(snapshots[CASE.branch],arm),
                                  (:silent,:unfamiliar,:familiar))
    late=contact_run(snapshots[CASE.split],:late)
    @assert silent.summary.first_split==CASE.split
    @assert silent.trajectory==unfamiliar.trajectory
    @assert all(f->getfield(silent.herd.animals,f)==getfield(unfamiliar.herd.animals,f),fieldnames(H.Animals))
    @assert silent.herd.world.grass==unfamiliar.herd.world.grass
    @assert all(iszero,unfamiliar.summary.recognized) && all(>(0),unfamiliar.summary.audible)
    @assert all(r->rand(copy(r.herd.rng))==rand(copy(silent.herd.rng)),(unfamiliar,familiar,late))
    mkpath(out)
    for row in (silent,unfamiliar,familiar,late)
        open(joinpath(out,"$(row.summary.arm).json"),"w") do io
            JSON3.pretty(io,(scenario=CASE,voices=TIMBRES,summary=row.summary,events=row.events))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-contact-day8") : first(ARGS)
    contact_day8(out;baseline=length(ARGS)>1 ? ARGS[2] : nothing)
end
