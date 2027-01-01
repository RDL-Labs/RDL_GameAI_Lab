# Each occupied (release group, current zone) cell makes a single departure
# decision. Only the headcounts persist. A day-end crossing is a proxy for
# travelling together, not evidence of proximity during the day.
struct DeerGroupSeason
    mortality::Vector{Float64}
    departure::Vector{Float64} # probability per survivor, given the origin
    routes::Vector{Vector{Int}} # cumulative observed crossings by destination
    sizes::Vector{Vector{Int}}  # cumulative events by number travelling
end

struct DeerGroupRates
    seasons::Vector{DeerGroupSeason}
    births::Vector{Float64}
end

function deer_group_rates(record,histogram)
    base=deer_population_rates(record)
    histogram.schema==1 && histogram.cohort_size>0 &&
        length(histogram.seasons)==length(base.seasons) || throw(ArgumentError("invalid group history"))
    seasons=map(eachindex(base.seasons)) do k
        history=histogram.seasons[k]
        length(history)==histogram.cohort_size || throw(ArgumentError("incomplete size observations"))
        sizes=map(eachindex(history)) do n
            bins=Int.(history[n])
            length(bins)==n && all(>=(0),bins) || throw(ArgumentError("invalid departure histogram"))
            cumsum(bins)
        end
        observed=record.seasons[k]
        routes=[cumsum(Int.(row)) for row in observed.moves]
        departure=map(eachindex(routes)) do i
            survival=observed.exposure[i]-observed.deaths[i]
            iszero(survival) ? 0. : last(routes[i])/survival
        end
        DeerGroupSeason(base.seasons[k].mortality,departure,routes,sizes)
    end
    DeerGroupRates(seasons,base.births)
end

function deer_group_sample(rng,cumulative)
    searchsortedfirst(cumulative,rand(rng,1:last(cumulative)))
end

# E[movers] = n * p, just as for n independent survivors. If the empirical
# conditional mean is too low even with a departure every day, mix in
# whole-group departures. This also handles a certain crossing (p=1).
function deer_group_movers(rng,n,p,sizes)
    (n==0 || p==0) && return 0
    p==1 && return n
    # Above the observed sizes use the largest sample's proportions.
    m=min(n,length(sizes))
    bins=sizes[m]
    last(bins)==0 && return rand(rng)<p ? n : 0
    mean_moved=m-sum(@view bins[1:end-1])/last(bins)
    expected=m*p
    if expected<=mean_moved
        rand(rng)<expected/mean_moved || return 0
    elseif rand(rng)<(expected-mean_moved)/(m-mean_moved)
        return n
    end
    k=deer_group_sample(rng,bins)
    m==n && return k
    # Stochastic rounding preserves the expected fraction after births.
    whole,remainder=divrem(widemul(n,k),m)
    Int(whole)+(rand(rng,1:m)<=remainder)
end

function deer_population_day(previous::DeerCensus,rates::DeerGroupRates)
    groups=previous.groups
    groups===nothing && throw(ArgumentError("missing release groups"))
    day=Base.checked_add(previous.day,1)
    date=mod1(day,ISLAND_YEAR.days)
    season=rates.seasons[cld(date,ISLAND_YEAR.days÷length(rates.seasons))]
    rng=Xoshiro(UInt64[previous.seed,day])
    regions=eachindex(ISLAND_ZONES)
    deaths=zeros(Int,DEER_REGION_COUNT)
    moves=zeros(Int,DEER_REGION_COUNT,DEER_REGION_COUNT)
    next_groups=similar(moves)
    fill!(next_groups,0)
    for i in regions,g in eachindex(groups)
        n=groups[g][i]
        iszero(n) && continue
        lost=deer_event_count(rng,n,season.mortality[i])
        deaths[i]+=lost
        remaining=n-lost
        moved=deer_group_movers(rng,remaining,season.departure[i],season.sizes)
        next_groups[g,i]+=remaining-moved
        if moved>0
            j=deer_group_sample(rng,season.routes[i])
            next_groups[g,j]+=moved
            moves[i,j]+=moved
        end
    end
    # Newborns stay with the local part of the group. Deaths and births
    # still use individual, independent binomial probabilities.
    births=zeros(Int,DEER_REGION_COUNT)
    if previous.first_birth_day!==nothing && day>=previous.first_birth_day && rates.births[date]>0
        for i in regions,g in eachindex(groups)
            born=deer_event_count(rng,next_groups[g,i],rates.births[date])
            next_groups[g,i]=Base.checked_add(next_groups[g,i],born)
            births[i]+=born
        end
    end
    rows=deer_group_rows(next_groups)
    census=DeerCensus(day,deer_region_totals(rows),previous.seed,previous.first_birth_day,rows)
    @assert sum(census.counts)-sum(previous.counts)==sum(births)-sum(deaths)
    (;census,births=Tuple(births),deaths=Tuple(deaths),moves)
end
