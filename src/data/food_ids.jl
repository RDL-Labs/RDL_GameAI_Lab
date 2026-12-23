# Stable food IDs; liking and nutrition belong to physiology, not identity.
const FRUIT_FOOD=1
const ORDINARY_FOOD=FRUIT_FOOD # legacy name; existing kind 1 is now explicitly fruit
const MEAT_FOOD=2
const RAW_ACORN=3
const ACORN_MEAL=4
const FISH_FOOD=5
const COOKED_FISH=7
const SALTED_FISH=8
const RAW_SHELLFISH=9
const COOKED_SHELLFISH=10
const SPOILED_FOOD=6 # shared rotten food state; not a disappearance
const FOOD_KIND_IDS=(FRUIT_FOOD,MEAT_FOOD,RAW_ACORN,ACORN_MEAL,FISH_FOOD,SPOILED_FOOD,
    COOKED_FISH,SALTED_FISH,RAW_SHELLFISH,COOKED_SHELLFISH)
const FOOD_KIND_LABELS=("fruit","meat","raw_acorn","acorn_meal","raw_fish","spoiled_food",
    "cooked_fish","salt_grilled_fish","raw_shellfish","cooked_shellfish")
const FOOD_APPEARANCE=("red_round_fruit","red_flesh","brown_capped_ovoid","brown_meal","silver_fish",
    "grey_flesh","roasted_fish","salt_grilled_fish","ridged_shell","roasted_shellfish")
# Game resource properties. Fish and gathered shellfish expire at the next day boundary.
const FOOD_EDIBLE=(true,true,true,true,false,false,true,true,false,true) # raw acorn is unpleasant
const FOOD_STORAGE=("ordinary","ordinary","long","long","same_day","spoiled",
    "same_day","same_day","same_day","same_day")
const FOOD_PROCESS_OUTPUT=(0,0,ACORN_MEAL,0,COOKED_FISH,0,0,0,COOKED_SHELLFISH,0)
# One shellfish portion takes the same 120 work ticks to roast as a fish.
const FOOD_PROCESS_TICKS=(0,0,120,0,120,0,0,0,120,0)
food_edible(kind)=kind in FOOD_KIND_IDS && FOOD_EDIBLE[kind]
