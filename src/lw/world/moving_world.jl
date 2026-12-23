function moving_world(spec)
    w=world(spec.hearing);w.capacity=4096
    for (i,a) in enumerate(IDS)
        w.positions[a]=(Float64(spec.positions[i][1]),Float64(spec.positions[i][2]))
        w.bodies[a]=Body(10.,0.,a=="npc_a" ? 50. : 100.,0.)
    end
    w.obstacles=[RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in spec.obstacles]
    w
end

# Carry bounds and optional sea geometry on the sampler, outside checkpoints.
struct DistrictGround{F,G}
    resistance::F
    extent::NTuple{4,Float64}
    coast::G
end
DistrictGround(f,extent::NTuple{4,Real},coast=nothing)=
    DistrictGround{typeof(f),typeof(coast)}(f,Float64.(extent),coast)
(ground::DistrictGround)(point)=ground.resistance(point)
ground_clear(ground,point,margin,origin=point)=true
function ground_clear(ground::DistrictGround,point,margin,origin=point)
    west,east,south,north=ground.extent
    west+margin<=point[1]<=east-margin && south+margin<=point[2]<=north-margin &&
        (ground.coast===nothing || LWGrazing.H.ocean_grid_clear(ground.coast,origin,point,margin))
end
const HUMAN_COLLISION_RADIUS=.2 # LW units, also used at placement.
function movement_clear(w,origin,endpoint,ground,obstacles=w.obstacles)
    margin=HUMAN_COLLISION_RADIUS
    ground_clear(ground,endpoint,margin,origin) &&
        !any(o->segment_hit(origin,endpoint,o,margin),obstacles)
end
