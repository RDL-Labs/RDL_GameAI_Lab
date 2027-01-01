# Local daylight experiment. The three layers are the finite world, an
# RGB-D packet, and the learner's observations. Never pass sites to a scorer.
using JSON3
isdefined(@__MODULE__,:LW) || include("../../../src/lw/LW.jl")
include("../../../src/lw/configured_paths/acorn_lesson.jl")
isdefined(@__MODULE__,:RGBDCamera) || include("camera.jl")
isdefined(@__MODULE__,:VillageEyes) || include("vision.jl")
include("acorn_sight.jl")

const PUPIL="npc_c"
const MENTOR="npc_a"
const GATHER="ground_pickup"
const GROVE_MESH=GroveCam.Mesh(GroveCam.Face[],GroveCam.Node[])
const ACORN_PRESET=LW.RDLBody.RAW_ACORN
const GROVE_STRIDE=LW.RDLBody.BODY_ACTION.walk_distance
const GROVE_REACH=LW.FOOD_AREA_RULES.reach_lw
const GROVE_SECOND=1_000_000

function grove_tree(pos;stock=0,bark=GROVE_OPTICS.bark,thin=false)
    appearance=thin ? "red_round_fruit" : "brown_capped_ovoid"
    kind=thin ? LW.RDLBody.FRUIT_FOOD : ACORN_PRESET
    site=(x=pos[1],z=pos[2],appearance=appearance,food_kind=kind,stock=stock,renewable=false)
    plant=GroveEye.plant_parts(site)
    bare=[b.color==GROVE_OPTICS.bark ? GroveCam.Ball(b.x,b.y,b.z,b.radius,bark) : b for b in plant.bare]
    (;site,bare,plant.crop)
end

function grove_scene(trees,start;pupil=PUPIL)
    world=LW.world(true)
    inventories=[Int[] for _ in LW.IDS]
    stores=Dict(a=>0 for a in LW.IDS)
    for a in LW.IDS
        world.inventory[a]=0
    end
    # A spare body slot renders the external instructor in this separate plot.
    mentor=first(a for a in LW.IDS if a!=pupil)
    world.positions[pupil]=start
    trunks=Dict((t.site.x,t.site.z)=>LW.RDLMigrationProbe.Circle(t.site.x,t.site.z,
        Float64(first(t.bare).radius)) for t in trees)
    append!(world.obstacles,values(trunks))
    sites=LW.village_food_sites([t.site for t in trees],trunks)
    stock=Int[t.site.stock for t in trees]
    foods=LW.food_resources((typed_food=true,initial_inventory_kinds=inventories),
        world,sites,stock,0,stores)
    (;world,foods,stock,sites,trees,stores,pupil,mentor)
end

function grove_balls(scene;teacher=nothing)
    balls=GroveCam.Ball[]
    for (i,tree) in enumerate(scene.trees)
        append!(balls,tree.bare)
        scene.stock[i]>0 && append!(balls,tree.crop)
    end
    if teacher!==nothing
        x,z=scene.world.positions[scene.mentor]
        push!(balls,GroveCam.Ball(x,.38,z,.20,first(GroveEye.SHIRTS)),
            GroveCam.Ball(x,.64,z,.20,0xf1c38f))
        hand_y=teacher===:reach ? .15 : .40
        push!(balls,GroveCam.Ball(x-.22,hand_y,z,.08,GROVE_OPTICS.hand))
        if teacher===:display && ACORN_PRESET in scene.foods.inventory[scene.mentor]
            radius=GroveEye.ACORN_SHAPE.body_radius*GroveEye.ACORN_SCALE[]
            push!(balls,GroveCam.Ball(x-.32,hand_y,z,radius,0xd38230))
        end
    end
    balls
end

function grove_grasp!(scene,actor,yaw,fruit;contact=false)
    # Aim at an individual visible surface. Match a real source only on
    # execution using the existing eye's aim tolerance, line and body reach.
    sn,cs=grove_axis(yaw)
    r,f=fruit.point
    tracks=GroveEye.Tracks()
    tracks.seen[0]=(r*cs+f*sn,f*cs-r*sn)
    p=scene.world.positions[actor]
    # Only the separate reach test uses the loose nut's geometry. Keep
    # the teacher's demonstration and the standard plot unchanged.
    j=contact ? GroveEye.acorn_contact_site(tracks,p,0,scene.sites,scene.trees,
        scene.stock,scene.world.obstacles) : GroveEye.reach(tracks,p,0,scene.sites)
    j==0 && return nothing
    site=scene.sites[j]
    if !contact
        q=LW.food_point(site)
        scene.stock[j]>0 && !LW.fishing_site(site) && grove_norm(p.-q)<=GROVE_REACH &&
            LW.food_segment_clear(p,q,site,scene.world.obstacles) || return nothing
    end
    scene.stock[j]-=1
    scene.world.inventory[actor]+=1
    LW.food_pickup!(scene.foods,actor,j,site)
    j
end

function grove_attempt!(scene,actor,yaw)
    pose=scene.world.positions[actor]
    reading=grove_read(grove_photo(GROVE_MESH,grove_balls(scene),pose,yaw;focus=true))
    isempty(reading.fruits) ? nothing : grove_grasp!(scene,actor,yaw,first(reading.fruits))
end

# The teacher's pointing gesture supplies a bearing only. A broken
# demonstration cannot turn the indicated stem into a food source.
function grove_lesson!(memory,lesson;hide=nothing,bark=GROVE_OPTICS.bark,on_photo=nothing)
    lesson===nothing && return nothing
    pupil=memory["actor"]
    scene=grove_scene([grove_tree(lesson.tree;stock=2,bark),grove_tree((-3.,4.);thin=true)],lesson.pupil_far;pupil)
    scene.world.positions[scene.mentor]=lesson.teacher
    frames=NamedTuple[]
    indicated=nothing
    for (i,gesture) in enumerate(lesson.sequence)
        now=i*GROVE_SECOND
        far=gesture===:point
        pose=far ? lesson.pupil_far : lesson.pupil_near
        scene.world.positions[pupil]=pose
        photo=grove_photo(GROVE_MESH,grove_balls(scene;teacher=gesture),pose,0.;focus=!far)
        reading=grove_read(photo)
        on_photo===nothing || on_photo(gesture,photo)
        attending=reading.peer && gesture!==hide
        push!(frames,(;gesture,attending,reading.reaching,reading.held,
            stems=length(reading.stems),fruits=length(reading.fruits)))
        if far
            bearing=grove_angle(lesson.tree.-pose)
            if attending && !isempty(reading.stems)
                indicated=argmin(stem->abs(grove_angle(stem.point)-bearing),reading.stems)
            end
            continue
        end
        visible=attending && indicated!==nothing && (reading.held || !isempty(reading.fruits))
        packet=visible ? LW.D("observer"=>pupil,"peer"=>"instructor","source"=>"ob:$now:$pupil",
            "capture_us"=>now,"place"=>"stem_base","appearance"=>reading.held ? "held_nut" : "ground_nut",
            "activity"=>reading.reaching ? "processing" : "not_processing") : nothing
        key=LW.craft_observe!(memory,packet,now;action=GATHER,
            motion=visible && reading.reaching ? (:reach,) : nothing)
        if key!==nothing
            relation=LW.processing_observation_state!(memory,GATHER)["relations"][key]
            relation["tree_example"]=(diameter=indicated.diameter,color=indicated.color)
            # Own gaze during the observed demonstration, not the teacher's intention.
            relation["view"]=(down=photo.down,width=size(photo.image.depth,2))
        end
        if gesture===:reach
            yaw=grove_angle(lesson.tree.-lesson.teacher)
            grove_attempt!(scene,scene.mentor,yaw)
        end
    end
    scene.world.seconds=length(frames)
    memory["grove_us"]=length(frames)*GROVE_SECOND
    LW.food_audit!(scene.foods,scene.world,scene.stock,0,scene.stores)
    (;scene,frames,indicated,teacher_count=scene.world.inventory[scene.mentor])
end
