using Test, JSON3
include("diary_lw_run.jl")
include("diary_lw_analyze.jl")

function reference_check_run(directory)
    mkpath(joinpath(directory,"run"))
    actors=["npc_a","npc_b","npc_c","npc_d"]
    input=Dict("scene"=>Dict("experimental_actor_ids"=>actors),"config"=>Dict("days"=>1))
    diaries=Dict(actor=>Dict("text"=>"","available_vocabulary"=>Any[],
        "start_us"=>0,"end_us"=>100,"entries"=>Any[],"created_names"=>Any[]) for actor in actors)
    result=Dict("daily"=>[Dict("symbol_diary"=>diaries)])
    write(joinpath(directory,"input.json"),JSON3.write(input))
    write(joinpath(directory,"run/result.json"),JSON3.write(result))
    directory
end

@testset "diary input provenance is not a completed reference run" begin
    mktempdir() do directory
        staged_input=joinpath(directory,"prepared-training-input.json")
        write(staged_input,"{}")
        @test diary_run_reference_for_input(staged_input)===nothing
        @test !isfile(joinpath(directory,"input.json")) # The reported failure's layout.

        incomplete=joinpath(directory,"incomplete");mkpath(incomplete)
        write(joinpath(incomplete,"input.json"),"{}")
        @test diary_run_reference_for_input(joinpath(incomplete,"input.json"))===nothing
        @test diary_run_reference_for_input(joinpath(directory,"missing/input.json"))===nothing

        completed=reference_check_run(joinpath(directory,"completed"))
        @test diary_run_reference_for_input(joinpath(completed,"input.json"))==abspath(completed)
        cd(directory) do
            @test diary_run_reference_for_input("completed/input.json")==abspath(completed)
        end
        custom=joinpath(completed,"modified-input.json")
        write(custom,read(joinpath(completed,"input.json")))
        @test diary_run_reference_for_input(custom)===nothing # No implicit association to adjacent results.

        # Exercise the analyzer call made by verification, without simulation.
        # Standalone input keeps the completed run's diaries exportable and
        # makes unavailable comparisons explicit rather than fabricating zero.
        current=reference_check_run(joinpath(directory,"current"))
        report=DiaryLWAnalysis.analyze_run(current;reference=diary_run_reference_for_input(staged_input))
        @test report["days"]==1 && report["diary_count"]==4
        @test report["reference_run"]===nothing
        @test report["reference_daily"]===nothing
        @test report["same_input_except_experiment_flags"]===nothing
        @test isfile(joinpath(current,"analysis/diaries.md"))

        # Existing complete reference runs still provide the previous behavior.
        comparison=reference_check_run(joinpath(directory,"comparison"))
        report=DiaryLWAnalysis.analyze_run(comparison;reference=diary_run_reference_for_input(joinpath(completed,"input.json")))
        @test report["reference_run"]==abspath(completed)
        @test length(report["reference_daily"])==1
        @test report["same_input_except_experiment_flags"]===true
    end
end
