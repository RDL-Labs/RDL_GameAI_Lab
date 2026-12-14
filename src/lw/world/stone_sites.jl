# Local world trial. Profiles are game distributions, not geological measurements.
const STONE_PROFILES = (
    riverbank=(size=(0.08, 0.24), roundness=(0.50, 1.00), flatness=(0.15, 0.85)),
    outcrop=(size=(0.15, 0.40), roundness=(0.05, 0.65), flatness=(0.20, 1.00)))
const STONE_MASS_SCALE = 100.0
const STONE_SEARCH = (slots=4, retention_seconds=300)

mutable struct StoneSite
    terrain::Symbol
    position::NTuple{2,Float64}
    remaining::Int
    rng::MersenneTwister
    exposed::Vector{NamedTuple}
    next_ref::Int
    last_search::Int
    function StoneSite(terrain::Symbol, position, stock::Int, seed::Int)
        hasproperty(STONE_PROFILES, terrain) || throw(ArgumentError("unknown stone terrain"))
        stock >= 0 || throw(ArgumentError("negative stock"))
        point = convert(NTuple{2,Float64}, position)
        all(isfinite, point) || throw(ArgumentError("invalid stone position"))
        new(terrain, point, stock, MersenneTwister(seed), NamedTuple[], 1, -1)
    end
end

function discover_stone!(site::StoneSite)
    site.remaining == 0 && return nothing
    profile = getproperty(STONE_PROFILES, site.terrain)
    sample(bounds) = bounds[1] + rand(site.rng) * (bounds[2] - bounds[1])
    size = sample(profile.size)
    stone = (; terrain=site.terrain, position=site.position, size,
        mass=STONE_MASS_SCALE * size^3, roundness=sample(profile.roundness),
        flatness=sample(profile.flatness), hardness=rand(site.rng), roughness=rand(site.rng))
    site.remaining -= 1
    stone
end

# Only untouched stones return to the distribution after a gap in observations.
function search_stones!(site::StoneSite, seconds::Int)
    seconds >= 0 && seconds >= site.last_search || throw(ArgumentError("stone search time"))
    if site.last_search >= 0 && seconds - site.last_search >= STONE_SEARCH.retention_seconds
        site.remaining += length(site.exposed)
        empty!(site.exposed)
    end
    site.last_search = seconds
    while length(site.exposed) < STONE_SEARCH.slots && site.remaining > 0
        stone = discover_stone!(site)
        push!(site.exposed, merge(stone, (site_ref=site.next_ref,)))
        site.next_ref += 1
    end
    copy(site.exposed)
end

function take_stone!(site::StoneSite, ref::Int)
    index = findfirst(stone -> stone.site_ref == ref, site.exposed)
    isnothing(index) && return nothing
    popat!(site.exposed, index)
end

# Register a local batch before the portable-item conservation baseline is sealed.
function stone_trial_items(stones, world; kind::Int)
    item_kind_valid(kind) && !(kind in ITEM_KIND_IDS) || throw(ArgumentError("stone kind"))
    entries = [(; id, kind, x=stone.position[1], z=stone.position[2],
                label="stone", color="gray", size=stone.size, mass=stone.mass)
               for (id, stone) in enumerate(stones)]
    state = portable_items((portable_items=entries,), world)
    for (id, stone) in enumerate(stones)
        state["items"][id]["stone"] = stone
    end
    state
end
