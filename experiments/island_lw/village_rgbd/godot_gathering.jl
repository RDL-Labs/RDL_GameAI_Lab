# Godot renders the field of view. The same mesh backs the OpenCL detail camera.
const GROUND_CAMERA=Ref{VillageGPU.Renderer}()
const GROUND_WIDTH=Ref(NUT_TRIAL.standard)

# The tilted, offset and detailed cameras must not see through darkness.
function VillageGPU.foot_image!(camera::VillageGodot.Renderer,position,yaw,parts;
        width=last(GroveEye.WIDTHS),down=52.,hfov=GroveEye.PANEL.hfov,offset=(0,0))
    @assert camera.mesh===GROUND_CAMERA[].mesh
    image=VillageGPU.foot_image!(GROUND_CAMERA[],position,yaw,parts;width,down,hfov,offset)
    GroveEye.expose!(camera,image,position,yaw,down,hfov,offset)
end

function acorn_ground_patch(camera::VillageGodot.Renderer,position,yaw,parts,down,offset)
    VillageGPU.foot_image!(camera,position,yaw,parts;offset,down,
        width=GROVE_FOVEA.width,hfov=GROVE_FOVEA.hfov)
end

function acorn_floor_photo(camera::VillageGodot.Renderer,position,yaw,parts,down)
    expose(width,hfov)=VillageGPU.foot_image!(camera,position,yaw,parts;width,down,hfov)
    GROUND_WIDTH[]==GROVE_FOVEA.width && return grove_foveated_photo(expose,down)
    hfov=GroveEye.PANEL.hfov
    (;image=expose(GROUND_WIDTH[],hfov),down,hfov)
end

function nut_metrics(record)
    residents=map(enumerate(record.people)) do (i,person)
        actor=person.actor
        @assert LW.IDS[i]==actor
        stats=record.acorn.actors[actor]
        (;actor,forward=stats["front_hits"],looks=stats["looks"],hits=stats["foot_hits"],
            attempts=stats["attempts"],nuts=stats["successes"],
            climbs=count(frame->frame.actions[i]=="climb",record.trial),
            picked=[(;p.t,p.kind) for p in person.pickups],
            returns=count(t->t.arrival!==nothing,person.trips),
            stored=person.harvested_unloaded)
    end
    (;residents,record.stats,lesson=record.acorn.lesson_seconds,foot=record.acorn.foot_seconds)
end

function with_gathering_cameras(run,source,out)
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)=godot_inputs(source,out,out)
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory) && base.config.stores=="personal"
    scene=LW.island_village(merge(NamedTuple(base.scene),(village_geometry=geometry,)),"four_houses")
    houses=Dict(h.owner=>h for h in LW.personal_houses(scene,LW.IDS))
    mesh=GroveEye.MESH[]=RGBDCamera.load_mesh(mesh_path)
    backend=VillageGodot.Renderer(mesh,out)
    try
        gpu=GROUND_CAMERA[]=VillageGPU.Renderer(mesh;max_foot_width=NUT_TRIAL.detail)
        GroveEye.ACORN_SCALE[]=NUT_TRIAL.scale
        GROVE_LESSON_WIDTH[]=NUT_TRIAL.detail
        GroveEye.ENTRY_SURFACE_ENABLED[]=(actor,now)->true
        GroveEye.FOOD_ROUTES[]=true
        conditions=(;seed=VILLAGE_SEED,mode=VILLAGE_MODE,actors=LW.IDS,seconds=VILLAGE_SECONDS,
            source_sha,geometry_sha,mesh_sha,houses,layout=geometry.layout,julia=string(VERSION),
            threads=Threads.nthreads(),godot=backend.info,gpu=gpu.device,start="return",deer=false,trade=false,
            food_routes=true,entry_routes=true,acorn_lesson=true,house_lesson_actors=LW.IDS,
            fixed="guided practice poses and demonstration; original house, delivery and rest settings",
            food_pursuit=FOOD_PURSUIT,neck=FOOD_NECK_STEERING,acorn=NUT_TRIAL,
            down=GROVE_OPTICS.down,hfov=GroveEye.PANEL.hfov,min_pixels=GROVE_OPTICS.min_pixels)
        run(base,geometry,backend,conditions)
    finally
        FOOD_DETOUR[]=ACORN_DETOUR[]=ACORN_APPROACH[]=ACORN_GOAL_REPLAY[]=false
        GroveEye.ACORN_CONTACT[]=false
        ACORN_LOOK_AROUND[]=false
        close(backend)
        isassigned(GROUND_CAMERA) && close(GROUND_CAMERA[])
        GroveEye.ACORN_SCALE[]=1.
        GROVE_LESSON_WIDTH[]=last(GroveEye.WIDTHS)
        GroveEye.FOOD_ROUTES[]=false
        GroveEye.ENTRY_SURFACE_ENABLED[]=nothing
        GroveEye.BACKEND[]=nothing
    end
end
