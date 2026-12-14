using Test, Serialization, JSON3
include("../../src/lw/LW.jl")
const L=LW
@testset "Stock to cord to joint" begin
    input=JSON3.read(read(joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")))
    trees=L.scene_tree_resources(input.scene,input.config.seed)
    ids=sort(collect(keys(trees.trees)))
    roots=[p for id in ids for p in L.tree_parts(trees,id,:root,1)]
    strengths=L.fiber_tensile.(L.root_fibers.(roots))
    println("roots ",length(roots)," tensile min/max ",extrema(strengths))
    root=roots[argmax(strengths)]
    branch=first(L.tree_parts(trees,root.id,:branch,1))
    w=L.Materials.World(0,0;long_grass=1,vines=2)
    @test L.make_cord!(w,:grass;damage=1)==:unusable
    @test_throws ArgumentError L.make_cord!(w,:vine;damage=-1)
    @test_throws ArgumentError L.make_cord!(trees,branch,1)
    @test L.make_cord!(trees,root,1;damage=1)==:unusable
    @test isempty(trees.ready)
    grass=L.make_cord!(w,:grass)
    vine=L.make_cord!(w,:vine)
    damaged=L.make_cord!(w,:vine;damage=0.5)
    fromroot=L.make_cord!(trees,root,1)
    @test L.make_cord!(w,:grass)==L.make_cord!(w,:vine)==:insufficient_fiber
    @test w.transport.vines==w.transport.long_grass==0
    @test L.make_cord!(trees,root,1)==:unavailable
    @test L.tree_parts(trees,root.id,:branch,1)[1]==branch
    @test fromroot.tensile==maximum(strengths)>minimum(strengths)
    @test damaged.tensile≈vine.tensile/2
    @test damaged.tensile<grass.tensile<vine.tensile
    @test L.fiber_tensile(L.FiberBundle(0.5,0.5,0.5,0.)) < L.fiber_tensile(L.FiberBundle(1.,0.5,0.5,0.))
    @test L.fiber_tensile(L.FiberBundle(1.,0.5,0.5,0.)) < L.fiber_tensile(L.FiberBundle(1.,0.5,1.,0.))
    a=L.wood_surface(branch)
    b=L.stone_surface(L.discover_stone!(L.StoneSite(:riverbank,(0.,0.),1,42));roughness=0.5)
    units=[u for id in ids for u in L.tree_exudates(trees,id,:resin,1)]
    for (name,cord) in (("grass",grass),("vine",vine),("damaged",damaged),("best root",fromroot))
        tie=L.bind_cord!(cord,a,b)
        resin=L.collect_exudate!(trees,pop!(units),1)
        L.expose_resin!(resin,15;heat=2)
        joint=L.BoundJoint(L.bond!(resin,a,b),tie)
        L.expose_resin!(resin,30)
        @test L.joint_strength(tie)<=cord.tensile
        @test L.joint_strength(joint)>=max(L.joint_strength(tie),L.joint_strength(joint.resin))
        io=IOBuffer()
        serialize(io,(joint,cord))
        saved,used=deserialize(seekstart(io))
        @test L.bind_cord!(used,a,b)==:already_used
        @test L.joint_strength(saved)==L.joint_strength(joint)
        failure=L.test_joint!(saved.cord,nextfloat(L.joint_strength(tie)))
        @test failure==(cord.tensile<0.675 ? :cord : :a)
        println(name," ",round.((cord.tensile,L.joint_strength(tie),L.joint_strength(joint));digits=4)," ",failure)
    end
end
