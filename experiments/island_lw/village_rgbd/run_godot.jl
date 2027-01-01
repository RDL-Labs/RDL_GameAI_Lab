# The regular 600 s near-food experiment, not the later depleted far district.
include("run.jl")
include("gpu.jl")
include("godot_sensor.jl")
include("godot_audit.jl")

function scenery(out,scene)
    ball(b)=(b.x,b.y,b.z,b.radius,b.color)
    plants=map(scene.food) do f
        parts=VillageEyes.plant_parts(f)
        (;bare=ball.(parts.bare),crop=ball.(parts.crop),f.stock)
    end
    land=scene.landscape
    write(joinpath(out,"plants.json"),JSON3.write(plants))
    write(joinpath(out,"terrain.json"),JSON3.write((;land.n,land.cell,land.surface,land.extent)))
end

function godot_inputs(source,layout,out)
    isfile(joinpath(out,"timing.json")) && error("Use a new output directory")
    geometry_path=joinpath(layout,"geometry.json")
    mesh_path=joinpath(out,"mesh.bin")
    digest(path)=bytes2hex(open(sha256,path))
    geometry_sha,source_sha,mesh_sha=digest.((geometry_path,source,mesh_path))
    @assert source_sha==gradient_reference.source_sha==SPACE_REFERENCE.source_sha
    @assert split(read(joinpath(out,"mesh.bin.geometry"),String))==[geometry_sha,mesh_sha]
    geometry=JSON3.read(read(geometry_path))
    @assert geometry.schema==2
    eyes=VillageEyes
    lens=JSON3.read(read(joinpath(out,"lens.json")))
    @assert (lens.eye,lens.down,lens.hfov,lens.far,Float32(lens.near),Tuple(lens.widths))==
        (eyes.EYE,eyes.PANEL.down,eyes.PANEL.hfov,eyes.PANEL.far,RGBDCamera.OPTICS.near,eyes.WIDTHS)
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)
end

function compare_godot(source,layout,out)
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)=godot_inputs(source,layout,out)
    eyes=VillageEyes
    seconds=VILLAGE_SECONDS
    # Each renderer completes an untimed run to warm the Julia paths specific
    # to its outcome. Every call resets world, personal history, clock and RNG.
    conditions=(;seed=VILLAGE_SEED,mode=VILLAGE_MODE,actors=LW.IDS,seconds,warm=seconds,repeat=2,
        source_sha,geometry_sha,mesh_sha,layout=geometry.layout,threads=Threads.nthreads(),
        julia=string(VERSION),deer=false,trade=false,acorn_lesson=false,
        house_pretrial="A only, guided and solo lesson",house_store="A only",known_centres=true,
        gates="original configured home, rest, step and contact rules",camera=eyes.PANEL,widths=eyes.WIDTHS,
        classification="daylight prototypes",start="doors",order=["gpu","godot","godot-2","gpu-2"])
    println(conditions)
    flush(stdout)
    scenery(out,JSON3.read(read(source)).scene)
    mesh=eyes.MESH[]=RGBDCamera.load_mesh(mesh_path)
    godot=VillageGodot.Renderer(mesh,out)
    gpu=nothing
    try
        gpu=VillageGPU.Renderer(mesh)
        conditions=merge(conditions,(;godot=godot.info,opencl=(;gpu.device,gpu.driver)))
        println((;conditions.godot,conditions.opencl))
        trial(backend)=run_camera(JSON3.read(read(source)),geometry,true,seconds;backend)
        for (label,backend) in (("gpu",gpu),("godot",godot))
            println("Warmup ",label)
            flush(stdout)
            trial(backend)
        end
        rows=NamedTuple[]
        for name in conditions.order
            println("Measured ",name)
            flush(stdout)
            run=trial(startswith(name,"godot") ? godot : gpu)
            record=(;source_sha,seed=VILLAGE_SEED,mode=VILLAGE_MODE,seconds,run.sample...,geometry_sha,layout=geometry.layout)
            write_time=@elapsed begin
                write(joinpath(out,name*".json"),JSON3.write(record))
                write(joinpath(out,name*"-views.json"),JSON3.write(eyes.SAMPLES))
            end
            if !endswith(name,"-2")
                save_eyes(mkdir(joinpath(out,name)))
            end
            push!(rows,(;name,run.stats...,write_time))
            write(joinpath(out,"timing.json"),JSON3.write((;conditions,rows)))
        end
        println("Checking common poses separately")
        flush(stdout)
        audit=MatchedCameras(gpu,godot)
        verified=trial(audit)
        reference=JSON3.read(read(joinpath(out,"gpu.json")))
        @assert JSON3.read(JSON3.write(verified.sample.trial))==reference.trial
        @assert verified.stats.pixels==audit.pixels==rows[1].pixels
        report=matched_views(audit)
        println(report)
        write(joinpath(out,"matched.json"),JSON3.write(report))
    finally
        eyes.BACKEND[]=nothing
        close(godot)
        isnothing(gpu) || close(gpu)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_godot(ARGS...)
end
