# Observer for the loaded Godot trial. Instrument only the disposable LW
# sources. Observe each real candidate once, without adding a decision.
const RESIDENT="npc_b"
const ENTRY_ROWS=Dict{Int,Dict{String,Any}}()
const SOLIDS=Dict{NTuple{3,Float64},String}()
entry_row(t)=get!(Dict{String,Any},ENTRY_ROWS,t)

function install_house_entry_probe!(swap,source)
    anchor="recall=familiar ? configured_entry_recall!(memory,view,target,yaw) : nothing"
    swap(anchor,"""previous_H=familiar ? get(memory,"H",nothing) : nothing
    $anchor""")
    swap("choice=relational_best(candidates) do c",
        "choice=Main.observe_openings(candidates,context,target,position,yaw,span,view,previous_H,recall) do c")
    # The five-way fallback can retain its original direction if the
    # continuous refinement fails its stride check. Record both.
    function instrument(file,changes...)
        path=joinpath(source,file)
        code=read(path,String)
        for (old,new) in changes
            length(findall(old,code))==1 || error("Entry audit hook moved: "*old)
            code=replace(code,old=>new)
        end
        write(path,code)
    end
    signature="function rho_descent(angle,map;clearance=RHO_DEFAULT_CLEARANCE,span=.5)"
    score="merge(relational_transition(before,-value.total),(potential=value,))"
    instrument("perception/rho_map.jl",
        signature=>replace(signature,"span=.5)"=>"span=.5,audit=nothing)"),
        score=>"""field=$score
        audit===nothing || push!(audit,(;angle=candidate,value...,score=field.expected))
        field""")
    anchor="_,status,_,_=step(body,action,w.inventory[a],resistance,clear)"
    instrument("decision/local_descent.jl",
        "v=use_rho ? rho_descent(angle,map;clearance=clearance,span=span)"=>"""
        audit=haskey(plan,"house_target") && a==Main.RESIDENT ? NamedTuple[] : nothing
    v=use_rho ? rho_descent(angle,map;clearance=clearance,span=span,audit=audit)""",
        anchor=>anchor*"""

    audit===nothing || Main.observe_descent(w,a,yaw[a],resistance_at,angle,span,audit,v,clear,status)""")
end

include("house_stores.jl")

# Counterchecks for the observer only, after evaluation. Reuse the immutable
# terrain/solid footprint test. The chosen step never sees these results.
function stride_check(world,ground,origin,yaw,span,angle)
    endpoint=origin.+span.*sincosd(yaw+angle)
    clear=LW.movement_clear(world,origin,endpoint,ground)
    hits=String[]
    if !clear
        for o in world.obstacles
            LW.segment_hit(origin,endpoint,o,LW.HUMAN_COLLISION_RADIUS) || continue
            push!(hits,get(SOLIDS,(o.x,o.z,o.radius),"other"))
        end
    end
    (;clear,hits)
end

function observe_openings(evaluate,candidates,context,target,position,yaw,span,view,previous_H,recall)
    if context.actor!=RESIDENT || startswith(context.source,"house_lesson:")
        return LW.relational_best(evaluate,candidates)
    end
    row=entry_row(context.world.seconds+1)
    scored=NamedTuple[]
    best=LW.relational_best(candidates) do c
        field=evaluate(c)
        check=stride_check(context.world,context.ground,position,yaw,span,c.angle)
        push!(scored,(;c...,check,score=isnothing(field) ? nothing : field.expected,
            miss=isnothing(field) ? nothing : field.cost))
        field
    end
    row["focus"]=(;position,yaw,span,target,previous_H,recall,scored,best,
        coverage=view["coverage"],limited=view["output_limited"],rays=view["samples"])
    best
end

function observe_descent(w,a,yaw,ground,angle,span,audit,v,clear,status)
    offsets=map(audit) do option
        check=stride_check(w,ground,w.positions[a],yaw,span,option.angle)
        (;option...,check)
    end
    entry_row(w.seconds+1)["descent"]=(;angle,span,offsets,selected=v.angle,clear,status)
end

function b_entry_probe(probe)
    function fallback(sec,a,plan,rows,views,structures,w)
        a==RESIDENT || return
        target=plan["house_target"]
        function sector(r)
            j=parse(Int,r["ref"])+1
            angle=LW.ANGLES[j]
            observed=VillageEyes.CURRENT[a].obs.clearance[j]
            distance=hypot(target["forward"]-cosd(angle),target["right"]-sind(angle))
            (;angle,distance,observed=isfinite(observed) ? observed : nothing,clear=r["clear"],cost=r["cost"])
        end
        entry_row(sec+1)["fallback"]=(;sectors=sector.(rows),selected=LW.ANGLES[plan["direction"]+1])
    end
    function stride(sec,a,p,q,clear,plan)
        probe.step(sec,a,p,q,clear,plan)
        a==RESIDENT && haskey(plan,"house_target") || return
        entry_row(sec+1)["stride"]=(;p,q,clear,angle=get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1]))
    end
    function account(stage,sec,a,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        probe.storage(stage,sec,a,w,stores,foods,cargo,maps,plan,status,activity)
        stage==:after && a==RESIDENT && haskey(plan,"house_target") || return
        entry_row(sec+1)["execution"]=(;status,position=w.positions[a],held=w.inventory[a],
            H=get(maps[a]["house_entry_memory"],"H",nothing),rho=get(plan,"rho_profile",nothing))
    end
    merge(probe,(;storage=account,step=stride,house=fallback))
end

function run_entry_audit(source,out,reference)
    old=JSON3.read(read(reference))
    cfg=old.conditions
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)=godot_inputs(source,out,out)
    @assert (source_sha,geometry_sha,mesh_sha)==(cfg.source_sha,cfg.geometry_sha,cfg.mesh_sha)
    @assert old.start=="loaded" && cfg.seed==VILLAGE_SEED && cfg.seconds==VILLAGE_SECONDS
    base=JSON3.read(read(source))
    scene=LW.island_village(merge(NamedTuple(base.scene),(village_geometry=geometry,)),"four_houses")
    houses=Dict(h.owner=>h for h in LW.personal_houses(scene,LW.IDS))
    visits,receipts=NamedTuple[],NamedTuple[]
    setup=probe->b_entry_probe(house_store_probe(probe,houses,visits,receipts))
    empty!(ENTRY_ROWS)
    empty!(SOLIDS)
    for o in geometry.obstacles
        o.solid && (SOLIDS[(o.x,o.z,o.radius)]=o.id)
    end
    mesh=VillageEyes.MESH[]=RGBDCamera.load_mesh(mesh_path)
    backend=VillageGodot.Renderer(mesh,out)
    try
        run=run_camera(base,geometry,true,VILLAGE_SECONDS;backend,start="loaded",all_houses=true,probe_setup=setup)
        @assert run.stats.dispatches>0
        record=(;run.sample...,visits,receipts,gates=outing[].observe_geometry.delivery_gates)
        fields=(:trial,:resolved,:training,:storage,:visits,:receipts,:gates,:events,:approaches,:readings)
        matched=Dict(k=>JSON3.read(JSON3.write(record[k]))==old[k] for k in fields)
        rows=map(sort(collect(keys(ENTRY_ROWS)))) do t
            row=ENTRY_ROWS[t]
            row["t"]=t
            row["steer"]=get(outing[].steering,(t,RESIDENT),nothing)
            row
        end
        write(joinpath(out,"entry-trace.json"),JSON3.write((;source_sha,geometry_sha,mesh_sha,
            actor=RESIDENT,matched,rows)))
        println((;matched,rows=length(rows)))
        @assert all(values(matched))
    finally
        VillageEyes.BACKEND[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_entry_audit(ARGS...)
end
