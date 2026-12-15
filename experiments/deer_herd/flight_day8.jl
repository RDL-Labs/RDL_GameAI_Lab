# Paired observation of the same day-8 encounter, no forced response.
include("large_predator_day8.jl")
const FLIGHT_MODES=(:legacy,:ready,:sync)
const FLIGHT_LABELS=("従来","警戒準備","準備＋同期")

function flight_metrics(row)
    summary=response_summary(row)
    heading_sum=0.
    concurrent_seconds=0
    blocked=steps=0
    blocked_by_id=zeros(Int,length(START))
    for record in @view row.trace[1:summary.initial.through+1]
        headings=(0.,0.)
        moving=0
        for (i,d) in enumerate(record.deer)
            (d===nothing || d.state!=H.FLEE) && continue
            if d.moved
                moving+=1
                headings=headings.+Deer.unit(d.step...)
            else
                blocked+=1
                blocked_by_id[i]+=1
            end
        end
        steps+=moving
        if moving>=2
            # Mean cosine across distinct pairs, from actual displacements.
            heading_sum+=(sum(abs2,headings)-moving)/(moving*(moving-1))
            concurrent_seconds+=1
        end
    end
    (;summary...,steps,blocked,blocked_by_id,concurrent_seconds,heading_sum)
end

function flight_day8(out;baseline=nothing,prior=nothing)
    println("Day 8 ",CASE,". One configured predator, all six eligible, silhouette x",
            LARGE_CASE.scale,", poses ",LARGE_PLACEMENTS,", ",EXPOSURE,
            ". Mother calls, recognition, alarm, synchrony on. Modes ",FLIGHT_MODES,
            ". Control without predator. Also branch with fresh deer RNG streams. No forced flight or leader.")
    snapshot=day8_snapshots(baseline)[CASE.branch]
    mkpath(out)
    controls=[encounter_trial(snapshot,nothing,CASE.seed;flight_mode) for flight_mode in FLIGHT_MODES]
    @assert all(c->c.encounter_stats==controls[1].encounter_stats,controls)
    println("No predator: alert/flee ",[(sum(c.encounter_stats.alert),sum(c.encounter_stats.flee)) for c in controls])
    open(io->JSON3.pretty(io,[response_summary(c) for c in controls]),joinpath(out,"controls.json"),"w")
    examples=NamedTuple[]
    labels=String[]
    for approach in LARGE_PLACEMENTS
        tag="deer-$(approach.anchor)-$(abs(approach.offset))"
        previous=prior===nothing ? nothing : JSON3.read(read(joinpath(prior,"large-$tag.json")))
        for (k,flight_mode) in enumerate(FLIGHT_MODES)
            runs=NamedTuple[]
            varied=NamedTuple[]
            example=nothing
            for (j,seed) in enumerate(EXPOSURE.predator_seeds)
                trial=encounter_trial(snapshot,approach,seed;flight_mode,record_motion=true,
                                      eligible=eachindex(START),silhouette_scale=LARGE_CASE.scale)
                if previous!==nothing && flight_mode==:legacy
                    @assert previous.runs[j].seed==seed
                    @assert previous.runs[j].events==JSON3.read(JSON3.write(trial.encounter_stats.events))
                    if j==1
                        @assert previous.example.encounter_stats==JSON3.read(JSON3.write(trial.encounter_stats))
                    end
                end
                j==1 && (example=trial)
                push!(runs,flight_metrics(trial))
                # Vary the deer stream only from the branch, pairing the
                # same new stream across all modes. Do not reseed the map.
                deer_seed=last(EXPOSURE.predator_seeds)+j
                alternate=deepcopy(snapshot)
                Random.seed!(alternate.rng,deer_seed)
                varied_trial=encounter_trial(alternate,approach,seed;flight_mode,record_motion=true,
                                             eligible=eachindex(START),silhouette_scale=LARGE_CASE.scale)
                push!(varied,(;deer_seed,flight_metrics(varied_trial)...))
            end
            # Compare transitions in both 6-unit approaches on the same time scale.
            if abs(approach.offset)==EXPOSURE.far || approach.anchor==6
                push!(examples,example)
                gap=abs(approach.offset)==EXPOSURE.far ? "6" : "3.5"
                push!(labels,(approach.anchor==5 ? "E北" : "F南")*gap*" "*FLIGHT_LABELS[k])
            end
            println(tag," ",flight_mode," peak ",[r.initial.peak for r in runs],
                " longest ",maximum(r->maximum(r.initial.longest),runs),
                " caught ",[r.victim for r in runs]," sample ",runs[1].initial)
            open(joinpath(out,"$flight_mode-$tag.json"),"w") do io
                JSON3.pretty(io,(;scenario=CASE,settings=EXPOSURE,geometry=LARGE_CASE,
                    approach,flight_mode,states=Deer.STATES,predator_states=Deer.P.NAMES,runs,varied,example))
            end
        end
    end
    predator_timeline(joinpath(out,"flight_day8.svg"),examples;subject="大型捕食者",labels)
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-flight-day8") : first(ARGS)
    flight_day8(out;baseline=length(ARGS)>1 ? ARGS[2] : nothing,
                prior=length(ARGS)>2 ? ARGS[3] : nothing)
end
