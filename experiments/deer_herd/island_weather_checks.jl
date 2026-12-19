using Test, Serialization
include("island_greenup.jl")

@testset "Seasonal rules and cross-year interpolation" begin
    field=Deer.SeasonalClouds(Deer.ISLAND_WATER.seed)
    year=Deer.ISLAND_YEAR
    cfg=Deer.ISLAND_WEATHER
    climates=map(d->Deer.seasonal_weather(d,field.year_seed),year.midpoints)
    spring,summer,autumn,winter=climates
    @test autumn.radius>spring.radius>summer.radius
    @test summer.intensity>autumn.intensity
    @test all(p->0<p*(1-cfg.spell_chance)<p*(1+cfg.spell_chance)<1,cfg.chance)
    for (i,climate) in pairs(climates)
        @test climate.annual_temp==Deer.weather_year(field.year_seed,1).temperature[i]
        @test climate.annual_rain==Deer.weather_year(field.year_seed,1).rain
        for _ in 1:12
            Deer.enter_seasonal_cloud!(field.storms,climate,.6)
            c=last(field.storms.active)
            @test (c.x==0 && c.dx>0) || (c.x==1 && c.dx<0) ||
                  (c.z==0 && c.dz>0) || (c.z==1 && c.dz<0)
            @test (i==2 ? c.dz>abs(c.dx) : i==4 ? c.dx>0>c.dz : c.dx>abs(c.dz))
        end
    end
    for day in (1,361,721)
        current=Deer.seasonal_weather(day,field.year_seed)
        left=Deer.seasonal_weather(day-45,field.year_seed)
        right=Deer.seasonal_weather(day+45,field.year_seed)
        @test current.annual_temp≈(left.annual_temp+right.annual_temp)/2
        @test current.annual_rain≈(left.annual_rain+right.annual_rain)/2
        @test current.heading≈(left.heading+right.heading)/2
    end
    @test spring.annual_temp!=Deer.seasonal_weather(year.days+year.midpoints[1],field.year_seed).annual_temp
end

@testset "Persistent spells and independent streams" begin
    a,b=Deer.SeasonalClouds(3),Deer.SeasonalClouds(3)
    cfg=Deer.ISLAND_WEATHER
    Deer.advance_spell!(a)
    duration=a.remaining+1
    @test cfg.spell_days[1]<=duration<=cfg.spell_days[2]
    target=(a.target_wet,a.target_temp)
    rand(b.storms.motion_rng)
    for _ in 2:duration
        Deer.advance_spell!(a)
        @test (a.target_wet,a.target_temp)==target
        @test abs(a.wet)<=1 && abs(a.temp)<=cfg.spell_temp
    end
    for _ in 1:duration
        Deer.advance_spell!(b)
    end
    @test a.remaining==0 && a.wet==b.wet && a.temp==b.temp
    Deer.advance_spell!(a)
    @test (a.target_wet,a.target_temp)!=target
end

@testset "Seasonal island continues into next year" begin
    pasture=Deer.island_vegetation(side=512,first_day=350,seasonal_weather=true)
    for _ in 350:360
        Deer.advance_vegetation!(pasture)
    end
    buffer=IOBuffer()
    serialize(buffer,pasture)
    resumed=deserialize(seekstart(buffer))
    @test resumed.day==360
    for day in 361:372
        Deer.advance_vegetation!(pasture)
        Deer.advance_vegetation!(resumed)
        @test pasture.day==resumed.day==day
        @test pasture.cells==resumed.cells
        @test pasture.clouds.storms.active==resumed.clouds.storms.active
        @test pasture.clouds.storms.motion_rng==resumed.clouds.storms.motion_rng
        @test pasture.rng==resumed.rng && pasture.clouds.spell_rng==resumed.clouds.spell_rng
    end
end
