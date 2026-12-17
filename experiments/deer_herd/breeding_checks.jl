using Test
include("breeding.jl")

# Isolated physiology tests advance the day boundary only. The experiment
# itself runs all ticks and never manufactures an encounter or pregnancy.
function settle_test_day!(run)
    run.trial.island_run.herd.tick=(run.elapsed+1)*DAY
    Deer.finish_deer_day!(run)
end

@testset "Deer contact, seasonal window and conception" begin
    run=breeding_state(:patrol)
    herd=run.trial.island_run.herd
    cfg=Deer.DEER_LIFE
    @test isempty(run.receptive) && all(iszero,herd.mother)
    @test sort([p.day for p in first(run.events).peaks])==211:240
    @test run.encounters.drives===run.rut.drives
    @test Deer.deer_conception_chance(100.,0)==0
    @test Deer.deer_conception_chance(cfg.energy_low,DAY)==0
    @test Deer.deer_conception_chance(cfg.energy_full,cfg.half_contact_seconds)≈cfg.max_chance/2
    @test 0<Deer.deer_conception_chance(50.,DAY)<Deer.deer_conception_chance(75.,DAY)<1
    run.elapsed=210
    Deer.prepare_deer_day!(run)
    i=only(run.receptive)
    j=first(STAGS)
    a=herd.animals
    rng=copy(herd.rng)
    Deer.sample_deer_contacts!(run)
    @test isempty(run.life[i].contacts)
    Deer.finish_deer_peak!(run,i)
    @test run.life[i].due==0 && last(run.events).chance==0
    a.x[j],a.z[j]=Deer.position(a,i)
    herd.gaze[j]=0.
    a.current_cell[j]=a.current_cell[i]
    k=a.current_cell[i]
    terrain=herd.world.material[k]
    herd.world.material[k]=H.WATER
    Deer.sample_deer_contacts!(run)
    @test isempty(run.life[i].contacts)
    herd.world.material[k]=terrain
    herd.mother[j]=i
    Deer.sample_deer_contacts!(run)
    @test isempty(run.life[i].contacts)
    herd.mother[j]=0
    herd.alive[j]=false
    Deer.sample_deer_contacts!(run)
    @test isempty(run.life[i].contacts)
    herd.alive[j]=true
    Deer.sample_deer_contacts!(run)
    @test run.life[i].contacts==Dict(j=>cfg.sample_seconds)
    a.energy[i]=cfg.energy_low
    Deer.finish_deer_peak!(run,i)
    @test run.life[i].due==0 && isempty(run.life[i].contacts)
    @test herd.rng==rng
    # The same restrictions apply even with only one known common parent.
    herd.mother[i]=herd.mother[j]=first(id for id in 1:30 if id!=i)
    @test Deer.deer_close_kin(run,i,j)
    herd.mother[i]=herd.mother[j]=0
    run.life[i].father=run.life[j].father=last(STAGS)
    @test Deer.deer_close_kin(run,i,j)
    # The peak window stays in autumn even after the number of does grows.
    rut=Deer.configured_deer_rut(herd;does=Tuple(id=>0 for id in eachindex(herd.alive)))
    @test_throws ArgumentError Deer.configured_deer_staggered_rut!(rut,0,Xoshiro(1);window=0)
    Deer.configured_deer_staggered_rut!(rut,0,Xoshiro(1);window=Deer.DEER_BREEDING_CALENDAR.window_days)
    @test extrema([1+t÷DAY for t in rut.starts])==(211,240)
    @test length(unique(rut.starts))==30
end

@testset "Settlement, newborn roster and maturation" begin
    run=breeding_state(:family)
    herd=run.trial.island_run.herd
    a=herd.animals
    Deer.enable_contact_calls!(herd,[.1,.2,.3,.4])
    cfg=Deer.DEER_LIFE
    for i in 1:3
        run.life[i].due=cfg.gestation_days
        run.life[i].sire=4
    end
    energy=copy(a.energy)
    settle_test_day!(run)
    @test run.paid≈3cfg.daily_cost
    @test_throws ArgumentError Deer.finish_deer_day!(run)
    herd.alive[2]=false
    a.energy[3]=cfg.daily_cost/2
    settle_test_day!(run)
    @test !herd.alive[3] && a.energy[3]==0
    @test run.lost≈2.5cfg.daily_cost && run.life[2].due==run.life[3].due==0
    @test count(e->e.kind==:loss,run.events)==2
    while run.elapsed<cfg.gestation_days-1
        settle_test_day!(run)
    end
    @test length(run.life)==4
    k=a.current_cell[1]
    terrain=herd.world.material[k]
    herd.world.material[k]=H.WATER
    settle_test_day!(run)
    @test length(run.life)==4 && run.life[1].invested≈cfg.daily_cost*cfg.gestation_days
    payment=run.paid
    herd.world.material[k]=terrain
    settle_test_day!(run)
    @test run.paid==payment && run.paid≈run.lost+run.delivered
    @test count(e->e.kind==:birth,run.events)==1
    @test all(name->size(getfield(a,name),1)==5,fieldnames(typeof(a)))
    @test length(run.life)==5 && herd.alive[5] && herd.mother[5]==1 && run.life[5].father==4
    @test run.life[1].due==0 && run.life[1].invested==0
    @test a.energy[5]≈run.delivered && a.energy[1]+a.energy[5]≈energy[1]
    @test Deer.position(a,5)==Deer.position(a,1) && all(iszero,a.counts[5,:])
    @test only(herd.attention[1].young).child==5 && herd.calls.familiar[5]==herd.calls.timbre[1]
    @test run.rut.starts[5]===nothing && run.rut.drives[5]==0 && !run.encounters.does[5]
    @test isempty(run.encounters.observers[5].places) && isempty(run.trial.migration.memory[5].current)
    @test Deer.deer_close_kin(run,1,5) && Deer.deer_close_kin(run,5,4)
    @test !Deer.deer_close_kin(run,1,4)
    @test length(Deer.step!(run;flight_mode=:sync))==5
    @test sum(a.counts[5,:])==1
    @test length(herd.rumens)==length(run.rut.noses)==length(herd.calls.emitted)==5
    while run.elapsed<run.life[5].born+cfg.maturity_days-1
        settle_test_day!(run)
    end
    @test !Deer.deer_mature(run.life[5],run.elapsed)
    settle_test_day!(run)
    @test Deer.deer_mature(run.life[5],run.elapsed)
    @test run.encounters.does[5]==run.life[5].female
    @test (run.rut.drives[5]>0)==!run.life[5].female
    @test herd.mother[5]==1 && isempty(herd.attention[1].young) && herd.calls.familiar[5]===nothing
end
