using Test, Serialization
include("../../src/lw/LW.jl")
const L=LW
@testset "parallel cord and resin" begin
    state=L.tree_landscape_scene(20261005).tree_resources
    ids=sort(collect(keys(state.trees)))
    units=[u for i in ids for u in L.tree_exudates(state,i,:resin,1)]
    wood=first(L.tree_parts(state,first(ids),:branch,1))
    rock=L.discover_stone!(L.StoneSite(:riverbank,(0.,0.),1,42))
    dry=L.wood_surface(wood)
    wet=L.wood_surface(wood;moisture=0.8)
    smooth=L.stone_surface(rock;roughness=0.)
    rough=L.stone_surface(rock;roughness=0.5)
    function trial(a,b;strength=0.60)
        lump=L.collect_exudate!(state,pop!(units),1)
        L.expose_resin!(lump,15;heat=2)
        adhesive=L.bond!(lump,a,b)
        cord=L.Cord(strength)
        binding=L.bind_cord!(cord,a,b)
        @test L.bind_cord!(cord,a,b)==:already_used
        L.expose_resin!(lump,30)
        L.BoundJoint(adhesive,binding)
    end
    for (name,a,b,expected) in (("wood/wood",dry,dry,1.2),
            ("wood/smooth",dry,smooth,0.44),("wood/textured",dry,rough,1.1),
            ("wet/textured",wet,rough,0.56))
        j=trial(a,b)
        capacity=L.joint_strength(j)
        println(name," ",round.((L.joint_strength(j.resin),L.joint_strength(j.cord),capacity);digits=4))
        @test capacity≈expected
        @test L.test_joint!(j,capacity).held
        @test !L.test_joint!(j,nextfloat(capacity)).held
        @test L.joint_strength(j)==0
    end
    j=trial(dry,rough;strength=0.2)
    @test L.test_joint!(j,0.45)==(held=true,resin=:held,cord=:cord)
    @test L.joint_strength(j)≈0.55
    @test !L.test_joint!(j,0.56).held
    j=trial(dry,smooth)
    @test L.test_joint!(j,0.45)==(held=false,resin=:b,cord=:b)
    j=trial(dry,rough)
    io=IOBuffer()
    serialize(io,(j,j.cord.cord))
    saved,cord=deserialize(seekstart(io))
    @test saved.cord.cord===cord && cord.used
    L.expose_resin!(saved.resin.resin,15;heat=2)
    @test L.test_joint!(saved,0.5)==(held=true,resin=:soft,cord=:held)
    L.expose_resin!(saved.resin.resin,30)
    @test L.joint_strength(saved)≈1.1
    @test_throws ArgumentError L.test_joint!(saved,NaN)
    @test_throws ArgumentError L.Cord(-1.)
    unused=L.Cord(0.6)
    @test L.bind_cord!(unused,dry,L.wood_surface(wood;dirt=1.))==:no_contact
    @test !unused.used
    @test L.joint_strength(L.bind_cord!(unused,dry,rough;tightness=0.5))≈0.3375
end
