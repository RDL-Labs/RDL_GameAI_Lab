# One continuous island. No deer and no reset of snow, soil, grass, storms or RNG.
include("island_greenup.jl")

# Aggregate 4 x 4 display pixels (= 32 x 32 LW) before clipping or rounding.
# Compare the share of each day's exposed young biomass in each spatial bin.
const WEATHER_TRIAL=(years=3,overlap_block=4)
function spatial_shares!(shares,grid)
    block=WEATHER_TRIAL.overlap_block
    n=grid.side÷block
    @assert n*block==grid.side && length(shares)==n^2
    fill!(shares,0.)
    for ix in eachindex(grid.amount)
        row,col=divrem(ix-1,grid.side)
        shares[1+col÷block+n*(row÷block)]+=grid.amount[ix]
    end
    total=sum(shares)
    total>0 || error("Cannot compare a day without any exposed young grass")
    shares ./= total
    @assert sum(shares)≈1
end

function write_overlap(path,shares)
    open(path,"w") do io
        println(io,"day,year1_year2,year2_year3,year1_year3")
        for day in axes(shares,2)
            overlap(i,j)=sum(k->min(shares[k,day,i],shares[k,day,j]),axes(shares,1))
            println(io,join((day,overlap(1,2),overlap(2,3),overlap(1,3)),","))
        end
    end
end

function write_regions(io,history,year)
    quarter=VEGETATION_TRIAL.days÷4
    for (j,region) in pairs(VEGETATION_REGIONS)
        cells=history[1][j].cells
        daily=[r[j].exposed/cells for r in history]
        mean_amount=sum(daily)/length(daily)
        rain=sum(r->r[j].precipitation,history)/cells
        temperature=sum(r->r[j].temperature,history)/(cells*length(history))
        for (i,season) in enumerate((:spring,:summer,:autumn,:winter))
            start=(i-1)*quarter+1
            period=@view daily[start:i*quarter]
            peak,offset=findmax(period)
            println(io,join((year,region,season,temperature,rain,mean_amount,
                             sum(period)/quarter,start+offset-1,peak),","))
        end
    end
end

function measure_weather_year!(pasture,grid,out,year,shares,ledger,summary)
    cfg=VEGETATION_TRIAL
    mkpath(out)
    initial=pasture_stock(pasture)
    history=Vector{DailyPasture}[]
    open(joinpath(out,"young.u8"),"w") do images
        for day in 1:cfg.days
            regions=daily_census!(pasture,grid,images)
            push!(history,regions)
            @assert pasture.day==(year-1)*cfg.days+day
            spatial_shares!(@view(shares[:,day,year]),grid)
            field=pasture.clouds
            climate=Deer.seasonal_weather(pasture.day,field.year_seed)
            storms=field.storms.active
            println(ledger,join((year,day,climate.annual_temp,climate.annual_rain,field.temp,
                field.wet,climate.heading,length(storms),count(c->c.ridge>0,storms)),","))
            if iszero(day%90)
                println("Year ",year,", day ",day,", exposed = ",regions[1].exposed/regions[1].cells)
                flush(stdout)
            end
        end
    end
    write_regions(summary,history,year)
    annual=Deer.weather_year(pasture.clouds.year_seed,year)
    vegetation_report(out,pasture,grid,initial,history,
        (;mode="seasonal",year,annual,initialization_days=year==1 ? cfg.warmup : 0,
         clouds=Deer.ISLAND_CLOUDS,weather=Deer.ISLAND_WEATHER,experiment=WEATHER_TRIAL))
end

function run_weather_years(out;side=Deer.ISLAND_TERRAIN.side)
    cfg=VEGETATION_TRIAL
    mkpath(out)
    println((;side,terrain_seed=Deer.ISLAND_TERRAIN.seed,weather_seed=Deer.ISLAND_WATER.seed,
             deer=0,trial=cfg,weather=Deer.ISLAND_WEATHER,experiment=WEATHER_TRIAL))
    pasture=Deer.island_vegetation(;side,first_day=1-cfg.warmup,seasonal_weather=true)
    grid=census_grid(pasture)
    for _ in 1:cfg.warmup
        Deer.advance_vegetation!(pasture)
    end
    @assert pasture.day==0
    shares=Array{Float64}(undef,(grid.side÷WEATHER_TRIAL.overlap_block)^2,cfg.days,WEATHER_TRIAL.years)
    open(joinpath(out,"weather.csv"),"w") do ledger
        println(ledger,"year,day,annual_temp_delta,annual_rain_factor,spell_temp_delta,spell_wet,heading_turns,clouds,attenuated")
        open(joinpath(out,"regions.csv"),"w") do summary
            println(summary,"year,region,season,annual_temperature,annual_precipitation,annual_young,season_young,peak_day,peak_young")
            previous=nothing
            for year in 1:WEATHER_TRIAL.years
                report=@time measure_weather_year!(pasture,grid,joinpath(out,"year$year"),
                                                   year,shares,ledger,summary)
                @assert previous===nothing || previous==report.balance.initial
                previous=report.balance.final
                flush(ledger)
                flush(summary)
            end
        end
    end
    write_overlap(joinpath(out,"overlap.csv"),shares)
    println("Grass and water balanced, contiguous days = ",pasture.day)
end

if abspath(PROGRAM_FILE)==@__FILE__
    @time run_weather_years(only(ARGS))
end
