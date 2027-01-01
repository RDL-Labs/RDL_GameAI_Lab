using Test, JSON3
include("../four_actors.jl")
include("camera.jl")
include("vision.jl")
include("stride_field.jl")

const FLAT=RGBDCamera.Mesh(RGBDCamera.Face[],RGBDCamera.Node[])
const OAK_FORM="brown_capped_ovoid"
const TEST_ACTOR=LW.IDS[2]
const GROUND_PROBE=p->1.
const STRIDE=LW.RDLBody.BODY_ACTION.walk_distance

function tree_row(gap;depth=1.,offset=0.)
    oak=(x=0.,z=depth,appearance=OAK_FORM)
    radius=Float64(first(VillageEyes.plant_parts(oak).bare).radius)
    [merge(oak,(x=offset+sign*(gap/2+radius),)) for sign in (-1,1)]
end

function passage_image(sites,width;position=(0.,0.),yaw=0.)
    plants=VillageEyes.plant_parts.(sites)
    parts=reduce(vcat,[p.bare for p in plants];init=VillageEyes.Ball[])
    panel=VillageEyes.PANEL
    images=ntuple(2) do i
        RGBDCamera.capture(FLAT,position,yaw+(i==1 ? -panel.yaw : panel.yaw),parts;
            width,hfov=panel.hfov,down=panel.down,eye=VillageEyes.EYE,far=panel.far)
    end
    VillageEyes.decode(images)
end

function passage_trial(gap,width,profile;offset=0.)
    sites=tree_row(gap;offset)
    geometry=geometry_with_stems((obstacles=Any[],),sites)
    p=(0.,0.)
    world=LW.world(false)
    world.obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in geometry.obstacles]
    world.positions[TEST_ACTOR]=p
    world.bodies[TEST_ACTOR]=LW.Body(10.,0.,100.,0.)
    world.inventory[TEST_ACTOR]=0
    cue=passage_image(sites,width)
    fan=stride_front(cue,"ob:0:$TEST_ACTOR",profile)
    model=stride_map(VillageEyes.ground(cue,TEST_ACTOR,0),fan,profile;boxes=true)
    move=VillageEyes.movement((;obs=cue,visible=Any[],coverage="complete"),world,TEST_ACTOR,0.,
        GROUND_PROBE,GROUND_PROBE,false)
    alternatives=LW.rho_opening_candidates(model,move)
    loop=LW.BasicLoop("food";probabilistic=true)
    steps=LW.search_candidates(move,nothing,loop)
    append!(steps,alternatives)
    LW.project_rho_affordance!(steps,model)
    probabilities=LW.method_distribution(loop,steps)
    front_mass=sum((probabilities[i] for i in eachindex(steps) if get(steps[i],"direction",nothing)==2);init=0.)
    opening_mass=sum((probabilities[i] for i in eachindex(steps) if startswith(steps[i]["method"],"opening:"));init=0.)
    straight=findfirst(c->get(c,"direction",nothing)==2,steps)
    straight_prior=straight===nothing ? nothing : steps[straight]["observation_log_prior"]
    openings=LW.rho_openings(model)
    direction=isempty(openings) ? nothing : only(openings).angle
    # World-side verification of the full corridor, independent of what
    # the actor saw. Also run a selected opening through normal steering.
    far=(0.,2sites[1].z)
    fits=LW.movement_clear(world,p,far,GROUND_PROBE)
    trial_path=[p]
    if !isempty(alternatives)
        plan=only(alternatives)
        for index in 1:round(Int,far[2]/STRIDE)
            pos=last(trial_path)
            reading=passage_image(sites,width;position=pos)
            rays=stride_front(reading,"ob:0:$TEST_ACTOR",profile)
            field=stride_map(VillageEyes.ground(reading,TEST_ACTOR,0),rays,profile;boxes=true)
            structures=LW.D("source"=>rays["source"],"observation"=>field)
            world.positions[TEST_ACTOR]=pos
            step_plan=copy(plan)
            applied=LW.steer_structure!(step_plan,nothing,rays,structures,world,TEST_ACTOR,
                Dict(TEST_ACTOR=>0.),GROUND_PROBE)
            applied || break
            point=pos.+step_plan["approach_span"].*sincosd(step_plan["approach_angle"])
            @test LW.movement_clear(world,pos,point,GROUND_PROBE)
            push!(trial_path,point)
        end
    end
    pressure=LW.rho_local_potential(LW.rho_local_field(model;span=STRIDE),(0.,STRIDE),0.).repulsion
    (;gap,width,profile,offset,beams=length(fan["samples"]),direction,straight_prior,pressure,
        options=length(alternatives),fits,opening_mass,front_mass,trial_path)
end

@testset "Width from the same pixels, an unknown ray and an exposed shoulder" begin
    samples=NamedTuple[]
    for gap in (.30,.65,1.20), width in VillageEyes.WIDTHS, profile in ("coarse","fine")
        trial=passage_trial(gap,width,profile)
        push!(samples,trial)
        @test trial.fits==(gap>2LW.HUMAN_COLLISION_RADIUS)
        @test trial.beams==(profile=="fine" ? 73 : 7)
        if gap<2LW.HUMAN_COLLISION_RADIUS
            @test trial.options==0 && isnothing(trial.straight_prior)
        elseif profile=="fine"
            @test trial.direction==0. && trial.options==1
            @test trial.straight_prior>0
            @test last(trial.trial_path)==(0.,2.)
        elseif gap==.65
            @test trial.options==0 && trial.straight_prior<0
        end
    end
    for width in VillageEyes.WIDTHS
        coarse,fine=filter(s->s.gap==.65 && s.width==width,samples)
        @test coarse.front_mass<fine.front_mass
        @test coarse.opening_mass==0.0<fine.opening_mass
        # Low rho can also resolve the wider passage as it draws nearer.
        close=passage_image(tree_row(1.20;depth=STRIDE),width)
        near_map=stride_map(VillageEyes.ground(close,TEST_ACTOR,0),
            stride_front(close,"ob:0:$TEST_ACTOR","coarse"),"coarse";boxes=true)
        @test only(LW.rho_openings(near_map)).angle==0.
    end
    sites=tree_row(.65)
    obs=passage_image(sites,128)
    fan=stride_front(obs,"ob:0:$TEST_ACTOR","fine")
    ground=VillageEyes.ground(obs,TEST_ACTOR,0)
    model=stride_map(ground,fan,"fine")
    @test length(LW.rho_openings(model))==1
    fan["samples"][37]["status"]="unknown"
    @test isempty(LW.rho_openings(stride_map(ground,fan,"fine")))
    @test shoulder_turn(0.,STRIDE)==0
    @test shoulder_turn(-90.,STRIDE)==-90
    @test shoulder_turn(90.,STRIDE)==90
    if !isempty(ARGS)
        write(ARGS[1],JSON3.write(samples))
    end
end

@testset "Finer gaps sharing a method, surface response and visibility limits" begin
    ground=VillageEyes.ground(passage_image(tree_row(.65),128),TEST_ACTOR,0)
    # Two clear intervals centered on -5 and +5 degrees, both opening:0.
    # Moving the right flank nearer increases the second depth contrast.
    fan=LW.D("source"=>"ob:0:$TEST_ACTOR","coverage"=>"complete","output_limited"=>false,
        "samples"=>[LW.D("angle"=>a,"distance"=>a in (-10,0,10) ? (a==-10 ? 9. : 7.) : 12.,
            "status"=>a in (-10,0,10) ? "hit" : "clear") for a in -10.:2.5:10.])
    field=stride_map(ground,fan,"fine")
    move=LW.D("energy"=>LW.D("rows"=>[LW.D("cost"=>1.) for _ in LW.ANGLES]))
    @test length(LW.rho_openings(field))==2
    candidate=only(LW.rho_opening_candidates(field,move))
    @test candidate["method"]=="opening:0" && candidate["steering_angle"]≈5.
    fan["samples"][1]["distance"]=7.
    @test only(LW.rho_opening_candidates(stride_map(ground,fan,"fine"),move))["steering_angle"]≈-5.
    for sign in (-1,1)
        # The same forward image with or without the out-of-view object.
        # The second exposure can affect only this particular stride.
        tree=(x=sign*.58,z=-.28,appearance=OAK_FORM)
        front=passage_image([tree],128)
        @test front.rays==passage_image([],128).rays
        normal=stride_front(front,"ob:0:$TEST_ACTOR","fine")
        original=stride_map(ground,normal,"fine")
        pose=deepcopy(original)
        measure(turn)=passage_image([tree],128;yaw=turn)
        probe(angle,sense)=observed_stride(sense,normal,ground,original,angle,STRIDE,LW.RHO_DEFAULT_CLEARANCE,
            LW.rho_descent(angle,original;span=STRIDE))
        @test probe(0.,turn->error("No new image needed")).turn==0.
        side=probe(90. *sign,measure)
        @test side.turn==90. *sign
        @test sign*side.choice.angle<90
        @test pose==original
        @test count(g->g["kind"]=="obstacle",side.model["groups"])==1
    end
    # A closer surface contributes more without any class-specific cost.
    function cost(depth)
        obs=passage_image([(x=0.,z=depth,appearance=OAK_FORM)],128)
        m=stride_map(ground,stride_front(obs,"ob:0:$TEST_ACTOR","fine"),"fine")
        LW.rho_local_potential(LW.rho_local_field(m;span=STRIDE),(0.,STRIDE),0.).repulsion
    end
    @test cost(.85)>cost(1.)>cost(2.)==0.
end

@testset "Bare stems do not depend on stock and do not duplicate an exported trunk" begin
    sites=[(;appearance,x=Float64(i),z=1.,stock=0) for (i,appearance) in enumerate(VillageEyes.APP)]
    supplied=(;x=2.,z=1.,radius=.235,forage=true)
    scene=(obstacles=Any[supplied],)
    overlay=geometry_with_stems(scene,sites)
    @test length(overlay.obstacles)==2 && first(overlay.obstacles)==supplied
    @test last(overlay.obstacles).x==3.
    @test geometry_with_stems(overlay,sites)==overlay
    @test length(scene.obstacles)==1
end
