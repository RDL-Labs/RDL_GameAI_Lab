using Test, Statistics
include("population_modes.jl")

# Deterministic fixture: a whole group leaves A for B, and B leaves for C.
# No deer may be counted at two destinations on the same day.
function fixture_rates()
    moves=zeros(Int,6,6)
    moves[1,2]=1
    moves[2,3]=1
    season=(;exposure=ones(Int,6),deaths=[0,0,1,0,0,0],moves=collect(eachrow(moves)))
    (;schema=1,zones=Deer.ISLAND_ZONES,year_days=Deer.ISLAND_YEAR.days,
        seasons=fill(season,4),births=fill((;exposure=1,born=1),Deer.ISLAND_YEAR.days))
end

@testset "Seasonal deer population" begin
    profile=population_profile()
    rates=profile.rates
    start=initial_census(nothing,profile.digest)
    @test start.counts==(4,4,4,4,4,4)
    @test_throws ArgumentError Deer.DeerCensus(0,(-1,0,0,0,0,0),1)
    @test_throws ArgumentError Deer.deer_population_rates(merge(fixture_rates(),(zones=reverse(Deer.ISLAND_ZONES),)))
    invalid=fixture_rates()
    invalid.seasons[1].deaths[1]=1
    @test_throws ArgumentError Deer.deer_population_rates(invalid)

    synthetic=Deer.deer_population_rates(fixture_rates())
    first_day=Deer.deer_population_day(start,synthetic)
    @test first_day.census.counts==(0,4,4,4,4,4)
    @test sum(first_day.moves)==8 && sum(first_day.deaths)==4 && sum(first_day.births)==0
    after_winter=Deer.DeerCensus(Deer.ISLAND_YEAR.days,start.counts,start.seed)
    spring=Deer.deer_population_day(after_winter,synthetic)
    @test spring.census.counts==(0,8,8,8,8,8)
    life=[Deer.DeerLife(female=true),Deer.DeerLife(female=false)]
    @test Deer.census_birth_bound(390,life,[true,true])==391+Deer.DEER_LIFE.gestation_days
    @test isnothing(Deer.census_birth_bound(390,life,[true,false]))
    @test isnothing(Deer.census_birth_bound(390,life,[false,true]))
    life[1].due=424
    @test Deer.census_birth_bound(390,life,[true,false])==424
    closed=Deer.DeerCensus(390,(0,0,6,3,3,0),start.seed,nothing)
    @test sum(Deer.deer_population_day(closed,synthetic).births)==0
    pending=Deer.DeerCensus(422,(0,0,0,3,3,0),start.seed,424)
    before=Deer.deer_population_day(pending,synthetic)
    @test sum(before.births)==0 && sum(Deer.deer_population_day(before.census,synthetic).births)==6
    empty_region=Deer.DeerCensus(after_winter.day,(0,0,0,0,0,0),start.seed)
    @test Deer.deer_population_day(empty_region,synthetic).census.counts==empty_region.counts
    @test rates.seasons[1].mortality[1]==8/696
    @test isapprox(rates.seasons[1].transfers[1,4],20/(696-8))

    # Same release, varying only the aggregate random stream.
    samples=Dict(day=>Deer.DeerCounts[] for day in (1,10,360,390,720))
    for seed in 1:256
        census=initial_census(nothing,profile.digest;seed)
        balanced=true
        for day in 1:2Deer.ISLAND_YEAR.days
            flow=Deer.deer_population_day(census,rates)
            balanced &= flow.census.day==day && all(eachindex(census.counts)) do i
                outgoing=sum(flow.moves[i,:])
                incoming=sum(flow.moves[:,i])
                flow.moves[i,i]==0 && outgoing+flow.deaths[i]<=census.counts[i] &&
                    census.counts[i]+incoming-outgoing+flow.births[i]-flow.deaths[i]==flow.census.counts[i]
            end
            census=flow.census
            haskey(samples,day) && push!(samples[day],census.counts)
        end
        @test balanced
    end
    for day in sort!(collect(keys(samples)))
        counts=samples[day]
        totals=sum.(counts)
        println((;day,mean_total=mean(totals),range_10_90=quantile(totals,[.1,.9]),
            means=map(i->mean(c[i] for c in counts),eachindex(Deer.ISLAND_ZONES)),
            west_at_least_12=count(c->c[3]>=12,counts),alpine_empty=count(c->c[2]==0,counts)))
    end
    mktempdir() do folder
        all_days=joinpath(folder,"two-years")
        continued=joinpath(folder,"continued")
        summary=approximate_population(all_days,720,nothing)
        snapshot=joinpath(all_days,"day-360.json")
        save_census(folder,closed,profile.digest)
        @test initial_census(joinpath(folder,"day-390.json"),profile.digest)==closed
        @test !hasproperty(JSON3.read(read(snapshot)),:run)
        @test_throws ErrorException initial_census(snapshot,"mismatched")
        @test_throws ErrorException full_population(continued,720,snapshot)
        @test !ispath(continued)
        restored=approximate_population(continued,720,snapshot)
        @test summary.counts==restored.counts
        @test readlines(joinpath(all_days,"days.jsonl"))[361:end]==readlines(joinpath(continued,"days.jsonl"))
        @test read(joinpath(all_days,"day-720.json"))==read(joinpath(continued,"day-720.json"))
        @test summary.alive==sum(start.counts)+summary.total_births-summary.total_deaths
        @test summary.total_births>0 && summary.total_deaths>0 && summary.total_moves>0
    end
end

# Optional read-only comparison with a full-mode checkpoint and its own log.
if !isempty(ARGS)
    @testset "Full to census at a completed day" begin
        checkpoint=only(ARGS)
        profile=population_profile()
        census=initial_census(checkpoint,profile.digest)
        row=JSON3.read(last(readlines(joinpath(dirname(checkpoint),"days.jsonl"))))
        @test census.day==row.day && sum(census.counts)==row.alive
        @test census.counts==ntuple(z->count(i->row.bodies[i].alive && row.locations[i].zone==z,
            eachindex(row.bodies)),length(Deer.ISLAND_ZONES))
    end
end
