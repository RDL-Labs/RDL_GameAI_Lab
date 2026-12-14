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

@testset "incidental tree observation" begin
    scene=LW.tree_landscape_scene(20261005)
    s=scene.tree_resources
    objects=LW.prepare_landmark_objects(scene.obstacles,s)
    trees=filter(o->o.tree_view!==nothing,objects)
    @test length(trees)==length(s.trees)
    @test length(unique(o.tree_view.size for o in trees))==2
    tree=merge(first(trees),(x=0.,z=0.))
    actor=first(LW.IDS)
    see(d,rho,t;objects=[tree])=LW.landmark_fan(objects,[0.,-d],0.,"ob:$t:$actor";rho)
    detail(ob)=only(ob["features"])["tree_view"]
    @test keys(detail(see(32.,"fine",1)))==(:crown,:size)
    @test length(detail(see(12.,"coarse",1)))==2
    @test length(detail(see(12.,"fine",1)))==4
    near=see(5.,"fine",1)
    @test keys(detail(near))==(:crown,:size,:branches,:leaf,:bark)
    wall=(x=0.,z=-2.,radius=0.8,height=2.,color="gray")
    @test all(f->!haskey(f,"tree_view"),see(5.,"fine",1;objects=[tree,wall])["features"])
    m=LW.mb_map_state(actor)
    LW.mb_observe!(m,near,1)
    LW.mb_observe!(m,see(5.,"coarse",2),2)
    @test only(values(only(values(m["nodes"]))["tree_views"]))==detail(near)
    @test isempty(s.ready)
    @test all(o->o.tree_view===nothing,LW.prepare_landmark_objects(scene.obstacles))
end
