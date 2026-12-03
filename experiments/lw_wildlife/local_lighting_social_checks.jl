using Test
include("../../src/lw/LW.jl")

@testset "social and item sight uses target illumination" begin
    world=LW.world(true);empty!(world.obstacles)
    observer,peer=LW.IDS[1:2]
    for actor in LW.IDS;world.positions[actor]=(100.,100.);end
    world.positions[observer]=(0.,0.);world.positions[peer]=(0.,6.)
    flame(x,z)=(x=Float64(x),z=Float64(z),radius=.08,height=1.4,
        color="orange",solid=false,light_source=.04)
    target_light=LW.prepare_local_lighting([flame(1,6)])
    observer_light=LW.prepare_local_lighting([flame(1,0)])
    dark=LW.social_sight(world,observer,0.,0;illumination=0.)
    lit=LW.social_sight(world,observer,0.,0;illumination=0.,lighting=target_light)
    @test isempty(dark["peers"])
    @test [row["ref"] for row in lit["peers"]]==[peer]
    @test isempty(LW.social_sight(world,observer,0.,0;illumination=0.,lighting=observer_light)["peers"])
    @test isempty(LW.social_sight(world,observer,180.,0;illumination=0.,lighting=target_light)["peers"])
    @test LW.social_sight(world,observer,0.,0;illumination=1.)==
        LW.social_sight(world,observer,0.,0;illumination=1.,lighting=target_light)
    # Light-to-target occlusion differs from observer-to-target occlusion.
    shadow_wall=(x=1.,z=6.,radius=.25,height=2.,solid=true)
    shadow=LW.prepare_local_lighting([flame(2,6),shadow_wall])
    @test isempty(LW.social_sight(world,observer,0.,0;illumination=0.,lighting=shadow)["peers"])
    sight_wall=LW.RDLMigrationProbe.Circle(0.,3.,.5)
    @test isempty(LW.social_sight(world,observer,0.,0;illumination=0.,lighting=target_light,
        visual_obstacles=[sight_wall])["peers"])

    spec=(portable_items=[
        (id=1,kind=2,x=0.,z=6.,location="ground",owner=nothing),
        (id=2,kind=2,x=0.,z=6.,location="held",owner=peer),
        (id=3,kind=2,x=0.,z=0.,location="stored",owner=peer),
        (id=4,kind=2,x=0.,z=.9,location="ground",owner=nothing)],)
    items=LW.portable_items(spec,world)
    item_ids(view)=sort([row["ref"] for row in view["visible"]])
    view(light)=LW.item_visible(items,world,(0.,0.),observer,0.,0;illumination=0.,lighting=light)
    @test isempty(item_ids(view(nothing)))
    @test item_ids(view(target_light))==[1,2]
    @test !(3 in item_ids(view(target_light))) # illumination does not open a private store
    @test !any(id->id in (1,2),item_ids(view(observer_light)))
    @test isempty(item_ids(view(shadow)))
    @test LW.item_visible(items,world,(0.,0.),observer,0.,0;illumination=1.)==
        LW.item_visible(items,world,(0.,0.),observer,0.,0;illumination=1.,lighting=target_light)

    near_light=LW.prepare_local_lighting([flame(.3,.9)])
    dark_attention=LW.incidental_item_state(observer)
    lit_attention=LW.incidental_item_state(observer)
    @test LW.item_attention_view!(dark_attention,items,world,(0.,0.),observer,0.,0;
        purpose=:pickup,illumination=0.)===nothing
    pickup=LW.item_attention_view!(lit_attention,items,world,(0.,0.),observer,0.,0;
        purpose=:pickup,illumination=0.,lighting=near_light)
    @test item_ids(pickup)==[4]
    @test lit_attention["attention"]["last_amount"]=="few"
end

@testset "consensus demonstration and reply lighting" begin
    world=LW.world(true);empty!(world.obstacles)
    states=Dict(actor=>LW.incidental_item_state(actor,29+index) for (index,actor) in enumerate(LW.IDS))
    maps=Dict(actor=>LW.mb_map_state(actor) for actor in LW.IDS)
    yaw=Dict(actor=>0. for actor in LW.IDS)
    for (index,actor) in enumerate(LW.IDS)
        world.positions[actor]=((index-1)*.2,0.)
        LW.configured_alphabet_setup!(states[actor],true;symbol_mb=true,seed=29+index)
    end
    facilities=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
        color="brown",processing_kinds=[3,5])]
    teacher=LW.configured_processing_teacher_station(
        (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
        facilities,(0.,.5);day_us=17_280_000_000)
    LW.configured_alphabet_teacher_setup!(teacher,29;symbol_mb=true)
    LW.configured_symbol_consensus_setup!(teacher,states,true;day_us=17_280_000_000,seed=29)
    control=teacher["symbol_consensus"]
    light=LW.prepare_local_lighting([(x=.3,z=.5,radius=.08,height=1.4,
        color="orange",solid=false,light_source=.04)])
    plans=Dict(actor=>LW.D("method"=>"symbol_consensus:listen") for actor in LW.IDS)
    now=2_000_000;control["last_tick_us"]=now
    dark=LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;illumination=0.)
    lit=LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;
        illumination=0.,lighting=light)
    @test all(row->row.packet===nothing,values(dark.observations))
    @test all(row->row.packet!==nothing,values(lit.observations))
    @test all(actor->dark.observations[actor].heard==lit.observations[actor].heard,LW.IDS)
    @test LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;illumination=1.)==
        LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;illumination=1.,lighting=light)

    now=3_000_000;control["last_tick_us"]=now
    for actor in LW.IDS
        plans[actor]["method"]="symbol_consensus:reply"
        states[actor]["symbol_consensus"]["proposal"]=control["proposal"]
        states[actor]["symbol_consensus"]["heard_cycle"]=0
    end
    dark=LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;illumination=0.)
    lit=LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;
        illumination=0.,lighting=light)
    @test isempty(dark.teacher_received)
    @test lit.teacher_received==Set(LW.IDS)
    wall=LW.RDLMigrationProbe.Circle(0.,.25,.1)
    blocked=LW.configured_symbol_consensus_frame(teacher,states,maps,world,plans,yaw,now;
        illumination=0.,lighting=light,visual_obstacles=[wall])
    @test !(first(LW.IDS) in blocked.teacher_received)
    @test blocked.observations[first(LW.IDS)].packet===nothing
end

@testset "configured camp signature requires an illuminated shape" begin
    fire=(x=0.,z=8.,radius=1.2,height=4.,color="orange",solid=false,light_source=16.)
    objects=[fire];light=LW.prepare_local_lighting(objects)
    @test LW.configured_camp_landmark_view(objects,(0.,0.),0.;night=true)===nothing
    @test LW.configured_camp_landmark_view(objects,(0.,0.),0.;night=true,lighting=light)!==nothing
    @test LW.configured_camp_landmark_view(objects,(0.,0.),0.)==
        LW.configured_camp_landmark_view(objects,(0.,0.),0.;lighting=light)
    observer_light=LW.prepare_local_lighting([(x=1.,z=0.,radius=.08,height=1.4,
        color="orange",solid=false,light_source=.04)])
    @test LW.configured_camp_landmark_view(objects,(0.,0.),0.;night=true,lighting=observer_light)===nothing
    @test LW.configured_camp_landmark_view(objects,(0.,0.),180.;night=true,lighting=light)===nothing
    # The centre line is clear, but the only shape ray (15 degrees) meets a dark
    # foreground object. It must occlude rather than be skipped for low light.
    offset_fire=merge(fire,(x=1.5,))
    foreground=(x=.75,z=2.8,radius=.15,height=1.4,color="gray",solid=true,light_source=0.)
    far_light=LW.prepare_local_lighting([(x=2.,z=8.,radius=.08,height=1.4,
        color="orange",solid=false,light_source=.04),foreground])
    @test LW.configured_camp_landmark_view([offset_fire],(0.,0.),0.;night=true,lighting=far_light)!==nothing
    @test LW.configured_camp_landmark_view([offset_fire,foreground],(0.,0.),0.;night=true,lighting=far_light)===nothing
end
