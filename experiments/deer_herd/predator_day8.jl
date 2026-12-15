# Same herd as the contact trial. Only the local predator has a restricted roster.
include("contact_day8.jl")
include("../../src/lw/configured_paths/deer_predator.jl")
include("predator_timeline.jl")

const EXPOSURE=(seconds=180,near=3.5,far=6.,predator_seeds=CASE.seed:CASE.seed+9)
const APPROACHES=[(anchor=i,offset=i==5 ? gap : -gap)
                 for i in YOUNG for gap in (EXPOSURE.near,EXPOSURE.far)]
const WATCH_INDEX=only(findall(==(H.ALERT),Deer.ACTIONS))
const RUN_INDEX=only(findall(==(H.FLEE),Deer.ACTIONS))

# Re-score a single recorded choice, keeping the same danger, sound and draw.
# No rollout and no feedback to the live herd.
function posture_probe(deer)
    p=deer.choice
    p===nothing && return nothing
    factor=exp(-Deer.CHOICE.attention*deer.posture)
    p.flee/(1-p.alert+p.alert*factor)
end

function placement(herd,approach,seed;eligible=YOUNG,silhouette_scale=1.)
    approach===nothing && return nothing
    # Set the initial pose once. Thereafter only ordinary predator vision,
    # short memory, collision, and contact resolution govern the pursuit.
    offset=get(approach,:east,false) ? (approach.offset,0.) : (0.,approach.offset)
    point=Deer.position(herd.animals,approach.anchor).+offset
    heading=get(approach,:east,false) ? Float64(pi) : -sign(approach.offset)*pi/2
    configured_deer_predator(herd,eligible,point,heading,seed;silhouette_scale)
end

function encounter_trial(snapshot,approach,seed;familiar=true,eligible=YOUNG,silhouette_scale=1.,
                         flight_mode=:legacy,record_motion=false)
    herd=deepcopy(snapshot)
    Deer.enable_contact_calls!(herd,TIMBRES;familiar)
    encounter=placement(herd,approach,seed;eligible,silhouette_scale)
    a=herd.animals
    choices=Vector{Union{Nothing,NamedTuple}}(nothing,length(START))
    function inspect(i,state,draw,scores,social,drive)
        rates=H.relational_score_distribution(collect(scores))
        choices[i]=(;draw,alert=rates[WATCH_INDEX],flee=rates[RUN_INDEX])
    end
    trace=NamedTuple[]
    for elapsed in 0:EXPOSURE.seconds-1
        t=herd.tick
        fill!(choices,nothing)
        before=Tuple(Deer.position(a,i) for i in eachindex(START))
        if encounter===nothing
            observations=Deer.step!(herd;on_choice=inspect,flight_mode)
            target=victim=mode=0
            origin=nothing
        else
            (;observations,target,mode,origin,victim)=configured_deer_encounter!(herd,encounter;on_choice=inspect,flight_mode)
            @assert (target==0 || target in eligible) && (victim==0 || victim in eligible)
            @assert all(i->encounter.alive[i]==(i in eligible && herd.alive[i]),eachindex(START))
        end
        deer=map(eachindex(START)) do i
            obs=observations[i]
            obs===nothing && return nothing
            record=(;state=a.state[i],moved=herd.moved[i],direct=obs.direct,heard=obs.heard,
              posture=obs.watch,alarm=herd.calling[i],contact=herd.calls.emitted[i]==t,
              matched=obs.voice_cue!=(0.,0.),mother_seen=obs.contact!==nothing,
              young_seen=obs.young_contacts!==nothing,risk=herd.attention[i].risk,choice=choices[i])
            record_motion || return record
            # Removal clears the live movement flag after contact. Measure
            # displacement from the actual endpoints, including the final step.
            step=Deer.position(a,i).-before[i]
            merge(record,(;obs.prepared,obs.runners,obs.runner_weight,step,moved=step!=(0.,0.)))
        end
        push!(trace,(;elapsed,origin,target,mode,victim,before,deer))
    end
    w=herd.world
    @assert w.initial+w.grown≈sum(w.grass)+w.eaten && w.eaten≈sum(a.consumed)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    @assert all(i->herd.alive[i] || i in eligible,eachindex(START))
    events=encounter===nothing ? NamedTuple[] : encounter.predator.events
    @assert count(!,herd.alive)==count(e->e.kind=="capture",events)
    if encounter!==nothing
        p=encounter.predator.body
        @assert p.attacks==p.captures+p.misses+(p.state==Deer.P.ATTACK)
    end
    # Event times are elapsed seconds at observation. Zero denotes the first tick.
    ids=eachindex(START)
    totals(test)=[count(r->r.deer[i]!==nothing && test(r.deer[i]),trace) for i in ids]
    encounter_stats=(;direct=totals(d->d.direct),alert=totals(d->d.state==H.ALERT),
        flee=totals(d->d.state==H.FLEE),contact=totals(d->d.contact),matched=totals(d->d.matched),
        alive=copy(herd.alive),targets=unique([r.target for r in trace if r.target!=0]),events)
    (;approach,seed,familiar,encounter_stats,trace)
end

# Follow both sides of a reunion after a recorded escape. Silence only the
# familiar association in the comparison, preserving calls and danger cues.
function reunion_log(row,event)
    child=event.id
    mother=MOTHERS[child]
    following=filter(r->r.elapsed>event.tick-CASE.branch,row.trace)
    both=findfirst(r->r.deer[child].mother_seen && r.deer[mother].young_seen,following)
    reunion=both===nothing ? nothing : following[both].elapsed
    calls=[r.elapsed for r in following if r.deer[mother].contact]
    matched=[r.elapsed for r in following if r.deer[child].matched]
    gap(r)=Deer.distance(r.before[child],r.before[mother])
    (;child,mother,reunion,calls,matched,last_observed_gap=gap(last(following)))
end

function predator_day8(out;baseline=nothing)
    println("Day 8 ",CASE,", contacts on, alarm on, normal deer decisions. ",
            "Configured visual predator, youth-only target and contact mask ",YOUNG,
            ", control + placements ",APPROACHES,", ",EXPOSURE)
    snapshot=day8_snapshots(baseline)[CASE.branch]
    mkpath(out)
    examples=NamedTuple[]
    for approach in (nothing,APPROACHES...)
        runs=NamedTuple[]
        reunions=NamedTuple[]
        for seed in EXPOSURE.predator_seeds
            row=encounter_trial(snapshot,approach,seed)
            push!(runs,(;seed,row.encounter_stats))
            if seed==first(EXPOSURE.predator_seeds)
                push!(examples,row)
                println(approach," ",row.encounter_stats)
            end
            events=row.encounter_stats.events
            if all(row.encounter_stats.alive) && !isempty(events) && first(events).kind=="escape" &&
                    first(events).tick<CASE.branch+EXPOSURE.seconds-1
                unknown=encounter_trial(snapshot,approach,seed;familiar=false)
                stop=first(events).tick-CASE.branch+1
                if row.trace[1:stop]==unknown.trace[1:stop] && all(unknown.encounter_stats.alive)
                    comparison=(;seed,familiar=reunion_log(row,first(events)),
                                unfamiliar=reunion_log(unknown,first(events)))
                    push!(reunions,comparison)
                    println("reunion ",comparison)
                end
            end
            approach===nothing && break
        end
        tag=approach===nothing ? "control" : "deer-$(approach.anchor)-$(abs(approach.offset))"
        captures=[count(r->!r.encounter_stats.alive[i],runs) for i in YOUNG]
        println(tag," captured E/F ",captures," in ",length(runs)," trials")
        if approach!==nothing
            for r in last(examples).trace
                r.victim==0 && continue
                deer=r.deer[r.victim]
                if deer.choice!==nothing
                    println("contact +",r.elapsed," s, victim ",r.victim,", flee ",deer.choice.flee,
                            ", without posture bonus at that choice ",posture_probe(deer))
                end
            end
        end
        open(joinpath(out,"$tag.json"),"w") do io
            JSON3.pretty(io,(;scenario=CASE,settings=EXPOSURE,states=Deer.STATES,
                predator_states=Deer.P.NAMES,runs,reunions,example=last(examples)))
        end
    end
    predator_timeline(joinpath(out,"predator_timeline.svg"),examples[2:end])
    examples
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-predator-day8") : first(ARGS)
    predator_day8(out;baseline=length(ARGS)>1 ? ARGS[2] : nothing)
end
