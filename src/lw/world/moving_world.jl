function moving_world(spec)
    w=world(spec.hearing);w.capacity=4096
    for (i,a) in enumerate(IDS)
        w.positions[a]=(Float64(spec.positions[i][1]),Float64(spec.positions[i][2]))
        w.bodies[a]=Body(10.,0.,a=="npc_a" ? 50. : 100.,0.)
    end
    w.obstacles=[RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in spec.obstacles]
    w
end

# A loaded district is a convex rectangle, with no implicit land outside it.
# Carry its bounds alongside the ground sampler, not in ContactWorld/checkpoints.
struct DistrictGround{F}
    resistance::F
    extent::NTuple{4,Float64}
end
DistrictGround(f,extent::NTuple{4,Real})=DistrictGround{typeof(f)}(f,Float64.(extent))
(ground::DistrictGround)(point)=ground.resistance(point)
ground_clear(ground,point,margin)=true
function ground_clear(ground::DistrictGround,point,margin)
    west,east,south,north=ground.extent
    west+margin<=point[1]<=east-margin && south+margin<=point[2]<=north-margin
end
const HUMAN_COLLISION_RADIUS=.2 # LW units, also used at placement.
function movement_clear(w,origin,endpoint,ground,obstacles=w.obstacles)
    margin=HUMAN_COLLISION_RADIUS
    ground_clear(ground,endpoint,margin) &&
        !any(o->segment_hit(origin,endpoint,o,margin),obstacles)
end
