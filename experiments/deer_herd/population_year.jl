# Compare a fresh first year of the same six-zone release, after both runs finish.
# Only daily counts are compared. Day zero is included in the CSV, not in the errors.
include("population_compare.jl")

function annual_deer_counts(folder, csv)
    days=Deer.ISLAND_YEAR.days
    zones=Deer.ISLAND_ZONES
    completed(mode)=JSON3.read(read(joinpath(folder,mode,"completed.json")))
    full=completed("full")
    approx=completed("approx")
    for run in (full,approx)
        @assert run.from_day==0 && run.target==run.day==days
    end
    @assert full.layout=="zones" && full.whole_herd && full.plant
    @assert Tuple(Symbol(f.reach) for f in full.founders)==Tuple(f.reach for f in zone_founders())
    @assert approx.movement=="group" && Tuple(Symbol.(approx.zones))==zones
    profile=population_profile(grouped=true)
    @assert approx.rates_sha==profile.digest && approx.seed==BREEDING_TRIAL.seed
    start=initial_census(nothing,profile.digest;grouped=true)
    # No births expected this first year. full_crossings checks the roster size.
    reference=full_crossings(folder)
    grouped_log=readlines(joinpath(folder,"approx","days.jsonl"))
    @assert length(reference)==length(grouped_log)==days
    @assert sum(reference[end].counts)==full.alive
    census=start
    grouped=Deer.DeerCounts[]
    for day in 1:days
        row=JSON3.read(grouped_log[day])
        flow=Deer.deer_population_day(census,profile.rates)
        census=flow.census
        @assert row.day==day && row.alive==sum(census.counts)
        @assert Tuple(row.counts)==census.counts && Tuple(Tuple.(row.groups))==census.groups
        @assert Tuple(row.births)==flow.births && Tuple(row.deaths)==flow.deaths
        @assert all(row.moves[i]==flow.moves[i,:] for i in eachindex(zones))
        push!(grouped,census.counts)
    end
    @assert approx.alive==sum(grouped[end]) && Tuple(approx.counts)==grouped[end]
    @assert approx.total_births==0 && approx.total_deaths==sum(start.counts)-approx.alive

    # Extra seeds measure how typical the grouped run is, outside both timed runs.
    movement_totals=zeros(Int,length(GROUP_SEEDS))
    end_counts=map(enumerate(GROUP_SEEDS)) do (index,seed)
        trial=initial_census(nothing,profile.digest;seed,grouped=true)
        for _ in 1:days
            flow=Deer.deer_population_day(trial,profile.rates)
            movement_totals[index]+=sum(flow.moves)
            trial=flow.census
        end
        trial.counts
    end
    totals=sum.(end_counts)
    deviations=[mean(abs(reference[d].counts[i]-grouped[d][i]) for d in 1:days)
        for i in eachindex(zones)]
    ispath(csv) && error("Use a new CSV path")
    open(csv,"w") do io
        columns=["$(mode)_$zone" for mode in ("full","group") for zone in (:total,zones...)]
        println(io,join(("day",columns...),","))
        for day in 0:days
            a=day==0 ? start.counts : reference[day].counts
            b=day==0 ? start.counts : grouped[day]
            println(io,join((day,sum(a),a...,sum(b),b...),","))
        end
    end
    (;days,zones,mean_abs_error=mean(deviations),regional_errors=deviations,
        full_crossings=sum(sum(r.moves) for r in reference),group_crossings=approx.total_moves,
        replicates=length(totals),mean_total=mean(totals),range_10_90=quantile(totals,[.1,.9]),
        move_range_10_90=quantile(movement_totals,[.1,.9]),mean_moves=mean(movement_totals),
        regional_means=[mean(c[i] for c in end_counts) for i in eachindex(zones)],
        regional_ranges=[quantile([c[i] for c in end_counts],[.1,.9]) for i in eachindex(zones)])
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("population_year.jl RUN_FOLDER NEW_COUNTS.csv")
    println(JSON3.write(annual_deer_counts(ARGS...)))
end
