# Optional regional weather. Provisional game values in spring/summer/autumn/
# winter order. Interpolate the *rules* at the existing season midpoints.
const ISLAND_WEATHER=(
    # Direction of travel in turns from east towards north. Westerly spring,
    # summer inflow from the south, broad autumn rain, northwesterly winter.
    heading=(0.,.25,0.,-.125), heading_jitter=.05,
    radius_factor=(1.07,.72,1.18,.96), intensity_factor=(.90,1.65,.78,1.),
    arrivals=2, chance=(.39,.46,.38,.42), # independent opportunities per day
    # Arrival shade is uniform on (0,1]. The thinnest quarter only shades
    # the land. At the threshold a cloud precipitates (provisional).
    rain_min_shade=.25,
    annual_temp=1.25, summer_temp=2., winter_temp=2., # +/- degrees C
    annual_rain=.18, # +/- fraction of centre precipitation
    spell_days=(3,8), response=.5, spell_temp=3.5, spell_chance=.80)

mutable struct SeasonalClouds
    storms::MovingClouds
    year_seed::UInt64
    spell_rng::Xoshiro
    remaining::Int
    target_wet::Float64
    target_temp::Float64
    wet::Float64
    temp::Float64
end

function SeasonalClouds(seed)
    streams=Xoshiro(seed)
    SeasonalClouds(MovingClouds(seed),rand(streams,UInt64),Xoshiro(rand(streams,UInt64)),
                   0,0.,0.,0.,0.)
end

weather_deviation(rng)=2rand(rng)-1
function weather_year(seed,year)
    # Calendar-keyed climate, including the preceding winter during warmup.
    rng=Xoshiro([seed,reinterpret(UInt64,Int64(year))])
    cfg=ISLAND_WEATHER
    annual=cfg.annual_temp*weather_deviation(rng)
    summer=annual+cfg.summer_temp*weather_deviation(rng)
    winter=annual+cfg.winter_temp*weather_deviation(rng)
    (;temperature=(annual,summer,annual,winter),rain=1+cfg.annual_rain*weather_deviation(rng))
end

function seasonal_weather(day,seed)
    cfg=ISLAND_WEATHER
    date=island_date(day)
    # After midwinter, blend toward the following spring, including on day 1.
    year=1+fld(day-first(ISLAND_YEAR.midpoints),ISLAND_YEAR.days)
    left=weather_year(seed,year)
    right=date.next==1 ? weather_year(seed,year+1) : left
    interpolate(series)=island_mix(series[date.i],series[date.next],date.weight)
    annual_temp=island_mix(left.temperature[date.i],right.temperature[date.next],date.weight)
    annual_rain=island_mix(left.rain,right.rain,date.weight)
    (;date,annual_temp,annual_rain,heading=interpolate(cfg.heading),
      radius=interpolate(cfg.radius_factor),intensity=interpolate(cfg.intensity_factor),
      chance=interpolate(cfg.chance),rain_mean=interpolate(ISLAND_WATER.rain_mean))
end

function advance_spell!(field)
    cfg=ISLAND_WEATHER
    if field.remaining==0
        field.remaining=rand(field.spell_rng,cfg.spell_days[1]:cfg.spell_days[2])
        field.target_wet=weather_deviation(field.spell_rng)
        field.target_temp=cfg.spell_temp*weather_deviation(field.spell_rng)
    end
    field.wet=island_mix(field.wet,field.target_wet,cfg.response)
    field.temp=island_mix(field.temp,field.target_temp,cfg.response)
    field.remaining-=1
    field
end

function enter_seasonal_cloud!(storms,climate,shade)
    cfg=ISLAND_CLOUDS
    rng=storms.motion_rng
    sample(bounds)=island_mix(bounds...,rand(rng))
    heading=climate.heading+ISLAND_WEATHER.heading_jitter*weather_deviation(rng)
    speed=sample(cfg.drift_x)
    dx,dz=speed*cospi(2heading),speed*sinpi(2heading)
    # Sample the two upwind edges in proportion to their projected widths.
    if rand(rng)*(abs(dx)+abs(dz))<abs(dx)
        x,z=dx>0 ? 0. : 1.,rand(rng)
    else
        x,z=rand(rng),dz>0 ? 0. : 1.
    end
    # Reference probability stays fixed. A wet spell changes frequency
    # without diluting every new storm as the chance of arrival rises.
    # Decide once at formation. Retain shade and motion even without rain.
    rain=0.
    if shade>=ISLAND_WEATHER.rain_min_shade
        rain=climate.rain_mean*2shade/ISLAND_WATER.wet_probability
        rain*=cfg.intensity*climate.intensity*climate.annual_rain
    end
    push!(storms.active,RainCloud(x,z,dx,dz,sample(cfg.radius_x)*climate.radius,
        sample(cfg.radius_z)*climate.radius,rain,shade,0.,rand(rng,cfg.lifetime[1]:cfg.lifetime[2])))
end

function vegetation_sky!(field::SeasonalClouds,island,day,rng)
    climate=seasonal_weather(day,field.year_seed)
    advance_spell!(field)
    move_clouds!(field.storms,island)
    cfg=ISLAND_WEATHER
    chance=climate.chance*(1+cfg.spell_chance*field.wet)
    for _ in 1:cfg.arrivals
        draw=rand(rng)
        draw<chance && enter_seasonal_cloud!(field.storms,climate,1-draw/chance)
    end
    (;date=climate.date,sunlight=island_sunlight(day),temperature_delta=climate.annual_temp+field.temp)
end

@inline local_sky(field::SeasonalClouds,sky,island,k)=local_sky(field.storms,sky,island,k)
@inline local_clouds(field::SeasonalClouds,island,k)=local_clouds(field.storms,island,k)
