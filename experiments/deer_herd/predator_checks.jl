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
