"""Read a moving terrain window in the original home frame. World side only.

Align to whole cells, clipping the centre near island edges. The window has
no resource state, and neither leaving nor entering it updates the island.
"""
function island_actor_land(gathering,actor)
    land=gathering.land
    get(gathering,:mobile,false) || return land # also pre-travel saves
    world=gathering.ground.world
    n=land.n
    land.cell==world.cellsize && n<=land.island_n==world.nx==world.nz ||
        throw(ArgumentError("mismatched island grid"))
    x,z=gathering.people.positions[actor]
    west0=world.xmin-land.origin[1]
    south0=world.zmin-land.origin[2]
    i=floor(Int,(x-west0)/land.cell)
    j=floor(Int,(z-south0)/land.cell)
    0<=i<world.nx && 0<=j<world.nz || throw(ArgumentError("person outside island"))
    i0=clamp(i-n÷2,0,world.nx-n)
    j0=clamp(j-n÷2,0,world.nz-n)
    west=west0+i0*land.cell
    south=south0+j0*land.cell
    side=n*land.cell
    terrain=reshape(world.material,world.nx,world.nz)
    surface=vec(view(terrain,i0+1:i0+n,j0+1:j0+n))
    merge(land,(extent=(west,west+side,south,south+side),surface=surface))
end

# Diagnostic world sample. A missing view is different from an empty patch.
# Never expose true stock or the global key as a person's sensory feature.
function island_patch_sample(gathering,actor,point)
    land=island_actor_land(gathering,actor)
    district_cell(land,point)==0 && return nothing
    cell=island_cell_from_district(land,point)
    patch=get(gathering.ground.acorns.patches,cell,nothing)
    (;cell,stock=isnothing(patch) ? 0. : patch.remaining)
end

# Only coast, real island limits and solids block travel. Check the saved
# island grid even for circles whose centres lie outside the current window.
# Camp solids include the tower. River cells retain LW's movement cost.
function island_step_clear(gathering,herd,p,q,ecology)
    world=herd.world
    world===gathering.ground.world && ecology.H.island_world(world) ||
        throw(ArgumentError("expected the joined island and its original ecology module"))
    margin=HUMAN_COLLISION_RADIUS
    origin=gathering.land.origin
    a=(p[1]+origin[1],p[2]+origin[2])
    b=(q[1]+origin[1],q[2]+origin[2])
    world.xmin+margin<=b[1]<=world.xmax-margin && world.zmin+margin<=b[2]<=world.zmax-margin &&
        ecology.H.ocean_clear(world,a,b,margin) &&
        ecology.H.segment_clear(world.obstacles,a,b,margin,herd.obstacle_grid) &&
        movement_clear(gathering.people,p,q,nothing)
end

"""Execute at most one walk step toward a target in home coordinates."""
function island_walk!(gathering,herd,actor,target,ecology)
    get(gathering,:mobile,false) || throw(ArgumentError("travel is not enabled"))
    people=gathering.people
    p=people.positions[actor]
    dx,dz=target[1]-p[1],target[2]-p[2]
    gap=hypot(dx,dz)
    isfinite(gap) || throw(ArgumentError("invalid walk target"))
    iszero(gap) && return "at_target"
    limit=RDLBody.BODY_ACTION.walk_distance
    q=gap<=limit ? (Float64(target[1]),Float64(target[2])) :
        (p[1]+limit*dx/gap,p[2]+limit*dz/gap)
    land=island_actor_land(gathering,actor)
    clear=island_step_clear(gathering,herd,p,q,ecology)
    midpoint=clear ? ((p[1]+q[1])/2,(p[2]+q[2])/2) : p
    resistance=landscape_resistance(land,midpoint)
    body,status,distance,_=step(people.bodies[actor],"walk",people.inventory[actor],resistance,clear)
    people.bodies[actor]=body
    if status=="performed"
        people.positions[actor]=distance>=min(gap,limit) ? q :
            (p[1]+distance*dx/gap,p[2]+distance*dz/gap)
    end
    status
end
