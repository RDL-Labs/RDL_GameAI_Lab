# Existing LW shape limits, inclusive at the visible surface. Point lights
# have a separate, potentially longer range and keep all their occluders.
const LANDMARK_SHAPE_RANGE = 48.
const LANDMARK_SHAPE_MIN_HEIGHT = 1.

# Light can travel beyond the shape range. Reuse the local list only if
# it covers the entire segment; a far light still tests every tall object.
landmark_emitters(objects,index)=index===nothing ? eachindex(objects) : index.emitters
function landmark_light_blocked(objects,i,position,direction,d,radius,index,shapes)
    limit=max(0.,d-radius)
    if index===nothing
        for (j,b) in enumerate(objects)
            (j==i || b.height<LANDMARK_SHAPE_MIN_HEIGHT) && continue
            hit=RDLMigrationProbe.ray_hit(position,direction,RDLMigrationProbe.Circle(b.x,b.z,b.radius))
            hit!==nothing && hit<limit && return true
        end
    else
        blockers=d<=LANDMARK_SHAPE_RANGE && shapes!==nothing ? shapes : index.occluders
        for (j,circle) in blockers
            j==i && continue
            hit=RDLMigrationProbe.ray_hit(position,direction,circle)
            hit!==nothing && hit<limit && return true
        end
    end
    false
end

# One transient list per observer and frame, in scene order for ties.
# Keep world indices here only, never in the returned visual features.
function landmark_shape_candidates(objects,position,cast_range=LANDMARK_SHAPE_RANGE)
    shapes=Tuple{Int,RDLMigrationProbe.Circle}[]
    sizehint!(shapes,length(objects))
    for (i,o) in enumerate(objects)
        o.height>=LANDMARK_SHAPE_MIN_HEIGHT || continue
        circle=RDLMigrationProbe.Circle(o.x,o.z,o.radius)
        dx=circle.x-position[1]
        dz=circle.z-position[2]
        # Conservative padding for cancellation in ray_hit's discriminant.
        # The exact surface-distance test still decides visibility below.
        reach=(cast_range+circle.radius)*(1+sqrt(eps(Float64)))
        dx*dx+dz*dz<=reach*reach && push!(shapes,(i,circle))
    end
    shapes
end

function landmark_shape_hit(shapes,position,direction,cast_range)
    idx=0
    best=Inf
    for (i,circle) in shapes
        d=RDLMigrationProbe.ray_hit(position,direction,circle)
        if d!==nothing && d<=cast_range && d<best
            idx=i
            best=d
        end
    end
    idx,best
end
