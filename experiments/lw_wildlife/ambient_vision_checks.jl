include("animals_only.jl")
@testset "shared ambient vision" begin
    v=LW.AmbientVision
    @test v.RULE==G.AmbientVision.RULE
    for species in (:human,:predator,:rabbit)
        @test v.range_factor(species,1.)==1.
        @test v.range_factor(species,0.)<v.range_factor(species,.5)<1
    end
    @test v.range_factor(:human,0.)<v.range_factor(:rabbit,0.)<v.range_factor(:predator,0.)
    @test v.range_factor(:human,0.)==.05
    @test v.range_factor(:predator,0.)==.65
    @test v.range_factor(:rabbit,0.)==.50
    @test v.illumination(11519)==1 && v.illumination(11520)==0
    @test v.illumination(17280)==1
    for seconds in (0.,127.,128.,256.)
        @test v.illumination(seconds;day_seconds=128.,night_start=128.)==1.
        @test v.illumination(seconds;day_seconds=128.,night_start=0.)==0.
    end
    for night_start in (-1.,129.,NaN,Inf)
        @test_throws ArgumentError v.illumination(0.;day_seconds=128.,night_start)
    end
    @test_throws ArgumentError v.illumination(0.;day_seconds=0.)
    @test_throws ArgumentError v.illumination(Inf)
    @test_throws ArgumentError v.range_factor(:human,-1.)
    obj=[(actor="",x=0.,z=4.,vx=.1,vz=0.)]
    @test LW.task_motion_notice((0.,0.),0.,obj;illumination=1.)!==nothing
    @test LW.task_motion_notice((0.,0.),0.,obj;illumination=0.)===nothing
    @test isempty(LW.wildlife_view((0.,0.),0.,obj;illumination=0.))
    objects=[(x=0.,z=20.,radius=2.,height=8.,color="red",light_source=1.)]
    @test !isempty(LW.landmark_fan(objects,(0.,0.),0.,"test";all_colors=true)["features"])
    dark=LW.landmark_fan(objects,(0.,0.),0.,"test";night=true,all_colors=true)
    @test isempty(dark["features"]) && !isempty(dark["lights"])
    @test isempty(LW.skyline_fan(objects,(0.,0.),0.,"test";illumination=0.)["features"])
    w=LW.world(true);actor=first(LW.IDS);w.positions[actor]=(0.,0.)
    yaw=Dict(a=>0. for a in LW.IDS)
    food=[(x=0.,z=8.,stock=1)]
    @test length(LW.perceive_movement(w,actor,yaw,food,[1];illumination=1.).visible)==1
    @test isempty(LW.perceive_movement(w,actor,yaw,food,[1];illumination=0.).visible)
    @test LW.home_observation(w,actor,yaw,(0.,8.);range=12,illumination=0.)===nothing
    # Strong darkness must not turn a remembered but unseen food site into an
    # empty-site observation. Near stock and near absence remain observable.
    local_food=[(x=0.,z=.4,stock=1),(x=0.,z=.8,stock=1)]
    daytime=LW.perceive_movement(w,actor,yaw,local_food,[1,1];illumination=1.)
    nighttime=LW.perceive_movement(w,actor,yaw,local_food,[1,1];illumination=0.)
    @test [row["ref"] for row in daytime.visible]==[0,1]
    @test [row["ref"] for row in nighttime.visible]==[0]
    @test LW.perceive_movement(w,actor,yaw,local_food,[0,0];known_food_sites=(0,1),illumination=1.).empty_sites==[0,1]
    @test LW.perceive_movement(w,actor,yaw,local_food,[0,0];known_food_sites=(0,1),illumination=0.).empty_sites==[0]
    @test daytime.surface==nighttime.surface && daytime.walks==nighttime.walks
    # Normal shapes disappear at night while their emitted light can remain.
    near_shape=[(x=0.,z=4.,radius=.25,height=2.,color="red",light_source=1.)]
    @test !isempty(LW.landmark_fan(near_shape,(0.,0.),0.,"day";all_colors=true)["features"])
    dark_shape=LW.landmark_fan(near_shape,(0.,0.),0.,"night";night=true,all_colors=true)
    @test isempty(dark_shape["features"]) && !isempty(dark_shape["lights"])
    @test LW.home_observation(w,actor,yaw,(0.,.4);range=6,illumination=0.)===nothing
    @test LW.home_observation(w,actor,yaw,(0.,.2);range=6,illumination=0.)!==nothing
    # Actual predator visual adapter: same target/geometry, only ambient light differs.
    s,ps=animal_trial_world();empty!(s.world.obstacles);s.world.grass.=0
    s.alive.=false;s.alive[1]=true
    p=ps[1];p.visual.body.x=0.;p.visual.body.z=0.;p.visual.body.heading=0.;p.visual.gaze=0.
    s.animals.x[1]=12.;s.animals.z[1]=0.;p.visual.previous_prey[1]=(11.,0.)
    function seen_count(light)
        p.visual.body.state=P.SEARCH;p.visual.body.target=0;p.visual.gaze=0.
        p.visual.previous_prey[1]=(11.,0.)
        observed=Ref(0)
        G.configured_wildlife_predator_plan!(trial_proxy(s,p),0;illumination=light,
            local_planner=(proxy,observations,t)->(observed[]=length(observations);true))
        observed[]
    end
    @test seen_count(1.)==1
    @test seen_count(0.)==0
    # Actual rabbit adapter, moving predator ahead at distance 7.
    function rabbit_seen(light)
        sw,preds=animal_trial_world();empty!(sw.world.obstacles);sw.world.grass.=0
        sw.alive.=false;sw.alive[1]=true
        sw.animals.x[1]=0.;sw.animals.z[1]=0.;sw.animals.heading[1]=0.;sw.gaze[1]=0.
        preds[1].visual.body.x=7.;preds[1].visual.body.z=0.;preds[1].visual.previous_position=(6.,0.)
        G.prepare!(sw,Tuple{Float64,Float64}[],0;additional_predators=[preds[1].visual],illumination=light)
        sw.seen_actor[1]
    end
    @test rabbit_seen(1.)==1
    @test rabbit_seen(0.)==0
end
@testset "night obstacle structure is bounded by visible range" begin
    world=LW.world(true);empty!(world.obstacles)
    actor=first(LW.IDS);world.positions[actor]=(0.,0.)
    headings=Dict(id=>0. for id in LW.IDS)
    wear=LW.GroundWear(17_280_000_000)
    now=11_520_000_000;source="ob:$now:$actor"
    rocks=[(x=-4.,z=8cosd(30),radius=.5,height=2.,color="red"),
        (x=4.,z=8cosd(30),radius=.5,height=2.,color="red")]
    daylight=LW.lateral_obstacles(rocks,(0.,0.),0.,source;illumination=1.)
    darkness=LW.lateral_obstacles(rocks,(0.,0.),0.,source;illumination=0.)
    @test LW.lateral_obstacles(rocks,(0.,0.),0.,source)==daylight
    @test length(daylight["items"])==2
    @test isempty(darkness["items"])
    @test daylight["sampled_range"]==12.
    @test darkness["sampled_range"]≈.6
    @test darkness["outside_observation"]=="unknown"
    @test length(darkness["samples"])==7
    @test all(row->row["status"]=="clear" && row["distance"]≈.6,darkness["samples"])
    # Near visible surfaces still exist; a farther surface must not become a
    # current obstacle just because its ray was sampled.
    near_rock=[(x=0.,z=.6,radius=.1,height=2.)]
    far_rock=[(x=0.,z=.8,radius=.1,height=2.)]
    near_view=LW.lateral_obstacles(near_rock,(0.,0.),0.,source;illumination=0.)
    @test length(near_view["items"])==1
    @test only(near_view["items"])["forward"]≈.5
    @test isempty(LW.lateral_obstacles(far_rock,(0.,0.),0.,source;illumination=0.)["items"])
    @test_throws ArgumentError LW.lateral_obstacles(rocks,(0.,0.),0.,source;illumination=-1.)
    day_ground=LW.ground_appearance(world,actor,headings,wear,now;illumination=1.)
    dark_ground=LW.ground_appearance(world,actor,headings,wear,now;illumination=0.)
    movement=LW.movement_observation(world,actor,headings,NamedTuple[],Int[];illumination=0.)
    dark_shapes=LW.landmark_fan(rocks,(0.,0.),0.,source;illumination=0.,night=true)
    dark_skyline=LW.skyline_fan(rocks,(0.,0.),0.,source;illumination=0.)
    for profile in ("coarse","fine")
        day_map=LW.rho_map(day_ground,daylight,profile;boxes=true)
        dark_map=LW.rho_map(dark_ground,darkness,profile;boxes=true)
        @test length(LW.rho_opening_candidates(day_map,movement))==1
        @test isempty(LW.rho_opening_candidates(dark_map,movement))
        @test !any(group->group["kind"]=="obstacle",dark_map["groups"])
        dark_pool=LW.observed_cues(dark_shapes,dark_skyline,dark_map,movement,nothing,source;level=2)
        @test isempty(LW.cue_candidates!(LW.cue_stats(),dark_pool,movement,2.,1.))
        @test LW.rho_potential(dark_map,(0.,.5),0.).repulsion==0.
        # Next tick becomes dark: retained structure memory must no longer be
        # presented as currently observed geometry.
        structure_state=LW.structure_memory(actor)
        LW.update_structures!(structure_state,day_map,nothing)
        next_source="ob:$(now+1_000_000):$actor"
        next_ground=deepcopy(dark_ground)
        next_ground["source"]["capture_us"]+=1_000_000
        next_ground["source"]["observation"]=next_source
        next_obstacles=LW.lateral_obstacles(rocks,(0.,0.),0.,next_source;illumination=0.)
        receipt=LW.D("actor"=>actor,"source"=>source,"before_us"=>now,"after_us"=>now+1_000_000,
            "forward"=>0.,"right"=>0.,"yaw"=>0.)
        LW.update_structures!(structure_state,LW.rho_map(next_ground,next_obstacles,profile;boxes=true),receipt)
        @test all(model->model["status"]!="observed" && model["current"]===nothing,structure_state["models"])
    end
end
@testset "light transition invalidates distant visual prediction" begin
    state=LW.skyline_state()
    sample_day()=LW.D("coverage"=>"complete","source"=>"day","features"=>Any[LW.D("color"=>"red","azimuth"=>[-5.,5.],"range_band"=>"far","elevation"=>15)])
    sample_night()=LW.D("coverage"=>"complete","source"=>"night","features"=>Any[])
    LW.interval_skyline!(sample_day,state,nothing,0,"0";enabled=true,illumination=1.)
    receipt=LW.D("forward"=>.1,"right"=>0.,"yaw"=>0.,"after_us"=>1_000_000)
    observed=LW.interval_skyline!(sample_night,state,receipt,1_000_000,"1";enabled=true,illumination=0.)
    @test isempty(observed["features"]) && observed["coverage"]=="complete"
    @test state["interval_observation"]["illumination"]==0.
    w=LW.world(true);a,b=LW.IDS[1:2]
    w.positions[a]=(0.,0.);w.positions[b]=(0.,6.)
    for other in LW.IDS[3:end];w.positions[other]=(100.,100.);end
    @test length(LW.social_sight(w,a,0.,0;illumination=1.)["peers"])==1
    @test isempty(LW.social_sight(w,a,0.,0;illumination=0.)["peers"])
end
