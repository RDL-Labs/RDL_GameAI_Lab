# Replay the original outing to C's stationary pose, then change only the
# static RGB-D tree mesh for all four residents. No heading/action overrides.
include("audit_passage.jl")

function raised_passage(input,source,new_mesh_path,out)
    ispath(out) && error("Use a fresh output directory")
    previous=JSON3.read(read(joinpath(source,"timing.json"))).conditions
    geometry_path=joinpath(source,"geometry.json")
    mesh_path=joinpath(dirname(source),"mesh.bin")
    digest(path)=bytes2hex(open(sha256,path))
    @assert digest(input)==previous.source_sha && digest(geometry_path)==previous.geometry_sha
    @assert digest(mesh_path)==previous.mesh_sha && previous.seed==VILLAGE_SEED
    new_sha=digest(new_mesh_path)
    @assert new_sha!=previous.mesh_sha
    @assert split(read(new_mesh_path*".geometry",String))==[previous.geometry_sha,new_sha]
    mkpath(out)
    base=JSON3.read(read(input))
    scene=merge(NamedTuple(base.scene),(village_geometry=JSON3.read(read(geometry_path)),
        house_entry_focus=true,house_lesson_actors=["npc_a"],house_storage_actors=["npc_a"]))
    original=RGBDCamera.load_mesh(mesh_path)
    raised=RGBDCamera.load_mesh(new_mesh_path)
    training=Ref{Any}(nothing)
    storage=NamedTuple[]
    observed=NamedTuple[]
    probe=vision_probe(training,storage)
    old_gpu=VillageGPU.Renderer(original)
    new_gpu=nothing
    try
        new_gpu=VillageGPU.Renderer(raised;verify=true)
        C_EYES.MESH[]=original
        C_EYES.reset!(true,old_gpu)
        function record(sec,args...)
            if sec==C_STOP
                C_EYES.MESH[]=raised
                C_EYES.BACKEND[]=new_gpu
            end
        end
        function camera_audit(sec,w,yaw,stock,dry,wear,ground,drag)
            sec>=C_STOP && haskey(C_EYES.CURRENT,C_ACTOR) || return
            p=w.positions[C_ACTOR]
            heading=yaw[C_ACTOR]
            width=C_EYES.RESOLUTION[C_ACTOR]
            obs=C_EYES.CURRENT[C_ACTOR].obs
            # Compare at the same current poses. The original mesh is read as
            # an observer only. The residents receive the raised camera images.
            render(mesh)=C_EYES.render(mesh,C_EYES.PLANTS[],stock,w.positions,C_ACTOR,p,heading,width,dry,wear)
            before=render(original)
            old_obs=C_EYES.decode(before)
            if sec==C_STOP
                after=render(raised)
                @assert C_EYES.decode(after).clearance==obs.clearance
                for (key,pair) in (("before",before),("after",after))
                    images=[(;rgb=collect(eachrow(im.rgb)),depth=collect(eachrow(im.depth))) for im in pair]
                    write(joinpath(out,key*".json"),JSON3.write((;sec,p,heading,width,images)))
                end
                println((;sec,p,heading,old=old_obs.clearance,new=obs.clearance))
                flush(stdout)
            end
            directions=map(enumerate(LW.ANGLES)) do (j,angle)
                (;angle,audit_direction(w,p,heading+angle,ground,drag)...,
                    old=old_obs.clearance[j]>1,image=obs.clearance[j]>1)
            end
            push!(observed,(;sec,p,heading,width,directions))
        end
        n=last(C_WINDOW)+1
        println((;seed=VILLAGE_SEED,n,change=C_STOP,device=new_gpu.device,new_sha))
        flush(stdout)
        trial=trust_outing((;scene,base.clock,base.config),VILLAGE_SEED,VILLAGE_MODE,n;
            observe_geometry=merge(probe,(;record,camera_audit)))
        @assert old_gpu.dispatches==C_STOP && new_gpu.checked>0
        write(joinpath(out,"replay.json"),JSON3.write((;trial.trial,trial.resolved,
            storage,training=training[],views=C_EYES.SAMPLES,observed,
            previous_sha=previous.mesh_sha,new_sha,change=C_STOP,checked=new_gpu.checked)))
        println((;old=old_gpu.dispatches,new=new_gpu.dispatches,checked=new_gpu.checked,views=length(observed)))
    finally
        C_EYES.MESH[]=original
        C_EYES.BACKEND[]=nothing
        isnothing(new_gpu) || close(new_gpu)
        close(old_gpu)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    raised_passage(ARGS...)
end
