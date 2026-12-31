# Observer-only reconstruction for the first failed reach following a step.
# Use the original mesh and initial stock to reconstruct the two panels.
# Other crops may have been consumed. Yaw is inferred from the preceding
# contact-free transition. This is not a replay of the entire simulation.
using SHA
include("acorn_day.jl")

function audit_aim(input,dir)
    day=JSON3.read(read(joinpath(dir,"gpu.json")))
    views=JSON3.read(read(joinpath(dir,"gpu-views.json")))
    timing=JSON3.read(read(joinpath(dir,"timing.json"))).conditions
    meshfile=joinpath(dirname(dir),"mesh.bin")
    @assert bytes2hex(open(sha256,input))==day.source_sha
    @assert bytes2hex(open(sha256,meshfile))==timing.mesh_sha
    food=JSON3.read(read(input)).scene.food
    mesh=GroveCam.load_mesh(meshfile)
    plants=GroveEye.plant_parts.(food)
    stock=Int[s.stock for s in food]
    for actor in timing.actors
        ix=findfirst(e->e.actor==actor && e.action=="pickup" && e.status=="not_found",day.storage)
        isnothing(ix) && continue
        sec=day.storage[ix].sec
        sec>0 || continue
        i=findfirst(==(actor),timing.actors)
        curr=day.trial[sec+1]
        pose=Tuple(curr.positions[i])
        delta=pose.-Tuple(day.trial[sec].positions[i])
        grove_norm(delta)>0 && isempty(day.resolved[sec].impacts) || continue
        yaw=grove_angle(delta)
        prev=only(v for v in views if v.sec==sec-1 && v.a==actor)
        width=prev.rho=="fine" ? last(GroveEye.WIDTHS) : first(GroveEye.WIDTHS)
        people=Dict(a=>Tuple(p) for (a,p) in zip(timing.actors,curr.positions))
        parts=GroveEye.visible_parts(plants,stock,people,actor)
        images=ntuple(j->GroveCam.capture(mesh,pose,yaw+(j==1 ? -1 : 1)*GroveEye.PANEL.yaw,parts;
            width,hfov=GroveEye.PANEL.hfov,down=GroveEye.PANEL.down,eye=GroveEye.EYE,far=GroveEye.PANEL.far),2)
        obs=GroveEye.decode(images)
        discarded=NamedTuple[]
        for (panel,image) in enumerate(images)
            reading=grove_read((;image,GroveEye.PANEL.down,GroveEye.PANEL.hfov);field=true)
            turn=(panel==1 ? -1 : 1)*GroveEye.PANEL.yaw
            for stem in reading.stems
                angle=grove_angle(stem.point)+turn
                (panel==1 ? 0<=angle<=90 : -90<=angle<0) || continue
                push!(discarded,(;panel,angle,range=grove_norm(stem.point)))
            end
        end
        ACORN_EYES[actor]=LW.D("trees"=>LW.D[])
        ACORN_STATS[actor]=LW.D("tree_frames"=>0)
        acorn_capture!(actor,images,obs,(0.,0.),yaw)
        reading=ACORN_EYES[actor]["reading"]
        tracks=GroveEye.Tracks()
        regular=GroveEye.edibles!(tracks,obs,(0.,0.),yaw)
        frame=acorn_visible!(regular,tracks,reading,yaw)
        @show actor sec pose yaw width discarded reading.fruits
        for v in frame.visible
            index=GroveEye.reach(tracks,pose,v["ref"],food)
            @show v index
            if index>0
                f=food[index]
                @show f.x f.z f.stock grove_norm(pose.-(f.x,f.z))
            end
        end
    end
end
audit_aim(ARGS...)
