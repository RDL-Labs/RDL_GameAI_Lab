# Optional world-only alternative to the single seasonal grass cap. Water is
# in mm equivalent per land cell, sunlight in [0,1], biomass in LW grass units.
# Provisional game values, not a fitted climate or plant growth model.
const ISLAND_WATER=(
    seed=20261219, # separate daily weather draws, never the animal RNG
    rain_mean=(2.6,3.8,3.0,2.1),wet_probability=.40,
    west_rain=1.20,east_rain=.80, # relative supply, following island forest humidity
    winter_light=.35,cloud_loss=.45,
    snow_below=-2.,rain_above=2.,melt_start=0.,melt_per_degree=2.2,
    snow_cover_mm=30.,soil_limit=80.,initial_fill=.50,
    # Daily atmospheric demand at full light, plus the warm-day increment.
    base_evap=1.2,evap_per_degree=.15)
const ISLAND_GRASS=(
    # Soil halfway full permits unstressed growth. Cold, heat and dry stress
    # accelerate loss of live material. Rates act on the previous day's pools.
    water_full=.50,frost_full=-3.,frost_free=8.,
    growth=.20,age_slow=.02,age_fast=.11,
    turnover=.011,stress_loss=.10,decay_min=.012,decay_extra=.035)

struct MeadowCell
    snow::Float64
    soil::Float64
    young::Float64
    mature::Float64
    dry::Float64
end
biomass(cell::MeadowCell)=cell.young+cell.mature+cell.dry
water_store(cell::MeadowCell)=cell.snow+cell.soil
snow_cover(snow)=island_ramp(0.,ISLAND_WATER.snow_cover_mm,snow)
# Snow restricts access without erasing the underlying stock. Same order as
# YOUNG_GRASS, MATURE_GRASS, DRY_GRASS. No feeding or lazy regrowth here.
function available_grass(cell::MeadowCell)
    exposed=1-ISLAND_YEAR.snow_loss*snow_cover(cell.snow)
    (;young=cell.young*exposed,mature=cell.mature*exposed,dry=cell.dry*exposed)
end

function island_sunlight(day)
    season_light=(1+cospi(2*(day-ISLAND_YEAR.midpoints[2])/ISLAND_YEAR.days))/2
    island_mix(ISLAND_WATER.winter_light,1.,season_light)
end

# One cloud/rain event across the island. The two edges have their own
# intensity, interpolated continuously. Two random draws per day, even if dry.
function island_sky(day,rng)
    cfg=ISLAND_WATER
    date=island_date(day)
    rain_mean=island_mix(cfg.rain_mean[date.i],cfg.rain_mean[date.next],date.weight)
    west,east=ntuple(2) do _
        draw=rand(rng)
        # Wet-day multiplier uniform from 0 to 2/p, unconditional mean 1.
        cloud=max(0.,1-draw/cfg.wet_probability)
        (;rain=rain_mean*2cloud/cfg.wet_probability,cloud)
    end
    sunlight=island_sunlight(day)
    (;date,sunlight,west,east)
end

@inline function meadow_weather(temperature,precipitation,light,bank,previous)
    cfg=ISLAND_WATER
    rain=precipitation*island_ramp(cfg.snow_below,cfg.rain_above,temperature)
    snowpack=previous.snow+(precipitation-rain)
    melt=min(snowpack,cfg.melt_per_degree*max(0.,temperature-cfg.melt_start))
    snow=snowpack-melt
    cover=snow_cover(snow)
    # Drain excess after rain and melt. Reuse the bank buffer as reduced
    # evaporation, not an unrecorded source of extra water.
    filled=previous.soil+rain+melt
    runoff=max(0.,filled-cfg.soil_limit)
    retained=min(cfg.soil_limit,filled)
    demand=light*(1-cover)*(cfg.base_evap+cfg.evap_per_degree*max(0.,temperature))
    evap=min(retained,bank ? demand*(1-ISLAND_YEAR.bank_buffer) : demand)
    # Exposed surfaces see liquid rain and the atmospheric drying demand,
    # even when there is too little water left in the soil to evaporate.
    (;temperature,precipitation,light,snow,cover,soil=retained-evap,runoff,evap,rain,demand)
end

@inline function meadow_growth(previous,capacity,weather)
    cfg=ISLAND_GRASS
    season=ISLAND_YEAR
    temp=weather.temperature
    moisture=island_ramp(0.,cfg.water_full*ISLAND_WATER.soil_limit,weather.soil)
    warm=island_ramp(season.green_start,season.green_full,temp)
    frost=1-island_ramp(cfg.frost_full,cfg.frost_free,temp)
    heat=season.dry_loss*island_ramp(season.dry_start,season.dry_full,temp)
    damage=cfg.stress_loss*max(frost,heat,1-moisture)
    # Occupied space includes standing dead grass. Today's growth cannot
    # mature or die twice in one day. Only decomposition leaves the ledger.
    room=max(0.,capacity-biomass(previous))
    growth=room*cfg.growth*warm*moisture*weather.light*(1-weather.cover)*(1-heat)
    ageing=previous.young*island_mix(cfg.age_slow,cfg.age_fast,
        island_ramp(season.green_start,season.dry_start,temp))
    withered_young=previous.young*damage
    withered_mature=previous.mature*(cfg.turnover+damage)
    decayed=previous.dry*(cfg.decay_min+cfg.decay_extra*warm*moisture)
    cell=MeadowCell(weather.snow,weather.soil,
        previous.young+growth-ageing-withered_young,
        previous.mature+ageing-withered_mature,
        previous.dry+withered_young+withered_mature-decayed)
    (;cell,growth,decayed)
end

include("island_rainclouds.jl")
include("island_seasonal_weather.jl")

mutable struct IslandVegetation{Sky}
    map::IslandMap
    land::Vector{Int32}
    capacity::Vector{Float64}
    cells::Vector{MeadowCell}
    rng::Xoshiro
    day::Int # last completed day, winter initialization may start before day 1
    clouds::Sky
end

function island_vegetation(;side=ISLAND_TERRAIN.side,seed=ISLAND_TERRAIN.seed,
                           weather_seed=ISLAND_WATER.seed,first_day=1,moving_clouds=false,
                           seasonal_weather=false)
    island,world=island_base_world(side,seed)
    island_vegetation(island,world;weather_seed,first_day,moving_clouds,seasonal_weather)
end

function island_vegetation(island,world;weather_seed,first_day,moving_clouds=false,seasonal_weather=false)
    land=Int32[k for k in eachindex(world.material) if world.material[k] ∉ (H.WATER,H.OCEAN)]
    cells=fill(MeadowCell(0.,0.,0.,0.,0.),length(world.grass))
    cells[land].=Ref(MeadowCell(0.,ISLAND_WATER.initial_fill*ISLAND_WATER.soil_limit,0.,0.,0.))
    # Retain only the original capacity. H.grass! would grow a second crop.
    clouds=seasonal_weather ? SeasonalClouds(weather_seed) :
           moving_clouds ? MovingClouds(weather_seed) : nothing
    IslandVegetation(island,land,world.capacity,cells,Xoshiro(weather_seed),first_day-1,clouds)
end

@inline function local_sky(::Nothing,sky,island,k)
    cfg=ISLAND_WATER
    east=(mod(k-1,island.n)+.5)/island.n
    precipitation=island_mix(sky.west.rain*cfg.west_rain,sky.east.rain*cfg.east_rain,east)
    light=sky.sunlight*(1-cfg.cloud_loss*island_mix(sky.west.cloud,sky.east.cloud,east))
    precipitation,light
end

function vegetation_sky!(field,island,day,rng)
    sky=island_sky(day,rng)
    field===nothing || advance_clouds!(field,island,sky)
    sky
end

function advance_vegetation!(pasture::IslandVegetation;observe=nothing)
    sky=vegetation_sky!(pasture.clouds,pasture.map,pasture.day+1,pasture.rng)
    apply_sky!(pasture,sky,pasture.clouds,observe)
end

# Optional local experiment. One weather index per island cell, not another
# liquid reservoir in the soil/snow budget. Start dry before weather warmup.
# 8 mm equivalent is a provisional saturation scale for a few fair days.
const SURFACE_WETNESS_MM = 8.

mutable struct SurfaceWetness{Sky}
    const vegetation::IslandVegetation{Sky}
    const wet_mm::Vector{Float32}
    day::Int
    function SurfaceWetness(vegetation::IslandVegetation{Sky}) where Sky
        new{Sky}(vegetation,zeros(Float32,length(vegetation.cells)),vegetation.day)
    end
end

@inline function surface_wetness_step(previous_mm,weather)
    Float32(clamp(previous_mm+weather.rain-weather.demand,0.,SURFACE_WETNESS_MM))
end

# Use the very same sky and land traversal as the grass. Save the wrapper
# together with its vegetation so a resumed run cannot skip a wet day.
function advance_vegetation!(surface::SurfaceWetness;observe=nothing)
    vegetation=surface.vegetation
    surface.day==vegetation.day || throw(ArgumentError("missed surface weather update"))
    function update_surface(k,weather,update)
        surface.wet_mm[k]=surface_wetness_step(surface.wet_mm[k],weather)
        observe===nothing || observe(k,weather,update)
    end
    advance_vegetation!(vegetation;observe=update_surface)
    surface.day=vegetation.day
    surface
end

function surface_wetness(surface::SurfaceWetness,k::Int,day::Int)
    day==surface.day==surface.vegetation.day || throw(ArgumentError("surface weather day mismatch"))
    surface.vegetation.map.surface[k] in (H.WATER,H.OCEAN) &&
        throw(ArgumentError("expected island land"))
    surface.wet_mm[k]/SURFACE_WETNESS_MM
end

function apply_sky!(pasture,sky,field,observe)
    island=pasture.map
    for index in pasture.land
        k=Int(index)
        precipitation,light=local_sky(field,sky,island,k)
        temperature=island_temperature(island,k,sky.date)+get(sky,:temperature_delta,0.)
        previous=pasture.cells[k]
        weather=meadow_weather(temperature,precipitation,light,island.surface[k]==H.BANK,previous)
        update=meadow_growth(previous,pasture.capacity[k],weather)
        pasture.cells[k]=update.cell
        observe===nothing || observe(k,weather,update)
    end
    pasture.day+=1
    pasture
end
