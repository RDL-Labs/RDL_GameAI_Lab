using JSON3, Dates
const REPO=raw"C:/Users/ken_m/OneDrive/Documents/ChatGPT/GAME AI/RDL_GameAI_Lab"
include(joinpath(REPO,"experiments/simple_language/diary_lw_run.jl"))
const BASE=raw"C:/Users/ken_m/Documents/Codex/lw-current-language-30d-20261204/input.json"
const OUTPUT=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-lw-30d-20261204"
const INPUT=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-input-20261204.json"
baseline=diary_run_read(BASE)
input=deepcopy(baseline)
input["scene"]["social_vocabulary_training"]=true
input["scene"]["social_vocabulary_training_days"]=5
input["scene"]["social_vocabulary_camp_name"]="ひだまり"
write(INPUT,JSON3.write(input))
diary_run_prepare(INPUT,OUTPUT,30;teacher_api=true,combinations=true,minutes=true)
conditions=diary_run_validate_freeze(OUTPUT)
for key in ("social_vocabulary_training","social_vocabulary_training_days","social_vocabulary_camp_name")
    conditions["scene_changes"][key]=Dict("before"=>get(baseline["scene"],key,nothing),"after"=>input["scene"][key])
    conditions["fixed_settings"][key]=input["scene"][key]
end
conditions["comparison_baseline_input"]=BASE
conditions["social_vocabulary_five_day_training_connected"]=true
conditions["sleep_semantic_generalization_connected"]=false
conditions["training_rule"]="Configured teacher timetable and gestures, first five day openings (120s/day), at most two actually seen/heard frames per concept per owner/day; no forced acquisition; sleep/body/unfinished work protected. Learned request/offer words replace buy/sell call roles; other dialogue acts retain existing paths."
conditions["run_scope_note"]="Thirty total days including five-day vocabulary training; new initial state; four human actors; existing processing/taste training and API diary meetings retained."
write(joinpath(OUTPUT,"conditions.json"),JSON3.write(conditions))
diary_run_validate_freeze(OUTPUT)
include(joinpath(OUTPUT,"source/src/lw/LW.jl"))
@assert collect(LW.IDS)==["npc_a","npc_b","npc_c","npc_d"]
@assert isdefined(LW,:configured_social_runtime_prepare!)
@assert isdefined(LW,:configured_social_training_interpret!)
@assert input["config"]["days"]==30
@assert length(input["scene"]["positions"])==length(LW.IDS)
@assert input["clock"]["day_us"]==LW.native_clock().day_us
normalized=deepcopy(diary_run_read(joinpath(OUTPUT,"input.json")))
for key in ("social_vocabulary_training","social_vocabulary_training_days","social_vocabulary_camp_name")
    if haskey(baseline["scene"],key)
        normalized["scene"][key]=baseline["scene"][key]
    else
        delete!(normalized["scene"],key)
    end
end
@assert normalized==baseline
preflight=(passed=true,checked_utc=string(Dates.now(Dates.UTC)),source_head=conditions["source_head"],
    requested_days=30,training_days=5,actors=collect(LW.IDS),frozen_source_verified=true,
    only_three_training_input_fields_changed=true,normal_day_us=input["clock"]["day_us"],
    five_day_training_connected=true,sleep_semantic_generalization_connected=false)
write(joinpath(OUTPUT,"preflight.json"),JSON3.write(preflight))
cp(@__FILE__,joinpath(OUTPUT,"prepare_and_preflight.jl"))
println(JSON3.write(preflight))
