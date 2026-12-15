# Day 8, same deer and RNG streams. Compare changing the roster alone with
# changing both the roster and apparent size. Nothing here selects a deer action.
include("predator_day8.jl")

# Provisional experimental size ratio, not a speed, range of contact or kill bonus.
# East starts outside even the enlarged night sight (7.5 LW units).
const LARGE_CASE=(scale=2.,east_gap=10.,early_seconds=TIMELINE_SECONDS)
const LARGE_PLACEMENTS=(APPROACHES...,(anchor=1,offset=LARGE_CASE.east_gap,east=true))
const PREDATOR_ARMS=((tag="young",eligible=YOUNG,scale=1.),
                     (tag="all",eligible=Tuple(eachindex(START)),scale=1.),
                     (tag="large",eligible=Tuple(eachindex(START)),scale=LARGE_CASE.scale))

function response_summary(row)
    trace=row.trace
    ids=eachindex(START)
    # Observations occur before motion. A captured deer's last action belongs
    # to that second, even if the subsequent contact removed it from the herd.
    early=trace[1:LARGE_CASE.early_seconds]
    first_time(test)=begin
        k=findfirst(test,trace)
        isnothing(k) ? nothing : trace[k].elapsed
    end
    function first_deer(test)
        t=first_time(r->any(d->d!==nothing && test(d),r.deer))
        found=isnothing(t) ? Int[] : [i for i in ids if
            trace[t+1].deer[i]!==nothing && test(trace[t+1].deer[i])]
        (;t,ids=found)
    end
    responses(test)=[i for i in ids if any(r->r.deer[i]!==nothing && test(r.deer[i]),early)]
    sight=first_deer(d->d.direct)
    chase=first_time(r->r.target!=0)
    first_target=isnothing(chase) ? 0 : trace[chase+1].target
    capture=first_time(r->r.victim!=0)
    victim=isnothing(capture) ? 0 : trace[capture+1].victim
    # Cut at the first resolved attempt, including movement on that tick.
    # Otherwise a resting predator can still be seen after a successful capture.
    events=row.encounter_stats.events
    stop=isempty(events) ? length(early) : min(length(early),first(events).tick-CASE.branch+1)
    running(d)=d!==nothing && d.state==H.FLEE && d.moved
    streak=zeros(Int,length(ids))
    longest=copy(streak)
    peak=0
    for r in @view early[1:stop]
        for i in ids
            streak[i]=running(r.deer[i]) ? streak[i]+1 : 0
        end
        longest=max.(longest,streak)
        peak=max(peak,count(>(0),streak))
    end
    initial=(;through=stop-1,peak,longest)
    pairs=map(YOUNG) do child
        mother=MOTHERS[child]
        # Only compare simultaneous survivors, never a dead animal's last position.
        together(r)=r.deer[mother]!==nothing && r.deer[child]!==nothing
        gap(r)=Deer.distance(r.before[mother],r.before[child])
        mutual(r)=together(r) && r.deer[child].mother_seen && r.deer[mother].young_seen
        (;mother,child,initial_gap=gap(first(early)),max_gap=maximum(gap,filter(together,early)),
          mutual_seconds=count(mutual,early),
          survived=row.encounter_stats.alive[mother] && row.encounter_stats.alive[child])
    end
    (;row.seed,sight,chase,first_target,capture,victim,
      seen=responses(d->d.direct),warned=responses(d->d.heard>0),
      alert=responses(d->d.state==H.ALERT),ran=responses(running),
      first_run=first_deer(running),initial,pairs,events)
end

function large_predator_day8(out;baseline=nothing,prior=nothing)
    println("Day 8 ",CASE,", mother calls + recognition, alarms, synchrony ON. ",
            "Configured predator (one per trial), fixed eligibility and relative silhouette only. ",
            "Control: absent. ",PREDATOR_ARMS," ",LARGE_CASE," ",LARGE_PLACEMENTS," ",EXPOSURE)
    snapshot=day8_snapshots(baseline)[CASE.branch]
    mkpath(out)
    control=encounter_trial(snapshot,nothing,CASE.seed)
    println("control ",response_summary(control))
    open(io->JSON3.pretty(io,control),joinpath(out,"control.json"),"w")
    examples=NamedTuple[]
    for approach in LARGE_PLACEMENTS, arm in PREDATOR_ARMS
        tag="deer-$(approach.anchor)-$(abs(approach.offset))"
        previous=prior!==nothing && arm.tag=="young" && approach in APPROACHES ?
            JSON3.read(read(joinpath(prior,"$tag.json"))) : nothing
        runs=NamedTuple[]
        example=nothing
        for (k,seed) in enumerate(EXPOSURE.predator_seeds)
            trial=encounter_trial(snapshot,approach,seed;eligible=arm.eligible,silhouette_scale=arm.scale)
            seed==CASE.seed && (example=trial)
            push!(runs,response_summary(trial))
            if previous!==nothing
                # Compare in one representation, including the event dictionaries.
                @assert JSON3.read(JSON3.write((;seed,trial.encounter_stats)))==previous.runs[k]
            end
        end
        if previous!==nothing
            @assert length(previous.runs)==length(runs)
            @assert JSON3.read(JSON3.write(example))==previous.example
        end
        arm.tag=="large" && push!(examples,example)
        victims=[count(r->r.victim==i,runs) for i in 0:length(START)]
        println(tag," ",arm.tag," none/A-F ",victims," sight ",runs[1].sight,
                " first target ",runs[1].first_target," capture ",runs[1].victim,
                " at ",runs[1].capture," ran ",runs[1].ran," first ",runs[1].first_run)
        open(joinpath(out,"$(arm.tag)-$tag.json"),"w") do io
            JSON3.pretty(io,(;scenario=CASE,settings=EXPOSURE,geometry=LARGE_CASE,
                arm,approach,states=Deer.STATES,predator_states=Deer.P.NAMES,runs,example))
        end
    end
    predator_timeline(joinpath(out,"large_predator_timeline.svg"),examples;
        subject="成獣も狙う大型捕食者")
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-large-day8") : first(ARGS)
    large_predator_day8(out;baseline=length(ARGS)>1 ? ARGS[2] : nothing,
                        prior=length(ARGS)>2 ? ARGS[3] : nothing)
end
