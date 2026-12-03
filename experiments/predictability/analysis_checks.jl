using Test, JSON3
include("analyze.jl")
const PRA=PredictabilityRunAnalysis
@testset "predictability run diagnostic aggregation" begin
    mktempdir() do directory
        mkpath(joinpath(directory,"run"));mkpath(joinpath(directory,"checkpoints"))
        input=Dict("scene"=>Dict("experimental_actor_ids"=>["A"]),
            "clock"=>Dict("day_us"=>100_000_000,"phase_boundaries_us"=>[0,0,60_000_000,100_000_000]))
        first_day=Dict("counts"=>Dict("A"=>Dict("walk"=>5)),"physical"=>Dict("A"=>Dict("energy"=>10)),
            "performance"=>nothing,"predictability"=>Dict("A"=>Dict("evaluations"=>2,"learning_updates"=>1)),"home_activity"=>Dict("events"=>[
                Dict("actor"=>"A","kind"=>"departures","us"=>70_000_000)]),
            "camp_activity"=>Dict("events"=>[
                Dict("actor"=>"A","kind"=>"departure","us"=>75_000_000),
                Dict("actor"=>"A","kind"=>"return","us"=>100_000_000)]),
            "night_activity"=>Dict("A"=>Dict("counts"=>Dict("walk"=>3),"cognition"=>Dict("normal"=>5,"sleep"=>35),
                "inside_ticks"=>30,"outside_ticks"=>10,"distance"=>2.)))
        second_day=Dict("counts"=>Dict("A"=>Dict("walk"=>8,"rest"=>2)),"physical"=>Dict("A"=>Dict("energy"=>9)),
            "predictability"=>Dict("A"=>Dict("evaluations"=>7,"learning_updates"=>3)))
        result=Dict("daily"=>[first_day,second_day],"mb_map"=>Dict("A"=>Dict("predictability"=>Dict("evaluations"=>2))))
        measurement=Dict("call_seconds"=>4.,"allocated_bytes"=>1000,"gc_seconds"=>.1)
        for (path,value) in (("input.json",input),("run/result.json",result),("run/summary.json",Dict("measurement"=>measurement)))
            write(joinpath(directory,path),JSON3.write(value))
        end
        write(joinpath(directory,"checkpoints/performance.jsonl"),JSON3.write(Dict("day"=>1,"total_seconds"=>2.,"checkpoint_seconds"=>.3))*"\n")
        report=PRA.analyze_run(directory)
        @test report["days"]==2
        @test report["measurement"]==measurement
        @test report["reference_measurement"]===nothing
        @test report["daily"][1]["performance"]["total_seconds"]==2.
        @test report["daily"][2]["performance"]===nothing
        first_actor=report["daily"][1]["actors"]["A"]
        second_actor=report["daily"][2]["actors"]["A"]
        @test first_actor["actions"]==Dict("walk"=>5)
        @test second_actor["actions"]==Dict("walk"=>3,"rest"=>2)
        @test length(first_actor["center_departures"])==1
        @test first_actor["camp_observed"] && !second_actor["camp_observed"]
        @test only(first_actor["camp_departures"])["time_of_day"].seconds==75.
        @test only(first_actor["camp_returns"])["time_of_day"].seconds==100.
        @test first_actor["night"]["coverage_complete"]
        @test first_actor["night"]["expected_night_ticks"]==40
        @test second_actor["night"]===nothing
        @test report["predictability"]["A"]["evaluations"]==7
        @test report["predictability_counters"]["A"]["evaluations"]==7
        @test first_actor["prediction_count_delta"]==Dict("evaluations"=>2,"learning_updates"=>1)
        @test second_actor["prediction_count_delta"]==Dict("evaluations"=>5,"learning_updates"=>2)
        @test isfile(joinpath(directory,"analysis/report.json"))
        markdown=read(joinpath(directory,"analysis/report.md"),String)
        @test occursin("未計測",markdown)
        @test occursin("拠点退出数",markdown)
        @test occursin("75.0（夜）",markdown)
        @test occursin("walk=3",markdown)
        @test occursin("sleep=35",markdown)
        # Current runtime nests performance in its append-only per-day record.
        write(joinpath(directory,"checkpoints/performance.jsonl"),JSON3.write(Dict("day"=>1,"performance"=>Dict(
            "total_seconds"=>3.,"checkpoint_seconds"=>.4,"simulation_seconds"=>2.6)))*"\n")
        nested=PRA.analyze_run(directory)
        @test nested["daily"][1]["performance"]["total_seconds"]==3.
        @test nested["daily"][1]["performance"]["simulation_seconds"]==2.6
        @test nested["daily"][1]["performance"]["checkpoint_seconds"]==.4
        @test !haskey(nested["daily"][1]["performance"],"performance")
        @test occursin("| 1 | 2.6 | 0.4 | 3.0 |",read(joinpath(directory,"analysis/report.md"),String))
    end
end
