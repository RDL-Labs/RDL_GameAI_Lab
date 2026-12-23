# Geometry only, on an archived first-day input. Keep the actual tower,
# camp visuals and vision. No movement overrides in the living simulation.
include("life_391.jl")

function probe_tour(input,world,objects,row;course_yaw=0.)
    scene=input.scene
    home=Tuple(scene.home)
    position=world.positions[row.actor]
    ground=LW.DistrictGround(identity,Tuple(scene.landscape.extent),LW.district_coast(scene.landscape))
    teacher=LW.configured_processing_teacher_for_camp(scene,LW.food_facilities(scene);
        day_us=input.clock.day_us)
    yaw=atand((teacher["position"].-position)...)
    tour=LW.configured_camp_landmark_state()
    sn,cs=sincosd(course_yaw)
    steps=0
    for sec in row.course.tour_start_s:DAY-1
        # Rotate only the instructional frame, never the sightline or map.
        dx,dz=position.-home
        local_point=home.+(dx*cs-dz*sn,dx*sn+dz*cs)
        local_yaw=yaw-course_yaw
        seen=LW.configured_camp_landmark_view(objects,position,yaw)
        plan=LW.configured_camp_landmark_tour!(tour,home,local_point,local_yaw,sec,seen,
            scene.reserve[1],0.,sec*1_000_000,input.clock;experience=scene.configured_camp_experience)
        plan===nothing && break
        if plan["action"]=="walk"
            yaw=LW.wrap_angle(yaw+plan["approach_angle"])
            target=position.+plan["approach_span"].*sincos(deg2rad(yaw))
            if !LW.movement_clear(world,position,target,ground)
                hits=findall(o->LW.segment_hit(position,target,o,LW.HUMAN_COLLISION_RADIUS),world.obstacles)
                return (;steps,position,target,blocked=sec,hits,finished=nothing)
            end
            position=target
            steps+=1
        else
            yaw=LW.wrap_angle(yaw+plan["scan_angle"])
        end
        tour["tour_completed"] && return (;steps,blocked=nothing,finished=sec)
    end
    dx,dz=home.-position
    d=hypot(dx,dz)
    obscuring=filter(objects) do obj
        obj.height>=1 && (obj.x,obj.z)!=home || return false
        hit=LW.RDLMigrationProbe.ray_hit(position,(dx/d,dz/d),LW.RDLMigrationProbe.Circle(obj.x,obj.z,obj.radius))
        hit!==nothing && hit<d-LW.ISLAND_DISTRICT.fire_radius
    end
    (;steps,blocked=nothing,finished=nothing,stage=tour["stage"],position,
        obscuring=[(o.x,o.z,o.radius) for o in obscuring])
end

function check_tour_geometry(dir)
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    report=JSON3.read(read(joinpath(dir,"life_391.json"),String))
    scene=input.scene
    world=LW.moving_world(scene)
    houses=LW.personal_houses(scene,LW.IDS)
    visuals=vcat(collect(scene.obstacles),collect(scene.visual_landmarks),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),
        LW.camp_torches(scene,houses))
    objects=LW.prepare_landmark_objects(visuals,LW.scene_tree_resources(scene,scene.tree_visual_seed))
    tower=only(i for (i,o) in enumerate(scene.obstacles) if o.world_id==0)
    for row in report.population
        forward=probe_tour(input,world,objects,row)
        println(row.actor," north ",forward)
        println(" south ",probe_tour(input,world,objects,row;course_yaw=180.))
        @test forward.blocked==row.course.first_blocked_s
        @test forward.steps==row.course.walk_status.performed
        @test forward.hits==[tower]
    end
    # Only a local sensitivity check. These headings are never injected into
    # the day, the movement policy or the camp memory.
    for angle in 15:15:345
        completion=[probe_tour(input,world,objects,row;course_yaw=angle).finished
            for row in report.population]
        all(!isnothing,completion) && println("all six stops at ",angle," degrees: ",completion)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    @testset "Replay the first obstruction on the island course" begin
        check_tour_geometry(only(ARGS))
    end
end
