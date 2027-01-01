# Branch from the same loaded run twice. The clock gates new sensory evidence
# only in this experiment; it never supplies an angle or a waypoint.
include("house_stores.jl")

function entry_branch(base,geometry,backend,houses,old,out,start)
    visits,receipts,trace=NamedTuple[],NamedTuple[],NamedTuple[]
    actor="npc_b"
    function setup(probe)
        standard=house_store_probe(probe,houses,visits,receipts)
        function receipt(stage,sec,a,w,stores,foods,cargo,maps,plan,status,activity=nothing)
            standard.storage(stage,sec,a,w,stores,foods,cargo,maps,plan,status,activity)
            stage==:after && a==actor && sec+1>=start || return
            state=get(maps[a],"configured_house",nothing)
            state===nothing && return
            stride=get(plan,"entry_stride",nothing)
            focus=get(plan,"entry_focus",nothing)
            active=get(state,"entry_route",nothing)
            trial=active===nothing ? get(state,"last_entry_trial",nothing) : active["trial"]
            steering=get(outing[].steering,(sec+1,a),nothing)
            push!(trace,(;t=sec+1,action=plan["action"],status,p=w.positions[a],held=w.inventory[a],
                recall=focus===nothing ? nothing : get(focus,:recall,nothing),
                method=get(plan,"method",nothing),stride,trial=deepcopy(trial),
                turn=steering===nothing ? nothing : steering.turn,
                pace=steering===nothing ? nothing : steering.pace,
                angle=get(plan,"approach_angle",nothing)))
        end
        merge(standard,(;storage=receipt))
    end
    VillageEyes.ENTRY_SURFACE_ENABLED[]=start==0 ? nothing : (a,now)->a==actor && now÷1_000_000+1>=start
    result=run_camera(base,geometry,true,VILLAGE_SECONDS;backend,start="loaded",all_houses=true,probe_setup=setup)
    sample=result.sample
    @assert result.stats.dispatches>0
    n=start==0 ? VILLAGE_SECONDS : start-1
    same(x,y)=JSON3.read(JSON3.write(x))==y
    @assert same(sample.training,old.training)
    @assert same(sample.trial[1:n],old.trial[1:n])
    @assert same(sample.resolved[1:n],old.resolved[1:n])
    @assert same(filter(r->r.t<=n,visits),filter(r->r.t<=n,old.visits))
    if start==0
        @assert same(receipts,old.receipts) && same(sample.storage,old.storage)
    else
        @assert same(sample.trial[start].positions,old.trial[start].positions)
        before=only(r for r in old.visits if r.actor==actor && r.t==start)
        @assert first(trace).t==start && same(first(trace).recall,before.recall)
    end
    record=(;start,matched_seconds=n,result.stats,sample.trial,sample.resolved,sample.storage,
        sample.training,trace,receipts,visits)
    write(joinpath(out,"route-$start.json"),JSON3.write(record))
    println((;start,matched=n,planned=[r.t for r in trace if r.stride!==nothing && r.stride.built],
        deposits=[(r.t,r.amount) for r in receipts if r.actor==actor],
        blocked=count(r->r.status=="blocked",trace)))
    flush(stdout)
end

function run_routes(source,out,reference)
    old=JSON3.read(read(reference))
    cfg=old.conditions
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)=godot_inputs(source,out,out)
    @assert (source_sha,geometry_sha,mesh_sha)==(cfg.source_sha,cfg.geometry_sha,cfg.mesh_sha)
    @assert old.start=="loaded" && cfg.seed==VILLAGE_SEED && cfg.seconds==VILLAGE_SECONDS
    base=JSON3.read(read(source))
    scene=LW.island_village(merge(NamedTuple(base.scene),(village_geometry=geometry,)),"four_houses")
    houses=Dict(h.owner=>h for h in LW.personal_houses(scene,LW.IDS))
    mesh=VillageEyes.MESH[]=RGBDCamera.load_mesh(mesh_path)
    backend=VillageGodot.Renderer(mesh,out)
    try
        conditions=(;cfg,actor="npc_b",branches=(0,27,126),rules=LW.HOUSE_ROUTE_RULES,
            entry="off / B from exposure 27 / B from exposure 126",godot=backend.info)
        println(conditions)
        flush(stdout)
        write(joinpath(out,"conditions.json"),JSON3.write(conditions))
        for start in conditions.branches
            entry_branch(base,geometry,backend,houses,old,out,start)
        end
    finally
        VillageEyes.ENTRY_SURFACE_ENABLED[]=nothing
        VillageEyes.BACKEND[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_routes(ARGS...)
end
