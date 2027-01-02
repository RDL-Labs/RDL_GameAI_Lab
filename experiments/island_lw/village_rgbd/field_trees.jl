# Same local appearance stream as tree_plot.jl. No actor randomness.
const FIELD_TREE_SEED=404
function day_tree_forms(scene)
    food=[f.appearance in ("red_round_fruit","brown_capped_ovoid") ?
        merge(NamedTuple(f),(tree_seed=FIELD_TREE_SEED+i-1,)) : f for (i,f) in enumerate(scene.food)]
    merge(scene,(;food))
end
