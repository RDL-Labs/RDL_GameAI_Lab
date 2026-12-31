# Finite, actor-relative evidence for a passage near a target. A wall beyond
# the target is positive depth evidence too. No object IDs or door coordinates.
function entry_depth_samples(view,target,radius,body_radius)
    out=NamedTuple[]
    view["coverage"]=="complete" && !view["output_limited"] || return out
    rays=view["samples"]
    d=target["distance"]
    bearing=atand(target["right"],target["forward"])
    deep(r)=r["status"] in ("hit","clear") && r["distance"]>=d
    i=1
    while i<=length(rays)
        if !deep(rays[i])
            i+=1
            continue
        end
        first_deep=i
        while i<=length(rays) && deep(rays[i])
            i+=1
        end
        # Require a depth jump beside an observed near edge. At a field
        # boundary the far side is unknown, never a fabricated second edge.
        left=first_deep>1 ? rays[first_deep-1] : nothing
        right=i<=length(rays) ? rays[i] : nothing
        left===right===nothing && continue
        edge(r,inner)=r===nothing || (r["status"]=="hit" && inner["distance"]-r["distance"]>=2body_radius)
        edge(left,rays[first_deep]) && edge(right,rays[i-1]) || continue
        bounded=left!==nothing && right!==nothing
        lo,hi=rays[first_deep]["angle"],rays[i-1]["angle"]
        aim=bounded ? (lo+hi)/2 : clamp(bearing,lo,hi)
        for k in first_deep:i-1
            angle=rays[k]["angle"]
            # Admit only rays that project into this target's footprint.
            cosd(angle-bearing)>0 && abs(d*sind(angle-bearing))<=radius || continue
            push!(out,(;angle,aim,lo,hi,bounded,depth=rays[k]["distance"]))
        end
    end
    out
end
