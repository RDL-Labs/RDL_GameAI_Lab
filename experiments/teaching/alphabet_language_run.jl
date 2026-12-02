# Fresh normal LW integration; keep the existing source freeze, first-day
# processing/tasting checks and complete-run physiology/resource audits.
# This wrapper only summarizes the normal day's compact language snapshots.
using JSON3, Test
length(ARGS) in (2,3) || error("usage: alphabet_language_run.jl INPUT FRESH_OUTPUT [DAYS] | --verify EXISTING_OUTPUT")
const alphabet_verify_only=ARGS[1]=="--verify"
const alphabet_input_path=alphabet_verify_only ? joinpath(ARGS[2],"input.json") : ARGS[1]
const alphabet_input_spec=JSON3.read(read(alphabet_input_path,String))
const alphabet_word_profile=something(get(alphabet_input_spec.scene,:symbol_word_profile,nothing),"hiragana")
get(alphabet_input_spec.scene,:alphabet_trade_language,false)===true || error("alphabet_trade_language must be enabled")
println(alphabet_verify_only ? "Language verification: word forms are checked against the completed run's frozen source." :
    "Language conditions: new-name profile=$alphabet_word_profile; hiragana=1-4 moras, english=1-4 simple syllables; meanings are owner-local.")
println("Word profiles are provisional spelling generators; remembered hiragana, English-style names and legacy A-Z remain usable without automatic translation.")
println("Configured first-day observed teaching and fixed request/reply gesture roles remain enabled as specified by input.")
println("Existing ordinary LW life, food stock, safety, body, trade choice and private warehouses are retained; no local two-object barter fixture.")
flush(stdout)
include("processing_teaching_run.jl")
cp(@__FILE__,joinpath(out,alphabet_verify_only ? "alphabet_language_verifier.jl" : "alphabet_language_runner.jl"))

function alphabet_summary_counter_delta(current,previous)
    Dict(String(key)=>Float64(value)-Float64(get(previous,String(key),0)) for (key,value) in pairs(current))
end
function alphabet_summary_camp(channel)
    channel===nothing && return nothing
    Dict(key=>get(channel,Symbol(key),nothing) for key in
        ("calls","heard","replied","ignored","sleep_ignored","expired","negotiated","event_counts"))
end
function alphabet_summary_world(items)
    items===nothing && return nothing
    negotiation=get(items,:negotiations,nothing)
    Dict("counts"=>get(items,:counts,nothing),
        "negotiation_counts"=>negotiation===nothing ? nothing : get(negotiation,:counts,nothing))
end
const alphabet_daily=Any[]
const alphabet_previous=Dict(actor=>Dict{String,Any}() for actor in roster)
@testset "daily private alphabet language connection" begin
    @test get(teaching_input.scene,:alphabet_trade_language,false)===true
    @test length(result.daily)==teaching_run_days
    for (day_index,daily) in enumerate(result.daily)
        actor_rows=Dict{String,Any}()
        @test haskey(daily,:incidental_items)
        for actor in roster
            state=daily.incidental_items[Symbol(actor)]
            @test haskey(state,:alphabet_language)
            language=state.alphabet_language
            @test language!==nothing && get(language,:enabled,false)===true
            @test get(language,:word_profile,"hiragana")==alphabet_word_profile
            evidence=get(language,:evidence,nothing)
            counters=get(language,:counters,nothing)
            known_words=get(language,:known_words,nothing)
            @test evidence!==nothing && counters!==nothing && known_words!==nothing
            # An observed word is not automatically a resolved meaning.
            # Preserve the evidence instead of inventing a second recognition rule.
            observed_words=sort!(String.(collect(keys(evidence))))
            @test all(symbol_valid_word,observed_words)
            @test all(value->value isa Real && isfinite(value) && value>=0,values(counters))
            delta=alphabet_summary_counter_delta(counters,alphabet_previous[actor])
            @test all(value->value>=0,values(delta))
            alphabet_previous[actor]=Dict{String,Any}(String(key)=>value for (key,value) in pairs(counters))
            actor_rows[actor]=Dict("word_profile"=>get(language,:word_profile,"hiragana"),
                "observed_words"=>observed_words,"observed_word_count"=>length(observed_words),
                "known_words"=>known_words,"provisional_word_count"=>length(known_words),
                "seen_count"=>get(language,:seen_count,nothing),
                "evidence"=>evidence,"counters"=>counters,"delta"=>delta,
                "recent_records"=>get(language,:records,Any[]),
                "camp_trade"=>alphabet_summary_camp(get(state,:camp_trade,nothing)))
        end
        # Existing world counters remain separate: language participation does
        # not by itself prove that a particular utterance caused an exchange.
        push!(alphabet_daily,Dict("day"=>day_index,"actors"=>actor_rows,
            "portable_items"=>alphabet_summary_world(get(daily,:portable_items,nothing))))
    end
end
const alphabet_summary=Dict("scope"=>"normal LW private alphabet language; observed words are not guaranteed meanings",
    "days"=>teaching_run_days,"roster"=>collect(roster),"daily"=>alphabet_daily,
    "seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime,
    "final_portable_items"=>alphabet_summary_world(get(result,:portable_items,nothing)))
open(joinpath(out,"alphabet_language_verified.json"),"w") do io
    JSON3.write(io,alphabet_summary)
end
println("Alphabet language connection, daily evidence and cumulative counters: verified.")
