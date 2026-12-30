# Single-thread, no day loop, no files written. Redirect stdout to save the report.
using Statistics
include("peer_tracking_fixture.jl")

function benchmark_scene(path, depths, requests)
    world = crossing_world()
    samples = map(eachindex(path)) do step
        heads = crossing_frame!(world, path[step], depths[step])
        seen, sight = sight_frame(world,heads,requests[step],step*SAMPLE_US)
        @assert length(seen) == 2 && sight["coverage"] == "complete"
        (; heads, haru=world.positions[HARU], natsu=world.positions[NATSU],
           glances=seen, identify=requests[step])
    end
    world, samples
end

function replay!(scene, memory, mode, with_sight, repetitions)
    world, samples = scene
    tracker = LW.PeerTracker()
    frames = responses = provisional = 0
    for episode in 1:repetitions
        empty!(tracker.current) # first frame begins with no contact
        for sample in samples
            frames += 1
            now = frames*SAMPLE_US
            glances = if with_sight
                world.positions[HARU] = sample.haru
                world.positions[NATSU] = sample.natsu
                first(sight_frame(world, sample.heads, sample.identify, now))
            else
                sample.glances
            end
            if mode === :appearance_only
                for seen in glances
                    responses += LW.peer_identity_match(memory,seen).peer !== nothing
                    tracker.scans += 1
                    tracker.scanned_rows += length(memory)
                end
            else
                rows = LW.track_peers!(tracker,memory,glances,now;motion=MOTION,
                                        identify=sample.identify,full_scan=mode === :rescan)
                for row in rows
                    responses += LW.confirmed_peer(row) !== nothing
                    provisional += row.guess !== nothing && row.status !== :recognized
                end
            end
        end
    end
    (;frames, scans=tracker.scans, rows_read=tracker.scanned_rows, one_peer_checks=tracker.prediction_checks,
      responses, provisional, conflicts=tracker.conflicts)
end

function compare(scene, memory, with_sight; frames=12_000, rounds=6)
    modes = (:appearance_only, :rescan, :track)
    results = Dict(mode=>NamedTuple[] for mode in modes)
    for mode in modes
        replay!(scene, memory, mode, with_sight, 30)
    end
    # Verify all predictions and confirmations, not only the counters.
    fast, slow = LW.PeerTracker(), LW.PeerTracker()
    for (i,sample) in enumerate(last(scene))
        args = (memory, sample.glances, i*SAMPLE_US)
        left = LW.track_peers!(fast,args...;motion=MOTION,identify=sample.identify)
        right = LW.track_peers!(slow,args...;motion=MOTION,identify=sample.identify,full_scan=true)
        @assert left == right
    end
    GC.gc()
    for run in 1:rounds
        for mode in (isodd(run) ? modes : reverse(modes))
            trial = @timed replay!(scene, memory, mode, with_sight, frames ÷ length(last(scene)))
            work = trial.value
            @assert work.frames == frames
            push!(results[mode], (; us=trial.time*1e6/frames, bytes=trial.bytes/frames,
                                    gc_ms=trial.gctime*1000, work))
        end
    end
    map(modes) do mode
        trials = results[mode]
        @assert all(t->t.work == trials[1].work,trials)
        times = [r.us for r in trials]
        (;mode, with_sight, known=length(memory), episode_frames=length(last(scene)),
          median_us=median(times), range_us=extrema(times), us=times,
          bytes_per_frame=median([t.bytes for t in trials]),
          median_gc_ms=median([t.gc_ms for t in trials]), work=trials[1].work)
    end
end

function tracking_bench()
    crossing = benchmark_scene(SWAP, DEPTH, CHECK_IDENTITY)
    # Reference workload: two visible people, identify at both ends only.
    steady = benchmark_scene(fill(-30.,60),fill(1.7,60),[i in (1,60) for i in 1:60])
    larger_memory = copy(TRACK_MEMORY)
    for i in 1:29
        # Distinct decoys; none can be the two near frontal subjects.
        larger_memory["other$i"] = (i/30, .95, .05, .6, .1)
    end
    timings = Any[]
    for scene in (crossing,steady), with_sight in (false,true)
        append!(timings, compare(scene,TRACK_MEMORY,with_sight))
    end
    append!(timings,compare(steady,larger_memory,false))
    traces = [(;case,trace=first(track_trace(crossing_frames(path))))
              for (case,path) in ((:pass,PASS),(:tie,TIE),(:swap,SWAP))]
    println(JSON3.write((;julia=string(VERSION),cpu=Sys.CPU_NAME,threads=Threads.nthreads(),timings,traces,
                         sweep=crossing_sweep())))
end
tracking_bench()
