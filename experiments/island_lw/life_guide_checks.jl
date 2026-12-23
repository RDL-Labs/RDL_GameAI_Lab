# Geometry + attendance only, optionally using a saved scene. The full day exercises the
# real demonstration, voluntary practice, body, learning and shared island.
include("life_391.jl")

function guide_fixture()
    camp=LW.district_camp_features()
    site=(seed=1,origin=(0.,0.))
    obstacles=LW.district_obstacles(site,(obstacles=(),))
    scene=(home=LW.ISLAND_DISTRICT.local_home,positions=LIFE_STARTS,
        hearing=true,personal_houses=true,food=NamedTuple[],food_batch_expiry=true,tree_visual_seed=1,
        visual_landmarks=[camp.fire],food_facilities=camp.facilities,obstacles=obstacles)
    (;scene,clock=(day_us=DAY*1_000_000,))
end

function guide_checks(dir=nothing)
    input=dir===nothing ? guide_fixture() : JSON3.read(read(joinpath(dir,"input.json"),String))
    scene=merge(dir===nothing ? input.scene : NamedTuple(input.scene),LIFE_COURSE)
    println("Fixed robot course ",LIFE_COURSE,". Synthetic late practice/arrival, then real sight and motion.")
    w=LW.moving_world(scene)
    teacher=LW.configured_processing_teacher_for_camp(scene,LW.food_facilities(scene);
        day_us=input.clock.day_us)
    LW.configured_camp_guide_setup!(teacher,(configured_camp_guide=false,),true)
    @test !haskey(teacher,"camp_guide")
    LW.configured_camp_guide_setup!(teacher,scene,true)
    teacher["status"]="complete"
    g=teacher["camp_guide"]
    base=teacher["position"]
    home=Tuple(scene.home)
    ground=dir===nothing ? LW.DistrictGround(identity,(-64.,64.,-58.,70.)) :
        LW.DistrictGround(identity,Tuple(scene.landscape.extent),LW.district_coast(scene.landscape))
    houses=LW.personal_houses(scene,LW.IDS)
    visuals=vcat(collect(scene.obstacles),collect(scene.visual_landmarks),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),
        LW.camp_torches(scene,houses))
    objects=LW.prepare_landmark_objects(visuals,LW.scene_tree_resources(scene,scene.tree_visual_seed))
    maps=Dict(a=>LW.D("processing_teaching"=>LW.D("completed_us"=>500_000_000,"lessons"=>["acorn","fish"])) for a in LW.IDS)
    states=Dict(a=>LW.D("camp_landmark"=>LW.configured_camp_landmark_state()) for a in LW.IDS)
    mark(a)=states[a]["camp_landmark"]
    yaw=Dict(a=>atand((base.-w.positions[a])...) for a in LW.IDS)
    tick(sec;roster=LW.IDS,night=false)=LW.configured_camp_guide_tick!(teacher,maps,states,w,scene,ground,
        roster,sec*1_000_000,night)
    late=last(LW.IDS)
    lesson=maps[late]["processing_teaching"]
    lesson["completed_us"]=nothing
    tick(1300)
    @test g["departed_us"]===nothing && teacher["position"]==base
    lesson["completed_us"]=1301_000_000
    tick(1302;roster=LW.IDS[1:end-1])
    @test g["departed_us"]===nothing
    w.positions[late]=(1.8,6.)
    frame=tick(1303)
    @test g["departed_us"]===nothing
    lost=LW.configured_camp_guide_plan!(frame,mark(late),late,90.,1303_000_000,nothing,false,nothing)
    @test lost["action"]=="scan"
    approach=LW.configured_camp_guide_plan!(frame,mark(late),late,-90.,1303_000_000,nothing,false,nothing)
    @test approach["action"]=="walk"
    w.positions[late]=LIFE_STARTS[end]
    blocked=0
    for sec in 1304:2504
        w.seconds=sec
        p=teacher["position"]
        frame=tick(sec)
        frame===nothing && break
        @test LW.movement_clear(w,p,teacher["position"],ground)
        @test hypot((p.-teacher["position"])...)<=LW.CAMP_GUIDE_RULES.stride+1e-9
        for a in LW.IDS
            pos=w.positions[a]
            view=LW.configured_camp_landmark_view(objects,pos,yaw[a])
            sight=LW.home_observation(w,a,yaw,home;illumination=1.)
            LW.configured_camp_landmark_observe!(mark(a),view,sight,true,sec*1_000_000)
            at_home=sight!==nothing && sight["distance"]<=1.25
            rays=LW.lateral_obstacles(scene.obstacles,pos,yaw[a],"ob:$sec:$a")
            plan=LW.configured_camp_guide_plan!(frame,mark(a),a,yaw[a],sec*1_000_000,view,at_home,rays)
            if plan["action"]=="walk"
                yaw[a]=LW.wrap_angle(yaw[a]+plan["approach_angle"])
                q=pos.+plan["approach_span"].*sincosd(yaw[a])
                LW.movement_clear(w,pos,q,ground) ? (w.positions[a]=q) : (blocked+=1)
            else
                yaw[a]=LW.wrap_angle(yaw[a]+plan["scan_angle"])
            end
        end
    end
    println((;departed=g["departed_us"],ended=g["ended_us"],phase=g["phase"],blocked,
        stages=[mark(a)["stage"] for a in LW.IDS]))
    @test g["departed_us"]==1304_000_000
    @test g["phase"]=="returned" && length(g["stops_us"])==7
    @test blocked==g["blocked_ticks"]==0
    @test hypot((teacher["position"].-base)...)<1e-6
    @test all(a->mark(a)["tour_completed"] && mark(a)["learned"] && mark(a)["outside_checked"] &&
        count(r->r["kind"]=="entrance_view",mark(a)["records"])==6,LW.IDS)
    @test all(a->hypot((w.positions[a].-home)...)<=1.25,LW.IDS)
    @test tick(2600)===nothing
    # Timeout cannot fabricate a visit, and a missing landmark cannot earn it.
    LW.configured_camp_guide_setup!(teacher,scene,true)
    for a in LW.IDS
        states[a]["camp_landmark"]=LW.configured_camp_landmark_state()
    end
    tick(3000)
    t=teacher["camp_guide"]
    @test t["departed_us"]==3000_000_000
    @test tick(4200)===nothing && t["reason"]=="tour_timeout"
    @test !any(a->mark(a)["tour_completed"],LW.IDS)
    unseen=mark(late)
    LW.configured_camp_stop_view!(unseen,1,4201,nothing,LW.D())
    @test unseen["stage_views"]==0
    LW.configured_camp_guide_setup!(teacher,scene,true)
    @test tick(11520;night=true)===nothing && teacher["camp_guide"]["reason"]=="night"
    # Even if placed directly in front of the tower facing north, the
    # instructor cannot jump through the wall and tries a lateral step.
    path=merge(scene,(configured_camp_guide_heading=0.,))
    teacher["position"]=(0.,7.4)
    LW.configured_camp_guide_setup!(teacher,path,true)
    g=teacher["camp_guide"];g["stage"]=1
    p=teacher["position"]
    @test !LW.movement_clear(w,p,(0.,7.65),ground)
    LW.configured_guide_advance!(teacher,g,w,path,ground,0,1.,nothing)
    @test LW.movement_clear(w,p,teacher["position"],ground)
    @test !iszero(teacher["position"][1])
end

if abspath(PROGRAM_FILE)==@__FILE__
    @testset "First-day cohort follows the visible instructor" begin
        guide_checks()
        isempty(ARGS) || guide_checks(only(ARGS))
    end
end
