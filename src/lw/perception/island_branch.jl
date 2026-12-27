# Local attention probe. The island's branch slot is for projecting one
# visible target only. Keep an approximate, egocentric cue for reinspection.
# Provisional visual steps in LW units and relative branch size, respectively.
const BRANCH_SIGHT = (position_step=.25, size_step=.25)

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
    sn,cs = sincosd(yaw)
    shape = visible_tree_traits(tree_appearance(trunk,trees),hypot(dx,dz),String(rho))
    anchor = (;shape, forward=round(Int,(dx*sn+dz*cs)/BRANCH_SIGHT.position_step),
               right=round(Int,(dx*cs-dz*sn)/BRANCH_SIGHT.position_step),
               size=round(Int,piece.size/BRANCH_SIGHT.size_step))
    (;actor,day,sighting=(;anchor,moisture,surface=FIRE_STICKS,place="on_tree"))
end
