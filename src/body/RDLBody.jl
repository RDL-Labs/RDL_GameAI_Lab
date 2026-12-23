module RDLBody

export Body, Digestion, can_ingest, taste, ingest!, digest!, digestion_snapshot
export AbstractBody, HumanBody, body_energy, body_alive, body_mobility, body_demand, body_food_gap, body_spendable, body_energy_delta, body_observed_energy, body_observed_demand
export GUT_CAPACITY, DIGEST_SECONDS, MEAL_ENERGY, FOOD_LIKING
export BodyDelta, step, metabolize, RS, SS
export FRUIT_FOOD, ORDINARY_FOOD, MEAT_FOOD, FOOD_KIND_IDS, FOOD_KIND_LABELS
export RAW_SHELLFISH, COOKED_SHELLFISH
export COOKED_FISH, SPOILED_FOOD, FISH_FOOD, RAW_ACORN, ACORN_MEAL, FOOD_EDIBLE, FOOD_STORAGE, FOOD_PROCESS_OUTPUT, FOOD_PROCESS_TICKS, food_edible

include("types.jl")
include("../data/food_ids.jl")
include("parameters.jl")
include("physiology.jl")
include("composition.jl")
include("actions.jl")
include("macronutrients.jl")
include("activity_wear.jl")
include("activity_capacity.jl")
include("macro_bridge.jl")
include("human.jl")
include("digestion.jl")

end
