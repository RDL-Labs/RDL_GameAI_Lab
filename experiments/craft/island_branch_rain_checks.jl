using Test, Serialization
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")
const WetIsland = LW.LWGrazing.DeerHerd

# Local weather comparison only. The same real island tree slot is harvested
# in separate copies. No instruction, actor policy or extra weather draw.
function branch_rain_fixture()
    seed = WetIsland.ISLAND_TERRAIN.seed
    island, world = WetIsland.island_base_world(512,seed)
    district = LW.district_plot(island,seed,(0,150),64,1)
    obstacles = LW.district_obstacles(district,world)
    trees = LW.scene_tree_resources((;obstacles),seed)
    ids = sort!(collect(keys(trees.trees)))
    branch = first(LW.tree_parts(trees,first(ids),:branch,1))
    (;island,world,district,trees,obstacles,branch,other=last(ids))
end

# The existing moving-cloud model draws new clouds at the two island edges.
# This central tree lies outside both entry strips. Centre a one-day cloud
# over its cell. Remove the cloud completely for a clear day.
function branch_sky!(surface,k;rain=0.,shade=0.,observe=nothing)
    vegetation = surface.vegetation
    n = vegetation.map.n
    row,col = divrem(k-1,n)
    clouds = vegetation.clouds.active
    empty!(clouds)
    if rain>0 || shade>0
        push!(clouds,WetIsland.RainCloud((col+.5)/n,(row+.5)/n,0.,0.,1/n,1/n,rain,shade,0.,2))
    end
    measured = Ref{NamedTuple}()
    function sample(id,weather,update)
        id==k && (measured[]=weather)
        observe===nothing || observe(id,weather,update)
    end
    WetIsland.advance_vegetation!(surface;observe=sample)
    measured[]
end

function wet_branch_sample(surface,trees,branch)
    source = deepcopy(trees)
    pile = LW.Hearth(0.,0.)
    day = surface.day
    @test LW.feed_island_branch!(pile,source,branch,day,surface)
    water = LW.fire_water(pile)
    @test !LW.feed_island_branch!(pile,source,branch,day,surface)
    @test LW.fire_water(pile)==water
    @test water.retained ≈ branch.size * WetIsland.surface_wetness(surface,branch.id,day)
    @test water.evaporated==0
    # Same still-air conditions for every harvested pile. Check the last
    # wet second and the first dry one against the actual world clock.
    dry_s = ceil(Int,water.retained*LW.HEARTH_RULES.drying_s_per_size*LW.Moisture.DRYING.heat /
                 LW.Moisture.DRYING.air)
    drying = deepcopy(pile)
    if dry_s>0
        @test LW.spread_branches!(drying,dry_s-1).retained>0
    end
    @test LW.spread_branches!(drying,dry_s).evaporated==water.supplied
    @test isempty(drying.drying) && drying.dry_wood==pile.supplied
    (;pile,water,dry_s)
end

function rain_roundtrip(surface)
    stream=IOBuffer()
    serialize(stream,surface)
    deserialize(seekstart(stream))
end

@testset "Island weather and branch collection" begin
    fixture=branch_rain_fixture()
    (;island,world,trees,branch,other)=fixture
    k=branch.id
    seed=WetIsland.ISLAND_WATER.seed
    @testset "One shower, two days after, same branch" begin
        vegetation=WetIsland.island_vegetation(island,world;first_day=136,weather_seed=seed,moving_clouds=true)
        rainy=WetIsland.SurfaceWetness(vegetation)
        @test eltype(rainy.wet_mm)==Float32 && length(rainy.wet_mm)==island.n^2
        @test WetIsland.surface_wetness(rainy,k,135)==0
        shower=branch_sky!(rainy,k;rain=16.,shade=1.)
        # The cloud input precedes ridge attenuation even at zero drift.
        ridge=WetIsland.island_ramp(WetIsland.ISLAND_TERRAIN.mountain...,island.elevation[k])
        @test shower.rain≈16*(1-WetIsland.ISLAND_CLOUDS.ridge_loss*ridge)
        @test rainy.day==136 && shower.temperature>=WetIsland.ISLAND_WATER.rain_above
        @test WetIsland.surface_wetness(rainy,k,136)==1
        @test WetIsland.surface_wetness(rainy,other,136)==0
        collected=wet_branch_sample(rainy,trees,branch)
        @test LW.fire_balance(collected.pile).damp>0
        sunny=deepcopy(rainy)
        cloudy=rain_roundtrip(rainy)
        replay=deepcopy(rainy)
        println((;day=rainy.day,tree=k,size=branch.size,weather=:rain,ridge,rain_mm=shower.rain,water=collected.water,
                 dry_s=collected.dry_s))
        for elapsed in 1:2
            previous=sunny.wet_mm[k]
            clear=branch_sky!(sunny,k)
            shade=branch_sky!(cloudy,k;shade=1.)
            branch_sky!(replay,k;shade=1.)
            @test clear.rain==shade.rain==0 && clear.temperature==shade.temperature
            @test clear.light>shade.light && clear.demand>shade.demand
            @test sunny.wet_mm[k]≈Float32(max(0.,previous-clear.demand))
            @test sunny.day==cloudy.day==136+elapsed
            @test cloudy.wet_mm==replay.wet_mm && cloudy.vegetation.cells==replay.vegetation.cells
            @test cloudy.vegetation.clouds.motion_rng==replay.vegetation.clouds.motion_rng
            samples=map((sunny,cloudy)) do surface
                result=wet_branch_sample(surface,trees,branch)
                println((;day=surface.day,weather=surface===sunny ? :sun : :cloud,
                         fraction=result.water.fraction,water=result.water.retained,
                         look=LW.Moisture.appearance(result.water.fraction,:fine),dry_s=result.dry_s))
                result
            end
            @test samples[1].water.retained<samples[2].water.retained<collected.water.retained
            @test LW.Moisture.appearance(samples[1].water.fraction,:fine) !=
                  LW.Moisture.appearance(samples[2].water.fraction,:fine)
            @test samples[1].dry_s<samples[2].dry_s<collected.dry_s
            @test all(sample->sample.pile.supplied==collected.pile.supplied,samples)
        end
        @test iszero(sunny.wet_mm[k]) && cloudy.wet_mm[k]>0
        @test LW.fire_water(collected.pile)==collected.water
        @test_throws ArgumentError LW.feed_island_branch!(collected.pile,trees,branch,137,sunny)
        @test branch in LW.tree_parts(trees,k,:branch,sunny.day)
        dry_sample=wet_branch_sample(sunny,trees,branch)
        branch_sky!(sunny,k;rain=16.)
        @test sunny.wet_mm[k]>0 && LW.fire_water(dry_sample.pile)==dry_sample.water
        WetIsland.advance_vegetation!(sunny.vegetation)
        @test_throws ArgumentError WetIsland.advance_vegetation!(sunny)
        @test_throws ArgumentError WetIsland.surface_wetness(sunny,k,sunny.day)
    end

    @testset "Ground contact, snow, dry soil and concept relations" begin
        vegetation=WetIsland.island_vegetation(island,world;first_day=136,weather_seed=seed,moving_clouds=true)
        surface=WetIsland.SurfaceWetness(vegetation)
        branch_sky!(surface,k)
        stock=LW.BranchWeather(deepcopy(trees))
        exposed=first(p for p in LW.tree_parts(stock.trees,k,:branch,136) if LW.branch_exposure(p)==:exposed)
        @test LW.branch_wind!(stock,exposed,:storm,136)==:fallen
        pile=LW.Hearth(0.,0.)
        @test surface.wet_mm[k]==0 && vegetation.cells[k].soil>0
        @test LW.feed_island_branch!(pile,stock,exposed,136,surface)
        @test LW.fire_water(pile).fraction≈vegetation.cells[k].soil/WetIsland.ISLAND_WATER.soil_limit
        @test !LW.feed_island_branch!(pile,stock,exposed,136,surface)
        bare=WetIsland.MeadowCell(0.,0.,0.,0.,0.)
        snow=WetIsland.meadow_weather(-5.,20.,1.,false,bare)
        @test snow.rain==0 && WetIsland.surface_wetness_step(0.,snow)==0
        parched=WetIsland.meadow_weather(20.,0.,1.,false,bare)
        @test parched.evap==0 && WetIsland.surface_wetness_step(6.,parched)<6.
        @test any(r->:rain in r.needs,LW.hearth_sources(:damp))
        @test any(r->:damp in r.needs,LW.hearth_sources(:dry))
        @test any(r->:damp in r.needs,LW.hearth_sources(:damp_branch))
    end

    @testset "Seasonal weather with and without the surface index" begin
        baseline=WetIsland.island_vegetation(island,world;first_day=1,weather_seed=seed,seasonal_weather=true)
        surface=WetIsland.SurfaceWetness(deepcopy(baseline))
        fractions=Float64[]
        for day in 1:WetIsland.ISLAND_YEAR.days
            WetIsland.advance_vegetation!(baseline)
            WetIsland.advance_vegetation!(surface)
            push!(fractions,WetIsland.surface_wetness(surface,k,day))
            if day==180
                surface=rain_roundtrip(surface)
            end
        end
        actual=surface.vegetation
        @test actual.cells==baseline.cells && actual.day==baseline.day
        @test actual.rng==baseline.rng && actual.clouds.spell_rng==baseline.clouds.spell_rng
        @test actual.clouds.storms.motion_rng==baseline.clouds.storms.motion_rng
        @test actual.clouds.storms.active==baseline.clouds.storms.active
        @test extrema(fractions)==(0.,1.)
        @test all(x->0<=x<=WetIsland.SURFACE_WETNESS_MM,surface.wet_mm)
        println((;natural_days=length(fractions),dry=count(iszero,fractions),
                 partial=count(x->0<x<1,fractions),saturated=count(==(1.),fractions),
                 bytes=sizeof(surface.wet_mm)))
    end
end
