using Test, JSON3
include("../../src/lw/LW.jl")
const deer=LW.LWGrazing.DeerHerd
const H=LW.LWGrazing.H

@testset "Passive island window without a saved run" begin
    # A 16 LW square centred at (2,6). East and north edges are exclusive.
    n=12
    terrain=(;n,surface=fill(H.GRASSLAND,n,n),zone=ones(UInt8,n^2),elevation=zeros(Float32,n^2))
    world=(grass=ones(n^2),obstacles=[(x=4.,z=6.,radius=.5)])
    animals=(x=[-6.,3.,10.,4.,3.],z=[-2.,6.,6.,14.,7.])
    alive=Bool[true,false,true,true,true]
    herd=(;world,animals,alive,tick=LW.native_clock().day_us÷1_000_000)
    pasture=(;world,map=terrain,elapsed_days=1)
    island=(;herd,pasture)
    cells=fill(deer.MeadowCell(0.,1.,.5,.25,.25),n^2)
    vegetation=(map=terrain,day=1,cells=cells)
    patches=Dict(28=>deer.AcornPatch(remaining=0.),29=>deer.AcornPatch(remaining=.25))
    ground=(;world,vegetation,acorns=(;patches))
    forage=(;ground,sasa=zeros(n^2),patches=Dict(),supply=deer.DEER_BROWSE)
    project(a,b)=LW.island_observation_window(a,b;anchor=(2,6),side=16)
    snap=project(island,forage)
    @test [d.id for d in snap.deer]==[1,5]
    @test (snap.deer[1].x,snap.deer[1].z)==(-8.,-2.)
    @test snap.cells[1].world_id==28
    @test snap.cells[1].plants.has_patch && snap.cells[1].plants.acorns==0.
    @test !snap.cells[3].plants.has_patch
    @test only(snap.obstacles)==LW.RDLMigrationProbe.Circle(2.,6.,.5)
    @test_throws DimensionMismatch LW.district_deer(snap.landscape,animals,alive[1:4])
    @test_throws ArgumentError project(merge(island,(herd=merge(herd,(tick=1,)),)),forage)
    @test_throws ArgumentError project(island,deepcopy(forage))
    snap.landscape.surface[1]=H.WATER
    @test terrain.surface[28]==H.GRASSLAND
    patches[29].remaining=0.
    animals.x[5]=12.
    @test snap.cells[2].plants.acorns==.25 && snap.deer[2].x==1.
    @test length(project(island,forage).deer)==1
end

@testset "Coastal districts retain ocean geometry and river access" begin
    # Centre cell is ocean. All comparisons must work with a dry first cell.
    land=(rule=LW.ISLAND_DISTRICT_RULE,surface=fill(H.GRASSLAND,9),
        cell=2,n=3,extent=(-2.,4.,-2.,4.))
    @test LW.district_coast(land)===nothing
    land.surface[5]=H.OCEAN
    land.surface[4]=H.BANK
    @test LW.landscape_material(land,(1.,1.))=="water"
    @test !LW.district_dry(land,-.1,1.,.2)
    @test !LW.district_river_bank(land,4)
    w=(obstacles=(),)
    for data in (land,JSON3.read(JSON3.write(land)))
        grid=LW.prepare_ground_lookup(data)
        ground=LW.DistrictGround(identity,grid.extent,LW.district_coast(grid))
        @test !LW.ground_clear(ground,(1.,1.),.2)
        @test !LW.movement_clear(w,(-1.,1.),(3.,1.),ground)
        @test !LW.movement_clear(w,(-.3,.1),(.1,-.3),ground)
        @test LW.movement_clear(w,(-.3,1.),(-.3,-1.),ground)
        @test !LW.movement_clear(w,(-.3,1.),(-.1,1.),ground)
        @test !LW.movement_clear(w,(-.3,1.),(-1.9,1.),ground)
    end
    land.surface[5]=H.WATER
    land.surface[9]=H.OCEAN
    @test LW.district_river_bank(land,4)
    ground=LW.DistrictGround(identity,land.extent,LW.district_coast(land))
    @test LW.movement_clear(w,(-1.,1.),(3.,1.),ground)
    @test LW.landscape_resistance(land,(1.,1.))==3.
    @test_throws ArgumentError LW.district_material(0)
    terrain=(n=12,surface=fill(H.GRASSLAND,12,12))
    terrain.surface[6,6]=H.OCEAN
    @test_throws ArgumentError LW.district_plot(terrain,1,(0,6),16,1)
end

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

    @testset "Repeated ground queries" begin
        @test LW.prepare_ground_lookup(nothing)===nothing
        @test LW.prepare_ground_lookup(legacy)===legacy
        @test LW.prepare_ground_lookup(land).surface===land.surface
        grid=LW.prepare_ground_lookup(input.landscape)
        @test all(eachindex(land.surface)) do k
            p=LW.district_center(land,k)
            LW.district_cell(grid,p)==k &&
                LW.landscape_material(grid,p)==LW.landscape_material(land,p) &&
                LW.landscape_resistance(grid,p)==LW.landscape_resistance(land,p)
        end
        west,east,south,north=land.extent
        for p in ((west,south),(east,0.),(0.,north),water)
            @test LW.landscape_material(grid,p)==LW.landscape_material(input.landscape,p)
        end
    end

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
