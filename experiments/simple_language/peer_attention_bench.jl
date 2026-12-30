# Redirect stdout to save the report. One observer, measured in frames of two peers.
using Statistics
include("peer_attention_fixture.jl")

function attention_scene()
    world = crossing_world()
    samples = map(eachindex(SWAP)) do step
        heads = crossing_frame!(world,SWAP[step],DEPTH[step])
        (;heads,haru=world.positions[HARU],natsu=world.positions[NATSU])
    end
    world,samples
end

function attention_replay!(scene, mode, episodes)
    world,samples = scene
    tracker = LW.PeerTracker()
    focus = mode === :fixed ? nothing : LW.configured_peer_contact(TRACK_MEMORY)
    frames = confirmed = 0
    for episode in 1:episodes
        empty!(tracker.current)
        if mode === :new_task && episode > 1
            focus = LW.configured_peer_contact(TRACK_MEMORY)
        end
        for (step,sample) in pairs(samples)
            frames += 1
            now = frames*SAMPLE_US
            world.positions[HARU] = sample.haru
            world.positions[NATSU] = sample.natsu
            rows = if mode === :fixed
                identify = CHECK_IDENTITY[step]
                glances, sight = sight_frame(world,sample.heads,identify,now)
                LW.track_peers!(tracker,TRACK_MEMORY,glances,now;motion=MOTION,identify,
                                complete=sight["coverage"] == "complete")
            else
                first(attend_frame!(tracker,focus,world,sample.heads,now))
            end
            for row in rows
                confirmed += LW.confirmed_peer(row) !== nothing
            end
        end
    end
    (;frames,confirmed,conflicts=tracker.conflicts,identity_scans=tracker.scans)
end

function attention_benchmark(;episodes=2000,rounds=6)
    scene = attention_scene()
    modes = (:fixed,:ongoing,:new_task)
    measurements = Dict(mode=>NamedTuple[] for mode in modes)
    for mode in modes
        attention_replay!(scene,mode,30)
    end
    for round in 1:rounds
        for mode in circshift(collect(modes),round-1)
            measured = @timed attention_replay!(scene,mode,episodes)
            counts = measured.value
            @assert counts.confirmed == 4episodes && counts.conflicts == 2episodes
            push!(measurements[mode],(;round,counts...,
                us=1e6*measured.time/counts.frames,bytes=measured.bytes/counts.frames,
                gc_s=measured.gctime))
        end
    end
    Dict(mode=>(;median_us=median(r.us for r in rows),median_bytes=median(r.bytes for r in rows),
                 low_us=minimum(r.us for r in rows),high_us=maximum(r.us for r in rows),rows)
         for (mode,rows) in measurements)
end

function attention_report()
    fixed_trace, fixed_tracker = track_trace(crossing_frames(SWAP))
    no_task = attention_trace(SWAP;focus=nothing)
    costly = attention_trace(SWAP;focus=LW.configured_peer_contact(TRACK_MEMORY;cost=0.25))
    (;julia=string(VERSION),threads=Threads.nthreads(),contact=LW.PEER_CONTACT_PROBE,
      motion=MOTION,bearings=SWAP,depths=DEPTH,sample_us=SAMPLE_US,
      fixed=(;trace=fixed_trace,scans=fixed_tracker.scans),
      automatic=attention_trace(SWAP),sweep=attention_sweep(),
      earlier=attention_trace(SWAP;depths=(1.7,3.,5.,1.7,3.,3.)),
      hidden=attention_trace(SWAP;depths=ntuple(_->1.7,6)),
      no_task_inspections=no_task.inspections,cost_tie_inspections=costly.inspections,
      benchmark=attention_benchmark())
end
println(JSON3.write(attention_report()))
