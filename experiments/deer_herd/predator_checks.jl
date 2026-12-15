using Test
include("predator_day8.jl")

@testset "Adults remain in the herd but outside the predator roster" begin
    h=family(CASE.seed)
    point=(-8.,28.)
    model=configured_deer_predator(h,YOUNG,point,0.,CASE.seed)
    @test model.alive!==h.alive && all(h.alive)
    @test Tuple(findall(model.alive))==YOUNG
    # B is directly in the path of a contact segment. Even an incidental
    # collision with B must not roll a capture or consume an attempt.
    p=model.predator.body
    p.state=Deer.P.ATTACK
    p.target=first(YOUNG)
    p.timer=3
    LWGrazing.configured_wildlife_predator_advance!(model,0)
    @test (p.x,p.z)==START[2]
    @test p.state==Deer.P.ATTACK && p.captures==p.misses==0
    @test all(h.alive) && isempty(model.predator.events)

    h=family(CASE.seed)
    empty_roster=configured_deer_predator(h,(),point,0.,CASE.seed)
    r=configured_deer_encounter!(h,empty_roster)
    @test r.target==0 && r.victim==0
    @test r.observations[2].direct || r.observations[5].direct
    @test all(h.alive)

    h=family(CASE.seed)
    model=configured_deer_predator(h,YOUNG,point,0.,CASE.seed)
    h.alive[5]=false
    r=configured_deer_encounter!(h,model)
    @test !model.alive[5] && r.target!=5 && r.observations[5]===nothing
    @test all(h.alive[1:4])
end

@testset "Silhouette changes apparent size only across an open line of sight" begin
    h=family(CASE.seed)
    far=disturbance(0)
    near=(START[1].+far)./2
    h.gaze[1]=pi
    @test !Deer.observe(h,1,far,0.).direct
    enlarged=Deer.observe(h,1,far,0.;silhouette_scale=2.)
    ordinary=Deer.observe(h,1,near,0.)
    @test enlarged.direct && ordinary.direct
    @test enlarged.danger==ordinary.danger && enlarged.away==ordinary.away
    @test enlarged.danger>Deer.observe(h,1,far,1.).danger
    @test_throws ArgumentError Deer.step!(h;stimulus=far,silhouette_scale=0.)
    @test h.tick==0
    h.gaze[1]=0.
    @test !Deer.observe(h,1,far,0.;silhouette_scale=2.).direct
    h.gaze[1]=pi
    push!(h.world.obstacles,H.RDLMigrationProbe.Circle(-14.,26.,.5))
    hidden=Deer.observe(h,1,far,0.;silhouette_scale=2.)
    @test !hidden.direct && hidden.danger==0 && hidden.away==(0.,0.)
end

@testset "All ages eligible, no privileged target cue" begin
    h=family(CASE.seed)
    point=(-8.,28.)
    all_ages=configured_deer_predator(h,eachindex(START),point,0.,CASE.seed;silhouette_scale=2.)
    @test all(all_ages.alive) && all_ages.alive!==h.alive
    other=family(CASE.seed)
    young_only=configured_deer_predator(other,YOUNG,point,0.,CASE.seed;silhouette_scale=2.)
    full=configured_deer_encounter!(h,all_ages)
    young=configured_deer_encounter!(other,young_only)
    @test full.target==2 && young.target!=2
    @test full.observations==young.observations
    @test h.animals.state==other.animals.state
    @test rand(copy(h.rng))==rand(copy(other.rng))
end

@testset "Only recognized running supplies a social escape direction" begin
    h=family(CASE.seed)
    h.gaze[5]=pi/2
    h.calling[2]=true
    h.animals.state[2]=H.ALERT
    alarm=Deer.observe(h,5,nothing,1.;flight_mode=:sync)
    @test alarm.heard>0 && alarm.watch>0 && alarm.runners==(0.,0.)
    Deer.plan!(h,5,alarm,.5,0.)
    att=h.attention[5]
    @test att.risk>0 && att.escape==(0.,0.)
    @test Deer.flight_response(att,alarm,true).urge==0
    h.animals.state[2]=H.FLEE
    h.animals.heading[2]=0.
    blocked=Deer.observe(h,5,nothing,1.;flight_mode=:sync)
    @test blocked.runner_weight==0 && blocked.runners==(0.,0.)
    h.moved[2]=true
    h.animals.state[5]=H.ALERT
    running=Deer.observe(h,5,nothing,1.;flight_mode=:sync)
    @test running.prepared>0 && running.watch==0 && running.walking==0
    @test running.runners[1]>0 && running.runners[2]==0
    @test Deer.flight_response(att,running,false).urge==0
    ready=Deer.observe(h,5,nothing,1.;flight_mode=:ready)
    @test Deer.flight_response(att,ready,true).urge==0
    follow=Deer.flight_response(att,running,true)
    @test follow.bearing==running.runners && follow.urge>0
    @test follow.urge>Deer.flight_response(att,merge(running,(prepared=0.,)),true).urge
    Deer.plan!(h,5,running,.5,0.)
    @test att.escape==(0.,0.) # peer motion is not a predator sighting
    h.bonds=false
    unknown=Deer.observe(h,5,nothing,1.;flight_mode=:sync)
    @test 0<unknown.runner_weight<running.runner_weight
    att.escape=(-1.,0.)
    @test Deer.flight_response(att,running,true).bearing[1]<0
    push!(h.world.obstacles,H.RDLMigrationProbe.Circle(-7.,27.,.3))
    obscured=Deer.observe(h,5,nothing,1.;flight_mode=:sync)
    @test obscured.heard>0 && obscured.runner_weight==0
    @test_throws ArgumentError Deer.step!(h;flight_mode=:unknown)
end

@testset "Readiness resolves motion without extending identity or inventing danger" begin
    h=family(CASE.seed)
    h.gaze[5]=pi/2
    h.moved[2]=true
    h.animals.state[2]=H.FLEE
    h.animals.z[2]=h.animals.z[5]+5
    quiet=Deer.observe(h,5,nothing,0.;flight_mode=:sync)
    @test quiet.runner_weight==0 && quiet.walking>0
    h.animals.state[5]=H.ALERT
    h.attention[5].risk=1.
    focused=Deer.observe(h,5,nothing,0.;flight_mode=:sync)
    @test focused.runner_weight>0 && focused.contact===nothing
    @test focused.direct==false && focused.danger==0
    h.gaze[5]=-pi/2
    @test Deer.observe(h,5,nothing,0.;flight_mode=:sync).runner_weight==0
    # Remove all fresh danger. Even coherent motion should not refresh risk.
    for _ in 1:Deer.HERD.memory_seconds
        Deer.plan!(h,5,focused,.5,0.)
    end
    @test h.attention[5].risk≈Deer.SENSE.risk_retention^Deer.HERD.memory_seconds
    @test Deer.flight_response(h.attention[5],focused,true).urge<1
end
