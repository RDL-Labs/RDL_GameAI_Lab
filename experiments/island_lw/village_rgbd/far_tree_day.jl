# Both treatments start with a fresh clock, cameras and personal memories.
const TREE_DAY_ACTIVE="--landmarks" in ARGS
TREE_DAY_ACTIVE && include("tree_day_hooks.jl")
include("far_exploration.jl")
TREE_DAY_ACTIVE && include("tree_day.jl")

# Same local appearance stream as tree_plot.jl. No actor randomness.
const FIELD_TREE_SEED=404
function day_tree_forms(scene)
    food=[f.appearance in ("red_round_fruit","brown_capped_ovoid") ?
        merge(NamedTuple(f),(tree_seed=FIELD_TREE_SEED+i-1,)) : f for (i,f) in enumerate(scene.food)]
    merge(scene,(;food))
end

if abspath(PROGRAM_FILE)==@__FILE__
    args=filter(!startswith("--"),ARGS)
    clock=JSON3.read(read(args[1])).clock
    seconds=length(args)>4 ? parse(Int,args[5]) : clock.day_us÷1_000_000
    println((;tree_landmarks=TREE_DAY_ACTIVE,tree_seed=FIELD_TREE_SEED,seconds,warm=min(seconds,VILLAGE_SECONDS),
        minimum_food_radius=FIELD_MIN_FOOD,scene="far",trade=false,deer=false,night="daylight materials"))
    far_experiment(args[1:4]...;seconds,tree_day=true)
end
