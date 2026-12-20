using Test, JSON3
include("../../src/lw/LW.jl")

light(x,z;intensity=.04)=(x=Float64(x),z=Float64(z),radius=.08,height=1.4,
    color="orange",solid=false,light_source=intensity)

@testset "Food sight circle retains world references and live stock" begin
    food=Any[(x=0.,z=nextfloat(12.)),(x=0.,z=12.),(x=0.,z=-1.),
        (x=0.,z=1.25),(x=0.,z=nextfloat(1.25)),(x=1.,z=1.,acquisition="fishing")]
    points=LW.prepare_food_points(food)
    stock=[1,1,1,0,0,0]
    function see(sites;obstacles=[],known=(3,4),ambient=1.,lighting=nothing)
        LW.visible_food_sites((0.,0.),0.,food,stock,obstacles,known,ambient,lighting,sites)
    end
    visible,empty_sites,coverage=see(points)
    @test [f["ref"] for f in visible]==[5,1]
    @test visible[1]["acquisition"]=="fishing" && visible[2]["distance"]==12.
    @test empty_sites==[3] && coverage=="complete"
    @test isempty(see(points;known=())[2])
    @test see(nothing)==see(points)
    wall=LW.RDLMigrationProbe.Circle(0.,.6,.1)
    blocked=see(points;obstacles=[wall])
    @test isempty(blocked[2]) && only(blocked[1])["ref"]==5
    @test isempty(see(points;ambient=0.)[1])
    lit=LW.prepare_local_lighting([light(0.,12.)])
    @test only(see(points;ambient=0.,lighting=lit)[1])["ref"]==1
    # The point stays put while the observed condition and quantity change.
    food[4]=merge(food[4],(condition=2,appearance="spoiled"))
    stock[4]=1
    changed=see(points)
    @test isempty(changed[2]) && first(changed[1])["condition"]==2
    @test first(changed[1])["appearance"]=="spoiled"
    # Dropping uses the uncached path for appended and recycled slots.
    push!(food,(x=0.,z=.5));push!(stock,1)
    @test first(see(nothing)[1])["ref"]==6
    food[7]=(x=0.,z=18.)
    @test first(see(nothing)[1])["ref"]==3
    tied=fill((x=0.,z=1.),6)
    limited=LW.visible_food_sites((0.,0.),0.,tied,ones(Int,6),[],(),1.,nothing,LW.prepare_food_points(tied))
    @test limited[3]=="partial" && [f["ref"] for f in limited[1]]==collect(0:4)
end

@testset "target lighting for ground, food, home and obstacle evidence" begin
    world=LW.world(true);empty!(world.obstacles)
    actor=first(LW.IDS);world.positions[actor]=(0.,0.)
    headings=Dict(id=>0. for id in LW.IDS)
    now=11_520_000_000;source="ob:$now:$actor";wear=LW.GroundWear(17_280_000_000)
    near=LW.prepare_local_lighting([light(0,0)])
    distant=LW.prepare_local_lighting([light(1,4)])
    dark_ground=LW.ground_appearance(world,actor,headings,wear,now;illumination=0.)
    lit_ground=LW.ground_appearance(world,actor,headings,wear,now;illumination=0.,lighting=near)
    @test all(cell->cell["status"]=="occluded",dark_ground["cells"])
    @test any(cell->cell["status"]=="sampled",lit_ground["cells"])
    @test all(cell->cell["status"]=="occluded",filter(cell->cell["distance"]==4,lit_ground["cells"]))
    @test LW.ground_appearance(world,actor,headings,wear,now;illumination=1.)==
        LW.ground_appearance(world,actor,headings,wear,now;illumination=1.,lighting=near)
    food=[(x=0.,z=4.,stock=1)]
    @test isempty(LW.perceive_movement(world,actor,headings,food,[1];illumination=0.).visible)
    @test length(LW.perceive_movement(world,actor,headings,food,[1];illumination=0.,lighting=distant).visible)==1
    @test isempty(LW.perceive_movement(world,actor,headings,food,[1];illumination=0.,lighting=near).visible)
    near_food=[(x=0.,z=.9,stock=0)]
    @test isempty(LW.perceive_movement(world,actor,headings,near_food,[0];known_food_sites=(0,),illumination=0.).empty_sites)
    @test LW.perceive_movement(world,actor,headings,near_food,[0];known_food_sites=(0,),illumination=0.,lighting=near).empty_sites==[0]
    @test LW.home_observation(world,actor,headings,(0.,4.);range=6,illumination=0.)===nothing
    @test LW.home_observation(world,actor,headings,(0.,4.);range=6,illumination=0.,lighting=distant)!==nothing
    @test LW.home_observation(world,actor,headings,(0.,4.);range=6,illumination=0.,lighting=near)===nothing
    rock=(x=0.,z=4.,radius=.25,height=2.,color="gray",solid=true)
    rock_light=LW.prepare_local_lighting([light(-1,3.5),rock])
    @test isempty(LW.lateral_obstacles([rock],(0.,0.),0.,source;illumination=0.)["items"])
    @test length(LW.lateral_obstacles([rock],(0.,0.),0.,source;illumination=0.,lighting=rock_light)["items"])==1
    clear_view=LW.lateral_obstacles([], (0.,0.),0.,source;illumination=0.,lighting=near)
    @test .6<clear_view["sampled_range"]<4.
    island=LW.prepare_local_lighting([light(0,8)])
    island_view=LW.lateral_obstacles([], (0.,0.),0.,source;illumination=0.,lighting=island)
    @test all(row->row["distance"]≈.6,island_view["samples"])
    # A lit far surface is visible without certifying the intervening dark floor.
    far_rock=merge(rock,(z=9.,))
    far_lighting=LW.prepare_local_lighting([light(0,8),far_rock])
    far_view=LW.lateral_obstacles([far_rock],(0.,0.),0.,source;illumination=0.,lighting=far_lighting)
    @test length(far_view["items"])==1
    @test all(row->row["status"]!="clear" || row["distance"]≈.6,far_view["samples"])
    @test isempty(LW.rho_openings(LW.rho_map(dark_ground,far_view,"coarse")))
    # A moving observation needs a fresh light/shadow check, rather than using
    # daylight or the previously lit face as new current evidence.
    for scheduling in (LW.predicted_skyline!,LW.interval_skyline!)
        state=LW.skyline_state();samples=Ref(0)
        sample()=(samples[]+=1;LW.D("source"=>"sample","coverage"=>"complete","features"=>Any[]))
        scheduling(sample,state,nothing,0,"0";enabled=true,illumination=0.,lighting=near)
        receipt=LW.D("forward"=>.1,"right"=>0.,"yaw"=>0.,"after_us"=>1_000_000)
        scheduling(sample,state,receipt,1_000_000,"1";enabled=true,illumination=0.,lighting=near)
        @test samples[]==2
        cache=state[scheduling===LW.predicted_skyline! ? "prediction" : "interval_observation"]
        @test scheduling===LW.predicted_skyline! ? cache["reason"]=="local_light_motion" : cache["reasons"]["local_light_motion"]==1
    end
end

@testset "normal LW uses static lighting and restores it once" begin
    # Deliberately short clock and awake cognition are test settings only.
    scene=merge(LW.native_scene(9),(sleep_external_gate=false,))
    clock=merge(LW.native_clock(),(day_us=16_000_000,
        phase_boundaries_us=[0,4_000_000,8_000_000,16_000_000],quiet_night_us=16_000_000,sleep_rest_us=8_000_000))
    navigation=(basic_loop=true,landmark_routes=true,ground_perception=true,
        ground_continuity=true,continuous_descent=true,rho_profile="coarse",skyline_mode="subrays")
    mktempdir() do checkpoints
        initial=LW.lw_day(scene,clock;days=1,navigation...,checkpoint_dir=checkpoints)
        restored=LW.lw_day(scene,clock;days=2,navigation...,resume_from=joinpath(checkpoints,"day-001.jls"))
        full=LW.lw_day(scene,clock;days=2,navigation...)
        @test !isempty(initial["world_checkpoint"]["camp_torches"])
        @test restored["final_agents"]==full["final_agents"]
        @test restored["counts"]==full["counts"]
        for actor in LW.IDS
            observation=full["ground_continuity"][actor]["structures"]["observation"]
            @test 24_000_000<=observation["source"]["capture_us"]<32_000_000
        end
    end
end
