# Local attention probe. The island's branch slot is for projecting one
# visible target only. Keep an approximate, egocentric cue for reinspection.
# Provisional visual steps in LW units and relative branch size, respectively.
const BRANCH_SIGHT = (position_step=.25, size_step=.25)

function branch_anchor(piece,shape,offset,yaw)
    dx,dz=offset
    sn,cs=sincosd(yaw)
    (;shape, forward=round(Int,(dx*sn+dz*cs)/BRANCH_SIGHT.position_step),
       right=round(Int,(dx*cs-dz*sn)/BRANCH_SIGHT.position_step),
       size=round(Int,piece.size/BRANCH_SIGHT.size_step))
end

function island_branch_view(surface,trees,piece,trunk,world,actor,yaw;rho=:coarse,illumination=1.)
    day = surface.day
    unseen = (;actor,day,sighting=nothing)
    piece.part == :branch || throw(ArgumentError("expected a branch"))
    trunk.kind == WorldFeatures.TREE && trunk.world_id == piece.id ||
        throw(ArgumentError("branch does not belong to this tree"))
    point = (trunk.x,trunk.z)
    target = RDLMigrationProbe.Circle(trunk.x,trunk.z,trunk.radius)
    target in world.obstacles || return unseen
    visible_work_point(world,actor,yaw,illumination,point;target) || return unseen
    piece in tree_parts(trees,piece.id,:branch,day) || return unseen
    fraction = LWGrazing.DeerHerd.surface_wetness(surface,piece.id,day)
    moisture = Moisture.appearance(fraction,rho)
    moisture === nothing && return unseen
    dx,dz = point .- world.positions[actor]
    shape = visible_tree_traits(tree_appearance(trunk,trees),hypot(dx,dz),String(rho))
    anchor = branch_anchor(piece,shape,(dx,dz),yaw)
    (;actor,day,sighting=(;anchor,moisture,surface=FIRE_STICKS,place="on_tree"))
end

# Local opportunity to see both a stored material and the area above it.
# Unobserved overhead space is not evidence of an open spot.
function stored_branch_view(surface,stock,roofs,world,actor,yaw;
                            overhead_visible=false,rho=:coarse,illumination=1.)
    sightings=NamedTuple[]
    for item in stock
        item.consumed && continue
        visible_work_point(world,actor,yaw,illumination,item.position) || continue
        moisture=Moisture.appearance(stored_fraction(item,surface),rho)
        moisture===nothing && continue
        anchor=branch_anchor(item.piece,FIRE_STICKS,item.position .- world.positions[actor],yaw)
        place=overhead_visible ? (under_roof(roofs,item.position) ? :roof : :open) : nothing
        push!(sightings,(;anchor,surface=FIRE_STICKS,moisture,place))
    end
    (;actor,day=surface.day,sightings)
end
