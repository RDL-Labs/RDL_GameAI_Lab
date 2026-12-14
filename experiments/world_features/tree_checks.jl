using Test, Serialization, Random
include("../../src/lw/LW.jl")
@testset "LW tree resources" begin
    seed = 20261005
    scene = LW.tree_landscape_scene(seed)
    s = scene.tree_resources
    original = LW.rich_landscape_scene(seed)
    @test scene.food == original.food && scene.obstacles == original.obstacles
    @test s.trees == LW.tree_landscape_scene(seed).tree_resources.trees
    @test length(s.trees) == count(o->o.kind == LW.WorldFeatures.TREE, vcat(scene.obstacles,scene.low_obstacles))
    @test all(t->(t.food_index>0)==(t.kind in (:nut,:fruit)), values(s.trees))
    @test all(i->length(unique([t.kind for t in values(s.trees) if t.food_index==i]))<=1, eachindex(scene.food))
    println([(k,count(t->t.kind==k,values(s.trees))) for k in keys(LW.TREE_PROFILES)])
    id = minimum(keys(s.trees))
    parts = LW.tree_parts(s,id,:branch,1)
    roots = LW.tree_parts(s,id,:root,1)
    @test !isempty(roots) && isempty(s.ready)
    @test parts == LW.tree_parts(s,id,:branch,2)
    @test LW.take_tree_piece!(s,parts[1],2)
    @test !LW.take_tree_piece!(s,parts[1],2)
    @test LW.tree_parts(s,id,:root,2) == roots
    @test_throws ArgumentError LW.tree_parts(s,id,:root,1)
    io = IOBuffer()
    serialize(io,s)
    restored = deserialize(seekstart(io))
    @test LW.tree_parts(restored,id,:branch,61) == parts[2:end]
    fresh = LW.tree_parts(restored,id,:branch,62)
    @test length(fresh)==length(parts) && fresh[1]!=parts[1]
    @test !LW.take_tree_piece!(restored,parts[1],62)
    @test LW.take_tree_piece!(restored,fresh[1],62)
    @test length(restored.ready)==1
end
