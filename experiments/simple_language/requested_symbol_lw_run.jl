# Fresh normal LW; request-driven name repair replaces the daily naming agenda.
# Existing source freeze, teaching/physiology/resource and language checks remain.
using JSON3, Test, Dates, SHA
length(ARGS) in (2,3) || error("usage: requested_symbol_lw_run.jl INPUT FRESH_OUTPUT [DAYS=10] | --verify EXISTING_OUTPUT")
const requested_run_verify=ARGS[1]=="--verify"
requested_run_verify && length(ARGS)!=2 && error("verify uses the saved day count")
!requested_run_verify && length(ARGS)==2 && push!(ARGS,"10")
const requested_run_input_path=requested_run_verify ? joinpath(ARGS[2],"input.json") : ARGS[1]
const requested_run_input=JSON3.read(read(requested_run_input_path,String))
const requested_run_word_profile=get(requested_run_input.scene,:symbol_word_profile,"hiragana")
const requested_run_starter=get(requested_run_input.scene,:symbol_starter_vocabulary,false)
get(requested_run_input.scene,:symbol_requested_meeting,false)===true || error("symbol_requested_meeting must be enabled")
get(requested_run_input.scene,:symbol_consensus_meeting,false)===false || error("daily teacher consensus must be disabled")
get(requested_run_input.scene,:symbol_meeting,false)===false || error("daily peer meeting must be disabled")
get(requested_run_input.scene,:symbol_mb_language,false)===true || error("owner MB language required")
get(requested_run_input.scene,:alphabet_trade_language,false)===true || error("ordinary language required")
const requested_run_started=string(Dates.now(Dates.UTC))
const requested_run_repo=normpath(joinpath(@__DIR__,"../.."))
const requested_run_commit=try
    readchomp(`git -C $requested_run_repo rev-parse HEAD`)
catch
    nothing
end
println("Requested naming meetings ON; daily peer/teacher meetings OFF; four ordinary LW humans, no wildlife/API.")
println("Word profile=$requested_run_word_profile; each owner names its own remembered MB; no receive-time shared truth lookup.")
println("Configured starter vocabulary=$requested_run_starter: six component names and six food expressions for humans and teacher when ON; no taste/recipe/stock injection. Ordinary learning and forgetting remain.")
println("Temporary scaffold: public clarification/teacher-request roles, meeting participation and exhibit/point-back/announcement opportunities.")
println("Different names alone and trade refusals are not semantic failure; unavailable evidence is not a failed reference.")
println("Existing first-day teacher processing/tasting, normal life/trade, private stores, renewable resources and sleep forgetting retained.")
println("First day is included in the requested duration; fresh memory; checkpoint each day; no added personal daily supply.")
println("Input SHA256="*bytes2hex(sha256(read(requested_run_input_path)))*"; source commit="*string(requested_run_commit))
flush(stdout)
include(joinpath(@__DIR__,"../teaching/symbol_mb_language_run.jl"))
cp(@__FILE__,joinpath(out,requested_run_verify ? "requested_symbol_verifier.jl" : "requested_symbol_runner.jl"))

const requested_daily_rows=Any[]
@testset "normal LW requested naming snapshots" begin
    @test length(result.daily)==teaching_run_days
    @test length(roster)==4
    for (day_index,day_result) in enumerate(result.daily)
        @test haskey(day_result,:symbol_requested_meeting)
        teacher_snapshot=day_result.symbol_requested_meeting
        @test teacher_snapshot!==nothing
        @test teacher_snapshot.enabled===true
        @test all(value->value isa Real && isfinite(value) && value>=0,values(teacher_snapshot.counters))
        actor_rows=Dict{String,Any}()
        for actor in roster
            actor_snapshot=day_result.incidental_items[Symbol(actor)]
            @test haskey(actor_snapshot,:symbol_repair)
            @test haskey(actor_snapshot,:symbol_requested_meeting)
            @test actor_snapshot.symbol_repair!==nothing
            @test actor_snapshot.symbol_requested_meeting!==nothing
            @test actor_snapshot.symbol_repair.enabled===true
            @test actor_snapshot.symbol_requested_meeting.enabled===true
            @test all(value->value isa Real && isfinite(value) && value>=0,
                values(actor_snapshot.symbol_requested_meeting.counters))
            actor_rows[actor]=Dict("repair"=>actor_snapshot.symbol_repair,
                "meeting"=>actor_snapshot.symbol_requested_meeting,
                "language"=>actor_snapshot.alphabet_language,
                "physical"=>day_result.physical[Symbol(actor)])
        end
        push!(requested_daily_rows,Dict("day"=>day_index,"teacher"=>teacher_snapshot,"actors"=>actor_rows))
    end
end
write(joinpath(out,"requested_symbol_verified.json"),JSON3.write(D(
    "scope"=>"normal LW request-driven name repair; meetings and agreement are not forced",
    "days"=>teaching_run_days,"roster"=>collect(roster),"daily"=>requested_daily_rows,
    "seconds"=>timing.time,"bytes"=>timing.bytes,"gc_seconds"=>timing.gctime)))
if !requested_run_verify
    write(joinpath(out,"experiment_provenance.json"),JSON3.write(D(
        "source_commit"=>requested_run_commit,"requested_days"=>teaching_run_days,
        "input"=>abspath(requested_run_input_path),"input_sha256"=>bytes2hex(sha256(read(joinpath(out,"input.json")))),
        "output_directory"=>out,"threads"=>Threads.nthreads(),"started_utc"=>requested_run_started,
        "scope"=>"normal LW four humans, owner self-naming and requested teacher meetings",
        "simulation_source_frozen"=>true,"verified"=>true)))
end
println("Requested-name snapshots and ordinary teaching/language/body/resource checks: verified.")
