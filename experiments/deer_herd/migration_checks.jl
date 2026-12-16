using Test, Serialization
include("migration.jl")

@testset "Calendar convention and removal of the teacher" begin
    guide=(summer=(0.,100.),winter=(0.,-100.))
    @test Deer.configured_deer_guide(nothing,0,1)===nothing
    @test Deer.configured_deer_season.((1,90,91,180,181,270,271,360,361))==(1,1,2,2,3,3,4,4,1)
    @test Deer.configured_deer_guide(guide,0,1).target==guide.summer
    @test Deer.configured_deer_guide(guide,180,3).target==guide.winter
    @test Deer.configured_deer_guide(guide,359,4).scale==1
    @test Deer.configured_deer_guide(guide,360,1).scale==.5
    @test Deer.configured_deer_guide(guide,719,4).scale==.5
    @test Deer.configured_deer_guide(guide,720,1)===nothing
end

@testset "Only realised intake builds individual associations" begin
    memory=Deer.SeasonalMemory()
    @test all(isnothing,memory.previous)
    Deer.record_bite!(memory,(10.,10.),0.)
    @test isempty(memory.current)
    Deer.record_bite!(memory,(0.,0.),1.)
    Deer.record_bite!(memory,(20.,0.),3.)
    Deer.record_bite!(memory,(200.,0.),2.)
    @test length(memory.current)==2
    @test memory.current[1].centre==(15.,0.)
    @test all(isnothing,memory.previous)
    for i in 1:30
        Deer.record_bite!(memory,(300. + 100i,0.),.05)
    end
    @test length(memory.current)==Deer.DEER_PLACE.slots
    Deer.finish_season!(memory,1)
    @test isempty(memory.current)
    @test memory.previous[1].food==4.
    @test memory.previous[1].centre==(15.,0.)
    @test Deer.recall_pull(memory.previous[1],(15.,0.))==(0.,0.)
    @test Deer.recall_pull(memory.previous[1],(30.,0.))[1]<0
    @test Deer.recall_pull(memory.previous[2],(30.,0.))==(0.,0.)
end

@testset "Guidance has no activity, flight or reward override" begin
    trial=pair_trial()
    run=trial.island_run
    herd=run.herd
    migration=trial.migration
    a=herd.animals
    a.heading[1]=0.
    obs=Deer.observe(herd,1,nothing,1.)
    ordinary=Deer.plan!(herd,1,obs,0.,0.)
    guided=Deer.plan!(herd,1,obs,0.,0.;migration)
    @test ordinary.state==guided.state==H.SEARCH
    @test guided.heading!=ordinary.heading
    @test all(m->isempty(m.current),migration.memory)
    @test Deer.plan!(herd,1,obs,.5,0.).state==Deer.plan!(herd,1,obs,.5,0.;migration).state
    danger=merge(obs,(direct=true,danger=1.,away=(1.,0.)))
    @test Deer.plan!(herd,1,danger,1.,0.)==Deer.plan!(herd,1,danger,1.,0.;migration)
    @test Deer.plan!(herd,1,danger,1.,0.;migration).state==H.FLEE
    k=a.current_cell[1]
    plan=(state=H.GRAZE,heading=0.,request=Deer.BODY.bite,calling=false)
    herd.ratio[k]=0.
    Deer.execute!(herd,1,plan,run.pasture.map,migration)
    @test isempty(migration.memory[1].current)
    herd.ratio[k]=.25
    Deer.execute!(herd,1,plan,run.pasture.map,migration)
    @test only(migration.memory[1].current).food==Deer.BODY.bite/4
    @test only(migration.memory[1].current).centre==(0.,0.)
    @test isempty(migration.memory[2].current)
end

@testset "No guidance and blank memory replay, then resume over a season boundary" begin
    pasture=Deer.island_pasture(side=512)
    pos=H.center(pasture.world,argmax(pasture.world.capacity))
    baseline=Deer.seasonal_herd([pos],[0];seed=9,side=512,first_day=90)
    trial=Deer.migration_run(deepcopy(baseline))
    @test trial.migration.guide===nothing
    for t in 1:DAY-2
        Deer.step!(baseline)
        Deer.step!(trial)
    end
    clone=trial.island_run
    @test clone.herd.rng==baseline.herd.rng
    @test clone.herd.world.grass==baseline.herd.world.grass
    @test clone.herd.animals.counts==baseline.herd.animals.counts
    @test Deer.position(clone.herd.animals,1)==Deer.position(baseline.herd.animals,1)
    @test all(isnothing,trial.migration.memory[1].previous)
    buffer=IOBuffer()
    serialize(buffer,trial)
    replay=deserialize(seekstart(buffer))
    for t in 1:4
        @test Deer.step!(replay)==Deer.step!(trial)
    end
    @test trial.migration.season==replay.migration.season==2
    @test trial.migration.memory[1].previous[1].food>0
    @test trial.migration.memory[1].previous[1].centre==replay.migration.memory[1].previous[1].centre
    @test trial.migration.displacement==replay.migration.displacement
    @test trial.island_run.herd.rng==replay.island_run.herd.rng
end
