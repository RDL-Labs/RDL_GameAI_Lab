using JSON3, Test
include("four_actors.jl")
include("village_report.jl")

@testset "A village on the existing clearing" begin
    cfg=LW.ISLAND_DISTRICT
    camp=LW.district_camp_features(;shellfish=true)
    obstacles=LW.district_obstacles((seed=1,origin=(0.,0.)),(obstacles=(),))
    base=(home=collect(cfg.local_home),personal_houses=true,food=NamedTuple[],
        obstacles=obstacles,food_facilities=camp.facilities,visual_landmarks=[camp.fire])
    @test LW.island_village(base,"auto")===base
    @test_throws ArgumentError LW.island_village(base,"typo")
    initial=LW.personal_houses(base,LW.IDS)
    @test [(h.x,h.z) for h in initial]==[(-4.,2.),(-2.,2.),(0.,2.),(2.,2.)]
    village=LW.island_village(base,"four_houses")
    houses=LW.personal_houses(village,LW.IDS)
    @test houses==LW.personal_houses(JSON3.read(JSON3.write(village)),LW.IDS)
    @test [h.rest_position for h in houses]==[(-3.4,8.),(-2.8,3.2),(3.4,7.8),(2.8,3.2)]
    @test all(h->hypot((h.entrance.-h.rest_position)...)≈h.radius,houses)
    @test [h.storage_owner for h in houses]==collect(LW.IDS)
    @test village.obstacles===base.obstacles && village.food_facilities===base.food_facilities
    @test length(village.visual_landmarks)==3 && first(village.visual_landmarks)==camp.fire
    @test all(m->!m.solid && iszero(m.light_source),village.visual_landmarks[2:end])
    # The tower already occupies the north proposal. The canopy now occupies
    # the west proposal too. Each house must still have its own torch.
    torches=LW.camp_torches(village,houses)
    @test Set(t.id for t in torches)==Set(["camp_torch:common:1","camp_torch:common:4",
        ("camp_torch:"*owner for owner in LW.IDS)...])
    @test setdiff([t.id for t in LW.camp_torches(base,initial)],[t.id for t in torches])==
        ["camp_torch:common:3"]
    expanded=LW.personal_houses(village,(LW.IDS...,"newcomer"))
    @test expanded[1:4]==houses
    @test all(h->hypot((h.rest_position.-last(expanded).rest_position)...)>=
        2h.radius+LW.PERSONAL_HOUSE_DEFAULTS.clearance,houses)
    @test_throws ArgumentError LW.personal_houses(merge(village,(food=[(x=-3.4,z=8.)],)),LW.IDS)
    for offsets in (((0.,0.),),((NaN,2.),),((3.,3.),(3.2,3.2)),((1.,),))
        @test_throws ArgumentError LW.personal_houses(merge(base,(personal_house_settings=(;offsets),)),LW.IDS)
    end
end

@testset "Joined island projects the same plots without moving the food or teacher" begin
    terrain=LW.LWGrazing.H
    land=(rule=LW.ISLAND_DISTRICT_RULE,seed=1,n=8,cell=2,extent=(-8.,8.,-2.,14.),
        surface=fill(terrain.GRASSLAND,64),first_day=435,origin=(1748.,80.))
    window=(landscape=land,obstacles=(),cells=[(;world_id=i) for i in 1:64],deer=())
    ground=(acorns=(patches=Dict(),),)
    seats=((0.,6.85),(-.65,6.85),(-.65,5.15),(0.,5.15))
    project(options)=LW.island_life_scene(window,ground,LW.LWGrazing.DeerHerd,seats,options)
    row=project((;))
    village=project((village_layout="four_houses",))
    @test !hasproperty(row.scene,:personal_house_settings)
    @test village.cells==row.cells && village.scene.food==row.scene.food
    @test village.scene.food_facilities==row.scene.food_facilities && village.scene.positions==seats
    @test length(village.scene.visual_landmarks)==3
    @test LW.validate_district(village.scene,false,1,0)===nothing
    houses=LW.personal_houses(village.scene,LW.IDS)
    @test houses[4].rest_position==(2.8,3.2)
    land.surface[LW.district_cell(land,houses[4].rest_position)]=terrain.OCEAN
    @test_throws ArgumentError LW.personal_houses(village.scene,LW.IDS)
end

@testset "Proximity, waking, alternating sight and reciprocal sight" begin
    houses=[(rest_position=(0.,0.),radius=.6) for _ in 1:4]
    frame(sec,code;awake=true,gap=.8)=(;sec,positions=[(0.,0.),(gap,0.),(10.,0.),(11.,0.)],
        active=[awake,true,false,false],sight=[code,0,0,0,0,0])
    trace=[frame(0,3),frame(1,2;awake=false),frame(2,1),frame(3,2),frame(4,0;gap=2.),
        frame(5,3),frame(6,0),frame(7,3),frame(8,0;gap=2.),frame(9,2;awake=false)]
    result=village_passes(trace,(0.,0.),6.,1.25,houses)
    @test (result.passes,result.joint_passes,result.inactive_at_home)==(3,2,1)
    @test (result.mutual,result.pair_seconds,result.one_way)==(1,2,4)
    @test result.met_pairs==["AB"]
end
