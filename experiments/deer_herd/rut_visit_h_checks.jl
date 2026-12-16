using Test, Serialization
include("rut_visit_h.jl")

# Stag at -64, first sighting six units to the east in its relative frame.
# No simulated doe is present unless explicitly turned on.
function visit_probe()
    herd=Deer.build(deer_scene(RUT_TRIAL.side),[(-58.,0.),(-64.,0.)],[0,0];seed=first(SEEDS))
    herd.gaze[2]=0.
    herd.alive[1]=false
    herd.animals.state[2]=H.REST
    rut=Deer.configured_deer_rut(herd;does=(1=>0,),stags=(2=>1.,))
    encounters=Deer.configured_deer_encounters(rut;search_H=true)
    history=encounters.observers[2]
    history.displacement=(6.,0.)
    Deer.record_encounter!(history,0)
    history.displacement=(0.,0.)
    herd.tick=Deer.DEER_ENCOUNTER.apart
    herd,encounters,history
end

function scan!(herd,encounters;light=1.,advance=true)
    obs=Deer.observe(herd,2,nothing,light;doe_cues=encounters.does)
    history=encounters.observers[2]
    Deer.check_encounter_places!(history,herd,2,obs,light)
    Deer.encounter_cue!(encounters,2,obs.doe_seen,herd.tick,nothing;nearby=obs.nearby>0)
    advance && (herd.tick+=1)
end

@testset "No negative evidence in darkness, behind cover or from an unidentified deer" begin
    herd,encounters,history=visit_probe()
    trial=only(history.places).check
    n=Deer.DEER_VISIT_CHECK.samples
    for _ in 1:n
        scan!(herd,encounters;light=0.)
    end
    @test trial.status==:checking && trial.samples==0
    push!(herd.world.obstacles,H.RDLMigrationProbe.Circle(-61.,0.,.5))
    for _ in 1:n
        scan!(herd,encounters)
    end
    @test trial.samples==0 && trial.H==0
    pop!(herd.world.obstacles)
    herd.alive[1]=true
    herd.animals.x[1]=-54.
    for _ in 1:n
        scan!(herd,encounters)
    end
    @test trial.samples==0 && trial.H==0
    herd.alive[1]=false
    scan!(herd,encounters;advance=false)
    scan!(herd,encounters)
    @test trial.samples==1
    history.displacement=(-4.,0.)
    scan!(herd,encounters)
    @test trial.status==:interrupted && trial.H==0
end

@testset "Frozen forecast, one miss per visit, release by local evidence only" begin
    herd,encounters,history=visit_probe()
    place=only(history.places)
    trial=place.check
    n=Deer.DEER_VISIT_CHECK.samples
    for _ in 1:n-1
        scan!(herd,encounters)
    end
    @test trial.expected==.5 && trial.H==0
    buf=IOBuffer()
    serialize(buf,(herd,encounters))
    copy_herd,copy_encounters=deserialize(seekstart(buf))
    scan!(copy_herd,copy_encounters)
    @test only(copy_encounters.observers[2].places).check.H==.5
    scan!(herd,encounters)
    @test trial.H==.5 && trial.misses==1 && trial.status==:missed
    @test Deer.encounter_expectation(place,true)≈1/3
    @test Deer.encounter_expectation(place,false)==.5
    for _ in 1:2Deer.DEER_ENCOUNTER.apart
        scan!(herd,encounters)
    end
    @test trial.H==.5 && trial.misses==1 && place.episodes==1
    history.displacement=(-6.,0.)
    scan!(herd,encounters)
    herd.tick+=Deer.DEER_ENCOUNTER.apart
    history.displacement=(0.,0.)
    for _ in 1:n
        scan!(herd,encounters)
    end
    @test trial.expected≈1/3 && trial.H≈.5+1/3 && trial.misses==2
    herd.alive[1]=true
    history.displacement=(-30.,0.)
    scan!(herd,encounters)
    @test length(history.places)==2 && trial.H>0
    herd.tick+=Deer.DEER_ENCOUNTER.apart
    history.displacement=(0.,0.)
    scan!(herd,encounters)
    @test trial.H==0 && trial.status==:confirmed
    @test place.episodes==2 && trial.misses==2
end

@testset "Strong association, alternative recall and widening without a target oracle" begin
    herd,encounters,history=visit_probe()
    place=only(history.places)
    Deer.record_encounter!(history,herd.tick)
    herd.tick+=Deer.DEER_ENCOUNTER.apart
    for _ in 1:Deer.DEER_VISIT_CHECK.samples
        scan!(herd,encounters)
    end
    @test place.check.H≈2/3
    recall(;nearby=false)=Deer.encounter_recall!(history,herd.tick,1.,true;search_H=true,nearby)
    @test recall().direction[1]<0
    @test recall(;nearby=true)==Deer.NO_RUT_CUE
    history.displacement=(-32.,0.)
    herd.tick+=1 # positive recovery after leaving the just-visited place
    @test recall().direction[1]>0
    place.check.H=Deer.DEER_VISIT_CHECK.full_H
    @test recall().direction[1]<0
    history.displacement=(-80.,0.)
    herd.tick+=DAY
    Deer.record_encounter!(history,herd.tick)
    history.displacement=(-32.,0.)
    herd.tick+=DAY
    @test Deer.encounter_recall!(history,herd.tick,1.,true).direction[1]>0
    @test recall().direction[1]<0
    @test last(history.places).check.H==0
end

@testset "Only fresh empty observations renew the outward gradient" begin
    herd,encounters,history=visit_probe()
    place=only(history.places)
    for _ in 1:Deer.DEER_VISIT_CHECK.samples
        scan!(herd,encounters)
    end
    t=place.check.missed_at
    cue(tick;fade_expansion=true)=Deer.encounter_recall!(history,tick,1.,true;
        search_H=true,fade_expansion)
    initial=cue(t)
    @test initial.signal>0 && initial.direction[1]<0
    @test initial==cue(t;fade_expansion=false)
    @test cue(t+DAY÷2).signal≈initial.signal/2
    @test cue(t+DAY)==Deer.NO_RUT_CUE
    @test cue(t+DAY;fade_expansion=false)==initial
    @test place.check.missed_at==t && place.check.H==.5
    @test Deer.encounter_expectation(place,true)≈1/3
    history.displacement=(-32.,0.)
    @test cue(t+2DAY).signal≈Deer.DEER_ENCOUNTER.strength/3
end
