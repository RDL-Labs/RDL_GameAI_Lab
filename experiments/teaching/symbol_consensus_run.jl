# Configured teacher-led naming; keep normal frozen-source and body/resource audits.
using JSON3, Test
length(ARGS) in (2,3) || error("usage: symbol_consensus_run.jl INPUT FRESH_OUTPUT [DAYS] | --verify EXISTING_OUTPUT")
const consensus_verify_only=ARGS[1]=="--verify"
const consensus_run_input=JSON3.read(read(consensus_verify_only ? joinpath(ARGS[2],"input.json") : ARGS[1],String))
get(consensus_run_input.scene,:symbol_consensus_meeting,false)===true || error("symbol_consensus_meeting must be enabled")
println("Teacher-led naming meeting ON: fruit only; day 2 onward, first 1800 simulation seconds while daytime.")
println("Temporary scaffold: teacher agenda/attention/public point-back/confirmation/announcement; ordinary walk/scan/rest ticks.")
println("All roster confirmations required; only actual observers adopt; old aliases follow sleep consolidation; unfinished round continues next day.")
println("Food, sleep, danger, work and pending social obligations retain priority; separate non-edible display fruit, quantity 1.")
flush(stdout)
include("symbol_mb_language_run.jl")
cp(@__FILE__,joinpath(out,consensus_verify_only ? "symbol_consensus_verifier.jl" : "symbol_consensus_runner.jl"))

const consensus_daily_rows=Any[]
@testset "teacher naming snapshots and custody" begin
    @test length(result.daily)==teaching_run_days
    for (consensus_day_index,consensus_daily) in enumerate(result.daily)
        @test haskey(consensus_daily,:symbol_consensus)
        consensus_teacher=consensus_daily.symbol_consensus
        @test consensus_teacher.display_quantity==1
        @test Set(String.(keys(consensus_teacher.confirmed))) ⊆ Set(roster)
        @test isempty(consensus_teacher.announced) || length(consensus_teacher.confirmed)==length(roster)
        consensus_actors=Dict{String,Any}()
        for consensus_actor in roster
            consensus_snapshot=consensus_daily.incidental_items[Symbol(consensus_actor)]
            @test haskey(consensus_snapshot,:symbol_consensus)
            @test consensus_snapshot.alphabet_language.symbol_mb.name_agreements.enabled
            consensus_actors[consensus_actor]=Dict("meeting"=>consensus_snapshot.symbol_consensus,
                "language"=>consensus_snapshot.alphabet_language)
        end
        push!(consensus_daily_rows,Dict("day"=>consensus_day_index,"teacher"=>consensus_teacher,"actors"=>consensus_actors))
    end
    consensus_final=deserialize(joinpath(out,"checkpoints/day-"*lpad(string(teaching_run_days),3,'0')*".jls"))
    @test configured_symbol_consensus_audit!(consensus_final.state[:processing_teacher])===nothing
    # A production probe on a deep copy verifies the normal adapter. This is
    # separate from spontaneous utterances and cannot affect the simulated run.
    consensus_probe=deepcopy(consensus_final.state)
    consensus_production=Dict{String,Any}()
    for consensus_actor in roster
        consensus_owner=consensus_probe[:incidental_items][consensus_actor]
        consensus_production[consensus_actor]=configured_symbol_mb_word!(consensus_owner,
            consensus_probe[:mb_maps][consensus_actor],Int(RDLBody.FRUIT_FOOD))
    end
    write(joinpath(out,"symbol_consensus_verified.json"),JSON3.write(D(
        "scope"=>"actual teacher-led meetings; private meanings; spontaneous use and production probe are distinct",
        "days"=>teaching_run_days,"roster"=>collect(roster),"daily"=>consensus_daily_rows,
        "post_run_production_probe"=>consensus_production,
        "seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime)))
end
println("Teacher naming snapshots, separate display custody and ordinary language/body/teaching/resource checks: verified.")
