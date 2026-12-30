using Test
include("peer_lookalike_probe.jl")

@testset "Same 0.01 gap, different details in sight" begin
    @test length(TRACK_MEMORY) == 3
    for (level,pair) in pairs(DETAIL_PAIRS)
        roster = lookalike_roster(pair)
        @test roster[HARU]["features"][2:end] == roster[NATSU]["features"][2:end]
        @test pair[2]-pair[1] ≈ .01
        crossing = attention_trace(SWAP;roster)
        @test crossing == attention_trace(SWAP;roster,reverse_order=true)
        @test crossing == attention_trace(SWAP;swap_ids=true,roster=lookalike_roster(pair;swap_ids=true))
        @test all(r->r.confirmed === nothing || r.truth == r.confirmed,crossing.trace)
        wrong = [r.step for r in crossing.trace if r.guess !== nothing && r.truth != r.guess]
        if level === :unresolved
            @test crossing.inspections == 0
            @test all(r->r.guess === nothing && iszero(r.H),crossing.trace)
        elseif level === :coarse
            @test isempty(wrong) && crossing.inspections == 0
            @test all(r->r.truth == r.confirmed,crossing.trace[7:8])
        else
            @test wrong == (level === :medium ? [4,4] : [4,4,5,5])
            correction = level === :medium ? 5 : 6
            @test crossing.conflicts == 2
            @test all(r->r.step == correction ?
                      r.rho === level && r.H ≈ 1/5 && r.confirmed == r.truth :
                      iszero(r.H),crossing.trace)
        end
    end
    @test detail_sweep() == (pairs=99,coarse=1,medium=2,fine=4,unresolved=92)
end

@testset "A previous encounter suggests a person without motion continuity" begin
    same = worker_encounter()
    @test same == worker_encounter(swap_ids=true)
    @test only(same.encounters).confirmed == "ハル"
    @test same.prior == Dict("ハル"=>1)
    @test all(r->r.truth == "ナツ",same.series)
    far,middle,side,front = same.series
    @test far.activity === nothing && far.guess === nothing
    @test middle.activity == "processing" && middle.guess == "ハル"
    @test middle.status === :ambiguous && middle.confirmed === nothing
    @test side.detail === nothing && side.status === :tracked && side.guess == "ハル"
    @test all(r->iszero(r.H) && r.confirmed === nothing,same.series[1:3])
    @test front.rho === :fine && front.confirmed == "ナツ" && front.detail == 5
    @test front.H ≈ 1/5 && same.conflicts == 1
    for control in (worker_encounter(earlier=()),worker_encounter(place="浜"),
                    worker_encounter(working=false),worker_encounter(earlier=("ナツ","ハル")))
        @test all(r->r.guess === nothing,control.series[1:3])
        @test last(control.series).confirmed == "ナツ" && control.conflicts == 0
    end
    familiar = worker_encounter(earlier=("ナツ",))
    @test familiar.series[2].guess == "ナツ" && familiar.series[2].confirmed === nothing
    @test familiar.conflicts == 0
end

@testset "Known limitation of a unique match in incomplete memory" begin
    stranger = worker_encounter(knows_natsu=false)
    @test all(r->r.truth == "ナツ",stranger.series)
    @test all(r->r.reason === :already_distinct && r.confirmed == "ハル",stranger.series)
    @test stranger.conflicts == 0
end
