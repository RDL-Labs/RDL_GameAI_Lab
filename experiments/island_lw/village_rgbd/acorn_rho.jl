# Standalone opt-in. Keep the ordinary Godot cameras and the existing route
# comparison. Only the elected look at the ground gets an OpenCL exposure.
const ACORN_DAY=true
include("house_stores.jl")
withenv("LW_VILLAGE_TRACK_FOOD"=>"0","LW_VILLAGE_NECK_STEERING"=>"0") do
    include("acorn_day.jl")
end

const GROUND_CAMERA=Ref{VillageGPU.Renderer}()
const GROUND_WIDTH=Ref(NUT_TRIAL.standard)

function VillageGPU.foot_image!(camera::VillageGodot.Renderer,position,yaw,parts;down,hfov)
    @assert camera.mesh===GROUND_CAMERA[].mesh
    VillageGPU.foot_image!(GROUND_CAMERA[],position,yaw,parts;width=GROUND_WIDTH[],down,hfov)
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

function compare_nuts(source,out)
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
        println(conditions)
        flush(stdout)
        scenery(out,base.scene)
        metrics=NamedTuple[]
        for label in ("warm","standard","detail")
            GROUND_WIDTH[]=label=="standard" ? NUT_TRIAL.standard : NUT_TRIAL.detail
            cfg=(;conditions...,foot_width=GROUND_WIDTH[])
            println("Starting ",label)
            flush(stdout)
            record=store_trial(base,geometry,backend,cfg,conditions.start,VILLAGE_SECONDS)
            label=="warm" && continue
            write(joinpath(out,label*".json"),JSON3.write(record))
            row=(;label,nut_metrics(record)...)
            push!(metrics,row)
            println(row)
            flush(stdout)
        end
        write(joinpath(out,"acorn-rho.json"),JSON3.write((;conditions,metrics)))
    finally
        close(backend)
        isassigned(GROUND_CAMERA) && close(GROUND_CAMERA[])
        GroveEye.ACORN_SCALE[]=1.
        GROVE_LESSON_WIDTH[]=last(GroveEye.WIDTHS)
        GroveEye.FOOD_ROUTES[]=false
        GroveEye.ENTRY_SURFACE_ENABLED[]=nothing
        GroveEye.BACKEND[]=nothing
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_nuts(ARGS...)
end
