# Compare the same ten-day release. A crossing is a survivor changing
# climate zone between daily snapshots, with no claims about its path.
using Statistics
include("population_modes.jl")

const GROUP_DAYS=10
const GROUP_SEEDS=1:256
const WEST=only(findall(==(:west),Deer.ISLAND_ZONES))
const ALPINE=only(findall(==(:alpine),Deer.ISLAND_ZONES))

function full_crossings(folder)
    origins=[only(findall(==(f.reach),Deer.ISLAND_ZONES)) for f in zone_founders()]
    map(readlines(joinpath(folder,"full","days.jsonl"))) do line
        row=JSON3.read(line)
        @assert length(row.bodies)==length(origins) # first ten days, no births
        counts=zeros(Int,length(Deer.ISLAND_ZONES))
        moves=zeros(Int,length(counts),length(counts))
        for i in eachindex(origins)
            row.bodies[i].alive || continue
            zone=row.locations[i].zone
            counts[zone]+=1
            origins[i]!=zone && (moves[origins[i],zone]+=1)
            origins[i]=zone
        end
        @assert sum(counts)==row.alive
        (;counts=Tuple(counts),moves)
    end
end

function compare_trial(days,reference)
    @assert length(days)==length(reference)==GROUP_DAYS
    error_heads=sum(sum(abs,days[i].counts.-reference[i].counts) for i in eachindex(days))
    # Use the same daily origin-destination table in all modes, even when
    # individual release groups are known. Independent crossings may coincide.
    counts=last(days).counts
    (;alive=sum(counts),west=counts[WEST],alpine=counts[ALPINE],
        crossings=sum(sum(d.moves) for d in days),
        together=sum(sum(n->n>=2 ? n : 0,d.moves) for d in days),
        mean_abs_error=error_heads/(GROUP_DAYS*length(counts)))
end

function compare_approx(folder,reference,grouped)
    profile=population_profile(;grouped)
    function sample(seed)
        census=initial_census(nothing,profile.digest;seed,grouped)
        map(1:GROUP_DAYS) do day
            flow=Deer.deer_population_day(census,profile.rates)
            for i in eachindex(census.counts)
                outgoing=sum(flow.moves[i,:])
                incoming=sum(flow.moves[:,i])
                @assert outgoing+flow.deaths[i]<=census.counts[i]
                @assert flow.census.counts[i]==census.counts[i]-outgoing+incoming-flow.deaths[i]+flow.births[i]
            end
            census=flow.census
            (;census.counts,flow.moves)
        end
    end
    usual=sample(BREEDING_TRIAL.seed)
    path=joinpath(folder,grouped ? "approx" : "independent","days.jsonl")
    rows=readlines(path)
    @assert length(rows)==GROUP_DAYS
    for (i,line) in enumerate(rows)
        row=JSON3.read(line)
        @assert row.day==i && Tuple(row.counts)==usual[i].counts
        @assert all(row.moves[j]==usual[i].moves[j,:] for j in eachindex(row.moves))
    end
    trials=[compare_trial(sample(seed),reference) for seed in GROUP_SEEDS]
    (;standard=compare_trial(usual,reference),final_counts=last(usual).counts,
        mean_alive=mean(t->t.alive,trials),mean_west=mean(t->t.west,trials),
        west_12=count(t->t.west>=12,trials),alpine_empty=count(t->iszero(t.alpine),trials),
        mean_crossings=mean(t->t.crossings,trials),coincident=sum(t->t.together,trials),
        total=sum(t->t.crossings,trials),no_movement=count(t->iszero(t.crossings),trials),
        mean_abs_error=mean(t->t.mean_abs_error,trials))
end

function compare_modes(folder)
    reference=full_crossings(folder)
    (;days=GROUP_DAYS,seed=BREEDING_TRIAL.seed,replicates=length(GROUP_SEEDS),
        zones=Deer.ISLAND_ZONES,full=compare_trial(reference,reference),
        full_final_counts=last(reference).counts,independent=compare_approx(folder,reference,false),
        grouped=compare_approx(folder,reference,true))
end

if abspath(PROGRAM_FILE)==@__FILE__
    println(JSON3.write(compare_modes(only(ARGS))))
end
