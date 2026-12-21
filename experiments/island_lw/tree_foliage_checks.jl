# Local sensory probe. No movement, training, weather advance or harvest.
using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

function foliage_probe(tree,day;climate=nothing,distance=5.,rho="fine",
        light=1.,blocked=false,lighting=nothing,now=day)
    trunk=(world_id=tree.id,x=0.,z=0.,height=8.,radius=.4,color="brown")
    resources=(trees=Dict(tree.id=>tree),)
    objects=LW.prepare_landmark_objects([trunk],resources;tree_season=(;day,climate))
    wall=(x=0.,z=-2.,height=3.,radius=.8,color="gray")
    LW.landmark_fan(blocked ? [only(objects),wall] : objects,(0.,-distance-.4),0.,
        "ob:$now:$(first(LW.IDS))";rho,illumination=light,night=light==0,lighting)
end

@testset "Island tree canopy and observed evidence" begin
    tree=LW.ResourceTree(1,:broadleaf,0,UInt64(67),.7)
    sample(d;kw...)=only(foliage_probe(tree,d;kw...)["features"])
    canopy(d;kw...)=sample(d;kw...)["foliage"]
    year=LW.LWGrazing.DeerHerd.ISLAND_YEAR
    east=[LW.LWGrazing.DeerHerd.ISLAND_TEMPERATURE.east]
    alpine=[LW.LWGrazing.DeerHerd.ISLAND_TEMPERATURE.alpine]
    stages=[canopy(d) for d in 1:year.days]
    buds=findfirst(f->f.tips=="buds",stages)
    opening=findfirst(f->f.tips=="opening",stages)
    red=findfirst(f->get(f,:tone,nothing) in ("red","gold"),stages)
    thin=findfirst(f->get(f,:tone,nothing) in ("red","gold") && f.density=="thin",stages)
    summer,winter=year.midpoints[2],year.midpoints[4]
    @test buds<opening<summer<red<thin<winter
    @test all(d->canopy(d;climate=east)==stages[d],1:year.days)
    @test canopy(buds;climate=alpine).tips=="twigs"
    @test canopy(thin;climate=alpine).density=="bare"
    @test canopy(buds;rho="coarse")==canopy(winter;rho="coarse")==(density="bare",)
    @test canopy(buds).tips=="buds" && canopy(winter).tips=="twigs"
    @test canopy(opening).tone=="pale_green" && canopy(summer).tone=="green"
    @test canopy(red).tone==canopy(thin).tone
    @test sample(opening)["tree_view"].leaf=="broad"
    @test all(d->!hasproperty(sample(d)["tree_view"],:leaf),(buds,winter))
    @test canopy(buds;distance=8.).tips=="buds"
    @test !hasproperty(canopy(buds;distance=8.01),:tips)
    @test canopy(red;distance=24.).tone==canopy(red).tone
    @test canopy(red;distance=24.01).tone=="warm"
    @test canopy(red;distance=16.,rho="coarse").tone=="warm"
    @test keys(sample(red;distance=32.)["tree_view"])==(:crown,:size)
    @test all(f->!haskey(f,"foliage"),foliage_probe(tree,red;blocked=true)["features"])
    @test isempty(foliage_probe(tree,red;light=0.)["features"])
    @test canopy(red;light=0.,distance=2.)==(density="full",)
    lamp=(x=0.,z=-1.,radius=.1,height=1.,light_source=1.,solid=false)
    @test canopy(red;light=0.,lighting=LW.prepare_local_lighting([lamp]))==canopy(red)
    @test keys(sample(red)["foliage"])==(:density,:tone,:tips)
    for kind in (:nut,:fruit,:broadleaf,:conifer,:bamboo)
        other=LW.ResourceTree(1,kind,0,tree.seed,.7)
        observe(d)=only(foliage_probe(other,d)["features"])["foliage"]
        @test (observe(summer)==observe(winter))==(kind==:bamboo)
    end
    memory=LW.mb_map_state(first(LW.IDS))
    for (i,d) in enumerate((summer,red,winter))
        obs=foliage_probe(tree,d;now=i,rho=d==winter ? "coarse" : "fine")
        LW.mb_observe!(memory,obs,i)
        node=only(values(memory["nodes"]))
        @test only(values(node["tree_foliage"]))==only(obs["features"])["foliage"]
        @test hasproperty(only(values(node["tree_views"])),:bark)
    end
    @test length(memory["nodes"])==1 && isempty(memory["edges"])
    io=IOBuffer()
    serialize(io,memory)
    @test deserialize(seekstart(io))["nodes"]==memory["nodes"]
    land=(first_day=360,)
    stamp=(participant_days=1,world_day=391)
    @test LW.island_tree_season(land,nothing,stamp).day==1
    life=(run=(trial=(island_run=(pasture=(map=(climate=east,),),),),),)
    @test LW.island_tree_season(land,life,stamp)==(day=31,climate=east)
end

@testset "Evergreen silhouette, new shoots and distance" begin
    fir=LW.ResourceTree(1,:conifer,0,UInt64(67),.55)
    observed(d;kw...)=only(foliage_probe(fir,d;kw...)["features"])
    canopy(d;kw...)=observed(d;kw...)["foliage"]
    year=LW.LWGrazing.DeerHerd.ISLAND_YEAR
    summer,winter=year.midpoints[2],year.midpoints[4]
    cycle=canopy.(1:year.days)
    @test all(f->f.density=="full",cycle)
    @test cycle[summer].tone=="deep_green" && cycle[winter].tone=="blue_green"
    @test first(cycle)==last(cycle)
    buds=findfirst(f->f.tips=="buds",cycle)
    shoots=findall(f->f.tips=="pale_shoots",cycle)
    @test first(shoots)==buds+LW.TREE_FOLIAGE.bud_days
    @test length(shoots)==LW.TREE_FOLIAGE.conifer_shoot_days
    @test canopy(first(shoots);climate=[LW.LWGrazing.DeerHerd.ISLAND_TEMPERATURE.alpine]).tone=="blue_green"
    @test canopy(first(shoots);distance=8.).tips=="pale_shoots"
    @test canopy(first(shoots);distance=8.01)==canopy(summer;rho="coarse")
    @test canopy(winter;distance=24.).tone=="blue_green"
    @test all(d->canopy(d;distance=32.)==(density="full",tone="green"),1:year.days)
    @test canopy(winter;light=0.,distance=2.)==(density="full",)
    @test observed(winter)["tree_view"].leaf=="needle"
    @test observed(winter;distance=32.)["tree_view"].crown=="tapered"
    @test !hasproperty(observed(winter;distance=32.)["tree_view"],:leaf)
    @test all(f->!haskey(f,"foliage"),foliage_probe(fir,winter;blocked=true)["features"])
end

# Keep the actual eastern tree's geometry and traits. Isolate its ray so a
# neighbouring obstacle cannot change which tree is compared across distances.
function foliage_district_probe(scene,climate)
    resources=LW.scene_tree_resources(scene,scene.tree_visual_seed)
    trees=filter(o->haskey(resources.trees,o.world_id),scene.obstacles)
    deciduous=filter(o->resources.trees[o.world_id].kind==:broadleaf,trees)
    sort!(deciduous,by=o->hypot(o.x-scene.home[1],o.z-scene.home[2]))
    project(o,d)=LW.tree_appearance(o,resources,(day=d,climate=climate)).foliage
    color_day=238
    red_trees=filter(o->project(o,color_day).tone=="red",deciduous)
    trunk=first(isempty(red_trees) ? deciduous : red_trees)
    @show length(trees) length(deciduous) length(red_trees) trunk
    snapshots=NamedTuple[]
    for day in 1:360
        objects=LW.prepare_landmark_objects([trunk],resources;tree_season=(;day,climate))
        function observe(distance,rho)
            position=(trunk.x,trunk.z-trunk.radius-distance)
            obs=LW.landmark_fan(objects,position,0.,"ob:$day:$(first(LW.IDS))";rho)
            only(obs["features"])["foliage"]
        end
        observed=(near=observe(5.,"fine"),mid=observe(16.,"fine"),far=observe(32.,"fine"))
        @test observe(5.,"coarse")==observed.mid && observe(16.,"coarse")==observed.far
        if isempty(snapshots) || last(snapshots).observed!=observed
            push!(snapshots,(;day,observed))
        end
    end
    println(JSON3.write(snapshots))
end
