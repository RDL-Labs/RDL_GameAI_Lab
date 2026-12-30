using Test, SHA
include("replay.jl")

# Balance all six orders twice. Repeats amortize timing overhead; the
# statistical unit is one batch, never a new decision or an independent seed.
const ORDERS=((1,2,3),(3,2,1),(2,3,1),(1,3,2),(3,1,2),(2,1,3))
const MODES=(:always,:deferred,:needed)
const RUNS=(cycles=2,full=16,opening=160)

function replay_batch!(actions,frames,rules,mode,reps)
    checks=0
    for _ in 1:reps
        calls=return_pass!(actions,frames,rules,mode)
        checks+=calls.estimates
    end
    checks
end

function measure_replay(frames,rules,passes,reps)
    actions=Vector{Symbol}(undef,length(frames))
    measurements=NamedTuple[]
    for mode in MODES
        replay_batch!(actions,frames,rules,mode,2)
    end
    GC.gc()
    for _ in 1:RUNS.cycles, order in ORDERS, i in order
        run=@timed replay_batch!(actions,frames,rules,MODES[i],reps)
        @assert run.value==reps*passes[i].calls.estimates && actions==passes[i].actions
        push!(measurements,(mode=MODES[i],ms=1000run.time/reps,bytes=run.bytes/reps,
                            gc_ms=1000run.gctime/reps,compile_s=run.compile_time))
    end
    stats=map(MODES) do mode
        rows=filter(r->r.mode===mode,measurements)
        ms=getproperty.(rows,:ms)
        (;mode,ms=median(ms),range_ms=extrema(ms),bytes=median(getproperty.(rows,:bytes)),
          gc_ms=median(getproperty.(rows,:gc_ms)),compile_s=sum(r->r.compile_s,rows))
    end
    (;reps,stats,measurements)
end

function compare_replay(frames,reference,rules,reps)
    passes=map(mode->record_pass(frames,rules,mode),MODES)
    eager,deferred,needed=passes
    immediate=f->f.front<=rules.walk
    decisions=map(eachindex(frames)) do i
        f=frames[i]
        (;f.sec,f.front,pixels=length(f.pixels),dense=reference[f.sec],
          always=eager.actions[i],deferred=deferred.actions[i],needed=needed.actions[i])
    end
    @testset "One decision per observation, n=$(length(frames))" begin
        @test all(f->0<=f.front<=f.reach && f.reach>TEST.goal,frames)
        @test eager.calls.inspections==deferred.calls.inspections==count(f->f.front<=TEST.goal,frames)
        @test eager.calls.estimates==deferred.calls.estimates
        @test needed.calls.inspections==count(immediate,frames)
        @test needed.calls.estimates==(length(TEST.modes)+2)*needed.calls.comparisons
        @test deferred.actions==needed.actions && deferred.trace==needed.trace
        @test all(d->d.front>rules.walk ? d.needed==:walk : d.needed==d.always,decisions)
        @test filter(row->only(d.front for d in decisions if d.sec==row.sec)<=rules.walk,eager.trace)==needed.trace
        for p in passes
            @test p.calls.comparisons==length(p.trace)
            @test sum(values(p.counts))==length(frames)
            @test all(r->r.draws==1 && isapprox(sum(r.probs),1),p.trace)
        end
    end
    timing=measure_replay(frames,rules,passes,reps)
    for (p,s) in zip(passes,timing.stats)
        println(length(frames)," ",p.mode," ",p.calls," ",p.counts)
        println(s)
    end
    misses=[d.sec for d in decisions if d.front>rules.walk>=d.dense]
    inspected_pixels=(always=sum(d->d.front<=TEST.goal ? d.pixels : 0,decisions),
                      needed=sum(d->d.front<=rules.walk ? d.pixels : 0,decisions))
    (;decisions,passes,misses,inspected_pixels,timing)
end

function main()
    dir=length(ARGS)>0 ? ARGS[1] : normpath(joinpath(@__DIR__,"../../../outputs/log-b5"))
    raw=joinpath(dir,"return.json")
    frames=return_frames(raw)
    audit=joinpath(dir,"return-dense.json")
    reference=Dict(s.sec=>s.reference for s in JSON3.read(read(audit,String)))
    rules=configured_passage_motion(BODY_ACTION)
    seconds=getproperty.(frames,:sec)
    @assert length(seconds)==47 && issorted(seconds) && allunique(seconds)
    @assert length(reference)==length(seconds) && all(t->haskey(reference,t),seconds)
    @assert seconds[1:7]==collect(2:8)
    @assert Threads.nthreads()==1
    println("B return | 128x64 | straight walk | entry=1 | goal=",TEST.goal,
            " | seed=",TEST.seed,"+sec | no learning, no other interruptions | ",rules)
    println("Modes ",MODES," batches ",RUNS,". No rendering, file I/O, trace recording or JIT warmup in timings.")
    five=only(f for f in frames if f.sec==5)
    @test five.pixels==return_frames_for_b5()
    all_straight=compare_replay(frames,reference,rules,RUNS.full)
    opening=compare_replay(frames[1:7],reference,rules,RUNS.opening)
    conditions=(;julia=string(VERSION),threads=Threads.nthreads(),cpu=Sys.CPU_NAME,
        rules,TEST.goal,TEST.seed,batches=RUNS,sha256=bytes2hex(sha256(read(raw))),
        reference_sha256=bytes2hex(sha256(read(audit))))
    write(joinpath(dir,"replay.json"),JSON3.write((;conditions,all_straight,opening))*"\n")
end

function return_frames_for_b5()
    sample=JSON3.read(read(joinpath(@__DIR__,"b5.json"),String))
    NTuple{5,Float64}[Tuple(p) for p in sample.pixels]
end

main()
