# Local daytime probe. We supply the opportunity to look, not an explanation
# of the weather or a drying time. The same observer sees the same branch.
include("passive_branch_checks.jl")

function branch_weather_trial()
    (;island,world,district,trees,obstacles,branch)=branch_rain_fixture()
    b=LW.IDS[2]
    k=branch.id
    trunk=only(o for o in obstacles if o.world_id==k)
    observer=(positions=Dict(b=>(trunk.x,trunk.z-1.)),
              obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in obstacles])
    @test LW.island_cell_from_district(district,observer.positions[b])==k
    seed=WetIsland.ISLAND_WATER.seed
    surface=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=136,weather_seed=seed,moving_clouds=true))
    memory=LW.mb_map_state(b)
    look(s)=LW.island_branch_view(s,trees,branch,trunk,observer,b,0.;rho=:medium)
    sky(s;visible=true)=LW.island_weather_view(s,district,observer,b;sky_visible=visible)
    watch!(m,s;visible=true)=LW.observe_surface_change!(m,look(s);weather=sky(s;visible))
    forecast(m,s;visible=true)=LW.surface_change_outlook(m,look(s);weather=sky(s;visible))
    channel=LW.processing_observation_key(LW.SURFACE_CHANGE)
    drying(m)=only(r for r in values(m[channel]["relations"]) if r["output"]=="dry")

    # Two experiences, on one clock. The shower is the baseline each time.
    for (episode,shades) in enumerate(((0.,0.),(1.,1.,1.)))
        branch_sky!(surface,k;rain=16.,shade=1.)
        @test sky(surface)==(;actor=b,day=surface.day,cue=:precipitation)
        @test look(surface).sighting.moisture==:damp
        watch!(memory,surface)
        for (elapsed,shade) in enumerate(shades)
            branch_sky!(surface,k;shade)
            @test look(surface).sighting.moisture==(elapsed==length(shades) ? :dry : :damp)
            if elapsed==1
                estimate=forecast(memory,surface)
                if episode==1
                    @test estimate===nothing
                else
                    @test estimate.basis==:pooled && estimate.changes==1
                    @test estimate.remaining_days==1.
                end
            end
            watch!(memory,surface)
        end
        @test drying(memory)["changes"]==episode
    end
    branch_sky!(surface,k;rain=16.,shade=1.)
    watch!(memory,surface)
    initial=forecast(memory,surface)
    @test initial.basis==:pooled && initial.changes==2
    @test initial.elapsed==0 && initial.remaining_days==2.5
    @test LW.surface_change_outlook(memory,look(surface)).first_changed_days==2.5
    @test Set(keys(drying(memory)["by_first_sky"]))==Set(["sunny","cloudy"])

    # Replay the third shower from one snapshot. Medium resolution removes
    # the fine difference in branch appearance. Only the sky can distinguish.
    sunny=deepcopy(surface)
    cloudy,restored=rain_roundtrip((surface,memory))
    clear=branch_sky!(sunny,k)
    shade=branch_sky!(cloudy,k;shade=1.)
    before=deepcopy(cloudy.vegetation)
    @test clear.rain==shade.rain==0 && clear.temperature==shade.temperature
    @test clear.light>shade.light
    @test look(sunny)==look(cloudy) && look(sunny).sighting.moisture==:damp
    @test sky(sunny).cue==:sunny && sky(cloudy).cue==:cloudy
    @test propertynames(sky(cloudy))==(:actor,:day,:cue)
    @test LW.island_weather_view(cloudy,district,observer,b).cue===nothing
    far=(positions=Dict(b=>LW.ISLAND_DISTRICT.local_home),)
    @test LW.island_weather_view(cloudy,district,far,b;sky_visible=true).cue==:sunny
    missing=(positions=Dict(b=>(district.extent[2]+1.,trunk.z)),)
    @test LW.island_weather_view(cloudy,district,missing,b;sky_visible=true).cue===nothing
    @test_throws ArgumentError LW.observe_surface_change!(memory,look(sunny);weather=sky(surface))
    @test_throws ArgumentError LW.surface_change_outlook(memory,look(sunny);
        weather=merge(sky(sunny),(;actor=LW.IDS[1])))
    @test_throws ArgumentError LW.observe_surface_change!(memory,look(sunny);
        weather=merge(sky(sunny),(;cue=:unknown)))
    no_field=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=136,weather_seed=seed))
    WetIsland.advance_vegetation!(no_field)
    @test sky(no_field).cue===nothing
    sun=forecast(memory,sunny)
    cloud=forecast(restored,cloudy)
    hidden=forecast(memory,cloudy;visible=false)
    @test hidden==forecast(memory,sunny;visible=false)
    @test (sun.basis,cloud.basis,hidden.basis)==(:sunny,:cloudy,:pooled)
    @test (sun.changes,cloud.changes,hidden.changes)==(1,1,2)
    @test sun.elapsed==cloud.elapsed==hidden.elapsed==1
    @test (sun.remaining_days,cloud.remaining_days,hidden.remaining_days)==(1.,2.,1.5)
    @test (sun.last_same_days,cloud.last_same_days)==(1.,2.)
    @test drying(memory)==drying(restored)
    @test cloudy.vegetation.day==before.day && cloudy.vegetation.rng==before.rng
    @test cloudy.vegetation.clouds.motion_rng==before.clouds.motion_rng
    @test cloudy.vegetation.clouds.active==before.clouds.active
    println((;actor=b,day=sunny.day,branch_cue=look(sunny).sighting.moisture,initial,sun,cloud,hidden))

    # Same footprint, much thinner cloud. A bright overcast sky still
    # looks cloudy but the branch receives more sunlight. Actual rain wins.
    bright=deepcopy(surface)
    thin=branch_sky!(bright,k;shade=WetIsland.ISLAND_WEATHER.rain_min_shade/2)
    @test shade.light<thin.light<clear.light
    @test sky(bright).cue==:cloudy
    @test bright.wet_mm[k]<cloudy.wet_mm[k]
    append!(bright.vegetation.clouds.active,surface.vegetation.clouds.active)
    @test sky(bright).cue==:precipitation

    # A later sunny sky cannot relabel the first cloudy or missed view.
    missed=deepcopy(memory)
    mixed=deepcopy(cloudy)
    changing=deepcopy(memory)
    watch!(missed,sunny;visible=false)
    watch!(changing,mixed)
    watch!(memory,sunny)
    watch!(restored,cloudy)
    delayed,later=deepcopy((sunny,memory))
    @test watch!(memory,sunny)===nothing
    @test forecast(memory,sunny)==sun && forecast(restored,cloudy)==cloud
    @test forecast(missed,sunny)==hidden
    branch_sky!(sunny,k)
    @test look(sunny).sighting.moisture==:dry
    watch!(memory,sunny)
    watch!(missed,sunny)
    @test drying(memory)["by_first_sky"]["sunny"]["changes"]==2
    @test drying(missed)["changes"]==3
    @test all(r["changes"]==1 for r in values(drying(missed)["by_first_sky"]))
    for (m,s,next_shade) in ((restored,cloudy,1.),(changing,mixed,0.))
        branch_sky!(s,k;shade=next_shade)
        @test look(s).sighting.moisture==:damp
        @test forecast(m,s).basis==:cloudy && forecast(m,s).remaining_days==1.
        watch!(m,s)
        branch_sky!(s,k;shade=next_shade)
        @test look(s).sighting.moisture==:dry
        watch!(m,s)
        @test drying(m)["changes"]==3
        @test drying(m)["by_first_sky"]["cloudy"]["changes"]==2
        @test drying(m)["by_first_sky"]["sunny"]["changes"]==1
    end

    # Sunny first, then overcast. The old estimate runs out but the branch
    # still looks damp. Only seeing the change may revise the next estimate.
    branch_sky!(delayed,k;shade=1.)
    @test look(delayed).sighting.moisture==:damp
    @test forecast(later,delayed).remaining_days==0
    @test watch!(later,delayed)===nothing && drying(later)["changes"]==2
    branch_sky!(delayed,k;shade=1.)
    @test look(delayed).sighting.moisture==:dry
    watch!(later,delayed)
    branch_sky!(delayed,k;rain=16.,shade=1.)
    watch!(later,delayed)
    branch_sky!(delayed,k)
    revised=forecast(later,delayed)
    @test revised.basis==:sunny && revised.changes==2
    @test revised.remaining_days==1.5
    println((;revised_after_delay=revised))

    # Unscripted seasonal clouds. The census reads physical fluxes separately
    # from the observer, whose only inputs are the branch and sky appearances.
    seasonal=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=1,weather_seed=seed,seasonal_weather=true))
    yearly=LW.mb_map_state(b)
    counts=Dict{Symbol,Int}()
    sky_log=Symbol[] # diagnostic only, not part of the observer's memory
    land_mm=Ref(0.)
    site_mm=Ref(0.)
    function measure(cell,weather,update)
        land_mm[]+=weather.precipitation
        cell==k && (site_mm[]+=weather.precipitation)
    end
    recalled_clouds=Int[]
    visibly_dry=0
    for _ in 1:WetIsland.ISLAND_YEAR.days
        WetIsland.advance_vegetation!(seasonal;observe=measure)
        observed=sky(seasonal)
        push!(sky_log,observed.cue)
        counts[observed.cue]=get(counts,observed.cue,0)+1
        daily=look(seasonal)
        visibly_dry+=daily.sighting.moisture==:dry
        estimate=LW.surface_change_outlook(yearly,daily;weather=observed)
        if estimate!==nothing && estimate.output=="dry" && estimate.elapsed==1 &&
           estimate.basis==:cloudy
            push!(recalled_clouds,observed.day)
        end
        LW.observe_surface_change!(yearly,daily;weather=observed)
    end
    @test length(sky_log)==seasonal.day==WetIsland.ISLAND_YEAR.days
    @test all(cue->get(counts,cue,0)>0,(:sunny,:cloudy,:precipitation))
    experience=Dict(cue=>totals["changes"] for (cue,totals) in drying(yearly)["by_first_sky"])
    @test sum(values(experience))<=drying(yearly)["changes"]
    println((;seasonal_days=sum(values(counts)),tree=k,seed,counts,
        land_mean_mm=land_mm[]/length(seasonal.vegetation.land),site_mm=site_mm[],visibly_dry,
        changes=drying(yearly)["changes"],experience,recalled_clouds))

    # A cloudy day alone is insufficient. Continue the same observer and
    # clock for another year to check when a complete example is recorded.
    cloudy_episodes=NamedTuple[]
    for _ in 1:WetIsland.ISLAND_YEAR.days
        WetIsland.advance_vegetation!(seasonal)
        observed=sky(seasonal)
        push!(sky_log,observed.cue)
        LW.observe_surface_change!(yearly,look(seasonal);weather=observed)===nothing && continue
        record=last(yearly[channel]["records"])
        if record["first_reinspection_sky"]===:cloudy && record["cue"]===:dry
            wet=record["first_day"]
            dry=record["day"]
            push!(cloudy_episodes,(;wet,cloudy=wet+1,dry,skies=sky_log[wet:dry]))
        end
    end
    learned=get(drying(yearly)["by_first_sky"],"cloudy",nothing)
    @test learned!==nothing && learned["changes"]==get(experience,"cloudy",0)+length(cloudy_episodes)
    @test all(episode->episode.skies[2]==:cloudy,cloudy_episodes)
    println((;continued_to=seasonal.day,cloudy_episodes,learned))
end

@testset "Observed sky and drying time" begin
    branch_weather_trial()
end
