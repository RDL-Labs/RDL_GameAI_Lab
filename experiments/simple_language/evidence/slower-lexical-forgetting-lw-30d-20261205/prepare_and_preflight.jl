using JSON3, Dates
const REPO=raw"C:/Users/ken_m/OneDrive/Documents/ChatGPT/GAME AI/RDL_GameAI_Lab"
const BASE=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-lw-30d-20261204"
const OUTPUT=raw"C:/Users/ken_m/Documents/Codex/slower-lexical-forgetting-lw-30d-20261205"
include(joinpath(REPO,"experiments/simple_language/diary_lw_run.jl"))
diary_run_prepare(joinpath(BASE,"input.json"),OUTPUT,30;teacher_api=true,combinations=true,minutes=true)
conditions=diary_run_validate_freeze(OUTPUT)
input=diary_run_read(joinpath(OUTPUT,"input.json"))
@assert input==diary_run_read(joinpath(BASE,"input.json"))
@assert normpath(conditions["reference_run"])==normpath(BASE)
@assert isfile(joinpath(BASE,"run/result.json"))
old_hashes=diary_run_read(joinpath(BASE,"source_sha256.json"))
new_hashes=diary_run_read(joinpath(OUTPUT,"source_sha256.json"))
native_keys=sort!([key for key in keys(new_hashes) if startswith(key,"source/")])
@assert native_keys==sort!([key for key in keys(old_hashes) if startswith(key,"source/")])
changed_sources=[key for key in native_keys if old_hashes[key]!=new_hashes[key]]
@assert changed_sources==["source/src/lw/learning/symbol_relations.jl"]
include(joinpath(OUTPUT,"source/src/lw/LW.jl"))
@assert collect(LW.IDS)==["npc_a","npc_b","npc_c","npc_d"]
@assert LW.SYMBOL_FORGETTING_RULES==(retention=.95,minimum_support=.1)
@assert input["config"]["days"]==30
@assert input["clock"]["day_us"]==LW.native_clock().day_us
@assert input["scene"]["social_vocabulary_training"]===true
@assert input["scene"]["social_vocabulary_training_days"]==5
for key in ("social_vocabulary_training","social_vocabulary_training_days","social_vocabulary_camp_name")
    conditions["fixed_settings"][key]=input["scene"][key]
end
conditions["input_semantically_identical_to_reference"]=true
conditions["native_changed_files"]=changed_sources
conditions["lexical_retention"]=Dict("previous"=>.8,"current"=>.95,"minimum_support"=>.1,
    "units"=>"remaining support per unused completed sleep review; at most one per day")
conditions["fresh_initial_state"]=true
conditions["training_rule"]="Same configured five-day teacher schedule/gestures/attention as reference; actual sight and hearing required; no guaranteed acquisition or automatic word reinjection."
conditions["analysis_targets"]=["taught owner-reference availability at days 5/10/20/30",
    "actual request/offer utterances and hearing","call_role expression failures",
    "trade proposals/completions and aid","body/activity and daily execution time"]
conditions["scope"]="Fresh 30-day four-human LW including five training days; same input/seed as previous run, native source change only shared unused lexical retention .8 to .95. Existing teacher API meetings/minutes retained; no API-controlled actor."
write(joinpath(OUTPUT,"conditions.json"),JSON3.write(conditions))
diary_run_validate_freeze(OUTPUT)
preflight=(passed=true,checked_utc=string(Dates.now(Dates.UTC)),source_head=conditions["source_head"],
    requested_days=30,training_days=5,actors=collect(LW.IDS),fresh_initial_state=true,
    input_semantically_identical_to_reference=true,changed_native_sources=changed_sources,
    retention=.95,minimum_support=.1,reference_run=conditions["reference_run"],
    frozen_source_verified=true,normal_day_us=input["clock"]["day_us"])
write(joinpath(OUTPUT,"preflight.json"),JSON3.write(preflight))
cp(@__FILE__,joinpath(OUTPUT,"prepare_and_preflight.jl"))
println(JSON3.write(preflight))
