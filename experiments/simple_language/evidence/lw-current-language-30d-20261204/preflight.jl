include(joinpath(@__DIR__,"runner.jl"))
conditions=diary_run_validate_freeze(@__DIR__)
input=diary_run_read(joinpath(@__DIR__,"input.json"))
original=diary_run_read(joinpath(@__DIR__,"original_input.json"))
@assert input==original
@assert conditions["source_head"]=="f727a0cef7b432199701eee3ffedddb1712074f4"
@assert conditions["requested_days"]==30
@assert conditions["actors"]==["npc_a","npc_b","npc_c","npc_d"]
@assert input["scene"]["symbol_mb_language"]===true
@assert input["scene"]["camp_future_products"]===true
@assert occursin("configured_work_symbol_emit!",read(joinpath(@__DIR__,"source/src/lw/configured_paths/camp_future_products.jl"),String))
conditions["input_semantically_identical_to_reference"]=true
conditions["changes_from_reference"]=["owner-vocabulary processing progress reports (e9d8e04)"]
conditions["social_vocabulary_five_day_training_connected"]=false
conditions["sleep_semantic_generalization_connected"]=false
conditions["run_scope_note"]="Current normal LW only. New five-day social vocabulary curriculum remains local-only. No additional semantic generalization or behavior changes."
conditions["diary_rule"]="daily retained owner experience readout; written word and component use retained by common sleep review"
write(joinpath(@__DIR__,"conditions.json"),JSON3.write(conditions))
write(joinpath(@__DIR__,"preflight.json"),JSON3.write((passed=true,
    checked_utc=string(Dates.now(Dates.UTC)),identical_input=true,frozen_source_verified=true,
    source_head=conditions["source_head"],actors=conditions["actors"],days=30,
    work_vocabulary_connected=true,five_day_training_connected=false)))
println(read(joinpath(@__DIR__,"preflight.json"),String))
