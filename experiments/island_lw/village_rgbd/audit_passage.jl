# Read-only replay of C's last step. Counterfactual images are never given to LW.
include("run_gpu.jl")
const C_EYES = VillageEyes
const C_ACTOR = "npc_c"
const C_STOP = 2040
const C_WINDOW = (C_STOP-4):(C_STOP+119)
const C_LEAF = 0x00548a33 # lower broadleaf tufts, gui-p5/village/island.js
const C_BRANCH = 0x008f5339
const C_RADIUS = 1.0 # selects the nearest tree's geometry in this recorded mesh only

# The loaded BVH stores the first vertex and the other two as edge vectors.
# Collapse selected triangles in a copy. Keep all boxes, original triangle
# ordering, trunks, fruit, people and lighting.
function tree_control(mesh,tree,colors)
    faces=copy(mesh.faces)
    removed=0
    for (i,f) in enumerate(faces)
        f.color in colors && hypot(f.a[1]-tree.x,f.a[3]-tree.z)<C_RADIUS || continue
        faces[i]=RGBDCamera.Face(f.a,(0f0,0f0,0f0),(0f0,0f0,0f0),f.color)
        removed+=1
    end
    @assert removed>0
    (;mesh=RGBDCamera.Mesh(faces,mesh.nodes),removed)
end

function leaf_heights(mesh,p)
    heights=Float64[]
    for f in mesh.faces
        f.color==C_LEAF || continue
        u,v=p[1]-f.a[1],p[2]-f.a[3]
        det=f.b[1]*f.c[3]-f.c[1]*f.b[3]
        iszero(det) && continue
        s=(u*f.c[3]-v*f.c[1])/det
        t=(v*f.b[1]-u*f.b[3])/det
        s>=0 && t>=0 && s+t<=1 && push!(heights,f.a[2]+s*f.b[2]+t*f.c[2])
    end
    sort!(heights)
end

function audit_direction(w,p,heading,ground,drag)
    unit=sincos(deg2rad(heading))
    clear(span)=LW.movement_clear(w,p,p.+span.*unit,ground)
    body=w.bodies[C_ACTOR]
    mid=p.+(.25*(1-body.damage)).*unit
    step_clear=clear(.5)
    _,status,distance,_=LW.step(body,"walk",w.inventory[C_ACTOR],drag(mid),step_clear)
    (;heading=mod(heading,360),step_clear,probe_clear=clear(1.),status,distance)
end

function replay_c(input,source,out)
    ispath(out) && error("Use a fresh output directory")
    reference=JSON3.read(read(joinpath(source,"timing.json"))).conditions
    geometry=joinpath(source,"geometry.json")
    meshfile=joinpath(dirname(source),"mesh.bin")
    for (path,digest) in ((input,reference.source_sha),(geometry,reference.geometry_sha),(meshfile,reference.mesh_sha))
        @assert bytes2hex(open(sha256,path))==digest
    end
    @assert reference.seed==VILLAGE_SEED && reference.seconds==17280
    mkpath(out)
    mesh=C_EYES.MESH[]=RGBDCamera.load_mesh(meshfile)
    gpu=VillageGPU.Renderer(mesh)
    samples=NamedTuple[]
    decisions=NamedTuple[]
    sweep=NamedTuple[]
    geometry_data=JSON3.read(read(geometry))
    control=Ref{Any}()
    bare=Ref{Any}()
    function camera_audit(sec,w,yaw,stock,dry,wear,ground,drag)
        sec in C_WINDOW || return
        p=w.positions[C_ACTOR]
        heading=yaw[C_ACTOR]
        width=C_EYES.RESOLUTION[C_ACTOR]
        frame=C_EYES.CURRENT[C_ACTOR]
        observed=frame.obs
        if sec==C_STOP
            tree=argmin(o->hypot(o.x-p[1],o.z-p[2])-o.radius,geometry_data.obstacles)
            @assert tree.kind=="tree"
            control[]=tree_control(mesh,tree,(C_LEAF,))
            bare[]=tree_control(mesh,tree,(C_LEAF,C_BRANCH))
            append!(sweep,[audit_direction(w,p,i,ground,drag) for i in 0:359])
        end
        test_image(scene)=C_EYES.render(scene,C_EYES.PLANTS[],stock,w.positions,C_ACTOR,p,heading,width,dry,wear)
        # Re-render on CPU, checking against the actual active GPU observation.
        # Both samples use the same dynamic colour overlay and height filter.
        images=test_image(mesh)
        @assert C_EYES.decode(images).clearance==observed.clearance
        other=sec>=C_STOP ? test_image(control[].mesh) : nothing
        alt=other===nothing ? nothing : C_EYES.decode(other)
        trunk=sec>=C_STOP ? test_image(bare[].mesh) : nothing
        alt_trunk=trunk===nothing ? nothing : C_EYES.decode(trunk)
        if sec<=C_STOP+6
            for (label,pair) in (("original",images),("without_lower_leaves",other),("without_lower_crown",trunk))
                isnothing(pair) && continue
                data=[(;rgb=collect(eachrow(im.rgb)),depth=collect(eachrow(im.depth))) for im in pair]
                write(joinpath(out,"$(label)_$sec.json"),JSON3.write((;sec,heading,p,width,images=data)))
            end
        end
        directions=map(enumerate(LW.ANGLES)) do (j,angle)
            gap=observed.clearance[j]
            (;angle,audit_direction(w,p,heading+angle,ground,drag)...,
              image=gap>1,gap=isfinite(gap) ? gap : nothing,
              leaf_control=alt===nothing ? nothing : alt.clearance[j]>1,
              crown_control=alt_trunk===nothing ? nothing : alt_trunk.clearance[j]>1)
        end
        leaf_pixels=sum(count(==(C_LEAF),im.rgb) for im in images)
        branch_pixels=sum(count(==(C_BRANCH),im.rgb) for im in images)
        push!(samples,(;sec,p,heading,width,leaf_pixels,branch_pixels,directions,
            heights=sec<=C_STOP ? leaf_heights(mesh,p) : nothing))
        if sec in (C_STOP-1,C_STOP,C_STOP+1)
            println((;sec,heading,leaf_pixels,branch_pixels));flush(stdout)
        end
    end
    function setup(probe)
        function record(sec,args...)
            gpu.verify=sec in C_WINDOW
        end
        function account(stage,sec,a,w,stores,foods,cargo,maps,plan,status,rest...)
            probe.storage(stage,sec,a,w,stores,foods,cargo,maps,plan,status,rest...)
            stage===:after && a==C_ACTOR && sec in C_WINDOW || return
            push!(decisions,(;sec,status,action=plan["action"],method=get(plan,"method",nothing),
                direction=get(plan,"direction",nothing),approach=get(plan,"approach_angle",nothing),
                scan=get(plan,"scan_angle",nothing),target=get(plan,"target",nothing),
                question=get(plan,"question",nothing),field=get(plan,"field_vector",nothing),
                steering=get(plan,"steering_angle",nothing),groups=get(plan,"structure_groups",nothing),
                rho=get(plan,"rho_profile",nothing),span=get(plan,"approach_span",nothing)))
        end
        merge(probe,(;record,camera_audit,storage=account))
    end
    try
        println((;source,device=gpu.device,seed=VILLAGE_SEED,actor=C_ACTOR,window=C_WINDOW))
        flush(stdout)
        n=last(C_WINDOW)+1
        trial=run_camera(JSON3.read(read(input)),geometry_data,true,n;backend=gpu,probe_setup=setup)
        @assert length(samples)==length(decisions)==length(C_WINDOW)
        @assert gpu.checked>0
        output=(;seconds=n,actor=C_ACTOR,stop=C_STOP,removed=control[].removed,
            branches=bare[].removed-control[].removed,checked_pixels=gpu.checked,samples,decisions,sweep)
        write(joinpath(out,"probe.json"),JSON3.write(output))
        write(joinpath(out,"replay.json"),JSON3.write((;trial.sample.trial,trial.sample.resolved,
            trial.sample.storage,views=C_EYES.SAMPLES)))
    finally
        C_EYES.BACKEND[]=nothing
        close(gpu)
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    replay_c(ARGS...)
end
