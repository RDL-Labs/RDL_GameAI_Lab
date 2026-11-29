# Run the existing full-LW fixture with the new lesson, then inspect real memory.
using JSON3, Serialization, Test
length(ARGS)==2 || error("usage: one_day_tasting_run.jl INPUT FRESH_OUTPUT")
const tasting_run_input=JSON3.read(read(ARGS[1],String))
@assert get(tasting_run_input.scene,:configured_tasting_one_day,false)
@assert !get(tasting_run_input.scene,:configured_tasting_training,false)
push!(ARGS,"1")
include("../body_macronutrients/lw_run.jl")
cp(@__FILE__,joinpath(out,"one_day_runner.jl"))
const tasting_checkpoint=deserialize(joinpath(out,"checkpoints/day-001.jls"))
@assert tasting_checkpoint.code==checkpoint_code_hash()
const tasting_day_us=tasting_run_input.clock.day_us
const tasting_run_report=Dict{String,Any}()
@testset "normal LW completes one-day real tasting" begin
    @test length(result.daily)==1
    @test Set(String.(keys(result.final_agents)))==Set(roster)
    for actor in roster
        actor_map=tasting_checkpoint.state[:mb_maps][actor]
        lesson=actor_map["one_day_tasting"]
        @test 0<lesson["completed_us"]<tasting_day_us
        @test [row["kind"] for row in lesson["records"]]==collect(ONE_DAY_TASTING_RULES.kinds)
        @test all(k->configured_tasted(actor_map,k),ONE_DAY_TASTING_RULES.kinds)
        @test !configured_one_day_tasting_active(actor_map)
        @test sort(trade_request_recall(actor_map))==collect(ONE_DAY_TASTING_RULES.kinds)
        events=filter(e->e.actor==actor && get(e,:configured_rule,nothing)=="one_day_tasting" && e.action=="eat" && e.status=="ate",result.events)
        @test length(events)==5
        @test any(e->e.actor==actor && get(e,:configured_rule,nothing)=="one_day_tasting" && e.action=="rest",result.events)
        supplied=[row for row in result.replenishments if get(row,:source,nothing)=="one_day_tasting_sample" && row.actor==actor]
        @test length(supplied)==5
        @test sum(row.added for row in supplied)==3 # reuse initial fruit and salted fish
        @test lesson["records"][2]["liking"]<0
        tasting_run_report[actor]=Dict("lesson"=>lesson,"recalled_kinds"=>trade_request_recall(actor_map),
            "sample_added"=>sum(row.added for row in supplied),
            "training_eat_us"=>[e.us for e in events],
            "fishing_training"=>get(actor_map,"fishing_training",nothing),
            "taste_samples"=>Dict(string(k)=>actor_map["food_taste_experiences"][food_taste_key(k,2)]["samples"] for k in ONE_DAY_TASTING_RULES.kinds))
    end
    day=only(result.daily)
    @test result.initial_food+day.replenished_food==day.consumed+day.discarded_food+day.ground+day.shared_stock+sum(p.inventory+p.personal_stock for p in values(day.physical))
end
write(joinpath(out,"tasting_verified.json"),JSON3.write((actors=tasting_run_report,day_us=tasting_day_us,added_samples=12,
    nutrition=result.digestion,food=result.food_resources)))
println(JSON3.write(D(a=>D("completed_us"=>r["lesson"]["completed_us"],"recalled"=>r["recalled_kinds"]) for (a,r) in tasting_run_report)))
