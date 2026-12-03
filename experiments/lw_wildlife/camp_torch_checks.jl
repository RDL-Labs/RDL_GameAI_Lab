using Test, JSON3, Random
include("../../src/lw/LW.jl")

@testset "camp torches: visible world markers, no action shortcuts" begin
    scene=merge(LW.native_scene(9),(obstacles=NamedTuple[],low_obstacles=NamedTuple[],food=NamedTuple[],
        visual_landmarks=[(x=0.,z=4.,radius=1.2,height=4.,color="orange",solid=false,light_source=16.)]))
    houses=LW.personal_houses(scene,LW.IDS)
    original=deepcopy(scene)
    torches=LW.camp_torches(scene,houses)
    @test length(torches)==4+length(houses)
    @test length(unique(t.id for t in torches))==length(torches)
    @test all(t->!t.solid && t.radius<1 && t.light_source>0,torches)
    @test scene==original
    @test LW.camp_torches(scene,houses)==torches
    @test isempty(LW.camp_torches(merge(scene,(camp_torches=false,)),houses))
    @test isempty(LW.camp_torches(merge(scene,(personal_houses=false,)),houses))
    @test_throws ErrorException LW.camp_torches(merge(scene,(camp_torch_settings=(light_source=-1.,),)),houses)
    Random.seed!(92);expected=rand();Random.seed!(92)
    LW.camp_torches(scene,houses)
    @test rand()==expected
    # A torch can be detected at night although its ordinary shape is too far.
    target=torches[1]
    observation=LW.landmark_fan([target],(target.x,target.z-8.),0.,"torch-night";night=true,all_colors=true)
    @test isempty(observation["features"])
    @test length(observation["lights"])==1
    @test !haskey(observation["lights"][1],"id") && !haskey(observation["lights"][1],"position")
    blocking=(x=target.x,z=target.z-4.,radius=.5,height=3.,color="gray",solid=true,light_source=0.)
    @test isempty(LW.light_fan([target,blocking],(target.x,target.z-8.),0.;night=true))
    blocked_scene=merge(scene,(obstacles=[merge(blocking,(x=target.x,z=target.z,))],))
    @test all(t->t.id!=target.id,LW.camp_torches(blocked_scene,houses))
end

@testset "LW camp torches rebuild once on checkpoint restore" begin
    # Short observation fixture: keep cognition awake to exercise both day and
    # night adapters; this override is not a production sleep rule.
    scene=merge(LW.native_scene(9),(sleep_external_gate=false,local_lighting=false,))
    clock=merge(LW.native_clock(),(day_us=16_000_000,
        phase_boundaries_us=[0,4_000_000,8_000_000,16_000_000],quiet_night_us=16_000_000,
        sleep_rest_us=8_000_000))
    navigation=(basic_loop=true,landmark_routes=true,ground_perception=true,
        ground_continuity=true,continuous_descent=true,rho_profile="coarse")
    mktempdir() do checkpoints
        initial=LW.lw_day(scene,clock;days=1,navigation...,checkpoint_dir=checkpoints)
        restored=LW.lw_day(scene,clock;days=2,navigation...,resume_from=joinpath(checkpoints,"day-001.jls"))
        full=LW.lw_day(scene,clock;days=2,navigation...)
        @test initial["world_checkpoint"]["camp_torches"]==LW.camp_torches(scene,LW.personal_houses(scene,LW.IDS))
        @test restored["world_checkpoint"]["camp_torches"]==full["world_checkpoint"]["camp_torches"]
        @test restored["final_agents"]==full["final_agents"]
        @test restored["counts"]==full["counts"]
        for actor in LW.IDS
            observation=full["ground_continuity"][actor]["structures"]["observation"]
            # Busy/rest attention may skip the final tick; require a genuine
            # second-night frame rather than a specific action-dependent tick.
            @test 24_000_000<=observation["source"]["capture_us"]<32_000_000
            @test all(n->hypot(n["point"]...)<=.6+1e-10,
                filter(n->n["layer"]=="obstacle",observation["nodes"]))
        end
    end
end

if !isempty(ARGS)
    input=JSON3.read(read(ARGS[1],String));scene=input.scene
    owners=get(scene,:experimental_actor_ids,LW.IDS)
    houses=LW.personal_houses(scene,owners)
    torches=LW.camp_torches(scene,houses)
    existing=vcat(collect(scene.obstacles),collect(get(scene,:visual_landmarks,Any[])))
    visual_objects=vcat(existing,LW.personal_house_visuals(houses),LW.food_facility_visuals(LW.food_facilities(scene)),torches)
    visible_from_houses=[(owner=h.owner,max_visible_lights=maximum(length(LW.light_fan(visual_objects,h.rest_position,yaw;night=true)) for yaw in 0:45:315)) for h in houses]
    report=(existing_lights=count(o->get(o,:light_source,0)>0,existing),added=length(torches),torches=torches,
        house_night_visible_lights=visible_from_houses,
        scope="World placement and night point-light detection; no full day behaviour test")
    if length(ARGS)>1
        ispath(ARGS[2]) && error("fresh evidence file required")
        open(io->JSON3.pretty(io,report),ARGS[2],"w")
    end
    println(JSON3.write(report))
end
