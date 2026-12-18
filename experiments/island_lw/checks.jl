using Test, JSON3
include("../../src/lw/LW.jl")
const deer=LW.LWGrazing.DeerHerd
const H=LW.LWGrazing.H

@testset "Island settlement / native LW geometry" begin
    scene=LW.island_settlement()
    land=scene.landscape
    island=deer.island_map()
    original=deer.island_scene(island,land.seed)
    @test scene.home .+ land.origin == collect(LW.ISLAND_DISTRICT.anchor)
    @test all(eachindex(land.surface)) do k
        p=LW.district_center(land,k)
        x,z=p .+ land.origin
        i=1+floor(Int,(x-original.landscape.extent[1])/land.cell)
        j=1+floor(Int,(z-original.landscape.extent[3])/land.cell)
        LW.district_cell(land,p)==k && island.surface[i,j]==land.surface[k] &&
            LW.island_cell_from_district(land,p)==i+(j-1)*island.n
    end
    original_circles=Set((o.x,o.z,o.radius) for o in original.obstacles
        if LW.district_cell(land,(o.x,o.z) .- land.origin)>0)
    @test Set((o.x+land.origin[1],o.z+land.origin[2],o.radius) for o in scene.obstacles
        if o.kind!=LW.WorldFeatures.OTHER)==original_circles
    @test_throws ArgumentError LW.district_plot(island,land.seed,(1,2),128,1)
    @test_throws ArgumentError LW.district_plot(island,land.seed,(-1900,-1900),128,1)
    @test_throws ArgumentError LW.validate_district(scene,true,2,0)
    @test_throws ArgumentError LW.validate_district(merge(scene,(food_season=(period_days=1,),)),true,1,0)
    input=JSON3.read(JSON3.write(scene))
    LW.validate_district(input,true,1,0)
    @test LW.landscape_material(input.landscape,(land.extent[2],0.))=="outside"
    ground=LW.DistrictGround(identity,Tuple(input.landscape.extent))
    @test LW.ground_clear(ground,(land.extent[1]+.2,0.),.2)
    @test !LW.ground_clear(ground,(land.extent[2]-.1,0.),.2)
    houses=LW.personal_houses(input,LW.IDS)
    @test length(houses)==length(LW.IDS)
    @test all(h->LW.district_dry(land,h.x,h.z,h.radius+LW.PERSONAL_HOUSE_DEFAULTS.clearance),houses)
    @test all(t->LW.district_dry(land,t.x,t.z,t.radius),LW.camp_torches(input,houses))
    water=LW.district_center(land,findfirst(==(H.WATER),land.surface))
    @test !LW.district_dry(land,water...,.2)
    @test LW.landscape_resistance(land,water)==3.
    legacy=LW.native_landscape_scene(97).landscape
    @test LW.landscape_material(legacy,(LW.river_x(legacy.phase,6.),6.))=="water"

    sites=LW.clay_sites(input)
    @test !isempty(sites) && all(s->LW.district_river_bank(land,LW.district_cell(land,s.position)),sites)
    resources=LW.scene_tree_resources(input,input.tree_visual_seed)
    @test Set(f.food_kind for f in scene.food)==Set((1,3,5))
    for (i,f) in enumerate(scene.food)
        if LW.fishing_site(f)
            @test LW.district_river_bank(land,LW.district_cell(land,(f.x,f.z)))
        else
            tree=only(t for t in values(resources.trees) if t.food_index==i)
            @test tree.kind==(f.food_kind==LW.RDLBody.RAW_ACORN ? :nut : :fruit)
        end
    end
    initial=[f.stock for f in scene.food]
    stock=copy(initial)
    @test LW.district_replenish!(stock,scene.food,land,1)==0
    fill!(stock,0)
    for day in 1:360
        before=copy(stock)
        added=LW.district_replenish!(stock,scene.food,land,day)
        @test sum(stock)-sum(before)==added && all(before .<= stock .<= initial)
    end
    for (i,f) in enumerate(scene.food)
        production=land.production[i]
        if f.food_kind==LW.RDLBody.RAW_ACORN
            @test sum(production[181:270])>sum(production[1:90])
        elseif f.food_kind==LW.RDLBody.FRUIT_FOOD
            @test sum(production[91:180])>sum(production[271:360])
        end
    end
    @test stock==initial
    # The island generator benefits from compilation. For two very short days,
    # compiling all of lw_day twice (fresh/resumed) costs more than the trial.
    mktempdir() do dir
        autumn=merge(land,(first_day=deer.ISLAND_YEAR.midpoints[3],))
        write(joinpath(dir,"scene.json"),JSON3.write(merge(scene,(landscape=autumn,))))
        script=joinpath(@__DIR__,"restart.jl")
        root=normpath(joinpath(@__DIR__,"../.."))
        run(`$(Base.julia_cmd()) --startup-file=no --project=$root --compile=min -O0 -t1 $script $dir`)
    end
end
