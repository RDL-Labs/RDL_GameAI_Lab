# Comparison only. Replay the unchanged prefix up to the last mobile
# frame. Switch the *sensors/world*, never an actor's goal, plan or RNG.
const STRIDE_TRIAL=Ref{Any}(nothing)
function install_stride_probe!(swap,source)
    anchor="Main.VillageEyes.capture!(thinking_ids,w,yaw,food,stock,dry,wear,now)"
    swap(anchor,"""
        stride_trial=Main.STRIDE_TRIAL[]
        if stride_trial!==nothing && sec==stride_trial.start
            # Insert the missing geometry ahead of the low circles and
            # rebuild the physical window index. Preserve all site refs.
            overlay=village_obstacle_layers(spec,stride_trial.geometry)
            high_objects=overlay.high
            high=[RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in high_objects]
            @assert high[1:length(village_layers.high)]==w.obstacles[1:length(village_layers.high)]
            w.obstacles=vcat(high,w.obstacles[length(village_layers.high)+1:end])
            @assert all(p->!any(c->segment_hit(p,p,c,HUMAN_COLLISION_RADIUS),values(overlay.trunks)),values(w.positions))
            food=village_food_sites(food,overlay.trunks)
            district_windows===nothing || (district_windows=prepare_district_windows(land,high_objects,
                w.obstacles,landmark_routes ? visual_objects : ()))
        end
        stride_enabled=rgbd_on && stride_trial!==nothing && stride_trial.mode!=:collision && sec>=stride_trial.start
        if stride_trial!==nothing
            stride_trial.sense[]=stride_enabled ?
                ((actor,turn)->Main.shoulder_picture(actor,turn,w.positions,yaw,stock,dry,wear,Main.VillageEyes.BACKEND[])) : nothing
        end
        $anchor""")
    anchor="                    structure=effective==\"off\" ? local_structures(view,lateral_views[a])"
    swap(anchor,"""                    if stride_enabled && stride_trial.mode==:gradient && effective!="off"
                        lateral_views[a]=Main.stride_front(Main.VillageEyes.CURRENT[a].obs,lateral_views[a]["source"],effective)
                        structure=Main.stride_map(view,lateral_views[a],effective;boxes=get(spec,:rho_box_boundaries,false))
                    else
$anchor""")
    anchor="                    update_structures!(ground_models[a][\"structures\"],structure,receipt)"
    swap(anchor,"                    end\n"*anchor)
    # The same call site covers ordinary movement, cue following, and
    # direct approaches. It precedes physical checks and peer steering.
    path=joinpath(source,"decision/local_descent.jl")
    original=read(path,String)
    needle="    p=w.positions[a];sn,cs=sincosd(yaw[a]+v.angle)"
    @assert length(findall(needle,original))==1
    write(path,replace(original,needle=>"""
    if use_rho && Main.STRIDE_TRIAL[]!==nothing && Main.STRIDE_TRIAL[].sense[]!==nothing
        v=Main.recheck_stride!(a,obstacles,map,angle,span,clearance,v)
    end
$needle"""))
end

include("far_b_probe.jl")
include("stride_field.jl")

function recheck_stride!(actor,front,model,angle,span,clearance,initial)
    trial=STRIDE_TRIAL[]
    source=model["source"]
    sec=source["capture_us"]÷1_000_000
    ground=VillageEyes.ground(VillageEyes.CURRENT[actor].obs,actor,source["capture_us"])
    observation=observed_stride(turn->trial.sense[](actor,turn),front,ground,model,angle,span,clearance,initial)
    if !iszero(observation.turn)
        trial.looks[]+=1
    end
    if actor==WATCHED
        field=LW.rho_local_field(observation.model;clearance,span)
        original=LW.rho_local_potential(field,span.*sincosd(initial.angle),angle)
        row_at(sec)["stride"]=(;angle,span,profile=model["rho"],rays=length(front["samples"]),
            observation.turn,first=initial.angle,before=initial.potential.repulsion,
            after=original.repulsion,selected=observation.choice.angle,repulsion=observation.choice.potential.repulsion)
    end
    observation.choice
end

function replay_stride(base,scene,geometry,walk,backend,ref,output,seconds,mode)
    reset_places!(walk)
    empty!(DECISIONS)
    start=STOP-1
    corrected=geometry_with_stems(geometry,scene.food)
    trial=STRIDE_TRIAL[]=(;start,mode,geometry=corrected,sense=Ref{Any}(nothing),looks=Ref(0))
    added=length(corrected.obstacles)-length(geometry.obstacles)
    println((;start,seconds,actor=WATCHED,mode,added,backend.device))
    flush(stdout)
    before=JSON3.read(read(joinpath(ref,"far.json")))
    id=only(findall(==(WATCHED),LW.IDS))
    stop=before.trial[STOP+1].positions[id]
    site=argmin([hypot(s.x-stop[1],s.z-stop[2]) for s in scene.food])
    target=scene.food[site]
    stem=only(p for p in corrected.obstacles if get(p,:forage,false) && (p.x,p.z)==(target.x,target.z))
    function record(sec,w,yaw,stock,dry,wear,ground,drag)
        sec>=start && haskey(VillageEyes.CURRENT,WATCHED) || return
        p=w.positions[WATCHED]
        reading=VillageEyes.CURRENT[WATCHED].obs
        row_at(sec)["view"]=(;p,heading=yaw[WATCHED],open=count(>(1),reading.clearance),
            width=get(VillageEyes.RESOLUTION,WATCHED,first(VillageEyes.WIDTHS)))
    end
    setup=probe->merge(probe,(camera_audit=record,))
    run=run_camera((;scene,base.clock,base.config),geometry,true,seconds;backend,probe_setup=setup)
    sample=run.sample
    @assert JSON3.read(JSON3.write(sample.trial[1:start]))==before.trial[1:start]
    @assert JSON3.read(JSON3.write(sample.resolved[1:start]))==before.resolved[1:start]
    @assert JSON3.read(JSON3.write(sample.trial[start+1].positions))==before.trial[start+1].positions
    rows=[DECISIONS[t] for t in start:seconds-1]
    for row in rows
        t=row["sec"]+1
        row["steer"]=outing[].steering[(t,WATCHED)]
        row["position_after"]=last(sample.resolved[t].paths[id])
    end
    trunk=LW.RDLMigrationProbe.Circle(stem.x,stem.z,stem.radius)
    clearance(p)=hypot(p[1]-stem.x,p[2]-stem.z)-stem.radius-LW.HUMAN_COLLISION_RADIUS
    @assert LW.segment_hit(Tuple(before.trial[start+1].positions[id]),Tuple(stop),trunk,LW.HUMAN_COLLISION_RADIUS)
    @assert all(sample.resolved[start+1:end]) do frame
        path=frame.paths[id]
        all(i->!LW.segment_hit(path[i-1],path[i],trunk,LW.HUMAN_COLLISION_RADIUS),2:length(path))
    end
    label=String(mode)
    write(joinpath(output,label*".json"),JSON3.write(rows))
    function entry(row)
        options=get(row,"options",[])
        step=findfirst(o->o.method=="step_-90",options)
        (;sec=row["sec"],row["view"].open,method=row["steer"].method,
            action=row["steer"].action,H=row["food_H"],profile=get(row,"stride",nothing),
            p_left=step===nothing ? nothing : options[step].probability,
            mobile=count(o->o.action in ("walk","run","climb"),options),
            pos=row["position_after"],clearance=clearance(row["position_after"]))
    end
    tail=rows[2:end]
    moved=count(r->r["view"].p!=r["position_after"],tail)
    summary=(;label,start,seconds,added,site,first=entry(rows[1]),next=entry(rows[2]),moved,
        frames=length(tail),frozen_views=count(r->r["view"].open==0,tail),
        min_clearance=minimum(r->clearance(r["position_after"]),rows),looks=trial.looks[],
        end_H=last(rows)["food_H"],end_position=last(rows)["position_after"])
    println(summary)
    flush(stdout)
    summary
end

function stride_trial(source,geometry_file,ref,output,seconds,modes=(:turn,:collision,:gradient))
    ispath(output) && error("Use a fresh output directory")
    world=JSON3.read(read(joinpath(ref,"world.json")))
    walk=JSON3.read(read(joinpath(@__DIR__,"walk-doors.json")))
    mesh=joinpath(ref,"mesh.bin")
    digest(file)=bytes2hex(open(sha256,file))
    @assert digest(source)==world.source_sha==walk.source_sha && world.seed==VILLAGE_SEED
    @assert digest(geometry_file)==world.geometry_sha==walk.geometry_sha && digest(mesh)==world.field_sha
    @assert STOP<seconds<=world.seconds
    base=JSON3.read(read(source))
    geometry=JSON3.read(read(geometry_file))
    scene=depleted_nearby(wide_district(base.scene),base.scene.landscape)
    mkpath(output)
    VillageEyes.MESH[]=RGBDCamera.load_mesh(mesh)
    backend=VillageGPU.Renderer(VillageEyes.MESH[])
    println((;world.seed,actors=LW.IDS,trade=false,deer=false,training="acorn all, A house",
        original_through=STOP-2,mask=world.min_food,modes))
    try
        comparisons=[replay_stride(base,scene,geometry,walk,backend,ref,output,seconds,mode) for mode in modes]
        write(joinpath(output,"summary.json"),JSON3.write(comparisons))
    finally
        VillageEyes.BACKEND[]=STRIDE_TRIAL[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    modes=length(ARGS)==5 ? (:turn,:collision,:gradient) : Tuple(Symbol.(ARGS[6:end]))
    @assert allunique(modes) && all(m->m in (:turn,:collision,:gradient),modes)
    stride_trial(ARGS[1:4]...,parse(Int,ARGS[5]),modes)
end
