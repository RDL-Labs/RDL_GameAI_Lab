using Test, Serialization
include("greenup.jl")

@testset "Appearance alone conveys no private taste or future yield" begin
    herd=wave_start(first(SEEDS)).herd
    model=Deer.green_metabolism(herd)
    forage=model.forage
    stage_ids=(Deer.YOUNG_GRASS,Deer.MATURE_GRASS,Deer.DRY_GRASS)
    forage.stage[1:3].=stage_ids
    quality(k,i=1)=Deer.deer_food(1.,forage,k,i).quality
    portion=Deer.BODY.bite
    @test all(k->quality(k)==1,stage_ids)
    @test iszero(Deer.record_forage_intake!(forage,1,1,0.))
    @test quality(1)==1
    for k in stage_ids
        Deer.record_forage_intake!(forage,1,k,portion)
    end
    @test quality(1)>quality(2)==1>quality(3)
    @test quality(1,2)==quality(3,2)==1
    @test model.bodies[1].ingested==0
    @test all(p->iszero(p.digested),forage.intake[1])
    Deer.add_forager!(forage)
    @test quality(1,5)==1
end

@testset "One shared stomach, outcome attached to the eaten cue" begin
    (;herd,island)=wave_start(first(SEEDS))
    model=Deer.green_metabolism(herd;taste=false)
    forage=model.forage
    a=herd.animals
    w=herd.world
    k=a.current_cell[1]
    a.current_cell[2]=k
    portion=Deer.BODY.bite
    push!(herd.active,k)
    herd.demand[k]=2portion
    plan=(state=H.GRAZE,heading=0.,request=portion,calling=false)
    for stage in (Deer.YOUNG_GRASS,Deer.MATURE_GRASS,Deer.DRY_GRASS)
        forage.stage[k]=stage
        w.grass[k]=portion
        Deer.allocate_forage!(herd,forage)
        @test w.grass[k]==0 && herd.ratio[k]==.5
        for i in 1:2
            Deer.execute!(herd,i,plan,island,nothing,nothing,model)
            @test Deer.deer_food(1.,forage,k,i).quality==1
        end
    end
    @test w.eaten≈sum(a.consumed)
    @test iszero(Deer.deer_ration_energy(a,forage))
    forage.stage[k]=Deer.MATURE_GRASS
    for i in 1:2
        Deer.execute!(herd,i,(state=Deer.RUMINATE,heading=0.,request=0.,calling=false),
            island,nothing,nothing,model)
        @test sum(p->p.rumen.fine,forage.intake[i])≈Deer.RUMEN.chew
        Deer.digest!(a,i,herd.rumens[i],model)
        young,mature,dry=forage.intake[i]
        @test young.digested>mature.digested>dry.digested>0
        @test Deer.grass_expectation(young)>Deer.grass_expectation(mature)==1>Deer.grass_expectation(dry)
        @test Deer.deer_food(1.,forage,k,i).quality==1
        for _ in 1:DAY
            Deer.digest!(a,i,herd.rumens[i],model)
            Deer.advance_deer_body!(model.bodies[i],Deer.BODY.quiet_cost,1.,true)
        end
    end
    @test Deer.deer_ration_energy(a,forage)≈sum(b->b.ingested,model.bodies)
    @test a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
end

@testset "Learned taste can turn a walker only within the local neighbourhood" begin
    (;herd,island)=wave_start(first(SEEDS))
    model=Deer.green_metabolism(herd;nutrition=false)
    forage=model.forage
    herd.alive[2:end].=false
    herd.gaze[1]=pi/2
    herd.animals.heading[1]=0.
    # Identical walking draw, no turn noise. A single young row north.
    obs=Deer.observe(herd,1,nothing,1.)
    heading()=Deer.plan!(herd,1,obs,0.,0.;forage,island).heading
    set_band!(forage.stage,herd.world,MEADOW_WAVE.width/2)
    @test heading()==0.
    Deer.record_forage_intake!(forage,1,findfirst(==(Deer.YOUNG_GRASS),forage.stage),Deer.BODY.bite)
    @test heading()>0
    set_band!(forage.stage,herd.world,MEADOW_WAVE.width)
    @test heading()==0.
end

@testset "Mature meadow preserves original trajectory and resumption" begin
    start=wave_start(first(SEEDS))
    herd=start.herd
    control=deepcopy(herd)
    model=Deer.green_metabolism(herd)
    legacy=Deer.initial_deer_metabolism(control)
    island=start.island
    for _ in 1:1200
        Deer.step!(herd;island,metabolism=model)
        Deer.step!(control;island,metabolism=legacy)
    end
    @test herd.animals.x==control.animals.x && herd.animals.z==control.animals.z
    @test herd.animals.counts==control.animals.counts
    @test herd.animals.gut==control.animals.gut
    @test herd.rng==control.rng
    set_band!(model.forage.stage,herd.world,0.)
    for _ in 1:1200
        Deer.step!(herd;island,metabolism=model)
    end
    buffer=IOBuffer()
    serialize(buffer,(herd,model))
    saved,restored=deserialize(seekstart(buffer))
    for _ in 1:1200
        Deer.step!(herd;island,metabolism=model)
        Deer.step!(saved;island,metabolism=restored)
    end
    @test herd.rng==saved.rng
    @test herd.animals.counts==saved.animals.counts
    @test JSON3.write(model)==JSON3.write(restored)
end
