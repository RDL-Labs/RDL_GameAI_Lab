using Test
include("acorn_day.jl")

@testset "Lesson belongs to the observer, never to the village inventory" begin
    maps=Dict(a=>LW.mb_map_state(a) for a in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    for a in LW.IDS
        @test maps[a]["actor"]==a
        state=LW.processing_observation_state!(maps[a],GATHER)
        @test state["last_us"]===state["trace"]===nothing
        @test isempty(state["records"]) && !haskey(maps[a],"tree_encounters")
        relation=grove_relation(maps[a])
        @test relation["teachers"]==Dict("instructor"=>1)
        @test relation["self_successes"]==1
    end
    LW.processing_self_success!(grove_relation(maps[first(LW.IDS)]),1.)
    @test grove_relation(maps[last(LW.IDS)])["self_successes"]==1
    @test acorn_report().actors[first(LW.IDS)]["practice_picks"]==1
end

@testset "Hypotheses steer search but cannot authorize a pickup" begin
    a=first(LW.IDS)
    blank=LW.mb_map_state(a)
    maps=Dict(id=>LW.mb_map_state(id) for id in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    eye=ACORN_EYES[a]
    # Real two-panel projection, with no fruit on the tree.
    tree=grove_tree((2.,4.))
    heading=0.
    images=ntuple(i->grove_photo(GROVE_MESH,tree.bare,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    push!(obs.clusters,GroveEye.Cluster(2,0.,1.,1,1.))
    acorn_capture!(a,images,obs,(0.,0.),heading)
    ids=(a,"npc_b","npc_c","npc_d")
    gaze=acorn_gaze(ids,Dict(a=>true))
    @test gaze[1]==(yaw=heading,down=GroveEye.PANEL.down,width=size(images[1].depth,2),foot=nothing)
    @test all(isnothing,gaze[2:end])
    @test all(isnothing,acorn_gaze(ids,Dict()))
    @test !any(c->c.kind==2,obs.clusters)
    @test isempty(eye["reading"].fruits) && !isempty(eye["reading"].stems)
    @test acorn_interest!(eye,blank,heading)===nothing && eye["walk"]===nothing
    @test acorn_interest!(eye,maps[a],heading)===nothing && eye["walk"]!==nothing
    steps=[LW.D("action"=>"walk","direction"=>j-1,"priority"=>1.) for j in eachindex(LW.ANGLES)]
    acorn_directions!(a,steps)
    @test length(steps)==length(LW.ANGLES)
    @test LW.ANGLES[argmax(c["priority"] for c in steps)]>0
    @test all(c->!haskey(c,"food_ref"),steps)
    @test acorn_track!(eye["trees"],grove_turn(only(eye["reading"].stems).point,-40.),40.)==1
    @test length(eye["trees"])==1
end

@testset "Head-on stem at B's first failed reach survives the seam" begin
    a=first(LW.IDS)
    tree=grove_tree((0.,1.358);stock=1)
    parts=vcat(tree.bare,tree.crop)
    images=ntuple(i->grove_photo(GROVE_MESH,parts,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    acorn_capture!(a,images,obs,(0.,0.),0.)
    reading=ACORN_EYES[a]["reading"]
    @test length(reading.stems)==1 && !isempty(reading.fruits)
    @test grove_norm(only(reading.stems).point)>GROVE_REACH
    tracks=GroveEye.Tracks()
    frame=GroveEye.edibles!(tracks,obs,(0.,0.),0.)
    cue=only(acorn_visible!(frame,tracks,reading,0.).visible)
    @test cue["distance"]>GROVE_REACH
    @test grove_norm(tracks.seen[cue["ref"]])<GROVE_REACH
    @test LW.configured_near_food(false,cue,Dict())===nothing
    # After the body turns away, independently aim at the nut. An
    # unrelated berry in the new forward field must survive refocusing.
    ref=cue["ref"]
    held=LW.D("camera"=>(yaw=0.,),"delta"=>(0.,0.))
    food_fixate!(held,tracks,0,1,ref)
    @test held["camera"].pursuit.north==tracks.seen[ref][2]
    frame=GroveEye.edibles!(tracks,(clusters=[GroveEye.Cluster(1,0.,2.,5,2.)],),(0.,0.),180.)
    berry=only(frame.visible)["ref"]
    arrival=LW.D("mode"=>"approach","entries"=>1,"target"=>ref)
    look=food_look_request!(held,tracks,arrival,1,180.)
    down=look.down
    hfov=GroveEye.PANEL.hfov
    image=GroveCam.capture(GROVE_MESH,(0.,0.),look.yaw,parts;
        width=last(GroveEye.WIDTHS),hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    found=food_look_merge!(frame,tracks,(;image,down,hfov),look,180.)
    @test Set(v["ref"] for v in found.visible)==Set([ref,berry])
    @test tracks.seen[berry]==(0.,-2.)
    @test tracks.seen[ref][2]>0
    @test only(v for v in found.visible if v["ref"]==ref)["forward"]<0
    @test !food_in_panels((0.,.1),2,0.) # straight ahead but below the panels
    @test food_in_panels((0.,1.),2,0.)
end

@testset "Local aim and support are distinct, exposures share odometry only once" begin
    tracks=GroveEye.Tracks()
    # Keep a regular edible visible when adding two images of the same nut.
    frame=GroveEye.edibles!(tracks,(clusters=[GroveEye.Cluster(1,.5,2.,5,2.)],),(0.,0.),90.)
    fresh=(point=(0.,.32),pixels=20)
    stem=(point=(0.,1.1),)
    @test acorn_visible!(frame,tracks,(stems=[stem],fruits=[]),90.)===frame
    merged=acorn_visible!(frame,tracks,(stems=[stem],fruits=[fresh,fresh]),90.)
    @test length(merged.visible)==2
    nut,berry=merged.visible
    @test nut["ref"]!=berry["ref"] && nut["distance"]==1.1
    @test tracks.seen[nut["ref"]]==(.32,0.)
    @test tracks.seen[berry["ref"]]==(2.,-.5)
    empty=GroveEye.edibles!(tracks,(clusters=GroveEye.Cluster[],),(.5,0.),90.)
    @test isempty(empty.visible) && isempty(tracks.seen)
    @test tracks.points[1]==(1,1.5,-.5)
    acorn_reset!()
    @test isempty(ACORN_STATS) && isempty(ACORN_EYES)
end

@testset "Approach follows measured pixels past a turn or a stride" begin
    plant=GroveEye.plant_parts((x=0.,z=1.,appearance="red_berry_cluster"))
    balls=vcat(plant.bare,plant.crop)
    function sweep!(tracks,position,heading)
        images=ntuple(i->grove_photo(GROVE_MESH,balls,position,heading+(i==1 ? -45. : 45.)).image,2)
        GroveEye.edibles!(tracks,GroveEye.decode(images),position,heading)
    end
    for (position,heading) in (((0.,.25),150.),((0.,1.5),0.))
        tracks=GroveEye.Tracks()
        ref=only(sweep!(tracks,(0.,0.),0.).visible)["ref"]
        eye=LW.D("camera"=>(yaw=0.,),"delta"=>position)
        food_fixate!(eye,tracks,12,4,ref)
        aim=eye["camera"].pursuit
        @test (aim.east,aim.north)==tracks.seen[ref]
        frame=sweep!(tracks,position,heading)
        @test isempty(frame.visible)
        arrival=LW.D("mode"=>"approach","entries"=>4,"target"=>ref)
        @test food_look_request!(copy(eye),tracks,arrival,14,heading)===nothing
        @test food_look_request!(copy(eye),tracks,arrival,13,grove_angle((aim.east,aim.north).-position))===nothing
        for change in (("mode"=>"search"),("entries"=>5),("target"=>ref+1))
            @test food_look_request!(copy(eye),tracks,merge(arrival,LW.D(change)),13,heading)===nothing
        end
        look=food_look_request!(eye,tracks,arrival,13,heading)
        @test look.yaw≈grove_angle((aim.east,aim.north).-position)
        @test abs(mod(look.yaw-heading+180,360)-180)>90
        @test food_look_request!(eye,tracks,arrival,13,heading)===nothing
        function expose(parts)
            down=look.down
            hfov=GroveEye.PANEL.hfov
            image=GroveCam.capture(GROVE_MESH,position,look.yaw,parts;
                width=last(GroveEye.WIDTHS),hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
            (;image,down,hfov)
        end
        prior=copy(tracks.points)
        @test food_look_merge!(frame,tracks,expose(plant.bare),look,heading)===frame
        @test isempty(tracks.seen) && tracks.points==prior
        found=food_look_merge!(frame,tracks,expose(balls),look,heading)
        fruit=only(found.visible)
        @test fruit["ref"]==ref && fruit["forward"]<0
        @test all(isapprox.(grove_turn((fruit["right"],fruit["forward"]),heading),tracks.seen[ref]))
        food_fixate!(eye,tracks,13,4,ref)
        @test food_look_request!(eye,tracks,arrival,14,heading)===nothing
    end
end

@testset "One gaze attraction, with obstacle deflection and feasible fallback" begin
    a="npc_b"
    eye=ACORN_EYES[a]=LW.D("camera"=>(yaw=0.,))
    tracks=GroveEye.Tracks([(2,0.,2.)],Dict(0=>(.6,1.8)))
    food_fixate!(eye,tracks,0,1,0)
    camera=eye["camera"]
    goal=LW.D("ref"=>0,"forward"=>2.,"right"=>0.,"distance"=>2.)
    plan=LW.D("action"=>"walk","method"=>"step_0","direction"=>2,
        "goal_arrival_target"=>0,"question"=>"target_nearer")
    angle=atand(.6,1.8)
    @test food_step_angle(camera,plan,goal)≈angle
    @test food_step_angle(camera,merge(plan,LW.D("question"=>"target_observed","method"=>"goal_arrival:food")),goal)≈angle
    @test food_step_angle(camera,plan,merge(goal,LW.D("ref"=>1)))===nothing
    @test food_step_angle(camera,merge(plan,LW.D("action"=>"scan")),goal)===nothing
    @test food_step_angle(camera,merge(plan,LW.D("question"=>"route")),goal)===nothing
    @test food_step_angle((yaw=0.,),plan,goal)===nothing
    w=(positions=Dict(a=>(0.,0.)),inventory=Dict(a=>0),bodies=Dict(a=>LW.Body(10.,0.,100.,0.)),
        obstacles=LW.RDLMigrationProbe.Circle[])
    yaw=Dict(a=>0.)
    obstacles=LW.D("coverage"=>"complete","output_limited"=>false,"items"=>LW.D[])
    walk=copy(plan)
    @test food_step!(walk,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test walk["approach_angle"]≈angle
    plain=copy(plan)
    @test LW.steer_structure!(plain,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test plain["approach_angle"]==0
    push!(obstacles["items"],LW.D("right"=>.55,"forward"=>.6))
    turn=copy(plan)
    @test food_step!(turn,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test turn["structure_groups"]==1 && turn["approach_angle"]<angle
    @info "gaze steering (degrees)" support=plain["approach_angle"] neck=angle clear=walk["approach_angle"] obstacle=turn["approach_angle"]
    push!(w.obstacles,LW.RDLMigrationProbe.Circle(0.,.36,.14))
    @test !food_step!(plan,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test !haskey(plan,"approach_angle") && plan["direction"]==2
    @test goal["right"]==0. && goal["distance"]==2.
    acorn_reset!()
end
