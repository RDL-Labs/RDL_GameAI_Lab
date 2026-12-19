using Test, Serialization
include("island_greenup.jl")

@testset "Local footprint, drift, ridge shadow, overlap and lifetime" begin
    n=20
    heights=zeros(Float32,n*n)
    heights[11+n*10]=1
    island=(;n,elevation=heights)
    dry=(rain=0.,cloud=0.)
    clear=(west=dry,east=dry,sunlight=1.)
    field=Deer.MovingClouds(1)
    cloud=Deer.RainCloud(.25,.5,.5,0.,.25,.15,10.,.9,0.,2)
    push!(field.active,cloud)
    @test Deer.cloud_weight(cloud,.25,.5)==1
    @test 0<Deer.cloud_weight(cloud,.375,.5)<1
    @test Deer.cloud_weight(cloud,.5,.5)==Deer.cloud_weight(cloud,.25,.7)==0
    near=5+n*10
    far=15+n*10
    wet,light=Deer.local_sky(field,clear,island,near)
    @test wet>0 && light<1
    @test Deer.local_sky(field,clear,island,far)==(0.,1.)
    push!(field.active,cloud)
    @test Deer.local_sky(field,clear,island,near)==(2wet,1-Deer.ISLAND_WATER.cloud_loss)
    pop!(field.active)
    @test Deer.drift_cloud(cloud,(;n,elevation=zeros(n*n))).ridge==0
    Deer.advance_clouds!(field,island,clear)
    @test only(field.active).ridge==1
    @test Deer.local_sky(field,clear,island,near)==(0.,1.)
    @test first(Deer.local_sky(field,clear,island,far))≈wet*(1-Deer.ISLAND_CLOUDS.ridge_loss)
    Deer.advance_clouds!(field,island,clear)
    @test isempty(field.active)
    Deer.advance_clouds!(field,island,(west=(rain=4.,cloud=.5),east=(rain=2.,cloud=.3)))
    @test field.active[1].dx>0>field.active[2].dx
    @test all(c->0<=c.z<=1,field.active)
    for _ in 1:maximum(Deer.ISLAND_CLOUDS.lifetime)
        Deer.advance_clouds!(field,island,clear)
    end
    @test isempty(field.active)
end

@testset "Same weather draws, partial rain, deterministic restart at year boundary" begin
    start=Deer.ISLAND_YEAR.days-10
    baseline=Deer.island_vegetation(side=512,first_day=start)
    local_rain=Deer.island_vegetation(side=512,first_day=start,moving_clouds=true)
    @test baseline.cells==local_rain.cells && baseline.land==local_rain.land
    @test baseline.capacity==local_rain.capacity && baseline.map.zone==local_rain.map.zone
    wet_count=Ref(0)
    partial_days=0
    function check_rain(k,weather,update)
        wet_count[]+=weather.precipitation>0
        @assert weather.precipitation>=0 && 0<=weather.light<=1
    end
    for _ in start:Deer.ISLAND_YEAR.days
        wet_count[]=0
        Deer.advance_vegetation!(baseline)
        Deer.advance_vegetation!(local_rain;observe=check_rain)
        @test local_rain.rng==baseline.rng
        partial_days+=0<wet_count[]<length(local_rain.land)
    end
    @test partial_days>0 && !isempty(local_rain.clouds.active)
    buffer=IOBuffer()
    serialize(buffer,local_rain)
    restored=deserialize(seekstart(buffer))
    for _ in 1:3
        Deer.advance_vegetation!(local_rain)
        Deer.advance_vegetation!(restored)
        @test restored.cells==local_rain.cells
        @test restored.clouds.active==local_rain.clouds.active
        @test restored.clouds.motion_rng==local_rain.clouds.motion_rng && restored.rng==local_rain.rng
    end
    @test restored.day==Deer.ISLAND_YEAR.days+3
end
