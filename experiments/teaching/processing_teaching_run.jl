# Fresh normal LW, four humans; teaching is an explicit first-day scaffold.
using JSON3, Serialization, Test
length(ARGS)==2 || error("usage: processing_teaching_run.jl INPUT FRESH_OUTPUT")
const teaching_input=JSON3.read(read(ARGS[1],String))
@assert get(teaching_input.scene,:configured_processing_teaching,false)
@assert get(teaching_input.scene,:configured_tasting_one_day,false)
println("Conditions: fresh 1 day; ordinary LW map/positions; 4 humans; wildlife/API OFF; macro body ON.")
println("Fixed training ON: robot acorn/fish demonstrations, attention, one material each, demonstrated-product samples, task instruction.")
println("Order: observe/smell -> actual taste -> single practice/defer choice using experienced taste, current demand and aroma.")
println("Samples use existing one-food units (no fractional portions); separately added supplies, no duplicated teacher custody.")
println("Normal processing, digestion, safety/sleep, learned taste; any-quality tasting; no personal daily supply.")
push!(ARGS,"1")
include("../body_macronutrients/lw_run.jl")
cp(@__FILE__,joinpath(out,"teaching_runner.jl"))
const teaching_checkpoint=deserialize(joinpath(out,"checkpoints/day-001.jls"))
const teaching_state=teaching_checkpoint.state
const teaching_report=Dict{String,Any}()
@testset "normal first-day observed teaching" begin
    @test teaching_checkpoint.code==checkpoint_code_hash()
    @test length(result.daily)==1 && length(roster)==4
    @test Set(keys(teaching_state[:w].inventory))==Set(roster)
    @test configured_processing_teacher_audit!(teaching_state[:processing_teacher])===nothing
    station=configured_processing_teacher_snapshot(teaching_state[:processing_teacher])
    @test station["status"]=="complete"
    @test length(station["records"])==2
    @test all(r->r["work_ticks"]==120,station["records"])
    @test sum(station["initial"])==2 && sum(station["added"])==0
    own_successes=0
    for actor in roster
        actor_map=teaching_state[:mb_maps][actor]
        teaching=actor_map["processing_teaching"];memory=actor_map["processing_mb"]
        @test teaching["completed_us"]!==nothing && teaching["completed_us"]<teaching_input.clock.day_us
        @test length(teaching["lessons"])==2 && length(teaching["choices"])==2
        @test length(memory["relations"])==2
        @test all(r->r["demonstrations"]==1 && r["teachers"]==D("teacher_robot"=>1),values(memory["relations"]))
        @test get(memory,"trial",nothing)===nothing
        @test teaching_state[:loops][actor]["observed_processing"].trial===nothing
        trials=filter(r->r["event"]=="self_trial",memory["records"])
        @test all(r->r["status"]=="achieved" && r["elapsed"]==120.,trials)
        @test length(trials)==count(c->c["action"]=="process_food",teaching["choices"])
        own_successes+=length(trials)
        @test all(k->configured_one_day_tasting_tasted(actor_map,k),ONE_DAY_TASTING_RULES.kinds)
        @test !configured_one_day_tasting_active(actor_map)
        @test length(actor_map["one_day_tasting"]["records"])==5
        @test actor_map["one_day_tasting"]["completed_us"]<teaching_input.clock.day_us
        @test teaching["aroma_observed_ticks"]>0 && teaching["aroma_recall_ticks"]>0
        @test "teacher_robot" in first(teaching["aroma_records"])["source_refs"]
        @test isempty(first(teaching["aroma_records"])["active"])
        for choice in teaching["choices"]
            sample=teaching["taste_samples"][choice["relation"]]
            @test sample["supplied_us"]<sample["tasted_us"]<=choice["us"]
            @test sample["tasted_us"] in [r["us"] for r in actor_map["one_day_tasting"]["records"]]
            @test actor_map["processing_mb"]["relations"][choice["relation"]]["output"]==sample["appearance"]
            candidates=filter(c->c["action"]=="process_food",choice["candidates"])
            @test length(candidates)==1
            candidate=only(candidates);evidence=candidate["benefit_evidence"]
            @test evidence.samples>0 && sample["taste_key"] in evidence.keys
            @test candidate["benefit"]==evidence.benefit
            @test evidence.aroma_bonus>0
            @test candidate["priority"]≈candidate["probability"]*candidate["benefit"]-candidate["cost"]
        end
        @test get(memory,"trace",nothing)===nothing || memory["trace"]["peer"]=="teacher_robot"
        teaching_report[actor]=D("teaching"=>teaching,"memory"=>memory,
            "tasting"=>actor_map["one_day_tasting"],"taste_experiences"=>actor_map["food_taste_experiences"],
            "practice_loop"=>loop_snapshot(teaching_state[:loops][actor]["observed_processing"]),
            "counts"=>result.daily[1].counts[Symbol(actor)],"body"=>result.daily[1].physical[Symbol(actor)].body)
    end
    @test own_successes>0
    d=result.daily[1]
    @test result.initial_food+d.replenished_food==d.consumed+d.discarded_food+d.ground+d.shared_stock+sum(p.inventory+p.personal_stock for p in values(d.physical))
    @test food_audit!(teaching_state[:foods],teaching_state[:w],teaching_state[:stock],teaching_state[:shared],teaching_state[:stores])===nothing
    @test food_age_audit!(teaching_state[:foods])===nothing
    # One serialization graph preserves teacher progress, learner MB/loop and RNG.
    stream=IOBuffer();serialize(stream,teaching_state);seekstart(stream);restored=deserialize(stream)
    @test configured_processing_teacher_snapshot(restored[:processing_teacher])==station
    for actor in roster
        @test restored[:mb_maps][actor]["processing_mb"]==teaching_state[:mb_maps][actor]["processing_mb"]
        @test loop_snapshot(restored[:loops][actor]["observed_processing"])==loop_snapshot(teaching_state[:loops][actor]["observed_processing"])
    end
end
write(joinpath(out,"teaching_verified.json"),JSON3.write(D("actors"=>teaching_report,
    "teacher"=>configured_processing_teacher_snapshot(teaching_state[:processing_teacher]),
    "replenishments"=>result.replenishments,"food"=>result.food_resources,"timing"=>D("seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime))))
println("Teaching, actual processing, tasting, resource ledgers and checkpoint: verified.")
