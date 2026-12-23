# A world-side projection for an LW district. This is NOT a person's
# perceived features: neither the cell ledger nor stable IDs go into an MB.
# Keep the full life-array index even when siblings have died or left the area.
function district_deer(land,animals,alive;deer_enabled=true)
    nearby=NamedTuple{(:species,:id,:x,:z),Tuple{Symbol,Int,Float64,Float64}}[]
    deer_enabled || return nearby
    for i in eachindex(animals.x,animals.z,alive)
        alive[i] || continue
        x=animals.x[i]-land.origin[1]
        z=animals.z[i]-land.origin[2]
        district_cell(land,(x,z))==0 && continue
        push!(nearby,(species=:deer,id=i,x=x,z=z))
    end
    nearby
end

# Copy scalar quantities only. A cell with an exhausted crop differs from one
# without any fall record. No conversion to human portions or daily production.
function district_vegetation(forage,k)
    # Checkpoint types may belong to the standalone Main.LWGrazing module.
    # Do not put the berry ledger (or any other mutable stock) in the window.
    browse=hasproperty(forage,:base) ? forage.base : forage
    ground=browse.ground
    cell=ground.vegetation.cells[k]
    patch=get(ground.acorns.patches,k,nothing)
    sasa,twigs,bark=LWGrazing.DeerHerd.exposed_browse(browse,k)
    plants=(snow_water_mm=cell.snow,soil=cell.soil,young=cell.young,mature=cell.mature,
        dry=cell.dry,grass_exposed=ground.world.grass[k],sasa=sasa,twigs=twigs,bark=bark,
        has_patch=!isnothing(patch),acorns=isnothing(patch) ? 0. : patch.remaining)
    hasproperty(forage,:base) || return plants
    berry=get(forage.patches,k,nothing)
    (;plants...,has_berries=!isnothing(berry),berries=isnothing(berry) ? 0. : berry.remaining)
end

"""Detached day-end snapshot of the seasonal island, in LW district coordinates.

Use the existing island and its browse forage. The terrain seed is metadata
only. Refresh only district_deer for positions between day boundaries.
"""
function island_observation_window(island,forage;anchor=ISLAND_DISTRICT.anchor,
        side=ISLAND_DISTRICT.side,seed=LWGrazing.DeerHerd.ISLAND_TERRAIN.seed,deer_enabled=true)
    herd=island.herd
    pasture=island.pasture
    world=herd.world
    ground=hasproperty(forage,:base) ? forage.base.ground : forage.ground
    vegetation=ground.vegetation
    terrain=pasture.map
    world===pasture.world && world===ground.world && terrain===vegetation.map ||
        throw(ArgumentError("herd, forage and terrain must belong to the same island"))
    day=pasture.elapsed_days
    day==vegetation.day && herd.tick*1_000_000==day*native_clock().day_us ||
        throw(ArgumentError("expected a completed island day"))
    land=district_plot(terrain,seed,anchor,side,day+1)
    ids=[island_cell_from_district(land,district_center(land,k)) for k in eachindex(land.surface)]
    cells=map(ids) do k
        (world_id=k,elevation=terrain.elevation[k],zone=terrain.zone[k],
            plants=district_vegetation(forage,k))
    end
    # Use saved collision geometry. No tower, generated heights or food sites.
    obstacles=[RDLMigrationProbe.Circle(o.x-land.origin[1],o.z-land.origin[2],o.radius)
        for o in world.obstacles if district_cell(land,(o.x-land.origin[1],o.z-land.origin[2]))>0]
    (day=day,tick=herd.tick,landscape=land,cells=cells,obstacles=obstacles,
        deer=district_deer(land,herd.animals,herd.alive;deer_enabled))
end
