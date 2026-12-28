# Optional daily weather for the seasonal island. Positions, radii and speeds
# use fractions of the map width (+x east, +z north). Provisional game scales:
# several days to traverse the island, regional footprints, finite lifetime.
const ISLAND_CLOUDS=(
    radius_x=(.20,.36), radius_z=(.12,.26), drift_x=(.13,.19), drift_z=.055,
    lifetime=(6,10), # inclusive days, including the day the cloud enters
    intensity=1.35, # concentrate edge rain over the smaller wet footprint
    ridge_loss=.45) # maximum permanent reduction after crossing high terrain

struct RainCloud
    x::Float64
    z::Float64
    dx::Float64
    dz::Float64
    rx::Float64
    rz::Float64
    rain::Float64 # mm equivalent at centre before terrain attenuation
    shade::Float64
    ridge::Float64 # strongest mountain crossed by the centre, [0,1]
    remaining::Int
end

struct MovingClouds
    active::Vector{RainCloud}
    motion_rng::Xoshiro
end
# Edge draws stay paired with the original weather even when a storm expires.
MovingClouds(seed)=MovingClouds(RainCloud[],Xoshiro(rand(Xoshiro(seed),UInt64)))

function enter_cloud!(field,source,west)
    source.rain>0 || return
    cfg=ISLAND_CLOUDS
    rng=field.motion_rng
    sample(bounds)=island_mix(bounds...,rand(rng))
    dx=sample(cfg.drift_x)
    rate=west ? ISLAND_WATER.west_rain : ISLAND_WATER.east_rain
    push!(field.active,RainCloud(west ? 0. : 1.,rand(rng),west ? dx : -dx,
        (2rand(rng)-1)*cfg.drift_z,sample(cfg.radius_x),sample(cfg.radius_z),
        source.rain*rate*cfg.intensity,source.cloud,0.,rand(rng,cfg.lifetime[1]:cfg.lifetime[2])))
end

function drift_cloud(cloud,island)
    # Sample the centre's path, including ridges between daily positions.
    # Crossing the same ridge repeatedly does not compound the penalty.
    n=island.n
    steps=max(1,ceil(Int,n*max(abs(cloud.dx),abs(cloud.dz))))
    ridge=cloud.ridge
    for j in 1:steps
        x=cloud.x+cloud.dx*(j/steps)
        z=cloud.z+cloud.dz*(j/steps)
        0<=x<1 && 0<=z<1 || continue
        k=1+floor(Int,x*n)+n*floor(Int,z*n)
        ridge=max(ridge,island_ramp(ISLAND_TERRAIN.mountain...,island.elevation[k]))
    end
    RainCloud(cloud.x+cloud.dx,cloud.z+cloud.dz,cloud.dx,cloud.dz,cloud.rx,cloud.rz,
              cloud.rain,cloud.shade,ridge,cloud.remaining-1)
end

function move_clouds!(field,island)
    active=field.active
    kept=0
    for cloud in active
        cloud.remaining>1 || continue
        moved=drift_cloud(cloud,island)
        -moved.rx<moved.x<1+moved.rx && -moved.rz<moved.z<1+moved.rz || continue
        kept+=1
        active[kept]=moved
    end
    resize!(active,kept)
    field
end

function advance_clouds!(field,island,sky)
    move_clouds!(field,island)
    enter_cloud!(field,sky.west,true)
    enter_cloud!(field,sky.east,false)
    field
end

@inline function cloud_weight(cloud,x,z)
    # Exactly zero outside the ellipse. No island-wide drizzle term.
    radial=max(0.,1-((x-cloud.x)/cloud.rx)^2-((z-cloud.z)/cloud.rz)^2)
    radial*(1-ISLAND_CLOUDS.ridge_loss*cloud.ridge)
end

# A thin cloud can cover the sky yet admit most of the sunlight. Sum its
# footprint separately from the shade driving evaporation and growth.
@inline function local_clouds(field::MovingClouds,island,k)
    row,col=divrem(k-1,island.n)
    x,z=(col+.5)/island.n,(row+.5)/island.n
    precipitation=shade=cover=0.
    for cloud in field.active
        weight=cloud_weight(cloud,x,z)
        precipitation+=cloud.rain*weight
        shade+=cloud.shade*weight
        cloud.shade>0 && (cover+=weight)
    end
    (;precipitation,shade=min(1.,shade),cover=min(1.,cover))
end

@inline function local_sky(field::MovingClouds,sky,island,k)
    clouds=local_clouds(field,island,k)
    clouds.precipitation,sky.sunlight*(1-ISLAND_WATER.cloud_loss*clouds.shade)
end
