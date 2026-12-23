# Full native day: the teaching display is explicit, no accelerated learner clock.
using JSON3, Serialization, Test
length(ARGS)==2 || error("usage: food_spoilage_training_run.jl INPUT FRESH_OUTPUT")
const spoilage_training_input=JSON3.read(read(ARGS[1],String))
@assert get(spoilage_training_input.scene,:configured_food_spoilage_teaching,false)
@assert get(spoilage_training_input.scene,:configured_processing_teaching,false)
println("Configured first-day spoilage display ON: paired normal/aged samples and a taught rejection cue.")
println("Normal sight/illumination/occlusion and thinking actors only; no forced move, ingestion or own loss.")
println("Prepared exhibit ledgers are separate from learner supplies. Wildlife/API remain OFF.")
@assert !get(spoilage_training_input.scene,:symbol_diary_teacher_api,false)
push!(ARGS,"1")
include("../body_macronutrients/lw_run.jl")
const spoilage_checkpoint=deserialize(joinpath(out,"checkpoints/day-001.jls"))
const spoilage_state=spoilage_checkpoint.state
const spoilage_report=Dict{String,Any}("days"=>1,"actors"=>Dict{String,Any}())
@testset "normal initial day observes actual spoilage curriculum" begin
    @test length(result.daily)==1
    station=spoilage_state[:processing_teacher]["food_spoilage_display"]
    @test station["kinds"]==Tuple(k for k in RDLBody.FOOD_KIND_IDS if k!=RDLBody.SPOILED_FOOD)
    for sample_group in (station["normal"],station["changed"])
        @test food_audit!(sample_group["foods"],sample_group["world"],Int[],0,sample_group["stores"])===nothing
        @test food_age_audit!(sample_group["foods"])===nothing
    end
    for actor in roster
        actor_map=spoilage_state[:mb_maps][actor]
        teaching=configured_food_spoilage_snapshot(actor_map)
        @test length(teaching["seen"])==length(station["kinds"])
        @test teaching["completed_us"]!==nothing
        @test Set(row["normal_appearance"] for row in teaching["records"])==
            Set(RDLBody.FOOD_APPEARANCE[k] for k in station["kinds"])
        @test all(row->row["elapsed_days"]===nothing,teaching["records"])
        @test all(row->row["changed_appearance"]==RDLBody.FOOD_APPEARANCE[RDLBody.SPOILED_FOOD],teaching["records"])
        @test length(unique(row["us"] for row in teaching["records"]))==length(station["kinds"])
        spoilage_report["actors"][actor]=teaching
    end
end
write(joinpath(out,"spoilage-training.json"),JSON3.write(spoilage_report))
cp(@__FILE__,joinpath(out,"spoilage_training_runner.jl"))
println("Full-day spoilage teaching verified; report: ",joinpath(out,"spoilage-training.json"))
