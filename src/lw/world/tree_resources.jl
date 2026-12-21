using Random
isdefined(@__MODULE__, :WorldFeatures) || include("../../world_features.jl")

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

include("tree_foliage.jl")

# No inventory, latent material quality or world key in the prepared view.
function tree_appearance(o, resources, season=nothing)
    resources === nothing && return nothing
    tree = get(resources.trees, get(o, :world_id, 0), nothing)
    tree === nothing && return nothing
    rng = Random.Xoshiro(tree.seed ⊻ 0x176fa7cad4ba3151)
    crown, leaf = tree.kind == :conifer ? ("tapered","needle") :
        tree.kind == :bamboo ? ("upright","narrow") :
        (rand(rng, ("rounded","spreading")), "broad")
    form=(crown=crown, size=o.height >= 7 ? "tall" : "low",
     branches=rand(rng, ("sparse","dense")), leaf=leaf,
     bark=rand(rng, ("smooth","ridged")))
    season===nothing && return form
    canopy=merge(form,(foliage=tree_foliage(tree,season,rng),))
    hasproperty(season,:crops) && tree.kind in (:broadleaf,:fruit,:nut) ?
        merge(canopy,(crop=tree_crop(tree,season),)) : canopy
end

const TREE_DETAIL_RANGE=(near=8.,focused=24.)
function visible_tree_traits(v, distance, rho)
    coarse = (crown=v.crown, size=v.size)
    fine = rho == "fine"
    distance > (fine ? TREE_DETAIL_RANGE.focused : TREE_DETAIL_RANGE.near) && return coarse
    medium = merge(coarse, (branches=v.branches,))
    if !hasproperty(v,:foliage) || v.foliage.density!="bare"
        medium=merge(medium,(leaf=v.leaf,))
    end
    fine && distance <= TREE_DETAIL_RANGE.near ? merge(medium, (bark=v.bark,)) : medium
end

function visible_tree_foliage(foliage,distance,rho,light)
    # Silhouette is visible with the tree. Colour and tiny tips require light.
    silhouette=(density=foliage.density,)
    light>0 || return silhouette
    fine=rho=="fine"
    detail=distance<=(fine ? TREE_DETAIL_RANGE.focused : TREE_DETAIL_RANGE.near)
    tone=foliage.tone
    if !detail && tone!==nothing
        tone=tone in ("green","pale_green","deep_green","blue_green") ? "green" : "warm"
    end
    observed=tone===nothing ? silhouette : merge(silhouette,(;tone))
    fine && distance<=TREE_DETAIL_RANGE.near ? merge(observed,(tips=foliage.tips,)) : observed
end

mutable struct TreeResources
    trees::Dict{Int,ResourceTree}
    ready::Dict{Tuple{Int,Symbol,Int},Int}
    last_harvest_day::Int
    sap_vessels::Dict{Int,Tuple{Int,Int}} # tree => (piece id, installation day)
end

function tree_landscape_scene(seed)
    scene = rich_landscape_scene(seed)
    merge(scene, (tree_resources=scene_tree_resources(scene,seed),))
end

tree_food_profile(seed,index)=rand(Random.Xoshiro(UInt64(seed) ⊻ UInt64(index) ⊻ 0xa3852ac439cb113f), (:nut,:fruit))

function scene_tree_resources(scene, seed)
    trees = Dict{Int,ResourceTree}()
    base = rand(Random.Xoshiro(seed), UInt64)
    for o in Iterators.flatten((scene.obstacles, get(scene,:low_obstacles,())))
        get(o,:kind,0) == WorldFeatures.TREE || continue
        haskey(trees,o.world_id) && error("duplicate tree world_id")
        key = base ⊻ UInt64(o.world_id)
        rng = Random.Xoshiro(key)
        kind = if o.food_index > 0
            tree_food_profile(seed,o.food_index)
        else
            rand(rng, (:conifer,:broadleaf,:bamboo))
        end
        h = TREE_PROFILES[kind].hardness * (0.85 + 0.3rand(rng))
        trees[o.world_id] = ResourceTree(o.world_id, kind, o.food_index, key, h)
    end
    TreeResources(trees, Dict(), 0, Dict())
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

function mark_tree_harvest!(state, piece, day, delay)
    state.ready[(piece.id,piece.part,piece.slot)] = Base.Checked.checked_add(day, delay)
    state.last_harvest_day = day
    true
end

function take_tree_piece!(state::TreeResources, piece::TreePiece, day::Int)
    piece in tree_parts(state, piece.id, piece.part, day) || return false
    mark_tree_harvest!(state, piece, day, TREE_RENEW_DAYS[piece.part])
end

# One unit per slot. Exudates have no wood hardness or branch dimensions.
const TREE_EXUDATES = (
    resin=(kind=:conifer, capacity=1:3, days=30),
    sap=(kind=:broadleaf, capacity=2:4, days=7))

struct TreeExudate
    id::Int
    part::Symbol
    slot::Int
    generation::Int
    seed::UInt64
end

exudate_capacity(tree,rule) = rand(Random.Xoshiro(tree.seed ⊻ 0xb632f1a15cc597db),rule.capacity)

function tree_exudates(state::TreeResources, id::Int, part::Symbol, day::Int)
    day >= state.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
    hasproperty(TREE_EXUDATES,part) || throw(ArgumentError("unknown tree exudate"))
    tree = state.trees[id]
    rule = TREE_EXUDATES[part]
    result = TreeExudate[]
    tree.kind == rule.kind || return result
    capacity = exudate_capacity(tree,rule)
    for slot in 1:capacity
        ready = get(state.ready, (id,part,slot), 0)
        day >= ready && push!(result, TreeExudate(id,part,slot,ready,tree.seed))
    end
    result
end

# Local thermal model in game units. No burning or material loss in this trial.
const RESIN_RULES = (softening_heat=2, thermal_capacity=30, heating_rate=2, cooling_rate=1)

mutable struct ResinLump
    const source::TreeExudate
    warmth::Int
    phase::Symbol
    bonded::Bool
end
ResinLump(source, warmth, phase) = ResinLump(source, warmth, phase, false)

function expose_resin!(lump::ResinLump, seconds::Int; heat::Int=0)
    min(seconds,heat) >= 0 || throw(ArgumentError("negative exposure"))
    rules = RESIN_RULES
    heating = heat >= rules.softening_heat
    rate = heating ? rules.heating_rate : -rules.cooling_rate
    # Saturation bounds the work even for a long unattended interval.
    elapsed = min(seconds,cld(rules.thermal_capacity,abs(rate)))
    lump.warmth = clamp(lump.warmth + elapsed*rate,0,rules.thermal_capacity)
    # Between endpoints retain the last phase, so briefly removing heat is reversible.
    lump.warmth == rules.thermal_capacity && (lump.phase = :soft)
    lump.warmth == 0 && (lump.phase = :hard)
    lump.phase
end

function collect_exudate!(state::TreeResources, unit::TreeExudate, day::Int)
    unit.part == :resin || return nothing
    unit in tree_exudates(state,unit.id,unit.part,day) || return nothing
    mark_tree_harvest!(state,unit,day,TREE_EXUDATES[unit.part].days)
    ResinLump(unit,0,:hard)
end
