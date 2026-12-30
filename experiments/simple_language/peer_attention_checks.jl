using Test
include("peer_attention_fixture.jl")

@testset "Self-directed attention on the same LW crossings" begin
    for path in (PASS,TIE,SWAP)
        fixed, tracker = track_trace(crossing_frames(path))
        observed = attention_trace(path)
        @test observed == attention_trace(path;swap_ids=true)
        @test observed == attention_trace(path;reverse_order=true)
        @test observed.inspections == observed.scans == 4
        @test tracker.scans == 6
        @test observed.conflicts == tracker.conflicts
        @test [r.guess for r in observed.trace] == [r.guess for r in fixed]
        @test [r.confirmed for r in observed.trace] == [r.confirmed for r in fixed]
        @test all(r->r.confirmed === nothing || r.confirmed == r.truth,observed.trace)
        @test all(r->r.reason === :no_split && r.bins == 2 && iszero(r.H),observed.trace[3:10])
        @test all(r->r.rho === :fine && r.confirmed == r.truth,observed.trace[[1,2,11,12]])
    end
    crossed = attention_trace(SWAP)
    @test all(r->r.guess !== nothing && r.guess != r.truth && r.confirmed === nothing,crossed.trace[7:10])
    @test all(r->r.H ≈ 1/5,crossed.trace[11:12])
    sweep = attention_sweep()
    @test [r.yaw for r in sweep if r.wrong == 2] == [-1,0,1]
    @test count(r->r.held == 2,sweep) == 12
    @test all(r->r.verified == 2 && r.inspections == 4,sweep)
end

@testset "The same bearings with different opportunities to see" begin
    # Change only the depth at the crossing. Inspect while the mix-up
    # is happening, instead of relying on the original sixth observation.
    earlier = attention_trace(SWAP;depths=(1.7,3.,5.,1.7,3.,3.))
    @test [r.step for r in earlier.trace if r.rho === :fine] == [1,1,4,4]
    @test all(r->r.confirmed == r.truth && r.H ≈ 1/5,earlier.trace[7:8])
    @test all(r->r.guess == r.truth,earlier.trace)
    # At constant near range both quantized bearings and both coarse
    # appearances stay constant throughout. A hidden swap remains possible.
    hidden = attention_trace(SWAP;depths=ntuple(_->1.7,6))
    @test hidden.inspections == 2
    @test all(r->r.reason === :unchanged && r.confirmed === nothing,hidden.trace[3:12])
    @test all(r->r.guess !== nothing && r.guess != r.truth,hidden.trace[11:12])
end

function sample_peer(name;memory=TRACK_MEMORY,rho=:coarse,distance=1.7,angle=0.)
    patch = LW.peer_identity_patch(memory[name],distance,angle,String(rho))
    LW.PeerGlance(0.,distance,distance,patch.features,patch.bins)
end
never_refine(j,rho) = error("unexpected second look")
function examine!(tracker,focus,glances,refine=never_refine;kwargs...)
    LW.attend_peers!(tracker,focus,glances,tracker.last_us+SAMPLE_US,refine;motion=MOTION,kwargs...)
end

@testset "Only an informative, relevant and affordable look" begin
    for focus in (nothing,LW.configured_peer_contact(TRACK_MEMORY;target="フユ"),
                  LW.configured_peer_contact(TRACK_MEMORY;loss=0.1),
                  LW.configured_peer_contact(TRACK_MEMORY;cost=0.25))
        control = attention_trace(SWAP;focus)
        @test control.inspections == control.scans == 0
        @test all(r->r.guess === nothing,control.trace)
    end
    @test_throws ArgumentError LW.configured_peer_contact(TRACK_MEMORY;target="unknown")
    @test_throws ArgumentError LW.configured_peer_contact(TRACK_MEMORY;cost=-1.)
    focus = LW.configured_peer_contact(TRACK_MEMORY)
    for (glance,reason) in ((sample_peer("ハル";angle=180.),:insufficient_view),
                            (sample_peer("ハル";angle=90.),:no_split),
                            (sample_peer("ハル";distance=3.),:no_split),
                            (sample_peer("フユ"),:other))
        row = only(examine!(LW.PeerTracker(),focus,[glance]))
        @test only(focus.decisions).reason === reason
        @test LW.confirmed_peer(row) === nothing
    end
    unique_focus = LW.configured_peer_contact(TRACK_MEMORY;target="フユ")
    row = only(examine!(LW.PeerTracker(),unique_focus,[sample_peer("フユ")]))
    @test only(unique_focus.decisions).reason === :already_distinct
    @test LW.confirmed_peer(row) == "フユ"

    # Mixed visual field. Only the second anonymous slot needs refining.
    requests = Int[]
    mixed = examine!(LW.PeerTracker(),LW.configured_peer_contact(TRACK_MEMORY),
                     [sample_peer("フユ"),sample_peer("ナツ")],
                     (j,rho)->begin
                         push!(requests,j)
                         sample_peer("ナツ";rho)
                     end)
    @test requests == [2]
    @test LW.confirmed_peer.(mixed) == [nothing,"ナツ"]

    memory = copy(TRACK_MEMORY)
    memory["ナツ"] = (.76,.2,.7,.3,.8)
    middle = LW.configured_peer_contact(memory)
    memory["ナツ"] = memory["ハル"] # Updating memory needs a new task snapshot.
    row = only(examine!(LW.PeerTracker(),middle,[sample_peer("ハル")],
                        (j,rho)->sample_peer("ハル";rho)))
    @test only(middle.decisions).rho === :medium
    @test row.glance.bins == 4 && LW.confirmed_peer(row) == "ハル"
    identical = LW.configured_peer_contact(memory)
    @test only(examine!(LW.PeerTracker(),identical,[sample_peer("ハル")])).guess === nothing
    @test only(identical.decisions).reason === :no_split
    @test_throws ErrorException examine!(LW.PeerTracker(),focus,[sample_peer("ハル")],
                                         (j,rho)->sample_peer("フユ";rho))
    unknown = copy(TRACK_MEMORY)
    unknown["他人"] = (.9,.2,.7,.3,.8)
    tracker = LW.PeerTracker()
    task = LW.configured_peer_contact(TRACK_MEMORY)
    coarse = [sample_peer("他人";memory=unknown)]
    row = only(examine!(tracker,task,coarse,(j,rho)->sample_peer("他人";memory=unknown,rho)))
    @test row.status === :unknown
    @test only(examine!(tracker,task,coarse)).guess === nothing
    @test only(examine!(tracker,task,coarse)).guess === nothing
    @test tracker.scans == 1
end

@testset "Task onset, continuity and recovery" begin
    tracker = LW.PeerTracker()
    focus = LW.configured_peer_contact(TRACK_MEMORY)
    looks = Tuple{Int,Symbol}[]
    function refine(j,rho)
        push!(looks,(j,rho))
        sample_peer("ハル";rho)
    end
    coarse = [sample_peer("ハル")]
    LW.track_peers!(tracker,TRACK_MEMORY,coarse,SAMPLE_US;motion=MOTION)
    @test LW.confirmed_peer(only(examine!(tracker,focus,coarse,refine))) == "ハル"
    @test looks == [(1,:fine)]
    for _ in 1:5
        row = only(examine!(tracker,focus,coarse))
        @test row.status === :tracked && LW.confirmed_peer(row) === nothing
        @test only(focus.decisions).reason === :unchanged
    end
    @test tracker.scans == 1
    @test isempty(examine!(tracker,focus,coarse;complete=false))
    @test LW.confirmed_peer(only(examine!(tracker,focus,coarse,refine))) == "ハル"
    @test LW.confirmed_peer(only(examine!(tracker,focus,coarse,refine;continuous=false))) == "ハル"
    @test isempty(examine!(tracker,focus,LW.PeerGlance[]))
    @test LW.confirmed_peer(only(examine!(tracker,focus,coarse,refine))) == "ハル"
    @test length(looks) == tracker.scans == 4
    @test_throws ErrorException LW.attend_peers!(tracker,focus,coarse,tracker.last_us,refine;motion=MOTION)
end
