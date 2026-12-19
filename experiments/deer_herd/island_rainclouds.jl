# Compare the moving weather field with its daily spatial mean, including
# the winter initialization. The saved original edge-weather run is separate.
include("island_greenup.jl")

const RAIN_DISPLAY_LIMIT=24. # mm/day for the raster only, no cap on rain
struct SpatialMean
    precipitation::Float64
    light::Float64
end
@inline Deer.local_sky(mean::SpatialMean,sky,island,k)=(mean.precipitation,mean.light)

mutable struct SkyTotals
    precipitation::Float64
    light::Float64
    wet::Vector{Int}
end

function record_weather!(pasture,grid,history,ledger,images,observe)
    cfg=VEGETATION_TRIAL
    totals=SkyTotals(0.,0.,zeros(Int,length(Deer.ISLAND_ZONES)))
    # Work buffers independent of the young grass accumulators.
    recording=pasture.day>=0
    rain=recording ? zeros(length(grid.area)) : Float64[]
    function measure(k,weather,update)
        totals.precipitation+=weather.precipitation
        totals.light+=weather.light
        if recording && weather.precipitation>0
            totals.wet[pasture.map.zone[k]]+=1
            rain[grid.raster[k]]+=weather.precipitation
        end
        observe===nothing || observe(k,weather,update)
        nothing
    end
    Deer.advance_vegetation!(pasture;observe=measure)
    land=length(pasture.land)
    daily=SpatialMean(totals.precipitation/land,totals.light/land)
    push!(history,daily)
    recording || return
    @assert sum(rain)≈totals.precipitation
    wet=sum(totals.wet)
    @assert 0<=wet<=land
    storms=pasture.clouds.active
    crossed=count(c->c.ridge>0,storms)
    println(ledger,join((pasture.day,length(storms),crossed,wet,totals.wet...),","))
    pixels=copy(grid.pixels)
    for px in eachindex(pixels)
        area=grid.area[px]
        area>0 || continue
        level=min(1.,rain[px]/area/RAIN_DISPLAY_LIMIT)
        pixels[px]=round(UInt8,cfg.levels*level)
    end
    write(images,pixels)
    nothing
end

function run_rainclouds(out;side=Deer.ISLAND_TERRAIN.side)
    mkpath(out)
    cfg=VEGETATION_TRIAL
    history=SpatialMean[]
    cloud_run=open(joinpath(out,"wet.csv"),"w") do ledger
        println(ledger,"day,active,attenuated,wet_land,",join(Deer.ISLAND_ZONES,","))
        open(joinpath(out,"rain.u8"),"w") do images
            step!(pasture,grid;observe=nothing)=record_weather!(pasture,grid,history,ledger,images,observe)
            @time run_vegetation(out;side,moving_clouds=true,step!,
                metadata=(;mode="moving",clouds=Deer.ISLAND_CLOUDS,rain_limit=RAIN_DISPLAY_LIMIT))
        end
    end
    @assert length(history)==cfg.warmup+cfg.days
    @assert filesize(joinpath(out,"rain.u8"))==cloud_run.pixels^2*cfg.days

    # Same land, temperature and daily island totals of rain + snow and light.
    # Only spatial variation of precipitation and cloud shade is removed.
    function replay!(pasture,grid;observe=nothing)
        day=pasture.day+1
        mean=history[day+cfg.warmup]
        sky=Deer.island_sky(day,pasture.rng)
        Deer.apply_sky!(pasture,sky,mean,observe)
    end
    control=@time run_vegetation(joinpath(out,"mean");side,step! = replay!,
        metadata=(;mode="moving_daily_mean"))
    @assert cloud_run.land==control.land
    @assert cloud_run.balance.rain_snow≈control.balance.rain_snow
    # Check every day, not just annual sums. CSV precision is 6 decimals.
    function island_weather_rows(dir)
        rows=readlines(joinpath(dir,"daily.csv"))
        [parse.(Float64,split(row,",")[[5,6]]) for row in rows if occursin(",island,",row)]
    end
    for dir in (out,joinpath(out,"mean"))
        rows=island_weather_rows(dir)
        @assert length(rows)==cfg.days
        for day in 1:cfg.days
            mean=history[day+cfg.warmup]
            @assert abs(rows[day][1]-mean.precipitation)<1e-6
            @assert abs(rows[day][2]-mean.light)<1e-6
        end
    end
    println("Matched all measured days of precipitation and sunlight.")
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_rainclouds(only(ARGS))
end
