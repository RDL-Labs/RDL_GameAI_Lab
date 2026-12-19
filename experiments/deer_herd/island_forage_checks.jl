using Test
include("island_forage.jl")

function small_climate_trial(build=Deer.island_metabolism)
    side=Deer.ISLAND_TERRAIN.min_side
    _,world=Deer.island_base_world(side,RUT_YEARS.terrain)
    k=argmax(world.capacity)
    point=H.center(world,k)
    island=Deer.seasonal_herd([point,point],[0,0];side,seed=RUT_YEARS.seed)
    rut=Deer.configured_deer_rut(island.herd;does=(1=>0,),stags=(2=>RUT_YEARS.drive,))
    encounters=Deer.configured_deer_encounters(rut;search_H=true,fade_expansion=true)
    run=Deer.breeding_run(;trial=Deer.migration_run(island),rut,encounters,
        seed=BREEDING_TRIAL.seed,calendar_seed=BREEDING_TRIAL.calendar_seed,growth=true)
    run,build(run)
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

@testset "Snow hides finite sasa and leaves reachable wood" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    herd=run.trial.island_run.herd
    forage=model.forage
    ground=forage.ground
    k=herd.animals.current_cell[1]
    Deer.prepare_forage_day!(forage,1)
    cfg=Deer.DEER_BROWSE
    ground.world.grass[k]=0.
    forage.sasa[k]=1.
    ground.acorns.patches[k]=Deer.AcornPatch(Deer.DEER_AUTUMN.crop,0.,0.)
    ground.vegetation.cells[k]=Deer.MeadowCell(cfg.buried_mm,0.,0.,0.,0.)
    @test Deer.exposed_browse(forage,k)==(0.,cfg.twigs_per_tree,cfg.bark_per_tree)
    @test Deer.deer_food(0.,forage,k,1).quality==1.
    @test isempty(forage.patches)
    @test all(p->p.consumed==0,forage.intake[1])
    ground.vegetation.cells[k]=Deer.MeadowCell(cfg.buried_mm/2,0.,0.,0.,0.)
    @test Deer.exposed_browse(forage,k)[1]==.5
    # Give one animal a taste of bark. The other still has its neutral estimate.
    Deer.record_grass_intake!(forage.intake[1][3],3,Deer.BODY.bite,true,Deer.BROWSE_PROFILE)
    @test Deer.deer_food(0.,forage,k,1).shares[4]<Deer.deer_food(0.,forage,k,2).shares[4]
    @test Deer.grass_expectation(forage.intake[2][3])==1.
    Deer.add_forager!(forage)
    @test all(p->p.consumed==0,Deer.island_portions(forage,3))
    @test length(ground.acorns.intake)==3
end

@testset "Two simultaneous mixed bites, exposed stock exhausted only once" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    herd=run.trial.island_run.herd
    forage=model.forage
    ground=forage.ground
    k=herd.animals.current_cell[1]
    Deer.prepare_forage_day!(forage,1)
    unit=Deer.BODY.bite/8
    ground.world.grass[k]=unit
    ground.vegetation.cells[k]=Deer.MeadowCell(Deer.DEER_BROWSE.buried_mm/2,0.,0.,1.,0.)
    forage.sasa[k]=2unit
    ground.acorns.patches[k]=Deer.AcornPatch(unit,unit,0.)
    supply=Deer.exposed_browse(forage,k)
    push!(herd.active,k)
    plans=map(1:2) do i
        plan=Deer.forage_plan(forage,(request=Deer.BODY.bite,),Deer.deer_food(unit,forage,k,i))
        herd.demand[k]+=plan.request
        Deer.request_portions!(forage,k,plan)
        plan
    end
    Deer.allocate_forage!(herd,forage)
    @test ground.world.grass[k]==0 && ground.acorns.patches[k].remaining==0
    @test all(iszero,Deer.exposed_browse(forage,k))
    for i in 1:2
        taken,_=Deer.take_forage!(forage,i,k,plans[i],herd.ratio[k])
        @test taken≈unit+sum(supply)/2
        @test collect(day_intake(ground,i))≈[0.,unit/2,0.,unit/2]
        @test [p.consumed for p in forage.intake[i]]≈collect(supply)./2
    end
    Deer.prepare_forage_day!(forage,1)
    @test Deer.deer_food(0.,forage,k,1).amount==0.
    ground.vegetation.cells[k]=Deer.MeadowCell(0.,0.,0.,1.,0.)
    @test Deer.exposed_browse(forage,k)==(supply[1],0.,0.)
end

@testset "Composition, rather than food label, sets yield and fermentation" begin
    traits=Deer.PlantTraits.FORAGE
    mature=traits.mature
    @test_throws ArgumentError Deer.PlantTraits.matter(;mature...,cellulose=.95)
    @test_throws ArgumentError Deer.PlantTraits.matter(;mature...,nitrogen=-.1)
    @test_throws ArgumentError Deer.PlantTraits.matter(;mature...,resistance=NaN)
    @test_throws ArgumentError Deer.plant_diet(merge(traits,(sasa=merge(mature,(woodiness=.9,)),)))
    profile(;kwargs...)=Deer.plant_digestion(Deer.PlantTraits.matter(;mature...,kwargs...))
    @test profile()==(yield=1.,fermentation=1.)
    @test profile(woodiness=.25).yield<1
    @test profile(woodiness=.25).fermentation<1
    @test profile(cellulose=.60).yield<1
    @test profile(cellulose=.60).fermentation<1
    @test profile(nitrogen=.95).yield>1
    @test profile(nitrogen=.95).fermentation>1
    @test profile(resistance=.80).yield==1
    @test profile(resistance=.80).fermentation<1
    @test profile(cellulose=0.,woodiness=1.).yield==0
    @test profile(cellulose=1.,woodiness=0.).yield>0
    @test Deer.plant_digestion(traits.young).yield>1>Deer.plant_digestion(traits.bark).yield
    shared=Deer.plant_diet(merge(traits,(bark=traits.sasa,acorns=traits.sasa)))
    @test shared.leaves[4]==shared.leaves[6]==shared.acorns
end

@testset "Independent sources in one stomach, including a synthetic acorn meal" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    herd=run.trial.island_run.herd
    animals=herd.animals
    forage=model.forage
    ground=forage.ground
    k=animals.current_cell[1]
    Deer.prepare_forage_day!(forage,1)
    dose=Deer.BODY.bite
    ground.world.grass[k]=0.
    ground.vegetation.cells[k]=Deer.MeadowCell(0.,0.,0.,0.,0.)
    forage.sasa[k]=1.
    ground.acorns.patches[k]=Deer.AcornPatch(0.,1.,0.)
    ground.acorns.fallen=1.
    food=Deer.deer_food(0.,forage,k,1)
    @test food.shares[2]≈1/(1+Deer.DEER_AUTUMN.relative_energy)
    plan=Deer.forage_plan(forage,(;request=dose),food)
    herd.demand[k]=dose
    push!(herd.active,k)
    Deer.request_portions!(forage,k,plan)
    Deer.allocate_forage!(herd,forage)
    taken,_=Deer.take_forage!(forage,1,k,plan,herd.ratio[k])
    animals.consumed[1]=animals.gut[1]=taken
    @test taken≈dose
    @test model.bodies[1].ingested==0
    sasa=forage.intake[1][1]
    nuts=ground.acorns.intake[1]
    @test iszero(sasa.yield_difference)
    Deer.digest!(animals,1,herd.rumens[1],model)
    profile=Deer.plant_digestion(Deer.PlantTraits.FORAGE.sasa)
    nut_profile=Deer.plant_digestion(Deer.PlantTraits.FORAGE.acorns)
    @test sasa.digested≈sasa.consumed*Deer.RUMEN.coarse_fermentation*profile.fermentation
    @test nuts.digested≈nuts.consumed*Deer.RUMEN.coarse_fermentation*nut_profile.fermentation
    @test sasa.yield_difference≈sasa.digested*(profile.yield-1)
    @test all(p->p.digested==0,forage.intake[2])
    credit=(sasa.digested*profile.yield+nuts.digested*nut_profile.yield)*Deer.BODY.yield
    @test model.bodies[1].ingested≈credit*Deer.DEER_NUTRITION.yield_multiplier
    @test Deer.deer_ration_energy(animals,forage)≈model.bodies[1].ingested
    @test Deer.acorn_balance(ground.acorns).eaten≈nuts.consumed
end

@testset "Local acorn ageing, mixed falls and both calendar boundaries" begin
    cfg=Deer.ACORN_DECAY
    wet=Deer.ISLAND_WATER.soil_limit
    @test Deer.acorn_age_step(cfg.warm_c,wet)==1
    @test 0<Deer.acorn_age_step(cfg.cold_c,0.)<Deer.acorn_age_step(cfg.cold_c,wet)<1
    @test Deer.acorn_age_step(cfg.warm_c,0.)==cfg.dry_rate
    run,model=small_climate_trial(Deer.browse_metabolism)
    ground=model.forage.ground
    veg=ground.vegetation
    acorns=ground.acorns
    empty!(acorns.patches)
    first_cell,second_cell=veg.land[1:2]
    for k in (first_cell,second_cell)
        acorns.patches[k]=Deer.AcornPatch(annual=Deer.DEER_AUTUMN.crop)
    end
    decay=Deer.AcornDecay(acorns)
    # Synthetic pre-autumn date. Simulate two cells with the same crop.
    acorns.day=veg.day=first(Deer.DEER_AUTUMN.fall_days)-1
    advance!(day)=Deer.prepare_forage_day!(ground,day;acorn_decay=decay)
    advance!(181)
    drop=Deer.DEER_AUTUMN.crop/length(Deer.DEER_AUTUMN.fall_days)
    @test only(decay.falls).quantity==[drop,drop]
    @test only(decay.falls).life[1]!=only(decay.falls).life[2]
    @test all(x->cfg.min_days<=x<=cfg.max_days,only(decay.falls).life)
    advance!(181)
    @test acorns.fallen==2drop && acorns.lost==0
    for day in 182:241
        advance!(day)
    end
    @test Tuple(f.day for f in decay.falls)==Deer.DEER_AUTUMN.fall_days
    @test acorns.fallen≈2Deer.DEER_AUTUMN.crop
    patch=acorns.patches[first_cell]
    quantities=[f.quantity[1] for f in decay.falls]
    lives=[f.life[1] for f in decay.falls]
    ground.world.grass[first_cell]=0.
    Deer.allocate_ground_food!(ground.world,acorns,first_cell,patch.remaining/2)
    Deer.reconcile_acorn_falls!(acorns,decay)
    @test [f.quantity[1] for f in decay.falls]≈quantities./2
    @test [f.life[1] for f in decay.falls]==lives
    @test_throws ArgumentError Deer.AcornDecay(acorns)
    for day in 242:361
        previous=patch.remaining
        advance!(day)
        if day in (271,361)
            @test previous/2<patch.remaining<previous
        end
    end
    @test Deer.acorn_balance(acorns).lost>0
    for fall in decay.falls
        fill!(fall.life,Deer.acorn_age_step(cfg.cold_c,0.))
    end
    advance!(362)
    @test isempty(decay.falls)
    @test Deer.acorn_balance(acorns).remaining==0
end

@testset "Ageing is independent of the weather and animal RNG, including restart" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    ground=model.forage.ground
    decay=Deer.AcornDecay(ground.acorns)
    control,baseline=deepcopy((run,model))
    row=climate_herd_day!(run,model,decay)
    @test isempty(row.falls)
    @test Base.structdiff(row,(;falls=nothing))==climate_herd_day!(control,baseline)
    @test run.trial.island_run.herd.rng==control.trial.island_run.herd.rng
    @test ground.vegetation.rng==baseline.forage.ground.vegetation.rng
    # Synthetic stock to exercise persistence without running half a year.
    Deer.add_acorn_fall!(ground.acorns,decay,run.elapsed)
    mktempdir() do out
        snapshot_climate(out,run,model,decay)
        saved=deserialize(joinpath(out,"day-1.jls"))
        @test saved.acorn_decay.cells==decay.cells
        @test saved.decay_config==Deer.ACORN_DECAY
        @test climate_herd_day!(run,model,decay)==climate_herd_day!(saved.run,saved.model,saved.acorn_decay)
        @test run.trial.island_run.herd.rng==saved.run.trial.island_run.herd.rng
    end
end

@testset "Browse shares the rumen and persists across a restart" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    herd=run.trial.island_run.herd
    forage=model.forage
    forage.sasa[herd.animals.current_cell[1]]=1.
    first_day=climate_herd_day!(run,model)
    for (i,location) in pairs(first_day.locations)
        @test location.ticks==DAY
        @test 0<=location.covered_ticks<=location.snow_ticks<=location.ticks
        @test length(location.diet)==7
        @test location.diet==day_intake(forage,i)
    end
    @test sum(p->p[1].digested,forage.intake)>0
    @test maximum(herd.animals.gut)<=Deer.BODY.gut_limit+eps(Deer.BODY.gut_limit)
    mktempdir() do out
        snapshot_climate(out,run,model)
        saved=deserialize(joinpath(out,"day-1.jls"))
        @test saved.model.forage.ground.world===saved.run.trial.island_run.herd.world
        @test saved.model.forage.digestion==Deer.plant_diet(Deer.PlantTraits.FORAGE)
        @test climate_herd_day!(run,model)==climate_herd_day!(saved.run,saved.model)
        @test herd.rng==saved.run.trial.island_run.herd.rng
        @test keys(forage.patches)==keys(saved.model.forage.patches)
        @test all(k->forage.patches[k].eaten==saved.model.forage.patches[k].eaten,keys(forage.patches))
    end
end

@testset "One release group in every island climate zone" begin
    founders=zone_founders()
    @test keys(ZONE_CENTRES)==Deer.ISLAND_ZONES
    @test length(founders)==length(bank_founders())
    @test allunique(f.point for f in founders)
    for zone in Deer.ISLAND_ZONES
        group=filter(f->f.reach==zone,founders)
        @test length(group)==4 && count(f->f.female,group)==3
    end
    run,model=small_climate_trial(Deer.browse_metabolism)
    mktempdir() do out
        snapshot_climate(out,run,model;layout=:zones)
        source=joinpath(out,"day-0.jls")
        @test deserialize(source).layout==:zones
        @test_throws ErrorException climate_herd(joinpath(out,"mismatch");resume=source,layout=:banks)
    end
end

@testset "All regions get individual checks, including later births" begin
    founders=bank_founders()
    @test length(founders)==24
    for reach in RIVER_REACHES, bank in BANK_SIDES
        group=filter(f->f.reach==reach.name && f.side==bank,founders)
        @test length(group)==4 && count(f->f.female,group)==3
    end
    run,model=small_climate_trial(Deer.browse_metabolism)
    decay=Deer.AcornDecay(model.forage.ground.acorns)
    place_checks=register_herd_sites!(Dict{Int,Deer.FeedingCheck}(),run.life)
    @test place_checks[1]!==place_checks[2]
    @test all(p->isnothing(p.gap) && iszero(p.H),herd_site_observations(run,model,place_checks))
    mktempdir() do out
        snapshot_climate(out,run,model,decay;place_checks,whole_herd=true)
        saved=deserialize(joinpath(out,"day-0.jls"))
        @test saved.whole_herd && issetequal(keys(saved.place_checks),eachindex(run.life))
        @test climate_herd_day!(run,model,decay;place_checks)==
            climate_herd_day!(saved.run,saved.model,saved.acorn_decay;place_checks=saved.place_checks)
        @test herd_site_observations(run,model,place_checks)==
            herd_site_observations(saved.run,saved.model,saved.place_checks)
        @test run.trial.island_run.herd.rng==saved.run.trial.island_run.herd.rng
    end
    original=place_checks[2]
    original.H=.5
    register_herd_sites!(place_checks,1:3)
    @test place_checks[2]===original && place_checks[2].H==.5
    @test isnothing(place_checks[3].place) && place_checks[3].H==0
end

@testset "Feeding site H resumes with its original remembered place" begin
    run,model=small_climate_trial(Deer.browse_metabolism)
    decay=Deer.AcornDecay(model.forage.ground.acorns)
    migration=run.trial.migration
    site=Deer.FeedingPlace(migration.displacement[1],Deer.DEER_PLACE.support_food)
    migration.memory[1].previous[migration.season]=site
    place_checks=Dict(1=>Deer.FeedingCheck(season=migration.season,place=site,H=.5))
    mktempdir() do out
        snapshot_climate(out,run,model,decay;place_checks)
        saved=deserialize(joinpath(out,"day-0.jls"))
        @test saved.search_config==Deer.DEER_PLACE_SEARCH
        @test !saved.whole_herd && collect(keys(saved.place_checks))==[1]
        restored=saved.run.trial.migration
        @test saved.place_checks[1].place===restored.memory[1].previous[restored.season]
        @test Deer.feeding_check!(saved.place_checks,restored,1,false).H==.5
        @test climate_herd_day!(run,model,decay;place_checks)==
            climate_herd_day!(saved.run,saved.model,saved.acorn_decay;place_checks=saved.place_checks)
        @test saved.place_checks[1].H==place_checks[1].H
        @test saved.run.trial.island_run.herd.rng==run.trial.island_run.herd.rng
    end
end
