# Fresh normal LW, four humans; teaching is an explicit first-day scaffold.
using JSON3, Serialization, Test
length(ARGS) in (2,3) || error("usage: processing_teaching_run.jl INPUT FRESH_OUTPUT [DAYS] | --verify EXISTING_OUTPUT")
const teaching_verify_only=ARGS[1]=="--verify"
teaching_verify_only && length(ARGS)!=2 && error("verify reads the day count from the saved input")
const teaching_input=JSON3.read(read(teaching_verify_only ? joinpath(ARGS[2],"input.json") : ARGS[1],String))
const teaching_run_days=teaching_verify_only ? Int(teaching_input.config.days) : length(ARGS)==3 ? parse(Int,ARGS[3]) : 1
teaching_run_days>0 || error("positive days required")
@assert get(teaching_input.scene,:configured_processing_teaching,false)
@assert get(teaching_input.scene,:configured_tasting_one_day,false)
println(teaching_verify_only ? "Verification only: read the completed run and its frozen source; do not simulate again." :
    "Conditions: fresh $teaching_run_days days; ordinary LW map/positions; 4 humans; wildlife/API OFF; macro body ON.")
println("Fixed training ON: robot acorn/fish demonstrations, attention, one material each, demonstrated-product samples, task instruction.")
println("Order: observe/smell -> actual taste -> practice/hold under the configured learn-by-trying parent goal.")
println("Parent value 4, confirmation prior 1; own product outcome stays separate. Hold releases ordinary life; no repeated draw from time alone.")
println("Samples use existing one-food units (no fractional portions); separately added supplies, no duplicated teacher custody.")
println("Normal processing, digestion, safety/sleep, learned taste; any-quality tasting; no personal daily supply.")
println("Teaching window: day 1 only. Held tasks remain unconfirmed after that window; imitation is not implemented.")
if teaching_verify_only
    const out=abspath(ARGS[2])
    const source=joinpath(out,"source")
    const roster=Tuple(teaching_input.scene.experimental_actor_ids)
    include(joinpath(source,"integrations/lightweight_julia/native.jl"))
    const result=JSON3.read(read(joinpath(out,"run/result.json"),String))
    const teaching_completed=JSON3.read(read(joinpath(out,"completed.json"),String))
    const timing=(time=teaching_completed.seconds,bytes=teaching_completed.bytes,gctime=teaching_completed.gctime)
else
    length(ARGS)==2 && push!(ARGS,"1")
    include("../body_macronutrients/lw_run.jl")
end
cp(@__FILE__,joinpath(out,teaching_verify_only ? "teaching_verifier.jl" : "teaching_runner.jl"))
const teaching_checkpoint=deserialize(joinpath(out,"checkpoints/day-001.jls"))
const teaching_state=teaching_checkpoint.state
const teaching_report=Dict{String,Any}()
@testset "normal first-day observed teaching" begin
    @test teaching_checkpoint.code==checkpoint_code_hash()
    @test length(result.daily)==teaching_run_days && length(roster)==4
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
        learning_parent=actor_map["processing_learning_goal"]
        @test length(teaching["lessons"])==2 && !isempty(teaching["choices"])
        confirmed=all(key->processing_learning_goal_confirmed(actor_map,key),teaching["lessons"])
        @test (teaching["completed_us"]!==nothing)==confirmed
        @test confirmed ? teaching["completed_us"]<teaching_input.clock.day_us :
            teaching["stage"]=="hold" && teaching["interrupted_us"]==teaching_input.clock.day_us
        @test length(memory["relations"])==2
        @test all(r->r["demonstrations"]==1 && r["teachers"]==D("teacher_robot"=>1),values(memory["relations"]))
        @test get(memory,"trial",nothing)===nothing
        @test teaching_state[:loops][actor]["observed_processing"].trial===nothing
        trials=filter(r->r["event"]=="self_trial",memory["records"])
        @test all(r->r["status"]!="achieved" || !get(r["trial"]["plan"],"duration_observed",true) || r["elapsed"]==120.,trials)
        @test length(trials)==count(c->c["action"]=="process_food",teaching["choices"])
        own_successes+=length(trials)
        @test all(k->configured_one_day_tasting_tasted(actor_map,k),ONE_DAY_TASTING_RULES.kinds)
        @test !configured_one_day_tasting_active(actor_map)
        @test length(actor_map["one_day_tasting"]["records"])==5
        @test actor_map["one_day_tasting"]["completed_us"]<teaching_input.clock.day_us
        @test teaching["aroma_observed_ticks"]>0 && teaching["aroma_recall_ticks"]>0
        @test "teacher_robot" in first(teaching["aroma_records"])["source_refs"]
        # The bounded history may have evicted the first observation during a
        # long hold. Only pre-taste observations can test the no-prior contract.
        first_taste_us=minimum(s["tasted_us"] for s in values(teaching["taste_samples"]) if s["tasted_us"]!==nothing)
        pre_taste_aroma=filter(r->r["us"]<first_taste_us,teaching["aroma_records"])
        @test all(r->isempty(r["active"]),pre_taste_aroma)
        @test !isempty(pre_taste_aroma) || length(teaching["aroma_records"])==FOOD_AROMA_RULE.history_limit
        for choice in teaching["choices"]
            sample=teaching["taste_samples"][choice["relation"]]
            @test sample["supplied_us"]<sample["tasted_us"]<=choice["us"]
            @test any(r->r["event"]=="product_tasted" && r["relation"]==choice["relation"] && r["us"]==sample["tasted_us"],teaching["records"])
            @test actor_map["processing_mb"]["relations"][choice["relation"]]["output"]==sample["appearance"]
            candidates=filter(c->c["action"]=="process_food",choice["candidates"])
            @test length(candidates)<=1
            isempty(candidates) && continue
            candidate=only(candidates);evidence=candidate["benefit_evidence"]
            @test evidence.samples>0 && sample["taste_key"] in evidence.keys
            @test candidate["benefit"]==evidence.benefit
            @test evidence.aroma_bonus>0
            @test candidate["expected_value"]≈candidate["probability"]*candidate["benefit"]-candidate["cost"]
            @test candidate["priority"]≈candidate["expected_value"]+max(0.,candidate["parent_expected_value"]-candidate["parent_forecast_H"])
            @test candidate["parent_benefit"]==PROCESSING_TEACHING_RULES.parent_strength
        end
        @test get(memory,"trace",nothing)===nothing || memory["trace"]["peer"]=="teacher_robot"
        teaching_report[actor]=D("teaching"=>teaching,"memory"=>memory,"learning_parent"=>learning_parent,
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
        @test restored[:mb_maps][actor]["processing_teaching"]==teaching_state[:mb_maps][actor]["processing_teaching"]
        @test restored[:mb_maps][actor]["processing_learning_goal"]==teaching_state[:mb_maps][actor]["processing_learning_goal"]
        @test loop_snapshot(restored[:loops][actor]["observed_processing"])==loop_snapshot(teaching_state[:loops][actor]["observed_processing"])
    end
end
@testset "teaching run daily food balance" begin
    for daily in result.daily
        @test result.initial_food+daily.replenished_food==daily.consumed+daily.discarded_food+daily.ground+daily.shared_stock+sum(p.inventory+p.personal_stock for p in values(daily.physical))
    end
end
write(joinpath(out,"teaching_verified.json"),JSON3.write(D("actors"=>teaching_report,
    "days"=>teaching_run_days,"teaching_checkpoint_day"=>1,
    "teacher"=>configured_processing_teacher_snapshot(teaching_state[:processing_teacher]),
    "replenishments"=>result.replenishments,"food"=>result.food_resources,"timing"=>D("seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime))))
println("Teaching, actual processing, tasting, resource ledgers and checkpoint: verified.")
