using Test, Serialization
include("../../src/lw/LW.jl")
@testset "resin contact and failure" begin
    state=LW.tree_landscape_scene(20261005).tree_resources
    trees=sort(collect(keys(state.trees)))
    units=[u for id in trees for u in LW.tree_exudates(state,id,:resin,1)]
    wood=first(LW.tree_parts(state,first(trees),:branch,1))
    rock=LW.discover_stone!(LW.StoneSite(:riverbank,(0.,0.),1,42))
    dry=LW.wood_surface(wood)
    wet=LW.wood_surface(wood;moisture=0.8)
    smooth=LW.stone_surface(rock;roughness=0.)
    textured=LW.stone_surface(rock;roughness=0.5)
    function trial(a,b;area=1.,cool=0)
        lump=LW.collect_exudate!(state,pop!(units),1)
        @test LW.bond!(lump,a,b)===:too_hard
        LW.expose_resin!(lump,15;heat=2)
        LW.expose_resin!(lump,cool)
        joint=LW.bond!(lump,a,b;area)
        @test LW.bond!(lump,a,b)===:already_used
        @test LW.joint_strength(joint)==0
        LW.expose_resin!(lump,30)
        joint
    end
    cases=[("dry/dry",dry,dry,:resin),("dry/wet",dry,wet,:b),
        ("dry/smooth",dry,smooth,:b),("dry/textured",dry,textured,:b),
        ("wet/textured",wet,textured,:a),("dry/sampled",dry,LW.stone_surface(rock),:b)]
    scores=Float64[]
    for (name,a,b,weak) in cases
        joint=trial(a,b)
        score=LW.joint_strength(joint)
        push!(scores,score)
        println(name," ",round(score;digits=4)," ",weak)
        @test LW.test_joint!(joint,score)==:held
        @test LW.test_joint!(joint,nextfloat(score))==weak
        @test LW.joint_strength(joint)==0
        @test LW.test_joint!(joint,0)==:broken
    end
    @test scores[1]>scores[4]>scores[3]
    @test scores[2]==scores[5]<scores[4]
    @test LW.joint_strength(trial(dry,textured;area=0.5))≈scores[4]/2
    @test LW.joint_strength(trial(dry,textured;cool=15))≈scores[4]/2
    @test LW.surface_grip(LW.wood_surface(wood;dirt=0.5))≈LW.surface_grip(dry)/2
    @test LW.surface_grip(LW.stone_surface(rock;roughness=1.))<LW.surface_grip(textured)
    @test LW.surface_grip(LW.stone_surface(rock;roughness=0.5,porosity=0.75))==LW.surface_grip(dry)
    @test_throws ArgumentError LW.wood_surface(wood;moisture=-1)
    joint=trial(dry,dry)
    io=IOBuffer()
    serialize(io,(joint,joint.resin))
    restored,lump=deserialize(seekstart(io))
    @test restored.resin===lump && lump.bonded
    LW.expose_resin!(lump,15;heat=2)
    @test LW.joint_strength(restored)==0
    LW.expose_resin!(lump,30)
    @test LW.joint_strength(restored)==scores[1]
end
