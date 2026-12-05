using JSON3, Test
include("reconcile_replay_day.jl")
const M=ReplayDayReconciliation
const BASE="C:/Users/ken_m/Documents/Codex/learning-parent-lw-10d-20261205"
const REPLAY=joinpath(@__DIR__,"replay-day9")
report=M.analyze(BASE,REPLAY,9)
original=M.readjson(joinpath(REPLAY,"daily-reconciliation-with-metric-scope.json"))
checked=@testset "Generic saved-day reconciliation" begin
    # The generic CLI normalizes directory separators; compare path identities
    # separately, then require all other recorded fields to match unchanged.
    for key in ("original_path","replay_path")
        @test normpath(report[key])==normpath(original[key])
    end
    # The declared exclusions now also document the existing aid timing paths;
    # require all original comparison results and evidence to remain identical.
    result_keys=setdiff(collect(keys(original)),["original_path","replay_path","exclusion_source"])
    @test Dict(k=>report[k] for k in result_keys) == Dict(k=>original[k] for k in result_keys)
    @test report["difference_count"]==13
    @test report["all_daily_fields_except_declared_measurement_metadata_equal"]===true
    sample=Dict("symbol_diary"=>Dict("actor"=>Dict("metrics"=>Dict("new_names"=>2,"seconds"=>1.))))
    altered=deepcopy(sample);altered["symbol_diary"]["actor"]["metrics"]["new_names"]=3
    @test M.reconcile(M.semantic_day(sample),M.semantic_day(altered),5)["difference_count"]==1
    aid=Dict("social_relationships"=>Dict("A"=>Dict(
        "aid_deliberation"=>Dict("records"=>[Dict("seconds"=>1.,"H"=>2.,"cost"=>3.)],
            "seconds_total"=>1.,"cost_total"=>3.,
            "receipts"=>Dict("aid_response"=>Dict("selected"=>Dict("aid_deliberation_trace"=>Dict("seconds"=>1.,"H"=>2.))))),
        "gradient_maps"=>Dict("records"=>[Dict("deliberation"=>Dict("seconds"=>1.,"H"=>2.))]))))
    timing_only=deepcopy(aid);relation=timing_only["social_relationships"]["A"]
    relation["aid_deliberation"]["records"][1]["seconds"]=2.
    relation["aid_deliberation"]["seconds_total"]=2.
    relation["aid_deliberation"]["receipts"]["aid_response"]["selected"]["aid_deliberation_trace"]["seconds"]=2.
    relation["gradient_maps"]["records"][1]["deliberation"]["seconds"]=2.
    @test M.reconcile(aid,timing_only,5)["difference_count"]==4
    @test M.semantic_day(aid)==M.semantic_day(timing_only)
    relation["aid_deliberation"]["records"][1]["H"]=4.
    @test M.reconcile(M.semantic_day(aid),M.semantic_day(timing_only),5)["difference_count"]==1
    relation["aid_deliberation"]["cost_total"]=4.
    @test M.reconcile(M.semantic_day(aid),M.semantic_day(timing_only),5)["difference_count"]==2
    @test M.semantic_day(Dict("ordinary_seconds"=>3.))["ordinary_seconds"]==3.
    day5=M.analyze(BASE,joinpath(@__DIR__,"replay-day5"),5)
    @test day5["difference_count"]==31
    @test day5["all_daily_fields_except_declared_measurement_metadata_equal"]===true
    @test day5["semantic_differences"]["difference_count"]==0
end
write(joinpath(@__DIR__,"reconcile-generic-checks-aid.json"),JSON3.write(Dict("passed"=>true,"tests"=>14,
    "baseline_day"=>9,"comparison"=>"generic result equals preserved day9 reconciliation after path normalization",
    "day5_saved_json_read"=>true,"simulation_executed"=>false,
    "semantic_diary_counter_difference_detected"=>true,"aid_H_and_cost_differences_detected"=>true)))
