# Local storage on raised supports. Vertical rain only. Open-sided roofs use
# the same inclusive footprint as personal houses, regardless of ownership.
under_roof(roofs,point) = any(roof->roof.height>0 &&
    hypot(point[1]-roof.x,point[2]-roof.z)<=roof.radius,roofs)

# An intact roof blocks the rain and direct solar exposure. This passive
# storage model omits lateral air flow, splash and contact with wet ground.
function stored_surface_step(wet_mm,weather,covered)
    covered ? wet_mm : LWGrazing.DeerHerd.surface_wetness_step(wet_mm,weather)
end

# Materialised only for a branch put down after harvest. The original tree
# no longer supplies moisture; the receiving hearth will own it after use.
mutable struct StoredBranch
    const piece::TreePiece
    position::NTuple{2,Float64}
    day::Int
    wet_mm::Float32
    consumed::Bool
end

function store_island_branch!(surface,land,trees,piece,position)
    piece.part==:branch || throw(ArgumentError("expected a branch"))
    island=LWGrazing.DeerHerd
    land.island_n==surface.vegetation.map.n || throw(ArgumentError("storage district scale"))
    # Validate both ends before withdrawing from the live tree.
    island.surface_wetness(surface,piece.id,surface.day)
    island.surface_wetness(surface,island_cell_from_district(land,position),surface.day)
    stock=StoredBranch(piece,position,surface.day,surface.wet_mm[piece.id],false)
    take_tree_piece!(trees,piece,surface.day) ? stock : nothing
end

# For use as the existing vegetation update's observe callback. Group by
# destination once per day; no second weather draw or island traversal.
function storage_weather_observer(surface,land,roofs,stock)
    land.island_n==surface.vegetation.map.n || throw(ArgumentError("storage district scale"))
    today=surface.day
    cells=Dict{Int,Vector{Tuple{StoredBranch,Bool}}}()
    for item in stock
        item.consumed && continue
        item.day==today || throw(ArgumentError("missed stored material update"))
        cell=island_cell_from_district(land,item.position)
        LWGrazing.DeerHerd.surface_wetness(surface,cell,today)
        push!(get!(Vector{Tuple{StoredBranch,Bool}},cells,cell),
              (item,under_roof(roofs,item.position)))
    end
    function apply_rain!(cell,weather,update)
        for (item,covered) in get(cells,cell,())
            # An alias in the placement list is still one physical item.
            (item.consumed || item.day!=today) && continue
            item.wet_mm=stored_surface_step(item.wet_mm,weather,covered)
            item.day=today+1
        end
    end
end

function stored_fraction(item,surface)
    item.day==surface.day==surface.vegetation.day || throw(ArgumentError("stale stored material"))
    item.wet_mm/LWGrazing.DeerHerd.SURFACE_WETNESS_MM
end

function feed_stored_branch!(fire::Hearth,item::StoredBranch,surface)
    item.consumed && return false
    _transfer_branch!(fire,item.piece,stored_fraction(item,surface)) do
        item.consumed=true
    end
end
