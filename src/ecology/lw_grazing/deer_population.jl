# World census, explicitly chosen instead of a BreedingRun. Climate labels
# are never an observation of a deer. No map, individual IDs or histories.
const DEER_REGION_COUNT=length(ISLAND_ZONES)
const DeerCounts=NTuple{DEER_REGION_COUNT,Int}
# Origin group by current zone. Parts of a group can reunite without
# merging distinct groups that happen to be in the same climate zone.
const DeerGroupCounts=NTuple{DEER_REGION_COUNT,DeerCounts}
deer_group_rows(m)=ntuple(i->Tuple(m[i,:]),DEER_REGION_COUNT)
deer_region_totals(groups)=ntuple(j->sum(g->g[j],groups),DEER_REGION_COUNT)

struct DeerCensus
    day::Int
    counts::DeerCounts
    seed::Int
    # A lower bound from the last known full state. Nothing means the closed
    # population had only one sex and no pregnancies at the handoff.
    first_birth_day::Union{Nothing,Int}
    groups::Union{Nothing,DeerGroupCounts}
    function DeerCensus(day::Int,counts::DeerCounts,seed::Int,first_birth_day=1+DEER_LIFE.gestation_days,
                        groups::Union{Nothing,DeerGroupCounts}=nothing)
        day>=0 && seed>=0 && all(>=(0),counts) || throw(ArgumentError("negative deer census"))
        isnothing(first_birth_day) || first_birth_day>0 || throw(ArgumentError("invalid birth day"))
        sum(Int128,counts)<=typemax(Int) || throw(ArgumentError("census overflow"))
        if groups!==nothing
            all(g->all(>=(0),g),groups) && deer_region_totals(groups)==counts ||
                throw(ArgumentError("group census differs from regional counts"))
        end
        new(day,counts,seed,first_birth_day,groups)
    end
end

function census_birth_bound(day,life,alive)
    doe=stag=false
    earliest=nothing
    for i in eachindex(life,alive)
        alive[i] || continue
        doe |= life[i].female
        stag |= !life[i].female
        if life[i].due>0
            earliest=isnothing(earliest) ? life[i].due : min(earliest,life[i].due)
        end
    end
    !isnothing(earliest) && return earliest
    doe && stag ? day+1+DEER_LIFE.gestation_days : nothing
end

function deer_census(run::BreedingRun,seed::Int;founder_groups=nothing)
    island=run.trial.island_run
    herd=island.herd
    run.elapsed==island.pasture.elapsed_days && herd.tick==run.elapsed*ISLAND_YEAR.seconds ||
        throw(ArgumentError("aggregate only at the island day boundary"))
    counts=zeros(Int,DEER_REGION_COUNT)
    groups=founder_groups===nothing ? nothing : zeros(Int,DEER_REGION_COUNT,DEER_REGION_COUNT)
    # Temporary labels for conversion only. Newborn IDs follow their mother's
    # founding group, including when the mother is no longer alive.
    labels=founder_groups===nothing ? Int[] : copy(founder_groups)
    for i in eachindex(herd.alive)
        if groups!==nothing && i>length(labels)
            push!(labels,labels[herd.mother[i]])
        end
        herd.alive[i] || continue
        zone=island.pasture.map.zone[herd.animals.current_cell[i]]
        counts[zone]+=1
        groups===nothing || (groups[labels[i],zone]+=1)
    end
    DeerCensus(run.elapsed,Tuple(counts),seed,census_birth_bound(run.elapsed,run.life,herd.alive),
        groups===nothing ? nothing : deer_group_rows(groups))
end

# Each season uses measured deer-days at the origin. Death and relocation
# are competing outcomes. Birth data has no locations: one island-wide
# probability by calendar day, pooled over the earlier family trial.
struct DeerSeasonRates
    mortality::Vector{Float64}
    transfers::Matrix{Float64}
end
struct DeerPopulationRates
    seasons::Vector{DeerSeasonRates}
    births::Vector{Float64}
end

function deer_population_rates(record)
    record.schema==1 && Tuple(Symbol.(record.zones))==ISLAND_ZONES &&
        record.year_days==length(record.births)==ISLAND_YEAR.days &&
        length(record.seasons)==length(ISLAND_YEAR.midpoints) ||
        throw(ArgumentError("incompatible deer rates"))
    regions=eachindex(ISLAND_ZONES)
    seasons=map(record.seasons) do season
        length(season.exposure)==length(season.deaths)==length(season.moves)==DEER_REGION_COUNT ||
            throw(ArgumentError("expected one flow row per region"))
        mortality=zeros(DEER_REGION_COUNT)
        transfers=zeros(DEER_REGION_COUNT,DEER_REGION_COUNT)
        for i in regions
            exposure=Int(season.exposure[i])
            deaths=Int(season.deaths[i])
            moves=Int.(season.moves[i])
            length(moves)==DEER_REGION_COUNT && moves[i]==0 && all(>=(0),moves) &&
                0<=deaths<=exposure && sum(moves)<=exposure-deaths ||
                throw(ArgumentError("invalid regional events"))
            # No observed days: do not invent a route or a regional hazard.
            exposure==0 && continue
            mortality[i]=deaths/exposure
            # Conditional probabilities partition the surviving group once.
            remaining=exposure-deaths
            for j in regions
                moves[j]==0 && continue
                transfers[i,j]=moves[j]/remaining
                remaining-=moves[j]
            end
        end
        DeerSeasonRates(mortality,transfers)
    end
    births=map(record.births) do entry
        0<=entry.born<=entry.exposure && entry.exposure>0 || throw(ArgumentError("invalid birth sample"))
        entry.born/entry.exposure
    end
    DeerPopulationRates(seasons,births)
end

# Exact binomial by geometric gaps between events. Only draw for the
# smaller tail, so sparse events do not require iterating over all deer.
function deer_event_count(rng,n,p)
    (n==0 || p==0) && return 0
    p==1 && return n
    p>.5 && return n-deer_event_count(rng,n,1-p)
    rate=-log1p(-p)
    events=0
    while n>0
        gap=randexp(rng)/rate
        gap>=n && break
        n-=floor(Int,gap)+1
        events+=1
    end
    events
end

"""Advance one aggregate day, returning a new census and a separate flow ledger."""
function deer_population_day(previous::DeerCensus,rates::DeerPopulationRates)
    previous.groups===nothing || throw(ArgumentError("grouped census needs group rates"))
    day=Base.checked_add(previous.day,1)
    date=mod1(day,ISLAND_YEAR.days)
    season=rates.seasons[cld(date,ISLAND_YEAR.days÷length(rates.seasons))]
    rng=Xoshiro(UInt64[previous.seed,day])
    regions=eachindex(ISLAND_ZONES)
    deaths=zeros(Int,DEER_REGION_COUNT)
    moves=zeros(Int,DEER_REGION_COUNT,DEER_REGION_COUNT)
    survivors=zeros(Int,DEER_REGION_COUNT)
    for i in regions
        n=previous.counts[i]
        deaths[i]=deer_event_count(rng,n,season.mortality[i])
        remaining=n-deaths[i]
        for j in regions
            moved=deer_event_count(rng,remaining,season.transfers[i,j])
            moves[i,j]=moved
            survivors[j]+=moved
            remaining-=moved
        end
        survivors[i]+=remaining
    end
    # No arrivals or newborns can be moved again on their day of arrival.
    eligible=previous.first_birth_day!==nothing && day>=previous.first_birth_day
    p=eligible ? rates.births[date] : 0.
    births=ntuple(i->deer_event_count(rng,survivors[i],p),DEER_REGION_COUNT)
    counts=ntuple(i->Base.checked_add(survivors[i],births[i]),DEER_REGION_COUNT)
    census=DeerCensus(day,counts,previous.seed,previous.first_birth_day)
    @assert sum(counts)-sum(previous.counts)==sum(births)-sum(deaths)
    (;census,births,deaths=Tuple(deaths),moves)
end

include("deer_group_movement.jl")
