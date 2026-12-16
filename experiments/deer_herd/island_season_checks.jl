using Test, Serialization
include("collective_walk.jl")

@testset "Seasonal island, weather and stock" begin
    @test_throws ArgumentError Deer.island_map(side=513)
    pasture=Deer.island_pasture(side=512)
    island=pasture.map
    w=pasture.world
    @test w.material==vec(island.surface)
    @test H.island_world(w)
    @test all(m->m==H.OCEAN,island.surface[[1,end],:])
    @test all(m->m==H.OCEAN,island.surface[:,[1,end]])
    @test all(m->any(==(m),w.material),(H.GRASSLAND,H.FOREST,H.WATER,H.BANK,H.ROCK))
    @test all(k->w.material[k] ∉ (H.OCEAN,H.WATER) || (!w.walkable[k] && w.grass[k]==0),eachindex(w.grass))
    @test all(o->H.ocean_clear(w,(o.x,o.z),(o.x,o.z),o.radius),w.obstacles)
    @test !H.clear(w,H.center(w,1),H.center(w,1))
    @test all(d->Deer.island_date(d)==Deer.island_date(d+360),1:360)
    @test Deer.island_map(side=512).surface==island.surface
    @test Deer.island_map(side=512,seed=22).surface!=island.surface

    # Check both the calendar and daily carry-over against the actual world.
    before=copy(w.capacity)
    target=argmax(w.capacity)
    w.eaten=w.grass[target]
    w.grass[target]=0.
    Deer.advance_pasture!(pasture)
    @test w.grass[target]≈min(before[target]/2,w.capacity[target])
    @test H.grass!(w,target,DAY)==w.grass[target]
    means=Dict{Int,Vector{Float64}}()
    for day in 2:360
        if day in Deer.ISLAND_YEAR.midpoints
            means[day]=[sum(w.grass[island.zone.==zone])/count(==(zone),island.zone) for zone=1:6]
        end
        Deer.advance_pasture!(pasture)
    end
    @test means[46][4]>means[136][4] # Eastern summer drought
    @test means[46][1]<means[136][1] # Northern summer growth
    @test means[316][5]>means[316][1]>means[316][2]
    @test w.capacity==before
    @test pasture.unavailable>0
    @test w.initial+w.grown≈sum(w.grass)+w.eaten+pasture.unavailable

    # Wet travel uses the new rivers, not the legacy sine-wave river.
    wet=findfirst(==(H.WATER),w.material)
    p=H.center(w,wet)
    @test Deer.island_wet(w,p,p)
    @test !Deer.island_wet(w,H.center(w,target),H.center(w,target))
    @test Deer.island_land_cost(island,argmax(island.elevation))>Deer.island_land_cost(island,target)
    @test_throws ErrorException("original spawn is not traversable") Deer.seasonal_herd([H.center(w,1)],[0];seed=9,side=512)
    @test_throws ArgumentError Deer.seasonal_herd([p],[0];seed=9,side=512)

    run=Deer.seasonal_herd([H.center(w,target)],[0];seed=9,side=512,first_day=360)
    # Mid-day snapshot, then continue the same animals and cross New Year.
    for t in 1:DAY-4
        Deer.step!(run)
    end
    @test run.herd.alive[1]
    buffer=IOBuffer()
    serialize(buffer,run)
    restored=deserialize(seekstart(buffer))
    @test restored.herd.world===restored.pasture.world
    for t in 1:12
        @test Deer.step!(restored)==Deer.step!(run)
    end
    @test restored.pasture.elapsed_days==run.pasture.elapsed_days==1
    @test restored.pasture.world.capacity==before
    @test restored.pasture.world.grass==run.pasture.world.grass
    @test restored.pasture.unavailable==run.pasture.unavailable
    @test restored.herd.rng==run.herd.rng

    # A physical step in a new river away from the legacy channel.
    wet=findfirst(k->w.material[k]==H.WATER && H.center(w,k)[1]<0,eachindex(w.material))
    probe=Deer.seasonal_herd([H.center(w,target)],[0];seed=9,side=512)
    animals=probe.herd.animals
    animals.x[1],animals.z[1]=H.center(w,wet)
    animals.current_cell[1]=wet
    start_x=animals.x[1]
    before_energy=animals.energy[1]
    Deer.execute!(probe.herd,1,(state=H.SEARCH,heading=0.,request=0.,calling=false),probe.pasture.map)
    @test animals.x[1]-start_x≈H.RABBIT_TERRAIN.water_speed
    @test before_energy-animals.energy[1]≈Deer.BODY.walk_cost*H.RABBIT_TERRAIN.water_cost_multiplier
end

@testset "Original 60 deer on the 4096 seasonal island" begin
    (;positions,mothers,young,voices)=island_family_inputs()
    run=Deer.seasonal_herd(positions,mothers;young,seed=WALK_TRIAL.seed,first_day=46,
                           attraction=first(WALK_TRIAL.attractions),collective_walk=true)
    herd=run.herd
    w=herd.world
    Deer.enable_contact_calls!(herd,voices)
    @test w.nx==w.nz==2048
    @test herd.world===run.pasture.world
    @test count(herd.alive)==60
    for _ in 1:DAY
        Deer.step!(run;stimulus=disturbance(herd.tick))
    end
    @test run.pasture.elapsed_days==1
    @test all(>(0),herd.animals.consumed)
    @test w.eaten≈sum(herd.animals.consumed)
    @test w.initial+w.grown≈sum(w.grass)+w.eaten+run.pasture.unavailable
    @test herd.animals.consumed≈herd.animals.digested.+herd.animals.gut.+getfield.(herd.rumens,:downstream)
    @test all(k->w.material[k]!=H.OCEAN,herd.animals.current_cell)
    println((day=46,alive=count(herd.alive),grass_eaten=w.eaten,
             travel=sum(herd.animals.distance),objects=length(w.obstacles)))
end
