# World-side weather events, not a per-tick simulation. Values are visual
# states for attached branches and have no physical units.
const BRANCH_WIND = (calm=0, breeze=1, gust=2, storm=3)
const BRANCH_EXPOSURE = (sheltered=0.25, exposed=0.75)

struct BranchWeather
    trees::TreeResources
    bent::Dict{TreePiece,Symbol}
    fallen::Set{TreePiece}
end
BranchWeather(trees::TreeResources) = BranchWeather(trees,Dict(),Set())

function branch_exposure(p::TreePiece)
    p.part == :branch || throw(ArgumentError("expected attached branch"))
    rng = Random.Xoshiro(UInt64[p.seed, p.slot, p.generation, 0x750e736adae91594])
    roll = rand(rng)
    roll < BRANCH_EXPOSURE.sheltered ? :sheltered :
        roll < BRANCH_EXPOSURE.exposed ? :ordinary : :exposed
end

function branch_wind!(weather::BranchWeather, p::TreePiece, wind::Symbol, day::Int)
    hasproperty(BRANCH_WIND,wind) || throw(ArgumentError("unknown wind"))
    exposure = branch_exposure(p)
    trees = weather.trees
    if !(p in tree_parts(trees,p.id,:branch,day))
        delete!(weather.bent,p)
        return :unavailable
    end
    level = BRANCH_WIND[wind]
    if wind == :calm
        return pop!(weather.bent,p,nothing) === nothing ? :still : :returned
    end
    if wind == :storm && exposure == :exposed
        take_tree_piece!(trees,p,day) || return :unavailable
        delete!(weather.bent,p)
        push!(weather.fallen,p)
        return :fallen
    end
    bend = level > BRANCH_WIND.breeze && exposure != :sheltered ? :deep : :slight
    weather.bent[p] = bend
end

function pick_fallen_branch!(weather::BranchWeather,p::TreePiece)
    p in weather.fallen || return nothing
    delete!(weather.fallen,p)
    p
end
