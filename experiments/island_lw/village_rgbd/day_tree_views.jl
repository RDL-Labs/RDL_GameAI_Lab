# Offline visual control. Replay the same pre-action poses and the direction
# selected on that tick. No actions or MB updates are simulated here.
using JSON3, SHA
module LW
include("../../../src/ecology/lw_grazing/LWGrazing.jl")
include("../../../src/lw/world/landscape.jl")
include("../../../src/lw/world/ground_wear.jl")
end
include("camera.jl")
include("vision.jl")

function replay_stride_clearance(mesh,parts,point,yaw,width,dry,wear)
    panels=ntuple(2) do side
        angle=yaw+(side==1 ? -VillageEyes.PANEL.yaw : VillageEyes.PANEL.yaw)
        image=VillageEyes.panel_image(nothing,mesh,side,point,angle,width,parts)
        VillageEyes.terrain!(image,point,yaw,VillageEyes.OPTICS[width][side],dry,wear)
        image
    end
    VillageEyes.decode(panels).clearance
end

function compare_tree_views(folder,corrected_mesh,actor,start,stop)
    run=JSON3.read(read(joinpath(folder,"day.json")))
    index=only(findall(==(actor),run.conditions.actors))
    residents=length(run.conditions.actors)
    @assert 0<=start<stop<=length(run.trial)
    @assert !haskey(run.conditions,:standard_crowns_from)
    original=joinpath(folder,"mesh.bin")
    @assert bytes2hex(open(sha256,original))==run.conditions.mesh_sha
    @assert split(read(corrected_mesh*".geometry",String))==
        [run.conditions.geometry_sha,bytes2hex(open(sha256,corrected_mesh))]
    # Keep all bare plant geometry and coast. Omit stock, people, lighting and
    # wear from both images, then check against the actual old clearance mask.
    terrain=JSON3.read(read(joinpath(folder,"terrain.json")))
    land=LW.prepare_ground_lookup(merge(NamedTuple(terrain),(rule=LW.ISLAND_DISTRICT_RULE,)))
    dry=p->!(LW.landscape_material(land,p) in ("water","outside"))
    wear=LW.GroundWear(run.conditions.day)
    plants=JSON3.read(read(joinpath(folder,"plants.json")))
    parts=RGBDCamera.Ball[RGBDCamera.Ball(b...) for plant in plants for b in plant.bare]
    meshes=RGBDCamera.load_mesh.((original,corrected_mesh))
    samples=NamedTuple[]
    for line in eachline(joinpath(folder,"decisions-"*actor*".jsonl"))
        row=JSON3.read(line)
        sec=row.sec
        sec>=stop && break
        start<=sec && row.plan.action=="walk" || continue
        all(iszero,run.resolved[sec+1].velocities[index]) || continue
        frame=run.trial[sec+1]
        gaze=frame.gaze[index]
        @assert row.position==frame.positions[index] && row.yaw==gaze.yaw
        # The same five 45-degree sectors and walking threshold as channels.jl.
        saved=run.views[sec*residents+index].options.clearance
        recorded=[d===nothing || d>1 for d in saved]
        sector=row.plan.direction+1
        old,new=map(mesh->replay_stride_clearance(mesh,parts,Tuple(row.position),gaze.yaw,gaze.width,dry,wear),meshes)
        push!(samples,(;sec,sector,recorded=recorded[sector],mask_agrees=(old.>1)==recorded,
            old_open=old[sector]>1,new_open=new[sector]>1,other_open=any(>(1),new)))
    end
    @assert !isempty(samples)
    println(JSON3.write((;actor,start,stop,stopped=length(samples),
        matched_masks=count(t->t.mask_agrees,samples),
        recorded_open=count(t->t.recorded,samples),original_open=count(t->t.old_open,samples),
        now_blocked=count(t->t.old_open && !t.new_open,samples),
        alternative=count(t->t.old_open && !t.new_open && t.other_open,samples),
        still_open=[t.sec for t in samples if t.new_open])))
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_tree_views(ARGS[1],ARGS[2],ARGS[3],parse(Int,ARGS[4]),parse(Int,ARGS[5]))
end
