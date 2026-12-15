# Coordinates in LW units. Keep the original scene for historical replays.
const ORIGINAL_SIDE=Int(SCENE.landscape.extent[2]-SCENE.landscape.extent[1])
const WIDE_SIDE=1024 # Original rectangular ten-day comparison.
const DEFAULT_SIDE=4096 # Entire island scene including open sea, in LW units.
default_island(side)=side==DEFAULT_SIDE

function deer_scene(side;island=default_island(side))
    side isa Integer && side>0 && iszero(rem(side,ORIGINAL_SIDE)) ||
        throw(ArgumentError("expected a positive integer multiple of $ORIGINAL_SIDE LW units"))
    # Even the corners of the original square must fit inside the inner disk.
    island && side*H.ISLAND_COAST.inner<hypot(ORIGINAL_SIDE,ORIGINAL_SIDE) &&
        throw(ArgumentError("island must contain the central pasture"))
    side==ORIGINAL_SIDE && return SCENE
    xmin,xmax,zmin,zmax=SCENE.landscape.extent
    cx,cz=(xmin+xmax)/2,(zmin+zmax)/2
    half=side/2
    extent=(cx-half,cx+half,cz-half,cz+half)
    # Repeat only the physical geometry of trees and rocks outside the core.
    # Do not duplicate towers, lights, food references, or object IDs.
    geometry=NamedTuple{(:x,:z,:radius),Tuple{Float64,Float64,Float64}}[]
    reach=cld(side,2ORIGINAL_SIDE)
    for entries in (SCENE.obstacles,SCENE.low_obstacles), o in entries
        get(o,:solid,true) || continue
        push!(geometry,(x=o.x,z=o.z,radius=o.radius))
    end
    for entries in (SCENE.obstacles,SCENE.low_obstacles), o in entries
        get(o,:solid,true) && o.kind in (H.WorldFeatures.TREE,H.WorldFeatures.ROCK) || continue
        for ix in -reach:reach, iz in -reach:reach
            ix==iz==0 && continue
            x,z=o.x+ix*ORIGINAL_SIDE,o.z+iz*ORIGINAL_SIDE
            extent[1]<=x<extent[2] && extent[3]<=z<extent[4] || continue
            push!(geometry,(;x,z,radius=o.radius))
        end
    end
    (;landscape=(;extent,phase=SCENE.landscape.phase,island),obstacles=geometry,
      low_obstacles=empty(geometry),wildlife=get(SCENE,:wildlife,NamedTuple()))
end

# Changing the grid width changes the order of grass draws. Preserve the
# original field by world coordinates, without copying cell/patch IDs.
function restore_central_grass!(world,habitat_seed)
    core,_=LWGrazing.build_habitat(SCENE,START;seed=habitat_seed)
    for k in eachindex(core.grass)
        dst=H.cell(world,H.center(core,k)...)
        @assert world.walkable[dst]==core.walkable[k]
        world.capacity[dst]=core.capacity[k]
        world.grass[dst]=core.grass[k]
        for trait in (:color,:height,:density)
            getproperty(world.traits,trait)[dst]=getproperty(core.traits,trait)[k]
        end
    end
    world.initial=sum(world.grass)
end

function family(seed;bonds=true,synchrony=true,side=DEFAULT_SIDE,indexed=true,island=default_island(side))
    habitat_seed=first(SEEDS)
    # A large unindexed control still needs a tractable initial walkability pass.
    herd=Deer.build(deer_scene(side;island),START,MOTHERS;seed,habitat_seed,bonds,synchrony,
        young=YOUNG,indexed=indexed || side>ORIGINAL_SIDE)
    indexed || (herd.obstacle_grid=nothing)
    side==ORIGINAL_SIDE || restore_central_grass!(herd.world,habitat_seed)
    herd
end
