using Test, Serialization
include("peer_tracking_fixture.jl")

function glance(name, heading=0.; angle=0., distance=1.7, rho="fine", memory=TRACK_MEMORY)
    patch = LW.peer_identity_patch(memory[name], distance, angle, rho)
    LW.PeerGlance(heading, distance, distance, patch.features, patch.bins)
end
function see!(tracker, observations...; memory=TRACK_MEMORY, kwargs...)
    LW.track_peers!(tracker, memory, LW.PeerGlance[observations...], tracker.last_us+SAMPLE_US;
                    motion=MOTION, kwargs...)
end

@testset "Anonymous motion on LW observations" begin
    @test fieldnames(LW.PeerGlance) == (:heading,:near,:far,:features,:bins)
    @test TRACK_MEMORY["ハル"][2:end] == TRACK_MEMORY["ナツ"][2:end]
    @test TRACK_MEMORY["ハル"][1] != TRACK_MEMORY["ナツ"][1]
    for path in (SWAP, PASS, TIE)
        frames = crossing_frames(path)
        trace, tracker = track_trace(frames)
        @test trace == first(track_trace(frames; reverse_order=true))
        @test trace == first(track_trace(crossing_frames(path; swap_ids=true)))
        @test trace == first(track_trace(crossing_frames(path; observer_yaw=15.)))
        baseline, slow = track_trace(frames; full_scan=true)
        @test trace == baseline
        @test tracker.scans < slow.scans
        @test all(row->row.confirmed === nothing || row.confirmed == row.truth, trace)
        @test all(row->row.step in (1,6) || row.confirmed === nothing, trace)
        @test all(row->row.confirmed == row.truth, trace[[1,2,11,12]])
        @test all(row->row.status === :ambiguous && row.bins==4, trace[9:10])
        if path == SWAP
            @test all(row->row.guess !== nothing && row.guess != row.truth, trace[7:10])
            @test all(row->row.rejected_H == 0, trace[1:10])
            @test all(row->row.rejected_H ≈ 1/5, trace[11:12])
            @test tracker.conflicts == 2
        elseif path == PASS
            @test all(row->row.guess == row.truth, trace)
            @test tracker.conflicts == 0
        else
            @test all(row->row.guess === nothing, trace[7:10])
            @test tracker.conflicts == 0
        end
    end
end

@testset "No identity shortcut on occlusion, motion gap or conflicting evidence" begin
    tracker = LW.PeerTracker()
    haru = glance("ハル")
    natsu = glance("ナツ")
    coarse = glance("ハル"; rho="coarse")
    @test only(see!(tracker, haru)).guess === nothing
    @test tracker.scans == 0
    @test LW.confirmed_peer(only(see!(tracker,haru; identify=true))) == "ハル"
    for angle in (90.,180.)
        row = only(see!(tracker,glance("ナツ";angle); identify=true))
        @test row.rejected_H == 0 && row.guess == "ハル"
        @test LW.confirmed_peer(row) === nothing
        @test row.status == (angle == 90. ? :ambiguous : :insufficient_observation)
    end
    @test isempty(see!(tracker))
    @test only(see!(tracker,coarse)).guess === nothing
    see!(tracker,haru; identify=true)
    @test only(see!(tracker,coarse; continuous=false)).guess === nothing
    see!(tracker,haru; identify=true)
    @test isempty(see!(tracker,coarse; complete=false))
    @test only(see!(tracker,coarse)).guess === nothing
    see!(tracker,haru; identify=true)
    @test only(see!(tracker,glance("ハル", 125.))).guess === nothing
    see!(tracker,haru; identify=true)
    @test only(see!(tracker,glance("ハル";distance=8.))).guess === nothing
    see!(tracker,haru; identify=true)
    row = only(see!(tracker,glance("フユ";rho="coarse")))
    @test row.rejected_H > 0 && row.guess == "フユ"
    @test tracker.conflicts == 1
    @test_throws ErrorException LW.track_peers!(tracker,TRACK_MEMORY,[haru],tracker.last_us;motion=MOTION)
    @test tracker.conflicts == 1
    @test only(see!(tracker,haru; memory=Dict("ナツ"=>TRACK_MEMORY["ナツ"]), identify=true)).status === :unknown
    duplicates = see!(tracker,glance("ハル",15.),glance("ハル",-15.); identify=true)
    @test all(row->row.status === :ambiguous && row.guess === nothing, duplicates)
    same = Dict("ハル"=>TRACK_MEMORY["ハル"],"別人"=>TRACK_MEMORY["ハル"])
    @test only(see!(tracker,haru; memory=same, identify=true)).status === :ambiguous
    see!(tracker,glance("ナツ",175.);identify=true)
    @test only(see!(tracker,glance("ナツ",-175.))).guess == "ナツ"
    seen = LW.PeerTracker()
    see!(seen,natsu; identify=true)
    io = IOBuffer()
    serialize(io,seen)
    seekstart(io)
    @test see!(deserialize(io),coarse) == see!(seen,coarse)
end

@testset "Encounter support gives only a hypothesis" begin
    function in_context(support)
        only(see!(LW.PeerTracker(),glance("ハル";rho="coarse");identify=true,support=[support]))
    end
    row = in_context(Dict("ハル"=>1,"ナツ"=>3))
    @test row.guess == "ナツ" && row.status === :ambiguous
    @test LW.confirmed_peer(row) === nothing
    @test in_context(Dict("ハル"=>2,"ナツ"=>2)).guess === nothing
    @test in_context(Dict("フユ"=>5)).guess === nothing
    @test in_context(Dict("ハル"=>2,"ナツ"=>1)).guess == "ハル"
    history = LW.PeerEncounters()
    @test !LW.record_peer_encounter!(history,"広場","加工",row)
    subject = only(see!(LW.PeerTracker(),glance("ナツ");identify=true))
    @test LW.record_peer_encounter!(history,"広場","加工",subject)
    @test in_context(LW.peer_support(history,"広場","加工")).guess == "ナツ"
    @test in_context(LW.peer_support(history,"浜","加工")).guess === nothing
    @test in_context(LW.peer_support(history,"広場","休息")).guess === nothing
    @test !LW.record_peer_encounter!(history,"広場",nothing,subject)
    @test LW.peer_support(history,"広場","加工") == Dict("ナツ"=>1)
end

@testset "Nearness alone and bearing phase" begin
    trace, tracker = track_trace(crossing_frames(SWAP;requests=(true,false,false,false,false,false)))
    @test all(r->r.bins == 2 && r.guess != r.truth && r.status === :tracked,trace[11:12])
    @test tracker.scans == 2 && tracker.conflicts == 0
    sweep = crossing_sweep()
    @test all(r->r.correct+r.wrong+r.held == 2 && r.verified == 2,sweep)
    @test sum(r.wrong for r in sweep) > 0
    @test sum(r.held for r in sweep) > 0
end
