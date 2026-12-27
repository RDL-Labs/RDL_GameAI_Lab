module Materials
using ..Moisture

# Local game units. One batch is one piece of clay throughout processing.
const CLAY_RULES = (forming_water=2, drying_seconds_per_unit=60,
                    firing_heat=3, firing_seconds=180, vessel_capacity=4)

mutable struct Piece
    substance::Symbol
    shape::Symbol
    moisture::Int
    contents::Int
    drying_seconds::Int
    firing_seconds::Int
    liquid::Symbol
    collecting::Bool
end
Piece(s,shape,m,c,d,f) = Piece(s,shape,m,c,d,f,c==0 ? :empty : :water,false)

# The existing stock ledger counts whole water units. The carry records the
# fraction already evaporated from the next unit in equivalent air seconds.
function clay_water(piece::Piece, dose::Int=0)
    load = Moisture.Load(CLAY_RULES.forming_water,piece.moisture,CLAY_RULES.drying_seconds_per_unit)
    Moisture.project(load,Base.checked_add(piece.drying_seconds,dose))
end

include("basket.jl")

mutable struct World
    pieces::Vector{Piece}
    water::Int
    evaporated::Int
    transport::BasketTransport
    function World(clay_count::Int, water::Int; vines::Int=0, long_grass::Int=0, site::Symbol=:camp)
        min(clay_count, water, vines, long_grass) >= 0 || throw(ArgumentError("negative stock"))
        new([Piece(:clay, :lump, 0, 0, 0, 0) for _ in 1:clay_count], water, 0,
            BasketTransport(vines, long_grass, :unbuilt, site, fill(site, clay_count), Int[]))
    end
end

function properties(piece::Piece)
    ceramic = piece.substance == :ceramic
    sealed = ceramic && piece.shape == :bowl
    (; moldable=piece.substance == :clay && piece.moisture == CLAY_RULES.forming_water,
       rigid=ceramic, retains_water=sealed,
       capacity=sealed ? CLAY_RULES.vessel_capacity : 0)
end

mutable struct Basin
    capacity::Int
    water::Int
    channel::Bool
    Basin() = new(0, 0, false)
end

# Local terrain only. A channel connects one excavated site to the finite supply.
mutable struct WaterSites
    bank::Symbol
    supply::Int
    basins::Dict{Symbol,Basin}
    function WaterSites(bank::Symbol, supply::Int)
        supply >= 0 || throw(ArgumentError("negative supply"))
        new(bank, supply, Dict{Symbol,Basin}())
    end
end

function dig_basin!(sites::WaterSites, site::Symbol, capacity_added::Int)
    capacity_added > 0 || throw(ArgumentError("expected positive excavation"))
    basin = get!(Basin, sites.basins, site)
    basin.capacity = Base.checked_add(basin.capacity, capacity_added)
    basin
end

function dig_channel!(sites::WaterSites, site::Symbol)
    haskey(sites.basins, site) || return :no_basin
    site == sites.bank && return :already_connected
    basin = sites.basins[site]
    basin.channel && return :already_connected
    basin.channel = true
    :connected
end

# incoming is the site's available flow over this interval, in water units.
function flow!(sites::WaterSites, site::Symbol, incoming::Int)
    incoming >= 0 || throw(ArgumentError("negative inflow"))
    basin = get(sites.basins, site, nothing)
    isnothing(basin) && return 0
    site == sites.bank || basin.channel || return 0
    transferred = min(incoming, sites.supply, basin.capacity - basin.water)
    basin.water += transferred
    sites.supply -= transferred
    transferred
end

function fill_water!(world::World, id::Int, amount::Int; sites::Union{Nothing,WaterSites}=nothing)
    amount > 0 || throw(ArgumentError("expected positive amount"))
    piece = world.pieces[id]
    capacity = properties(piece).capacity
    capacity > 0 || return :not_a_vessel
    piece.collecting && return :installed
    piece.liquid in (:empty,:water) || return :other_liquid
    amount <= capacity - piece.contents || return :insufficient_capacity
    source = isnothing(sites) ? world : get(sites.basins, world.transport.piece_sites[id], nothing)
    isnothing(source) && return :no_basin
    amount <= source.water || return :insufficient_water
    source.water -= amount
    piece.liquid = :water
    piece.contents += amount
    :filled
end

function wet!(world::World, id::Int)
    piece = world.pieces[id]
    id in world.transport.cargo && return :unload_first
    piece.substance == :clay || return :rigid
    needed = CLAY_RULES.forming_water - piece.moisture
    needed == 0 && return :already_wet
    world.water >= needed || return :insufficient_water
    world.water -= needed
    piece.moisture += needed
    # Adding whole water units must not restore a partly evaporated unit.
    piece.firing_seconds = 0
    :wetted
end

function form_bowl!(world::World, id::Int)
    piece = world.pieces[id]
    id in world.transport.cargo && return :unload_first
    properties(piece).moldable || return :not_moldable
    piece.shape = :bowl
    :formed
end

# Advance only this piece's exposure. Heat is supplied by the local environment.
function expose!(world::World, id::Int, seconds::Int; heat::Int=0, sun=false, wind=false)
    min(seconds, heat) >= 0 || throw(ArgumentError("negative exposure"))
    piece = world.pieces[id]
    id in world.transport.cargo && return :unload_first
    seconds == 0 && return :unchanged
    piece.substance == :ceramic && return :already_fired
    if heat < CLAY_RULES.firing_heat
        piece.firing_seconds = 0
        rate = CLAY_RULES.drying_seconds_per_unit
        water = clay_water(piece,Moisture.exposure(seconds;heat,sun,wind))
        units = cld(water.remaining,rate)
        world.evaporated += piece.moisture - units
        piece.moisture = units
        piece.drying_seconds = units*rate - water.remaining
        return piece.moisture == 0 ? :dry : :drying
    end
    piece.moisture == 0 || return :too_wet
    piece.firing_seconds += min(seconds, CLAY_RULES.firing_seconds - piece.firing_seconds)
    piece.firing_seconds < CLAY_RULES.firing_seconds && return :firing
    piece.substance = :ceramic
    :fired
end

end
