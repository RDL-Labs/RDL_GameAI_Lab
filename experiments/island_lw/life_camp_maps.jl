# Read-only cartography for the camp trace. Use the saved island, not another seed.
using Serialization, SHA, Test
include("four_actors.jl")
include("../deer_herd/island_seasons.jl")

function camp_terrain(terrain,day)
    date=Deer.island_date(day)
    @assert date.i==2
    coast=offshore(terrain)
    n=terrain.n
    raster=Matrix{UInt8}(undef,3,n*n)
    for row in 1:n, i in 1:n
        k=i+(n-row)*n
        m=terrain.surface[k]
        rgb=m==H.OCEAN ? mixrgb(SEA,(54.,132.,152.),exp(-coast[k]/18)) :
            m==H.WATER ? RIVER : terrain_rgb(terrain,k,Deer.island_weather(terrain,k,date),date.i)
        pixel!(raster,i+(row-1)*n,rgb)
    end
    raster
end

function camp_maps(prefix,reference,trace,out)
    readjson(file)=JSON3.read(read(file,String))
    digest(file)=bytes2hex(open(sha256,file))
    archive=joinpath(prefix,"joined-500.jls")
    input_path=joinpath(prefix,"input.json")
    proof=readjson(joinpath(trace,"completed.json"))
    daily=readjson(joinpath(reference,"day-501.json"))
    @test proof.day==daily.day==501 && proof.actor=="npc_b" && daily.deer==0
    @test digest(input_path)==proof.input_sha && digest(archive)==proof.source_sha
    saved=deserialize(archive)
    scene=readjson(input_path).scene
    terrain=saved.saved.run.trial.island_run.pasture.map
    land=scene.landscape
    home=Tuple(scene.home)
    origin=Tuple(land.origin)
    @test saved.island.day==daily.day-1 && !saved.island.deer_enabled
    @test home==Tuple(proof.home) && home.+origin==LW.ISLAND_DISTRICT.anchor
    @test land.cell*land.n==128 && terrain.n*land.cell==4096
    @test all(eachindex(land.surface)) do k
        global_index=LW.island_cell_from_district(land,LW.district_center(land,k))
        land.surface[k]==terrain.surface[global_index]
    end
    supply=map(JSON3.read,readlines(joinpath(trace,"supply.jsonl")))
    fruit=only(first(supply).sites)
    position=(fruit.x,fruit.z)
    pickup=only(daily.people.npc_d.pickups)
    @test length(supply)==2 && fruit.n==1 && isempty(last(supply).sites)
    @test daily.fruit_by_actor.npc_d==1 && daily.fruit_stock==0
    @test pickup.cell==LW.island_cell_from_district(land,position) && pickup.food_kind==LW.RDLBody.FRUIT_FOOD
    @test pickup.sec+1==last(supply).after && first(supply).after==1
    @test LW.food_point(scene.food[fruit.ref+1])==position
    start=Tuple(saved.state[:w].positions[proof.actor])
    path=Tuple{Float64,Float64,Int,Bool}[(start..., -1,false)]
    previous=start
    closest=Inf
    nearest_sec=0
    for line in eachline(joinpath(trace,"steps.jsonl"))
        step=JSON3.read(line)
        if step.sec<=pickup.sec
            d=hypot((previous.-position)...)
            if d<closest
                closest=d
                nearest_sec=step.sec
            end
        end
        point=Tuple(step.position)
        if point!=previous
            dim=length(step.sig)>=6 && step.sig[3]=="walk" &&
                startswith(something(step.sig[6],""),"cue:light:dim:")
            push!(path,(point...,step.sec,dim))
        end
        previous=point
    end
    @test length(path)==daily.people.npc_b.actions.walk+1
    @test count(last,path)==1111
    @test closest>LW.FOOD_VISUAL_RANGE
    # Geometric range only, including sites that were empty. No light or line-of-sight test.
    fruit_points=[LW.food_point(f) for f in scene.food if f.food_kind==LW.RDLBody.FRUIT_FOOD]
    min_site_gap=minimum(hypot(x-fx,z-fz) for (x,z,sec,dim) in path for (fx,fz) in fruit_points)
    @test min_site_gap>LW.FOOD_VISUAL_RANGE
    radii=[hypot(x-home[1],z-home[2]) for (x,z,sec,dim) in path]
    peak=path[argmax(radii)]
    @test maximum(radii)≈daily.people.npc_b.max_radius
    houses=LW.personal_houses(scene,LW.IDS)
    torches=LW.camp_torches(scene,houses)
    @test length(torches)==7 && length(proof.beacons)==8 && length(houses)==4
    @test all(i->(torches[i].x,torches[i].z)==(proof.beacons[i+1].x,proof.beacons[i+1].z),eachindex(torches))
    side=terrain.n*land.cell
    info=(day=daily.day,n=terrain.n,side,centre_z=Deer.ISLAND_TERRAIN.centre_z,
        home,anchor=home.+origin,extent=land.extent,cell=land.cell,origin,
        surface=[LW.district_material(k) for k in land.surface],local_n=land.n,
        obstacles=scene.obstacles,houses,lights=proof.beacons,min_site_gap,
        sites=[(f.x,f.z,f.food_kind==LW.RDLBody.FRUIT_FOOD) for f in scene.food],
        position,pickup=pickup.sec,closest,nearest_sec,distance=hypot((home.-position)...),
        food=LW.FOOD_VISUAL_RANGE,shape=LW.LANDMARK_SHAPE_RANGE,clearing=proof.outer,
        path,peak,radius=maximum(radii))
    mkpath(out)
    write(joinpath(out,"island.bgr"),camp_terrain(terrain,info.day))
    write(joinpath(out,"atlas.json"),JSON3.write(info))
    println((;info.anchor,info.extent,info.closest,info.nearest_sec,info.peak,info.distance,info.min_site_gap))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_camp_maps.jl FIVE_DAY_DIR TEN_DAY_DIR TRACE_DIR OUTPUT_DIR")
    @testset "Island to human district and B's route" camp_maps(ARGS...)
end
