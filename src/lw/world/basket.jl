# One basket in the local materials world. Cargo references the original pieces.
const BASKET_RULES = (frame_vines=3, weave_grass=6, capacity=3)

mutable struct BasketTransport
    vines::Int
    long_grass::Int
    stage::Symbol
    site::Symbol
    piece_sites::Vector{Symbol}
    cargo::Vector{Int}
end

function build_frame!(world)
    basket = world.transport
    basket.stage == :unbuilt || return :already_started
    basket.vines >= BASKET_RULES.frame_vines || return :insufficient_vines
    basket.vines -= BASKET_RULES.frame_vines
    basket.stage = :frame
end

function weave_basket!(world)
    basket = world.transport
    basket.stage == :frame || return :requires_frame
    basket.long_grass >= BASKET_RULES.weave_grass || return :insufficient_grass
    basket.long_grass -= BASKET_RULES.weave_grass
    basket.stage = :woven
end

function load_clay!(world, id::Int)
    basket = world.transport
    basket.stage == :woven || return :unfinished
    piece = world.pieces[id]
    piece.substance == :clay && piece.shape == :lump || return :not_clay_lump
    id in basket.cargo && return :already_loaded
    basket.piece_sites[id] == basket.site || return :out_of_reach
    length(basket.cargo) < BASKET_RULES.capacity || return :full
    push!(basket.cargo, id)
    :loaded
end

# Local experiment supplies the destination after a completed trip.
function carry_basket!(world, destination::Symbol)
    basket = world.transport
    basket.stage == :woven || return :unfinished
    basket.site = destination
    for id in basket.cargo
        basket.piece_sites[id] = destination
    end
    :arrived
end

function unload_basket!(world)
    basket = world.transport
    isempty(basket.cargo) && return :empty
    empty!(basket.cargo)
    :unloaded
end
