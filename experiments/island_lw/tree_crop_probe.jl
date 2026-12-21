# Rebuild the eastern entry window without writing to the old cohort or
# advancing weather, animals or people. Sweep the fruit calendar in memory.
include("life_continue.jl")

function eastern_crop_probe(dir)
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    joined=deserialize(joinpath(dir,"joined-401.jls"))
    LW.island_life_check_resume(joined,input,Deer)
    (;run,model)=joined.saved
    island=run.trial.island_run
    ground=Deer.ground_forage(model.forage)
    @test joined.island.acorns.picked>0
    @test_throws ArgumentError LW.island_life_day!(run,model;config=LIFE_CONFIG,
        positions=LIFE_STARTS,ecology=Deer,acorn_decay=joined.saved.acorn_decay)
    @test run.elapsed==401
    window=LW.island_observation_window(island,model.forage)
    fresh=LW.island_life_scene(window,ground,Deer,LIFE_STARTS,LIFE_COURSE)
    scene=JSON3.read(JSON3.write(fresh.scene))
    land=scene.landscape
    LW.validate_district(scene,false,1,0)
    sites=LW.island_life_sites(ground,fresh.cells,scene.food,Deer)
    resources=LW.scene_tree_resources(scene,land.seed)
    @test all(i->LW.island_cell_from_district(land,(scene.food[i].x,scene.food[i].z))==fresh.cells[i],eachindex(scene.food))
    @test all(c->resources.trees[c.tree].kind==:broadleaf,land.tree_crops)
    @test all(c->c.fruit_site==0 || fresh.cells[c.fruit_site]==c.tree,land.tree_crops)
    @test all(i->scene.food[i].stock==0,values(sites.fruit_sites))
    println("day=",land.first_day," old sites=",length(joined.cells),
        " acorn sites=",length(sites.patches)," ground portions=",sum(f.stock for f in scene.food),
        " crop trees=",length(land.tree_crops)," fruit=",length(sites.fruit_sites),
        " nut=",count(c->c.fruit_site==0,land.tree_crops))
    @test !isempty(sites.fruit_sites) && length(land.tree_crops)>length(sites.fruit_sites)
    days=1:Deer.ISLAND_YEAR.days
    # The actual eastern tree pair. Their bearings differ by 60 degrees.
    left=(-19.,25.)
    right=(-15.,29.)
    pos=(left.+right)./2 .+ (4.,-4.)./(2tand(30))
    @test LW.district_dry(land,pos...,LW.HUMAN_COLLISION_RADIUS)
    @test all(o->hypot(o.x-pos[1],o.z-pos[2])>o.radius+LW.HUMAN_COLLISION_RADIUS,scene.obstacles)
    houses=LW.personal_houses(scene,LW.IDS)
    visuals=vcat(collect(scene.obstacles),collect(scene.visual_landmarks),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),
        LW.camp_torches(scene,houses))
    stock=Int[f.stock for f in scene.food]
    total=Int[]
    for day in days
        for j in values(sites.fruit_sites)
            stock[j]=LW.island_fruit_on_entry(land.production[j],day)
        end
        push!(total,sum(stock[j] for j in values(sites.fruit_sites)))
        season=LW.island_tree_season(land,(;run),(world_day=day,),stock)
        if day in (75,136,175,181,211,241,316)
            objects=LW.prepare_landmark_objects(visuals,resources;tree_season=season)
            obs=LW.landmark_fan(objects,pos,-45.,"ob:$day:$(first(LW.IDS))";rho="fine",all_colors=true)
            pair=map((-30,30)) do angle
                f=only(f for f in obs["features"] if sum(f["azimuth"])/2==angle)
                @test isapprox(f["distance"],hypot((left.-pos)...)-.43)
                (;f["foliage"].density,tone=get(f["foliage"],:tone,nothing),crop=f["tree_crop"])
            end
            println("day ",day," ",pair)
        end
        for c in land.tree_crops
            crop=LW.tree_crop(resources.trees[c.tree],season)
            if c.fruit_site>0
                @test (crop!==nothing && crop.tone=="red")==(stock[c.fruit_site]>0)
            else
                @test (crop!==nothing)==(first(Deer.DEER_AUTUMN.fall_days)-LW.TREE_CROP.nut_green_days<=day<last(Deer.DEER_AUTUMN.fall_days))
            end
        end
    end
    println("No harvest, first ripe day=",findfirst(>(0),total)," peak=",findmax(total),
        " stocks=",[(d,total[d]) for d in (75,91,110,136,180,181,241,316)])
    for c in land.tree_crops
        o=only(filter(o->o.world_id==c.tree,scene.obstacles))
        println(c.fruit_site>0 ? "fruit" : "nut"," ",(o.x,o.z))
    end
    @test LW.island_life_check_resume(joined,input,Deer)==length(joined.state[:daily])
end

@testset "Seasonal crop in the eastern district" eastern_crop_probe(only(ARGS))
