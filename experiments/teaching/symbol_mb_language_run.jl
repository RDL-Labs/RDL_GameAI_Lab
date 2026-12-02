# Fresh normal LW. Reuse the ordinary teaching/body/resource and language audits;
# the MB-symbol adapter remains behind an explicit opt-in scene setting.
using JSON3, Test
length(ARGS) in (2,3) || error("usage: symbol_mb_language_run.jl INPUT FRESH_OUTPUT [DAYS] | --verify EXISTING_OUTPUT")
const symbol_run_verify=ARGS[1]=="--verify"
const symbol_run_input=JSON3.read(read(symbol_run_verify ? joinpath(ARGS[2],"input.json") : ARGS[1],String))
get(symbol_run_input.scene,:symbol_mb_language,false)===true || error("symbol_mb_language must be enabled")
println("MB symbols ON: privately remembered objects, observed places/actions and processing relations; no shared dictionary.")
println("Configured six-food starter knowledge="*string(get(symbol_run_input.scene,:symbol_starter_vocabulary,false))*
    "; initial component names and food composition relations, no taste/recipe/stock; each owner retains separate MBs.")
println(get(symbol_run_input.scene,:symbol_unused_name_decay,true) ?
    "Unused names: sleep consolidation ON, at most once per day; actual use protects a relation, candidate preparation does not." :
    "Unused names: sleep consolidation OFF; existing name relations are retained.")
println(get(symbol_run_input.scene,:symbol_consensus_meeting,false) ?
    "Temporary scaffold: first-day teaching, then teacher-led naming confirmation; private MBs and old aliases remain." :
    get(symbol_run_input.scene,:symbol_meeting,false) ?
    "Temporary scaffold: first-day teacher joint attention, then configured daily peer meetings alongside ordinary life/trade." :
    "Temporary scaffold: first-day teacher joint-attention roles; ordinary life/trade decides later speaking opportunities.")
println("No wildlife/API; no extra daily personal supply; checkpoint each day; unknown meaning is not a trade rejection.")
flush(stdout)
include("alphabet_language_run.jl")
cp(@__FILE__,joinpath(out,symbol_run_verify ? "symbol_mb_language_verifier.jl" : "symbol_mb_language_runner.jl"))

const symbol_run_daily=Any[]
@testset "normal LW owner MB symbol snapshots" begin
    @test length(result.daily)==teaching_run_days
    for (day_index,symbol_day) in enumerate(result.daily)
        symbol_actors=Dict{String,Any}()
        for actor in roster
            symbol_language=symbol_day.incidental_items[Symbol(actor)].alphabet_language
            @test get(symbol_language,:symbol_mb,nothing)!==nothing
            if get(symbol_run_input.scene,:symbol_starter_vocabulary,false)===true
                starter=symbol_language.symbol_mb.starter_vocabulary
                @test starter.enabled===true && starter.applied===true
                @test starter.version in ("food-six-v1","food-composition-v2")
                @test length(starter.records)==6
                if starter.version=="food-composition-v2"
                    @test length(starter.food_expressions)==6
                end
            end
            symbol_actors[actor]=symbol_language
        end
        push!(symbol_run_daily,Dict("day"=>day_index,"actors"=>symbol_actors,
            "portable_items"=>alphabet_summary_world(get(symbol_day,:portable_items,nothing))))
    end
end
write(joinpath(out,"symbol_mb_language_verified.json"),JSON3.write(D(
    "scope"=>"normal LW owner MB symbols; scaffolded first-day joint attention; names are not proof of use",
    "days"=>teaching_run_days,"roster"=>collect(roster),"daily"=>symbol_run_daily,
    "seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime)))
println("Owner MB symbol snapshots, ordinary language/body/teaching/resource checks: verified.")
