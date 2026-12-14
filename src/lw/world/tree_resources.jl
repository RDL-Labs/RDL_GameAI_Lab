# World-side material profiles. Counts and renewal days are game parameters.
const TREE_PROFILES = (
    nut       = (branch=4, root=2, leaf=4, bark=2, culm=0, hardness=0.80),
    fruit     = (branch=3, root=2, leaf=5, bark=1, culm=0, hardness=0.60),
    conifer   = (branch=5, root=3, leaf=2, bark=3, culm=0, hardness=0.55),
    broadleaf = (branch=5, root=3, leaf=5, bark=2, culm=0, hardness=0.72),
    bamboo    = (branch=2, root=1, leaf=3, bark=0, culm=4, hardness=0.48))
const TREE_RENEW_DAYS = (branch=60, root=120, leaf=10, bark=180, culm=45)

struct ResourceTree
    id::Int
    kind::Symbol
    food_index::Int
    seed::UInt64
    hardness::Float64
end

# Static visible traits only. No inventory, latent material quality or world key.
function tree_appearance(o, resources)
    resources === nothing && return nothing
    tree = get(resources.trees, get(o, :world_id, 0), nothing)
    tree === nothing && return nothing
    rng = Random.Xoshiro(tree.seed ⊻ 0x176fa7cad4ba3151)
    crown, leaf = tree.kind == :conifer ? ("tapered","needle") :
        tree.kind == :bamboo ? ("upright","narrow") :
        (rand(rng, ("rounded","spreading")), "broad")
    (crown=crown, size=o.height >= 7 ? "tall" : "low",
     branches=rand(rng, ("sparse","dense")), leaf=leaf,
     bark=rand(rng, ("smooth","ridged")))
end

function visible_tree_traits(v, distance, rho)
    coarse = (crown=v.crown, size=v.size)
    fine = rho == "fine"
    distance > (fine ? 24 : 8) && return coarse
    medium = merge(coarse, (branches=v.branches, leaf=v.leaf))
    fine && distance <= 8 ? merge(medium, (bark=v.bark,)) : medium
end

mutable struct TreeResources
    trees::Dict{Int,ResourceTree}
    ready::Dict{Tuple{Int,Symbol,Int},Int}
    last_harvest_day::Int
end

function tree_landscape_scene(seed)
    scene = rich_landscape_scene(seed)
    merge(scene, (tree_resources=scene_tree_resources(scene,seed),))
end

function scene_tree_resources(scene, seed)
    trees = Dict{Int,ResourceTree}()
    base = rand(Random.Xoshiro(seed), UInt64)
    for o in Iterators.flatten((scene.obstacles, get(scene,:low_obstacles,())))
        get(o,:kind,0) == WorldFeatures.TREE || continue
        haskey(trees,o.world_id) && error("duplicate tree world_id")
        key = base ⊻ UInt64(o.world_id)
        rng = Random.Xoshiro(key)
        kind = if o.food_index > 0
            rand(Random.Xoshiro(UInt64(seed) ⊻ UInt64(o.food_index) ⊻ 0xa3852ac439cb113f), (:nut,:fruit))
        else
            rand(rng, (:conifer,:broadleaf,:bamboo))
        end
        h = TREE_PROFILES[kind].hardness * (0.85 + 0.3rand(rng))
        trees[o.world_id] = ResourceTree(o.world_id, kind, o.food_index, key, h)
    end
    TreeResources(trees, Dict(), 0)
end

function tree_parts(state::TreeResources, id::Int, part::Symbol, day::Int)
    day >= state.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
    hasproperty(TREE_RENEW_DAYS, part) || throw(ArgumentError("unknown tree part"))
    tree = state.trees[id]
    n = TREE_PROFILES[tree.kind][part]
    index = findfirst(==(part), keys(TREE_RENEW_DAYS))
    # Slot and renewal date identify a specific piece. Looking again never rerolls it.
    result = TreePiece[]
    for slot in 1:n
        ready = get(state.ready, (id,part,slot), 0)
        day < ready && continue
        rng = Random.Xoshiro([tree.seed, UInt64(index), UInt64(slot), UInt64(ready)])
        push!(result, TreePiece(id, part, slot, ready, tree.seed,
            0.25 + 0.75rand(rng), tree.hardness * (0.7 + 0.3rand(rng))))
    end
    result
end

struct TreePiece
    id::Int
    part::Symbol
    slot::Int
    generation::Int
    seed::UInt64
    size::Float64
    hardness::Float64
end

function take_tree_piece!(state::TreeResources, piece::TreePiece, day::Int)
    piece in tree_parts(state, piece.id, piece.part, day) || return false
    state.ready[(piece.id,piece.part,piece.slot)] = Base.Checked.checked_add(day, TREE_RENEW_DAYS[piece.part])
    state.last_harvest_day = day
    true
end
