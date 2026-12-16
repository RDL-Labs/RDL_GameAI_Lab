using Test, Serialization
include("rut.jl")

@testset "Doe emission relative to her own onset" begin
    day=Deer.ISLAND_YEAR.seconds
    onset=3day
    offsets=(-2day-1,-2day,-day,-1,0,day,day+day÷2,2day)
    @test Deer.configured_deer_emission.(offsets.+onset,onset)==(0.,.2,.5,.5,1.,1.,.5,0.)
end

@testset "Local anonymous traces and individual adaptation" begin
    cfg=Deer.DEER_SCENT
    marks=Deer.RutMarks()
    point=(cfg.radius/2,0.)
    origin=(0.,0.)
    Deer.leave_rut_mark!(marks,point,0.,0)
    @test isempty(marks)
    Deer.leave_rut_mark!(marks,point,1.,0)
    Deer.leave_rut_mark!(marks,point,.5,10)
    @test only(values(marks))==Deer.RutMark(point,1.,0)
    nose=Deer.RutNose()
    cue=Deer.smell_rut!(nose,marks,origin,1.,0)
    @test cue==Deer.RutCue(.5,(1.,0.))
    @test Deer.smell_rut!(nose,marks,origin,.5,0).signal==.25
    @test Deer.smell_rut!(nose,marks,origin,1.,0;bearings=false)==Deer.RutCue(.5,origin)
    @test Deer.smell_rut!(nose,marks,origin,1.,cfg.lifetime÷2).signal==.25
    @test Deer.smell_rut!(nose,marks,origin,1.,cfg.lifetime)==Deer.NO_RUT_CUE
    @test Deer.smell_rut!(nose,marks,origin,1.,-1)==Deer.NO_RUT_CUE
    opposite=(-point[1],0.)
    @test Deer.smell_rut!(nose,marks,opposite,1.,0)==Deer.NO_RUT_CUE
    @test Deer.smell_rut!(nose,marks,point,1.,0)==Deer.NO_RUT_CUE
    other=Deer.RutNose()
    for fraction in (0.,.5,1.)
        tick=Int(fraction*cfg.recovery)
        fresh=Deer.smell_rut!(other,marks,origin,1.,tick).signal
        @test Deer.smell_rut!(nose,marks,origin,1.,tick).signal≈fraction*fresh
    end
    Deer.leave_rut_mark!(marks,opposite,1.,0)
    @test Deer.smell_rut!(other,marks,origin,1.,0)==Deer.RutCue(.5,origin)
end

@testset "Shared ground sampled before deposit and ordinary activity selection" begin
    herd=Deer.build(deer_scene(RUT_TRIAL.side),[(-60.,0.),(-64.,0.)],[0,0];seed=first(SEEDS))
    @test_throws ArgumentError Deer.configured_deer_rut(herd;does=(1=>0,),stags=(1=>1.,))
    @test_throws ArgumentError Deer.configured_deer_rut(herd;stags=(2=>1.1,))
    @test_throws ArgumentError Deer.configured_deer_rut(herd;does=(3=>0,))
    rut=Deer.configured_deer_rut(herd;does=(1=>0,),stags=(2=>1.,))
    Deer.sense_rut!(rut,herd)
    @test rut.noses[2].cue==Deer.NO_RUT_CUE
    @test length(rut.marks)==1
    herd.alive[1]=false
    herd.tick=Deer.DEER_SCENT.interval
    Deer.sense_rut!(rut,herd)
    @test rut.noses[2].cue.signal>0
    @test only(values(rut.marks)).tick==0
    herd.tick=Deer.DEER_SCENT.lifetime
    Deer.sense_rut!(rut,herd)
    @test isempty(rut.marks)
    @test rut.noses[2].cue==Deer.NO_RUT_CUE
    herd.animals.heading[2]=0.
    herd.tick=0
    obs=Deer.observe(herd,2,nothing,1.)
    cue=Deer.RutCue(1.,(0.,1.))
    base=Deer.plan!(deepcopy(herd),2,obs,0.,0.)
    guided=Deer.plan!(deepcopy(herd),2,obs,0.,0.;rut_cue=cue)
    @test base.state==guided.state==H.SEARCH
    @test guided.heading!=base.heading
    threat=merge(obs,(direct=true,danger=1.,away=(1.,0.)))
    escape=Deer.plan!(deepcopy(herd),2,threat,.99,0.)
    @test escape.state==H.FLEE
    @test escape==Deer.plan!(deepcopy(herd),2,threat,.99,0.;rut_cue=cue)
end

@testset "Remember a rising signal along the animal's displacement" begin
    cfg=Deer.DEER_SCENT_TIME
    for direction in ((1.,0.),(-1.,0.),(0.,1.),(0.,-1.))
        nose=Deer.RutNose()
        @test Deer.rut_trend!(nose,(0.,0.),.4,0)==(0.,0.)
        @test Deer.rut_trend!(nose,direction,.6,cfg.sample-1)==(0.,0.)
        @test nose.sample.level==.4
        rise=Deer.rut_trend!(nose,direction,.6,cfg.sample)
        @test sum(rise.*direction)>0
        @test Deer.rut_trend!(nose,direction,.6,cfg.sample)==rise
        dip=Deer.rut_trend!(nose,2 .* direction,.4,2cfg.sample)
        @test 0<sum(dip.*direction)<sum(rise.*direction)
        turn=Deer.rut_trend!(nose,direction,.8,3cfg.sample)
        @test sum(turn.*direction)<0
        flat=Deer.rut_trend!(nose,direction,.8,4cfg.sample)
        @test hypot(flat...)<hypot(turn...)
        @test Deer.rut_trend!(nose,direction,.8,4cfg.sample+cfg.span)==(0.,0.)
        @test Deer.rut_trend!(nose,direction,.9,5cfg.sample+cfg.span)==(0.,0.)
        @test Deer.rut_trend!(nose,direction,0.,6cfg.sample+cfg.span)==(0.,0.)
        @test nose.sample===nothing
    end
end

@testset "Temporal steering is local and independent of habituation and drive" begin
    cfg=Deer.DEER_SCENT_TIME
    origin=(0.,0.)
    marks=Deer.RutMarks()
    Deer.leave_rut_mark!(marks,(4.,0.),1.,0)
    nose=Deer.RutNose()
    other=Deer.RutNose()
    first_cue=Deer.smell_rut!(nose,marks,origin,1.,0;temporal=true)
    @test first_cue==Deer.smell_rut!(other,marks,origin,1.,0)
    cue=Deer.smell_rut!(nose,marks,(1.,1.),.5,cfg.sample;temporal=true)
    spatial=Deer.smell_rut!(other,marks,(1.,1.),.5,cfg.sample)
    @test cue.signal==spatial.signal
    @test cue.direction[2]>spatial.direction[2]
    @test hypot(cue.direction...)<=1+eps()
    @test other.sample===nothing
    @test nose.sample.level>first_cue.signal
    adapted=Deer.smell_rut!(nose,marks,(2.,0.),.5,2cfg.sample;temporal=true)
    @test adapted==Deer.NO_RUT_CUE
    @test nose.sample.level>first_cue.signal
    @test Deer.smell_rut!(nose,marks,(20.,0.),1.,2cfg.sample+1;temporal=true)==Deer.NO_RUT_CUE
    @test nose.sample===nothing
    Deer.smell_rut!(nose,marks,origin,1.,3cfg.sample;temporal=true)
    @test nose.sample.trend==(0.,0.)
    @test Deer.smell_rut!(nose,marks,origin,1.,4cfg.sample;temporal=true,bearings=false).direction==(0.,0.)
    @test nose.sample===nothing
end

@testset "No drive, frozen trail and resume" begin
    initial=crossing(first(SEEDS),1)
    control=deepcopy(initial.herd)
    passive=deepcopy(initial.herd)
    inactive=replay_scent(initial,:renewed)
    inactive.drives[RUT_TRIAL.stag]=0.
    active=deepcopy(initial.herd)
    trail=replay_scent(initial,:trail;temporal=true)
    @test Deer.configured_deer_rut(active).temporal
    @test !Deer.configured_deer_rut(active;bearings=false).temporal
    for _ in 1:200
        Deer.step!(control)
        Deer.step!(passive;rut=inactive)
        Deer.step!(active;rut=trail)
    end
    @test all(key->isequal(getfield(control.animals,key),getfield(passive.animals,key)),fieldnames(H.Animals))
    @test control.world.grass==passive.world.grass
    @test active.rng==control.rng==passive.rng
    @test trail.marks==initial.rut.marks
    @test trail.marks!==initial.rut.marks
    @test trail.noses[RUT_TRIAL.stag].sample!==nothing
    buffer=IOBuffer()
    serialize(buffer,(active,trail))
    restored,scent=deserialize(seekstart(buffer))
    for _ in 1:200
        Deer.step!(active;rut=trail)
        Deer.step!(restored;rut=scent)
    end
    @test all(key->isequal(getfield(active.animals,key),getfield(restored.animals,key)),fieldnames(H.Animals))
    @test active.world.grass==restored.world.grass
    @test active.rng==restored.rng
    @test trail.marks==scent.marks
    @test getfield.(trail.noses,:inspected)==getfield.(scent.noses,:inspected)
    @test getfield.(trail.noses,:cue)==getfield.(scent.noses,:cue)
    @test getfield.(trail.noses,:sample)==getfield.(scent.noses,:sample)
end
