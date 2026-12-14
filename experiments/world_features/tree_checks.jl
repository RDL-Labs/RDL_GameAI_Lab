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

using JSON3
@testset "Resin and sap on shared rod map" begin
    path = joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")
    input = JSON3.read(read(isempty(ARGS) ? path : first(ARGS)))
    scene = input.scene
    source = LW.scene_tree_resources(scene,get(scene,:tree_visual_seed,input.config.seed))
    @test length(source.trees)==93
    for (part,kind,delay) in ((:resin,:conifer,30),(:sap,:broadleaf,7))
        state = deepcopy(source)
        trees = sort(collect(values(state.trees));by=t->t.id)
        stock = [LW.tree_exudates(state,t.id,part,1) for t in trees]
        @test all((t.kind==kind)==!isempty(units) for (t,units) in zip(trees,stock))
        @test isempty(state.ready)
        if part == :sap
            @test all(LW.collect_exudate!(state,u,1)===nothing for units in stock for u in units)
            @test isempty(state.ready)
            continue
        end
        basket = LW.ResinLump[]
        for units in stock, unit in units
            lump=LW.collect_exudate!(state,unit,1)
            @test lump.source == unit && lump.phase == :hard && lump.warmth == 0
            push!(basket,lump)
        end
        @test length(basket)==length(state.ready)==sum(length,stock)
        @test all(isempty(LW.tree_exudates(state,t.id,part,1)) for t in trees)
        io=IOBuffer()
        serialize(io,(state,basket))
        restored,items=deserialize(seekstart(io))
        @test all(a.source==b.source && a.phase==b.phase && a.warmth==b.warmth for (a,b) in zip(items,basket))
        @test all(isempty(LW.tree_exudates(restored,t.id,part,delay)) for t in trees)
        @test LW.collect_exudate!(restored,first(items).source,delay)===nothing
        @test all(length(LW.tree_exudates(restored,t.id,part,delay+1))==length(units)
                  for (t,units) in zip(trees,stock))
        @test LW.collect_exudate!(restored,first(items).source,delay+1)===nothing
        id=first(items).source.id
        @test LW.tree_parts(restored,id,:branch,delay+1)==LW.tree_parts(source,id,:branch,1)
        fresh=first(LW.tree_exudates(restored,id,part,delay+1))
        @test LW.collect_exudate!(restored,fresh,delay+1).source==fresh
        @test_throws ArgumentError LW.tree_exudates(restored,id,part,delay)
        println((part=part,trees=count(!isempty,stock),collected=length(items),renewed_day=delay+1))
    end
end

@testset "Reversible resin heating" begin
    state=LW.tree_landscape_scene(20261005).tree_resources
    id=minimum(t.id for t in values(state.trees) if t.kind==:conifer)
    source=first(LW.tree_exudates(state,id,:resin,1))
    lump=LW.collect_exudate!(state,source,1)
    @test LW.collect_exudate!(state,source,1)===nothing
    @test LW.expose_resin!(lump,100;heat=1)==:hard && lump.warmth==0
    @test LW.expose_resin!(lump,10;heat=2)==:hard && lump.warmth==20
    io=IOBuffer()
    serialize(io,(state,lump))
    restored,piece=deserialize(seekstart(io))
    @test piece.warmth==20 && piece.source==source
    @test LW.expose_resin!(piece,5;heat=2)==:soft
    @test LW.expose_resin!(piece,29)==:soft && piece.warmth==1
    @test LW.expose_resin!(piece,1)==:hard
    @test LW.expose_resin!(piece,15;heat=2)==:soft
    @test LW.expose_resin!(piece,typemax(Int))==:hard
    @test piece.source==source && state.ready==restored.ready
    @test_throws ArgumentError LW.expose_resin!(piece,-1)
    @test_throws ArgumentError LW.expose_resin!(piece,1;heat=-1)
end
