# Extra hooks are installed only into the throwaway LW copy in this process.
const WATCHED="npc_b"
const STOP=1093 # first pre-action frame at the final position in far-field2
const TRACE_START=1000
const DECISIONS=Dict{Int,Dict{String,Any}}()
row_at(sec)=get!(()->Dict{String,Any}("sec"=>sec),DECISIONS,sec)

function install_far_decision_audit!(swap)
    guarded(expr)="if a==Main.WATCHED && sec>=Main.TRACE_START\n$expr\nend\n"
    anchor="candidates=search_candidates(moves[a],target,s)"
    swap(anchor,anchor*"\n"*guarded("Main.capture_generation!(sec,candidates,moves[a],s,family,mb_maps[a],target)"))
    anchor="plan=choose_method!(s,candidates,source;observe_distribution=route_review)"
    swap(anchor,guarded("route_review=Main.distribution_audit(sec,route_review)")*anchor*"\n"*
        guarded("Main.row_at(sec)[\"chosen\"]=get(plan,\"method\",nothing)"))
    anchor="            plans[a]=plan"
    swap(anchor,guarded("Main.capture_final!(sec,plan,loops[a],returning,capacity_mode)")*anchor)
end

include("far_exploration.jl")

function capture_generation!(sec,candidates,move,s,family,memory,target)
    row=row_at(sec)
    row["generated"]=[c["method"] for c in candidates]
    row["motor"]=[(;clear=r["clear"],status=r["status"],cost=r["cost"]) for r in move["energy"]["rows"]]
    row["target"]=target!==nothing
    row["family"]=family
    row["loop_H"]=s.H
    row["threshold"]=s.threshold
    trial=get(memory["parent_mb"]["active"],family,nothing)
    row["active_H"]=trial===nothing ? nothing : get(trial,"applied_H",0.)
    if !isempty(s.events)
        e=last(s.events)
        row["last_result"]=(;e.source,e.method,e.H_before,e.H_after,e.goal_H_before,e.goal_H_after,
            e.goal_H_increment,e.method_forecast,e.goal_forecast,e.failed)
    end
end

function distribution_audit(sec,original)
    function observe(loop,options,probabilities)
        original===nothing || original(loop,options,probabilities)
        row_at(sec)["options"]=map(eachindex(options)) do i
            c=options[i]
            parts=LW.method_score_parts(loop,c)
            method=c["method"]
            node=loop.methods[method]
            (;method,action=c["action"],priority=c["priority"],node_H=node.H,
                forecast_H=get(c,"forecast_H",nothing),node.threshold,parts.learned,parts.penalty,
                prior=get(c,"observation_log_prior",0.),parts.score,
                probability=probabilities===nothing ? nothing : probabilities[i])
        end
    end
end

function capture_final!(sec,plan,loops,returning,capacity)
    row=row_at(sec)
    row["food_H"]=loops["food"].H
    row["home_H"]=loops["home"].H
    row["returning"]=returning
    row["capacity"]=capacity
    row["final"]=(;method=get(plan,"method",nothing),action=plan["action"],
        rule=get(plan,"configured_rule",nothing),fixed=get(plan,"configured_observation",false),
        scan_angle=get(plan,"scan_angle",nothing))
end

# Re-render only in the audit, with everything except the stem unchanged.
# Record actual clearance independently. None of these probes feeds the walker.
function camera_probe(site,output)
    function audit(sec,w,yaw,stock,dry,wear,ground,drag)
        sec>=TRACE_START && haskey(VillageEyes.CURRENT,WATCHED) || return
        row=row_at(sec)
        p=w.positions[WATCHED]
        heading=yaw[WATCHED]
        width=get(VillageEyes.RESOLUTION,WATCHED,first(VillageEyes.WIDTHS))
        obs=VillageEyes.CURRENT[WATCHED].obs
        body=w.bodies[WATCHED]
        clear=map(LW.ANGLES) do angle
            unit=sincos(deg2rad(heading+angle))
            actual(span)=LW.movement_clear(w,p,p.+span.*unit,ground)
            step=actual(.5)
            _,status,_,_=LW.step(body,"walk",w.inventory[WATCHED],drag(p.+(.25*(1-body.damage)).*unit),step)
            (;step,probe=actual(1.),status)
        end
        row["view"]=(;p,heading,width,clear,stock=stock[site],
            range=[isfinite(d) ? d : nothing for d in obs.clearance],
            open=count(>(1),obs.clearance),energy=LW.body_energy(body),strain=body.strain)
        sec in (STOP-2,STOP-1,STOP,STOP+1,STOP+2,STOP+3,1200,1800,2400,3000,3599) || return
        plants=VillageEyes.PLANTS[]
        stem=plants[site].bare
        alternative=copy(plants)
        alternative[site]=merge(plants[site],(bare=[part for part in stem if part.color!=0x754632],))
        @assert length(alternative[site].bare)==1<length(stem)
        capture(parts)=VillageEyes.render(VillageEyes.MESH[],parts,stock,w.positions,WATCHED,p,heading,width,dry,wear)
        observed=capture(plants)
        removed=capture(alternative)
        before=VillageEyes.decode(observed)
        after=VillageEyes.decode(removed)
        @assert (before.clearance.>1)==(obs.clearance.>1)
        row["ablation"]=(;before=count(>(1),before.clearance),after=count(>(1),after.clearance),
            stem_pixels=sum(count(==(0x754632),im.rgb) for im in observed),pixels=sum(length(im.rgb) for im in observed))
        if sec==STOP
            for (label,pair) in (("actual",observed),("without-stem",removed))
                write(joinpath(output,label*".json"),JSON3.write([collect(eachrow(im.rgb)) for im in pair]))
            end
        end
    end
end

function audit_far(source,geometry_file,ref,output,seconds)
    ispath(output) && error("Use a new directory")
    world=JSON3.read(read(joinpath(ref,"world.json")))
    prev=JSON3.read(read(joinpath(ref,"far.json")))
    @assert STOP<seconds<=world.seconds
    mesh=joinpath(ref,"mesh.bin")
    walk=JSON3.read(read(joinpath(@__DIR__,"walk-doors.json")))
    digest(file)=bytes2hex(open(sha256,file))
    @assert digest(source)==world.source_sha==walk.source_sha && world.seed==VILLAGE_SEED
    @assert digest(geometry_file)==world.geometry_sha==walk.geometry_sha && digest(mesh)==world.field_sha
    base=JSON3.read(read(source))
    geometry=JSON3.read(read(geometry_file))
    scene=depleted_nearby(wide_district(base.scene),base.scene.landscape)
    @assert length(scene.food)==length(world.sites) && all(zip(scene.food,world.sites)) do (s,f)
        (s.x,s.z,s.appearance,s.stock)==(f.x,f.z,f.appearance,f.far)
    end
    index=only(findall(==(WATCHED),LW.IDS))
    stop=prev.trial[STOP+1].positions[index]
    site=argmin([hypot(s.x-stop[1],s.z-stop[2]) for s in scene.food])
    plant=scene.food[site]
    @assert plant.appearance=="brown_capped_ovoid" && plant.stock==0
    mkpath(output)
    reset_places!(walk)
    empty!(DECISIONS)
    VillageEyes.MESH[]=RGBDCamera.load_mesh(mesh)
    backend=VillageGPU.Renderer(VillageEyes.MESH[])
    println((;seconds,world.seed,actor=WATCHED,site,plant.x,plant.z,stop,backend.device,trade=false,deer=false,
        training="acorn all, A house",mask=world.min_food,probe="read-only, separate CPU ablation"))
    flush(stdout)
    setup=probe->merge(probe,(camera_audit=camera_probe(site,output),))
    try
        run=run_camera((;scene,base.clock,base.config),geometry,true,seconds;backend,probe_setup=setup)
        rows=[DECISIONS[t] for t in TRACE_START:seconds-1]
        write(joinpath(output,"decisions.json"),JSON3.write(rows))
        for key in (:trial,:resolved,:places,:storage,:approaches)
            current=key==:places ? FIELD_LOG : getproperty(run.sample,key)
            before=getproperty(prev,key)
            reference=key in (:trial,:resolved) ? before[1:seconds] : filter(r->r.sec<seconds,before)
            @assert JSON3.read(JSON3.write(current))==reference key
        end
        println((;matched=seconds,observed=length(rows),choices=count(r->haskey(r,"options"),rows)))
        write(joinpath(output,"matched.json"),JSON3.write((;seconds,world.field_sha,site,stop)))
    finally
        VillageEyes.BACKEND[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    audit_far(ARGS[1:4]...,parse(Int,ARGS[5]))
end
