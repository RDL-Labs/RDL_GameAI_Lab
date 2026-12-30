include("../../src/lw/LW.jl")
using JSON3
Base.include(LW, joinpath(@__DIR__, "../../src/lw/perception/peer_tracking.jl"))
Base.include(LW, joinpath(@__DIR__, "../../src/lw/configured_paths/peer_tracking_probe.jl"))

const OBSERVER, HARU, NATSU = LW.IDS[1:3]
const MOTION = LW.PEER_TRACKING_PROBE
const SAMPLE_US = 1_000_000
const ROSTER = JSON3.read(read(joinpath(@__DIR__, "../trade_living/identity_input.json"), String)).scene.peer_identity_roster
const TRACK_MEMORY = LW.configured_peer_tracking_memory(OBSERVER, ROSTER)
const SWAP = (-21., -15., -9., 9., 15., 21.)
const PASS = (-75., -45., -15., 15., 45., 75.)
const TIE = (-45., -30., -15., 0., 15., 30.)
const DEPTH = (1.7, 3., 5., 5., 3., 1.7)
const CHECK_IDENTITY = (true, false, false, false, true, true)

function crossing_world()
    world = LW.world(true)
    empty!(world.obstacles)
    world.positions[OBSERVER] = (0., 0.)
    world
end

# The two trajectories have different depths, even when they share a bearing.
# Only the scoring fixture knows whose position or stored name this is.
function crossing_frame!(world, bearing, depth; swap_ids=false, observer_yaw=0.)
    left, right = swap_ids ? (NATSU, HARU) : (HARU, NATSU)
    heads = Dict(OBSERVER=>observer_yaw, left=>bearing+180., right=>180. - bearing)
    world.positions[left] = (depth*sind(bearing), depth*cosd(bearing))
    world.positions[right] = (-(depth+.25)*sind(bearing), (depth+.25)*cosd(bearing))
    heads
end

function sight_frame(world, heads, identify, now; roster=ROSTER, activities=nothing)
    sight = LW.social_sight(world, OBSERVER, heads[OBSERVER], now; illumination=1.,activities)
    rho = LW.configured_peer_tracking_rho(identify)
    glances = LW.PeerGlance[LW.peer_glance(row, world.positions, OBSERVER, heads, roster, rho)
                            for row in sight["peers"]]
    glances, sight
end

function crossing_roster(swap_ids)
    # Preserve every remembered profile, even when that person is offstage.
    Dict(key=>ROSTER[swap_ids && key==HARU ? NATSU : swap_ids && key==NATSU ? HARU : key]
         for key in String.(keys(ROSTER)))
end

function crossing_frames(path; swap_ids=false, observer_yaw=0., requests=CHECK_IDENTITY)
    world = crossing_world()
    roster = crossing_roster(swap_ids)
    map(eachindex(path)) do step
        identify = requests[step]
        heads = crossing_frame!(world, path[step], DEPTH[step]; swap_ids, observer_yaw)
        glances, sight = sight_frame(world, heads, identify, step*SAMPLE_US; roster)
        @assert sight["coverage"] == "complete" && length(glances) == 2
        labels = [String(roster[row["ref"]]["name"]) for row in sight["peers"]]
        (; glances, identify, labels)
    end
end

# Vary the observer's view within one 15-degree bin. Each row counts two
# observations of the same pair, not two independent groups of villagers.
function crossing_sweep()
    map(-7:7) do yaw
        trace, _ = track_trace(crossing_frames(SWAP; observer_yaw=Float64(yaw)))
        after = trace[7:8]
        (;yaw, correct=count(r->r.guess == r.truth,after),
          wrong=count(r->r.guess !== nothing && r.guess != r.truth,after),
          held=count(r->r.guess === nothing,after),
          verified=count(r->r.confirmed == r.truth, trace[11:12]))
    end
end

function track_trace(frames; reverse_order=false, full_scan=false, memory=TRACK_MEMORY)
    tracker = LW.PeerTracker()
    trace = NamedTuple[]
    for (step, frame) in enumerate(frames)
        order = reverse_order && iseven(step) ? [2,1] : [1,2]
        rows = LW.track_peers!(tracker, memory, frame.glances[order], step*SAMPLE_US;
                               motion=MOTION, identify=frame.identify, full_scan)
        for (i, row) in enumerate(rows)
            push!(trace, (step=step, truth=frame.labels[order[i]], heading=row.glance.heading,
                          bins=row.glance.bins, identify=frame.identify, guess=row.guess,
                          confirmed=LW.confirmed_peer(row), status=row.status, rejected_H=row.rejected_H))
        end
    end
    sort!(trace; by=r->(r.step,r.truth)), tracker
end
