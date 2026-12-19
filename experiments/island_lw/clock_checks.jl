using Test, Serialization
include("../../src/lw/LW.jl")
const Deer=LW.LWGrazing.DeerHerd
const H=LW.LWGrazing.H

# Synthetic only: a funded pregnancy and the first autumn crop fall due
# together. Never advance the calendar this way on a real checkpoint.
function autumn_fixture()
    side=Deer.ISLAND_TERRAIN.min_side
    _,world=Deer.island_base_world(side,Deer.ISLAND_TERRAIN.seed)
    p=H.center(world,argmax(world.capacity))
    island=Deer.seasonal_herd([p,p],[0,0];side,seed=20261215)
    herd=island.herd
    rut=Deer.configured_deer_rut(herd;does=(1=>0,),stags=(2=>1.,))
    encounters=Deer.configured_deer_encounters(rut;search_H=true)
    run=Deer.breeding_run(;trial=Deer.migration_run(island),rut,encounters,
        seed=20261218,calendar_seed=20261218,growth=true)
    model=Deer.browse_metabolism(run)
    ground=model.forage.ground
    day=first(Deer.DEER_AUTUMN.fall_days)
    run.elapsed=island.pasture.elapsed_days=ground.vegetation.day=ground.acorns.day=day-1
    herd.tick=run.elapsed*Deer.ISLAND_YEAR.seconds
    run.trial.migration.season=Deer.configured_deer_season(day)
    mother=run.life[1]
    mother.due=day
    mother.sire=2
    for _ in 1:Deer.DEER_LIFE.gestation_days-1
        mother.invested+=Deer.deer_gestation_transfer!(model.bodies[1])
    end
    run.paid=mother.invested
    herd.animals.energy[1]=Deer.deer_condition(model.bodies[1])
    Deer.deer_body_balance(run,model)
    (;run,model,acorn_decay=Deer.AcornDecay(ground.acorns),
        place_checks=Dict(i=>Deer.FeedingCheck() for i in eachindex(run.life)))
end

@testset "Island day boundary, first autumn crop and new life" begin
    state=autumn_fixture()
    run,model=state.run,state.model
    day=run.elapsed+1
    herd=run.trial.island_run.herd
    ground=model.forage.ground
    initial_rng=copy(ground.vegetation.rng)
    clock=LW.native_clock()
    options=(;day,acorn_decay=state.acorn_decay,whole_herd=true,place_checks=state.place_checks)
    @test_throws ArgumentError LW.island_day!(run,model;options...,day=day+1)
    @test_throws ArgumentError LW.island_day!(run,model;options...,observe=identity)
    @test_throws ArgumentError LW.island_day!(run,model;options...,clock=merge(clock,(day_us=12_000_000,)))
    bad_night=merge(clock,(phase_boundaries_us=[0,0,0,clock.day_us],))
    @test_throws ArgumentError LW.island_day!(run,model;options...,clock=bad_night)
    @test initial_rng==ground.vegetation.rng && isempty(state.acorn_decay.falls)
    openings=Int[]
    closings=Int[]
    function watch(stamp)
        stamp.opens_day && push!(openings,stamp.world_day)
        stamp.closes_day && push!(closings,stamp.world_day)
        @assert stamp.first_day==(stamp.world_day==day)
        @assert stamp.participant_days==stamp.world_day-day
    end
    report=LW.island_day!(run,model;options...,observe=watch,joined_day=day)
    @test only(state.acorn_decay.falls).day==day
    @test report.acorns.fallen≈sum(p->p.annual,values(ground.acorns.patches))/length(Deer.DEER_AUTUMN.fall_days)>0
    @test only(filter(e->e.kind==:birth,run.events)).day==day
    @test length(run.life)==length(state.place_checks)==length(model.bodies)==3
    @test herd.mother[3]==1 && sum(herd.animals.counts[3,:])==0
    @test_throws ArgumentError LW.island_day!(run,model;options...)
    @test_throws ArgumentError Deer.finish_breeding_day!(run,model)
    # Saving at dusk must not pre-apply tomorrow's sky or repeat day one.
    restored=mktemp() do _,io
        serialize(io,state)
        seekstart(io)
        deserialize(io)
    end
    second=LW.island_day!(run,model;options...,day=day+1,observe=watch,joined_day=day)
    resumed=LW.island_day!(restored.run,restored.model;day=day+1,acorn_decay=restored.acorn_decay,
        place_checks=restored.place_checks,whole_herd=true)
    @test openings==closings==[day,day+1]
    @test second==resumed
    @test second.acorns.fallen==report.acorns.fallen && second.acorns.lost>report.acorns.lost
    @test ground.vegetation.cells==restored.model.forage.ground.vegetation.cells
    @test only(state.acorn_decay.falls).quantity==only(restored.acorn_decay.falls).quantity
    @test herd.rng==restored.run.trial.island_run.herd.rng
    @test count(e->e.kind==:birth,run.events)==1 && length(run.life)==3
    @test herd.animals.counts==restored.run.trial.island_run.herd.animals.counts
    @test sum(herd.animals.counts[3,:])==Deer.ISLAND_YEAR.seconds
end

@testset "A late arrival gets one first-day teaching window" begin
    clock=LW.native_clock()
    joined_us=390clock.day_us
    stamps=[LW.lw_tick_time(clock,joined_us+sec*1_000_000,joined_us)
        for sec in 0:2Deer.ISLAND_YEAR.seconds-1]
    @test [t.world_day for t in stamps if t.opens_day && t.first_day]==[391]
    @test [t.world_day for t in stamps if t.closes_day && t.first_day]==[391]
    @test count(t->t.first_day,stamps)==Deer.ISLAND_YEAR.seconds
    @test all(t->t.now_us==t.world_us-joined_us,stamps)
    @test all(t->t.illumination==LW.AmbientVision.illumination(t.world_us÷1_000_000),stamps)
end
