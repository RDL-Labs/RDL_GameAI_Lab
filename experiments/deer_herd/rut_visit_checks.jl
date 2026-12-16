using Test, Serialization
include("rut_visit.jl")

function pair_trial(gap=6.)
    herd=Deer.build(deer_scene(RUT_TRIAL.side),[(-64. + gap,0.),(-64.,0.)],[0,0];seed=first(SEEDS))
    herd.gaze[2]=0.
    rut=Deer.configured_deer_rut(herd;does=(1=>0,),stags=(2=>1.,))
    herd,rut,Deer.configured_deer_encounters(rut)
end

@testset "Visible detailed encounters only, independent of scent" begin
    herd,rut,encounters=pair_trial()
    observed(light)=Deer.observe(herd,2,nothing,light;doe_cues=encounters.does)
    @test !hasproperty(Deer.observe(herd,2,nothing,1.),:doe_seen)
    @test observed(1.).doe_seen
    @test observed(0.).nearby==1 && !observed(0.).doe_seen
    @test !Deer.observe(herd,2,nothing,1.;doe_cues=falses(2)).doe_seen
    herd.gaze[2]=pi
    @test !observed(1.).doe_seen
    herd.gaze[2]=0.
    herd.alive[1]=false
    @test !observed(1.).doe_seen
    herd.alive[1]=true
    push!(herd.world.obstacles,H.RDLMigrationProbe.Circle(-61.,0.,.5))
    @test !observed(1.).doe_seen
    Deer.step!(herd;rut,encounters)
    @test isempty(encounters.observers[2].places)
    @test !isempty(rut.marks)
    other=Deer.build(deer_scene(RUT_TRIAL.side),[(-64.,0.)],[0];seed=1)
    @test_throws DimensionMismatch Deer.step!(other;encounters)
end

@testset "Only realised movement locates a new sighting" begin
    herd,_,encounters=pair_trial()
    history=encounters.observers[2]
    walk=(request=0.,state=H.SEARCH,heading=0.,calling=false)
    Deer.execute!(herd,2,walk,nothing,nothing,encounters)
    offset=history.displacement
    @test herd.moved[2] && offset[1]≈Deer.BODY.walk_speed
    @test Deer.step!(herd;encounters)[2].doe_seen
    @test only(history.places).centre==offset
    before=history.displacement
    push!(herd.world.obstacles,H.RDLMigrationProbe.Circle(herd.animals.x[2]+Deer.BODY.walk_speed,
        herd.animals.z[2],.1))
    Deer.execute!(herd,2,walk,nothing,nothing,encounters)
    @test !herd.moved[2] && history.displacement==before
end

@testset "One encounter per episode, bounded individual places, no empty-place reinforcement" begin
    cfg=Deer.DEER_ENCOUNTER
    history=Deer.EncounterHistory()
    history.displacement=(2.,3.)
    recall(tick)=Deer.encounter_recall!(history,tick,1.,true)
    @test recall(0)==Deer.NO_RUT_CUE
    Deer.record_encounter!(history,0)
    Deer.record_encounter!(history,cfg.apart-1)
    place=only(history.places)
    @test place.episodes==1 && place.centre==(2.,3.)
    history.displacement=(2. + 2cfg.radius,3.)
    half=recall(history.last_seen+DAY÷2)
    full=recall(history.last_seen+DAY)
    @test full.signal≈cfg.strength/2 && full.direction==(-1.,0.)
    @test 2half.signal≈full.signal
    history.displacement=(2. + cfg.radius,3.)
    @test recall(2DAY)==Deer.NO_RUT_CUE
    @test place.episodes==1 && place.visited==2DAY
    history.displacement=(2. + 2cfg.radius,3.)
    @test recall(2DAY+1).signal<half.signal
    # Reaching the place only cools the pull. Seeing another doe there
    # changes support and pools the observer's new estimated position.
    history.displacement=(4.,3.)
    Deer.record_encounter!(history,2DAY+1)
    @test only(history.places).centre==(3.,3.)
    history.displacement=(40.,3.)
    @test recall(3DAY+1).signal>full.signal
    for j in 1:cfg.slots+1
        history.displacement=(3. + 2j*cfg.radius,3.)
        Deer.record_encounter!(history,4DAY+j*cfg.apart)
    end
    @test length(history.places)==cfg.slots
    @test first(history.places)===place && place.episodes==2
    @test any(p->p.centre==history.displacement,history.places)
end

@testset "One cue and one RNG budget, no steering in learn-only mode" begin
    herd,rut,encounters=pair_trial()
    control=deepcopy(herd)
    encounters.recall=false
    for _ in 1:Deer.CHOICE.interval
        Deer.step!(herd;encounters)
        Deer.step!(control)
    end
    @test all(k->isequal(getfield(herd.animals,k),getfield(control.animals,k)),fieldnames(H.Animals))
    @test herd.world.grass==control.world.grass && herd.rng==control.rng
    @test isempty(encounters.observers[1].places)
    history=encounters.observers[2]
    @test only(history.places).episodes==1
    @test only(history.places).centre==(0.,0.)
    history.displacement=(32.,0.)
    t=history.last_seen+DAY
    @test Deer.encounter_cue!(encounters,2,false,t,nothing)===nothing
    encounters.recall=true
    cue=Deer.encounter_cue!(encounters,2,false,t,nothing)
    @test Deer.encounter_cue!(encounters,2,false,t,cue)==cue
    opposite=Deer.RutCue(cue.signal,(1.,0.))
    @test Deer.encounter_cue!(encounters,2,false,t,opposite)==Deer.RutCue(cue.signal,(0.,0.))
    @test Deer.encounter_cue!(encounters,2,true,t,opposite)==opposite
    @test length(history.places)==2
end

@testset "Day boundary, saved encounter state and paired replays" begin
    initial=visit_morning(first(SEEDS))
    buf=IOBuffer()
    serialize(buf,initial)
    restored=deserialize(seekstart(buf))
    @test restored.encounters.drives===restored.rut.drives
    @test restored.info==initial.info
    @test restored.herd.tick==DAY
    original,rng=revisit(initial,:both)
    replay,resumed_rng=revisit(restored,:both)
    @test original==replay && rng==resumed_rng
    vacant,vacant_rng=revisit(restored,:empty_memory)
    @test vacant_rng==rng && vacant.first_sight===nothing && vacant.support==1
    @test restored.herd.tick==DAY && isempty(restored.rut.marks)
    @test !restored.encounters.recall
end
