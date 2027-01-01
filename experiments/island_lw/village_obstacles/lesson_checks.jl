include("entry_checks.jl")

@testset "Guided visit, independent entry, private evidence" begin
    base=JSON3.read(read(ARGS[1]))
    geometry=JSON3.read(read(joinpath(OUT,"geometry.json")))
    scene=LW.island_village(NamedTuple(base.scene),"four_houses")
    houses=LW.personal_houses(scene,LW.IDS)
    spec=merge(scene,(positions=[h.entrance for h in houses],))
    layers=LW.village_obstacle_layers(spec,geometry)
    circle(o)=LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
    high=circle.(layers.high)
    w=LW.moving_world(spec)
    w.obstacles=vcat(high,circle.(layers.low))
    h=first(houses)
    actor=h.owner
    ground=p->1.
    teach(learner)=LW.configured_house_lesson!(learner,h,w,ground,layers.high,high,base.clock.day_us)
    before=deepcopy((w.positions,w.bodies,w.inventory,w.obstacles,w.seconds))
    learner=LW.mb_map_state(actor)
    @test teach(learner)
    @test (w.positions,w.bodies,w.inventory,w.obstacles,w.seconds)==before
    lesson=learner["house_lesson"]
    memory=learner["house_entry_memory"]
    @test lesson["status"]=="complete"
    @test all(lesson[k]>0 for k in ("guided","exit","practice"))
    @test memory["passages"]==2 && length(lesson["observations"])==2
    @test memory["rested"] && memory["taught"].storage_owner==actor
    @test !haskey(memory,"entrance") && !haskey(memory,"route")
    @test !teach(learner) && learner["house_entry_memory"]===memory
    @test !haskey(lesson,"adjusted_start_distance")
    # A trunk between the class and the entrance, with room to stand on
    # its house side. The doorway and all existing walls stay unchanged.
    stride=LW.RDLBody.BODY_ACTION.walk_distance
    nominal=h.radius+LW.RHO_DEFAULT_CLEARANCE-LW.HUMAN_COLLISION_RADIUS
    trunk_position=h.rest_position.+(h.entrance.-h.rest_position).*((nominal-stride)/h.radius)
    trunk=LW.RDLMigrationProbe.Circle(trunk_position...,LW.HUMAN_COLLISION_RADIUS)
    push!(w.obstacles,trunk)
    relocated=LW.mb_map_state(actor)
    @test teach(relocated)
    @test relocated["house_lesson"]["adjusted_start_distance"]≈nominal-2stride
    @test relocated["house_lesson"]["exit"]==relocated["house_lesson"]["guided"]
    @test relocated["house_entry_memory"]["passages"]==2
    @test pop!(w.obstacles)==trunk
    @test (w.positions,w.bodies,w.inventory,w.obstacles,w.seconds)==before
    @test isempty(LW.configured_house_lesson_roster(scene,false))
    roster=(house_lesson_actors=[actor],)
    @test LW.configured_house_lesson_roster(roster,true)==[actor]
    @test_throws "house_lesson_requires_unique_village_residents" LW.configured_house_lesson_roster(roster,false)
    @test_throws "house_lesson_requires_unique_village_residents" LW.configured_house_lesson_roster((house_lesson_actors=[actor,actor],),true)
    @test_throws "house_lesson_requires_unique_village_residents" LW.configured_house_lesson_roster((house_lesson_actors=["visitor"],),true)
    @test_throws "house_lesson_requires_own_house" teach(LW.mb_map_state(last(LW.IDS)))

    poses=JSON3.read(read(joinpath(OUT,"connected-views.json")))
    visits=filter(o->o.actor==actor && get(o,:method,nothing)=="personal_house_return" && o.sec>=379,poses)
    first_view=only(o for o in visits if o.sec==382)
    home=(;h.x,h.z,h.radius,h.id)
    function inspect(obs,entry_memory;target=home)
        p=w.positions[actor]=Tuple(obs.p)
        rows=[LW.D("cost"=>o.clear ? 1. : nothing,"clear"=>o.clear,"ref"=>string(i-1))
            for (i,o) in enumerate(obs.probes)]
        ctx=(;world=w,actor,ground,resistance=ground,objects=layers.high,window=nothing,
            source="test",illumination=1.,lighting=nothing,entry_memory)
        LW.configured_house_plan!(LW.configured_house_state(),target,p,obs.heading,0,base.clock.day_us,rows;
            eligible=true,entry_context=ctx)
    end
    seen=inspect(first_view,nothing)
    recalled=inspect(first_view,memory)
    @test seen["entry_view"]==recalled["entry_view"]
    @test recalled["entry_focus"].recall.weight>0 && recalled["entry_focus"].recall.H==0
    @test seen["entry_focus"].score!=recalled["entry_focus"].score
    @test inspect(first_view,memory;target=merge(home,(id="other",)))==seen
    @test inspect(first_view,merge(memory,LW.D("owner"=>"other")))==seen
    @test inspect(first(visits),memory)==inspect(first(visits),nothing)

    # Compare individual decisions at the historical poses. These are
    # counterfactuals, not a second trajectory or a count of actual arrivals.
    differences=NamedTuple[]
    for pose in visits
        a,b=inspect(pose,nothing),inspect(pose,deepcopy(memory))
        (a===nothing || b===nothing) && continue
        old=get(a,"approach_angle",nothing)
        new=get(b,"approach_angle",nothing)
        old==new && continue
        @test old!==nothing && new!==nothing && b["entry_focus"].recall.weight>0
        push!(differences,(sec=pose.sec,old=old,new=new,predicted=b["entry_focus"].recall.angle))
    end
    @test !isempty(differences)
    println((poses=length(visits),changed=length(differences),examples=differences))

    # A closure just after the rehearsal cannot be walked through. Low
    # obstructions are not visual evidence, but do stop the guided walk.
    closed=LW.RDLMigrationProbe.Circle(h.entrance...,h.radius/2)
    push!(w.obstacles,closed)
    blocked=LW.mb_map_state(actor)
    @test !teach(blocked) && blocked["house_lesson"]["status"]=="guided_blocked"
    @test !haskey(blocked,"house_entry_memory")
    push!(layers.high,(x=closed.x,z=closed.z,radius=closed.radius,height=1.))
    push!(high,closed)
    wall=inspect(first_view,memory)
    @test wall["entry_focus"].recall.H>0 && wall["entry_focus"].recall.weight==0
    @test wall["entry_focus"].opening==inspect(first_view,nothing)["entry_focus"].opening
    # In darkness an unobserved prefix neither confirms nor contradicts.
    hidden=deepcopy(seen["entry_view"])
    for ray in hidden["samples"]
        ray["status"]="clear"
        ray["distance"]=.5
    end
    @test LW.configured_entry_recall!(memory,hidden,seen["house_target"],first_view.heading)===nothing
    @test memory["H"]==wall["entry_focus"].recall.H
    @test !teach(blocked) && !haskey(blocked,"house_entry_memory")
    pop!(layers.high)
    pop!(high)
    pop!(w.obstacles)
    @test inspect(first_view,memory)["entry_focus"].recall.H==0
    # Hide only the guide, leaving the exterior depth fan unaffected.
    push!(high,LW.RDLMigrationProbe.Circle(first(h.entrance),last(h.entrance),.1))
    @test !teach(blocked) && blocked["house_lesson"]["status"]=="teacher_not_visible"
    @test !haskey(blocked,"house_entry_memory")
end
