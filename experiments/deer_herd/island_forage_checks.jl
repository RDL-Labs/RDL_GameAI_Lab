using Test
include("island_forage.jl")

function small_climate_trial()
    side=Deer.ISLAND_TERRAIN.min_side
    _,world=Deer.island_base_world(side,RUT_YEARS.terrain)
    k=argmax(world.capacity)
    point=H.center(world,k)
    island=Deer.seasonal_herd([point,point],[0,0];side,seed=RUT_YEARS.seed)
    rut=Deer.configured_deer_rut(island.herd;does=(1=>0,),stags=(2=>RUT_YEARS.drive,))
    encounters=Deer.configured_deer_encounters(rut;search_H=true,fade_expansion=true)
    run=Deer.breeding_run(;trial=Deer.migration_run(island),rut,encounters,
        seed=BREEDING_TRIAL.seed,calendar_seed=BREEDING_TRIAL.calendar_seed,growth=true)
    run,Deer.island_metabolism(run)
end

@testset "Snow, finite mixed bites and counterfactual observation" begin
    cell=Deer.MeadowCell(Deer.ISLAND_WATER.snow_cover_mm,10.,1.,2.,3.)
    exposed=sum(Deer.available_grass(cell))
    @test Deer.remaining_meadow(cell,exposed)==cell
    @test Deer.biomass(Deer.remaining_meadow(cell,0.))≈6-exposed
    @test collect(Deer.grass_shares(Deer.remaining_meadow(cell,0.)))≈collect((1.,2.,3.))./6
    run,model=small_climate_trial()
    herd=run.trial.island_run.herd
    forage=model.forage
    world=herd.world
    k=herd.animals.current_cell[1]
    Deer.prepare_forage_day!(forage,1)
    @test_throws ArgumentError Deer.prepare_forage_day!(forage,3)
    forage.vegetation.cells[k]=cell
    world.grass[k]=exposed
    forage.acorns.patches[k]=Deer.AcornPatch(0.,exposed,0.)
    @test Deer.deer_food(exposed,forage,k,1).quality≈(1+Deer.DEER_AUTUMN.relative_energy)/2
    herd.demand[k]=4exposed
    push!(herd.active,k)
    Deer.allocate_forage!(herd,forage)
    @test herd.ratio[k]==.5
    @test world.grass[k]==0 && forage.acorns.patches[k].remaining==0
    for i in 1:2
        Deer.record_forage_intake!(forage,i,k,exposed)
        @test collect(day_intake(forage,i))≈exposed.*[1/12,2/12,3/12,1/2]
    end
    Deer.prepare_forage_day!(forage,1)
    @test world.grass[k]==0
    @test Deer.grass_reader(forage)(world,k,DAY)==0
    @test all(iszero,world.updated)
    Deer.add_forager!(forage)
    @test day_intake(forage,3)==(0.,0.,0.,0.)
    @test all(p->Deer.grass_expectation(p)==1,forage.intake[3])
end

@testset "Climate is independent of observations and resumes with the herd" begin
    run,model=small_climate_trial()
    forage=model.forage
    control=Deer.island_vegetation(side=Deer.ISLAND_TERRAIN.min_side,
        first_day=1-Deer.ISLAND_YEAR.days÷2,seasonal_weather=true)
    while control.day<1
        Deer.advance_vegetation!(control)
    end
    Deer.prepare_forage_day!(forage,1)
    @test control.cells==forage.vegetation.cells
    @test control.capacity==forage.world.capacity
    row=climate_herd_day!(run,model)
    @test all(iszero,forage.world.updated)
    @test row.biomass.eaten>0
    @test sum(k->Deer.biomass(control.cells[k])-Deer.biomass(forage.vegetation.cells[k]),
              control.land)≈row.biomass.eaten
    @test_throws ArgumentError Deer.island_metabolism(run)
    mktempdir() do out
        snapshot_climate(out,run,model)
        saved=deserialize(joinpath(out,"day-1.jls"))
        @test saved.model.forage.world===saved.run.trial.island_run.herd.world
        @test saved.model.forage.world.capacity===saved.model.forage.vegetation.capacity
        @test climate_herd_day!(run,model)==climate_herd_day!(saved.run,saved.model)
        @test run.trial.island_run.herd.rng==saved.run.trial.island_run.herd.rng
        @test forage.vegetation.cells==saved.model.forage.vegetation.cells
        @test forage.vegetation.clouds.spell_rng==saved.model.forage.vegetation.clouds.spell_rng
    end
end
