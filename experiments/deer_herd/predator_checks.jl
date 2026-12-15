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
