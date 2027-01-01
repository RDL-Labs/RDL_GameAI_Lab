# Untimed pass: the OpenCL eye controls movement. Compare Godot at those same
# poses, resolutions, occlusions, stocks, surface wear and other residents.
Base.@kwdef mutable struct MatchedCameras
    gpu::VillageGPU.Renderer
    godot::VillageGodot.Renderer
    dispatches::Int=0
    pairs::Int=0
    pixels::Int=0
    rgb::Int=0
    jointly_known::Int=0
    depth_missing::Int=0
    abs_lw::Float64=0.
    over_cm::Int=0
    food_changes::Int=0
    peer_changes::Int=0
    flame_changes::Int=0
end
MatchedCameras(gpu,godot)=MatchedCameras(;gpu,godot)

function VillageEyes.prepare!(audit::MatchedCameras,ids,people,yaw,widths)
    VillageEyes.prepare!(audit.gpu,ids,people,yaw,widths)
    VillageEyes.prepare!(audit.godot,ids,people,yaw,widths)
    isempty(ids) || (audit.dispatches+=1)
end

function VillageEyes.render(mesh,plants,stock,people,a,p,yaw,width,dry,wear,audit::MatchedCameras,index)
    capture(r)=VillageEyes.render(mesh,plants,stock,people,a,p,yaw,width,dry,wear,r,index)
    original,other=capture(audit.gpu),capture(audit.godot)
    audit.pairs+=1
    for (l,r) in zip(original,other)
        audit.pixels+=length(l.depth)
        for i in eachindex(l.depth)
            audit.rgb+=l.rgb[i]!=r.rgb[i]
            x,y=l.depth[i],r.depth[i]
            if x>0 && y>0
                audit.jointly_known+=1
                audit.abs_lw+=abs(x-y)
                audit.over_cm+=abs(x-y)>.01
            else
                audit.depth_missing+=(x>0)!=(y>0)
            end
        end
    end
    # Appearance clusters only, prior to temporal association.
    kinds(images)=sort([c.kind for c in VillageEyes.decode(images).clusters])
    left,right=kinds(original),kinds(other)
    audit.food_changes+=filter(<=(4),left)!=filter(<=(4),right)
    audit.peer_changes+=filter(>(5),left)!=filter(>(5),right)
    audit.flame_changes+=count(==(5),left)!=count(==(5),right)
    original
end

function matched_views(a::MatchedCameras)
    (;a.dispatches,a.pairs,a.pixels,rgb_mismatch=a.rgb,a.jointly_known,a.depth_missing,
      mean_abs_lw=a.abs_lw/a.jointly_known,over_001_lw=a.over_cm,
      a.food_changes,a.peer_changes,a.flame_changes)
end
