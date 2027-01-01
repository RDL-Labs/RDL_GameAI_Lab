# Replay only the residents' binocular exposures. No decisions, picking,
# terrain tint, foot camera or changes to the world during measurement.
using JSON3, Statistics, SHA
module LW
const IDS=("npc_a","npc_b","npc_c","npc_d")
end
include("camera.jl")
include("vision.jl")
include("gpu.jl")
include("godot_sensor.jl")
const Eyes=VillageEyes
const Cam=RGBDCamera
const COPY_SHIFT=224f0 # stress only: a whole second village beyond every frustum
const REPEATS=3

function frames(path)
    rows=JSON3.read(read(path)).trial
    result=NamedTuple[]
    for i in 1:11:1093 # same sample as tree_timing.jl
        r=rows[i]
        any(isnothing,r.gaze) && continue
        @assert all(r.active) && all(g->g.down==Eyes.PANEL.down,r.gaze)
        people=Dict(a=>Tuple(Float64.(r.positions[j])) for (j,a) in enumerate(LW.IDS))
        yaw=Dict(a=>Float64(r.gaze[j].yaw) for (j,a) in enumerate(LW.IDS))
        widths=Dict(a=>Int(r.gaze[j].width) for (j,a) in enumerate(LW.IDS))
        push!(result,(;people,yaw,widths))
    end
    @assert !isempty(result)
    result
end

function make_cases(base,field,out,views)
    w=JSON3.read(read(joinpath(field,"world.json")))
    settings=JSON3.read(read(joinpath(base,"timing.json"))).conditions
    @assert w.source_sha==settings.source_sha
    lens=JSON3.read(read(joinpath(base,"lens.json")))
    @assert (lens.eye,lens.down,lens.hfov,lens.far,Float32(lens.near),Tuple(lens.widths))==
        (Eyes.EYE,Eyes.PANEL.down,Eyes.PANEL.hfov,Eyes.PANEL.far,Cam.OPTICS.near,Eyes.WIDTHS)
    x0,x1,z0,z1=w.old_extent
    inside(p)=x0<=p.x<x1 && z0<=p.z<z1
    n=count(inside,w.sites)
    @assert all(inside,w.sites[1:n]) && all(!inside,w.sites[n+1:end])
    @assert [s.stock for s in w.sites[1:n]]==[s.stock for s in JSON3.read(read(joinpath(base,"plants.json")))]
    near=read(joinpath(base,"mesh.bin"))
    @assert bytes2hex(sha256(near))==settings.mesh_sha
    far=read(joinpath(field,"mesh.bin"))
    @assert bytes2hex(sha256(far))==w.field_sha
    # field_mesh appends missing inner objects, *then* new outer objects.
    # Keep the baseline crowns and omit the unrelated inner corrections.
    outer=filter(!inside,w.obstacles)
    @assert length(outer)==w.added-w.old_missing && outer==w.obstacles[end-length(outer)+1:end]
    tree_bytes=32*40 # field_solid!: eight sides, four triangles per side
    @assert length(far)-length(near)==tree_bytes*w.added
    ring=far[end-tree_bytes*length(outer)+1:end]
    for (i,o) in enumerate(outer)
        j=(i-1)*tree_bytes÷4
        xyz=reinterpret(Float32,ring)
        @assert o.kind==1 && xyz[j+1]==Float32(o.x+o.radius) && xyz[j+3]==o.z
    end
    copy_mesh=copy(near)
    coords=reshape(reinterpret(Float32,copy_mesh),10,:)
    for k in (1,4,7)
        coords[k,:].+=COPY_SHIFT
    end
    # 48 is axial depth. Include both horizontal and vertical half angles.
    reach=Eyes.PANEL.far*sqrt(1+1.25tand(Eyes.PANEL.hfov/2)^2)
    limit=maximum(p[1] for v in views for p in values(v.people))+reach
    @assert minimum(coords[[1,4,7],:])>limit
    sites=[(;x=Float64(s.x),z=Float64(s.z),appearance=String(s.appearance),stock=Int(s.stock)) for s in w.sites]
    original=sites[1:n]
    translated=[merge(s,(x=s.x+COPY_SHIFT,)) for s in original]
    function scene(label,bytes,food)
        dir=mkdir(joinpath(out,label))
        cp(joinpath(base,"lens.json"),joinpath(dir,"lens.json"))
        path=joinpath(dir,"mesh.bin")
        write(path,bytes)
        mesh=Cam.load_mesh(path)
        plants=Eyes.plant_parts.(food)
        stock=[s.stock for s in food]
        parts=length(Eyes.visible_parts(plants,stock,first(views).people,first(LW.IDS)))
        if label=="offscreen_copy"
            @assert all(b.x-b.radius>limit for p in plants[n+1:end] for balls in (p.bare,p.crop) for b in balls)
        end
        info=(;label,faces=length(mesh.faces),sites=length(stock),bearing=count(>(0),stock),parts,
            sha256=bytes2hex(sha256(bytes)))
        println(info)
        (;dir,mesh,plants,stock,info)
    end
    [scene("village128",near,original),scene("ring192",vcat(near,ring),sites),
        scene("offscreen_copy",vcat(near,copy_mesh),vcat(original,translated))]
end

function batch(r,scene,views,audit=nothing)
    sensor_ns=UInt64(0)
    for v in views
        start=time_ns()
        Eyes.prepare!(r,LW.IDS,v.people,v.yaw,v.widths)
        sensor_ns+=time_ns()-start
        for (i,a) in enumerate(LW.IDS)
            parts=Eyes.visible_parts(scene.plants,scene.stock,v.people,a)
            for (side,offset) in enumerate((-Eyes.PANEL.yaw,Eyes.PANEL.yaw))
                im=Eyes.panel_image(r,scene.mesh,2i-2+side,v.people[a],v.yaw[a]+offset,v.widths[a],parts)
                if audit!==nothing
                    append!(audit.rgb,vec(im.rgb))
                    append!(audit.depth,vec(im.depth))
                end
            end
        end
    end
    sensor_ns
end

function measure(r,scene,views,ref)
    # Full unmeasured pass warms the renderer and records the actual pixels.
    img=(rgb=UInt32[],depth=Float32[])
    batch(r,scene,views,img)
    @assert all(isfinite,img.depth) && any(>(0),img.depth)
    if ref[]===nothing
        ref[]=img
    end
    diff=(pixels=length(img.rgb),color=count(img.rgb.!=ref[].rgb),
          depth_001=count(abs.(img.depth.-ref[].depth).>.01))
    batch(r,scene,views[1:4])
    rows=map(1:REPEATS) do _
        GC.gc()
        t=@timed batch(r,scene,views)
        (;total_ms=t.time*1e3/length(views),sensor_ms=t.value*1e-6/length(views),
            allocated=t.bytes,gc_ms=t.gctime*1e3)
    end
    println((;scene.info.label,diff,ms=[round(t.total_ms;digits=2) for t in rows]))
    flush(stdout)
    (;diff,rows)
end

function with_camera(measurement,exe,scene)
    dir=scene.dir
    path=joinpath(dir,"endpoint.json")
    isfile(path) && mv(path,joinpath(dir,"first-endpoint.json"))
    project=normpath(joinpath(@__DIR__,"../../../godot/four-houses"))
    log=joinpath(dir,isfile(joinpath(dir,"sensor.log")) ? "second.log" : "sensor.log")
    args=[exe,"--disable-render-loop","--disable-vsync","--audio-driver","Dummy","--log-file",log,"--","--sensor",dir]
    p=run(Cmd(Cmd(args);dir=project,windows_hide=true);wait=false)
    try
        timedwait(()->isfile(path) || !process_running(p),60)==:ok && isfile(path) || error("See $log")
        r=VillageGodot.Renderer(scene.mesh,dir)
        result=try
            measurement(r)
        finally
            close(r)
        end
        timedwait(()->!process_running(p),10)==:ok && success(p) || error("See $log")
        result
    finally
        process_running(p) && kill(p)
    end
end

function main(exe,base,field,out)
    ispath(out) && error("Use a fresh output path")
    mkpath(out)
    poses=joinpath(field,"far.json")
    views=frames(poses)
    cases=make_cases(base,field,out,views)
    meta=(;julia=string(VERSION),threads=Threads.nthreads(),frames=length(views),residents=LW.IDS,
        fine=count(==(last(Eyes.WIDTHS)),w for v in views for w in values(v.widths)),
        pose_sha=bytes2hex(open(sha256,poses)),camera=Eyes.PANEL,cases=[c.info for c in cases])
    results=NamedTuple[]
    for engine in ("godot","opencl")
        ref=Ref{Any}(nothing)
        for i in (1,2,3,3,2,1)
            scene=cases[i]
            if engine=="godot"
                data=with_camera(exe,scene) do r
                    (;r.info.device,version=r.info.engine,measure(r,scene,views,ref)...)
                end
            else
                r=VillageGPU.Renderer(scene.mesh)
                data=try
                    (;r.device,version=r.driver,measure(r,scene,views,ref)...)
                finally
                    close(r)
                end
            end
            push!(results,(;engine,scene.info.label,data...))
            open(joinpath(out,"scale.json"),"w") do io
                JSON3.pretty(io,(;meta,results))
            end
        end
    end
    for engine in ("godot","opencl"), c in cases
        rows=[t for r in results if r.engine==engine && r.label==c.info.label for t in r.rows]
        med(f)=round(median(f.(rows));digits=3)
        println((;engine,c.info.label,total=med(t->t.total_ms),camera=med(t->t.sensor_ms),
            julia=med(t->t.total_ms-t.sensor_ms)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    main(abspath.(ARGS)...)
end
