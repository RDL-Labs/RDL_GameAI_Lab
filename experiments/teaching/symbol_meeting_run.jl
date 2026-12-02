# Daily peer meetings are an explicit scaffold, not learned social scheduling.
# Keep the normal source freeze and body/ownership/first-day teaching audits.
using JSON3, Test
length(ARGS) in (2,3) || error("usage: symbol_meeting_run.jl INPUT FRESH_OUTPUT [DAYS] | --verify EXISTING_OUTPUT")
const meeting_verify_only=ARGS[1]=="--verify"
const meeting_run_input=JSON3.read(read(meeting_verify_only ? joinpath(ARGS[2],"input.json") : ARGS[1],String))
get(meeting_run_input.scene,:symbol_meeting,false)===true || error("symbol_meeting must be enabled")
println("Temporary daily peer symbol meeting ON, from day 2; ordinary movement and actual held items; no shared dictionary.")
println("Sleeping, incapacitated, endangered or occupied actors may miss the meeting; no forced agreement or exchange.")
flush(stdout)
include("symbol_mb_language_run.jl")
cp(@__FILE__,joinpath(out,meeting_verify_only ? "symbol_meeting_verifier.jl" : "symbol_meeting_runner.jl"))

const meeting_daily_rows=Any[]
@testset "daily peer meeting snapshots" begin
    @test length(result.daily)==teaching_run_days
    for (meeting_day_index,meeting_daily) in enumerate(result.daily)
        meeting_actors=Dict{String,Any}()
        for meeting_actor in roster
            meeting_actor_state=meeting_daily.incidental_items[Symbol(meeting_actor)]
            @test haskey(meeting_actor_state,:symbol_meeting)
            meeting_snapshot=meeting_actor_state.symbol_meeting
            @test meeting_snapshot!==nothing
            meeting_actors[meeting_actor]=Dict("meeting"=>meeting_snapshot,
                "known_words"=>meeting_actor_state.alphabet_language.known_words,
                "word_distributions"=>meeting_actor_state.alphabet_language.symbol_mb.word_distributions)
        end
        push!(meeting_daily_rows,Dict("day"=>meeting_day_index,"actors"=>meeting_actors))
    end
end
write(joinpath(out,"symbol_meeting_verified.json"),JSON3.write(D(
    "scope"=>"daily configured peer meetings; private meanings; recurrence is reported, not forced by an audit",
    "days"=>teaching_run_days,"roster"=>collect(roster),"daily"=>meeting_daily_rows,
    "seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime)))
println("Daily meeting snapshots and ordinary language/body/teaching/resource checks: verified.")
