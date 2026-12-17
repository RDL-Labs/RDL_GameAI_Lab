using Test
include("breeding.jl")
const Nutrients=Deer.Macronutrients

@testset "Rumen credit, tissue floor and activity" begin
    body=Nutrients.MacroBody()
    @test Deer.deer_condition(body)==Deer.BODY.energy_limit
    @test Deer.deer_condition(Nutrients.MacroBody(fat=0.))<Deer.deer_condition(body)
    cfg=Deer.DEER_NUTRITION
    @test cfg.fast+cfg.amino+cfg.fat≈1
    @test cfg.yield_multiplier==1.03
    for cost in (Deer.BODY.quiet_cost,Deer.BODY.walk_cost,
                 Deer.BODY.flee_cost*H.RABBIT_TERRAIN.water_cost_multiplier)
        control=Nutrients.MacroBody()
        Deer.feed_deer_body!(control,Deer.BODY.bite)
        @test control.ingested≈Deer.BODY.bite*3.09
        Deer.advance_deer_body!(control,cost,1.1,false)
        @test iszero(sum(control.gut))
        @test control.spent-control.repaired*Deer.DEER_MACRO.repair_energy_cost≈cost*1.1
    end
    empty_fuel=Nutrients.MacroBody(sugar=0.,amino=0.,fat=0.,tissue=Deer.DEER_MACRO.tissue_minimum+1.)
    @test empty_fuel.alive && iszero(Deer.deer_condition(empty_fuel))
    Deer.advance_deer_body!(empty_fuel,Deer.BODY.walk_cost,1.,false)
    @test empty_fuel.alive && empty_fuel.tissue_used>0
    for _ in 1:DAY
        Deer.advance_deer_body!(empty_fuel,Deer.BODY.walk_cost,1.,false)
        empty_fuel.alive || break
    end
    @test !empty_fuel.alive && empty_fuel.tissue==Deer.DEER_MACRO.tissue_minimum
end

@testset "Pregnancy transfer, death and birth, no extra pool" begin
    run=breeding_state(:family;growth=true)
    herd=run.trial.island_run.herd
    metabolism=Deer.deer_metabolism(run)
    cfg=Deer.DEER_LIFE
    for i in 1:2
        run.life[i].sire=4
        run.life[i].due=cfg.gestation_days
    end
    # Fixture: track an already depleted second mother on the same ledger.
    mother=metabolism.bodies[2]
    before=Nutrients.nutrient_energy(mother)
    mother.tissue=Deer.DEER_MACRO.tissue_minimum+.01
    mother.sugar=mother.fat=mother.amino=0.
    mother.spent=before-Nutrients.nutrient_energy(mother)
    for day in 1:cfg.gestation_days
        herd.tick=day*DAY
        Deer.finish_deer_day!(run,metabolism)
        Deer.deer_body_balance(run,metabolism)
    end
    @test !herd.alive[2] && !mother.alive && run.lost≈.01
    @test run.delivered≈cfg.daily_cost*cfg.gestation_days
    @test length(metabolism.bodies)==5 && herd.mother[5]==1
    @test Nutrients.nutrient_energy(metabolism.bodies[5])≈run.delivered
    Deer.step!(run;metabolism,flight_mode=:sync,stag_drive_active=false)
    @test herd.alive[5] && !herd.alive[2]
    Deer.deer_body_balance(run,metabolism)
end

@testset "Resume with the same body, days, actions and random state" begin
    mktempdir() do root
        prior=joinpath(root,"prior")
        resumed=joinpath(root,"resumed")
        comparison=:seasonal_macro
        run_breeding(prior;days=1,comparison,checkpoint=true)
        @test_throws ErrorException run_breeding(joinpath(root,"bad");days=2,comparison=:seasonal_growth,resume=prior)
        run_breeding(resumed;days=2,comparison,checkpoint=true,resume=prior)
        direct=breeding_state(:family;growth=true)
        metabolism=Deer.deer_metabolism(direct)
        frames=IOBuffer()
        rows=readlines(joinpath(resumed,"days.jsonl"))
        for day in 1:2
            actual=breeding_day!(direct,frames;seasonal=true,metabolism)
            row=JSON3.read(rows[day])
            @test row.energy==actual.energy
            @test row.bodies==JSON3.read(JSON3.write(actual.bodies))
        end
        saved=deserialize(joinpath(resumed,"state.jls"))
        @test read(joinpath(resumed,"family.bin"))==take!(frames)
        @test saved.run.trial.island_run.herd.rng==direct.trial.island_run.herd.rng
        @test saved.run.rng==direct.rng && saved.run.calendar_rng==direct.calendar_rng
        @test all(f->getfield.(saved.metabolism.bodies,f)==getfield.(metabolism.bodies,f),
                  fieldnames(Nutrients.MacroBody))
        @test island_stag_balance(saved.run)==island_stag_balance(direct)
    end
end
