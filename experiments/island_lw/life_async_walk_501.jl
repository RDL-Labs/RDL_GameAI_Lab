# Windows-only independent-clock comparison. The regular LW runtime never
# includes the probe. Re-read the same trusted day-500 save before each arm.
include("life_async_501.jl")

function stride_checks()
    @testset "async walk forecast boundaries" begin
        ahead=(;forward=4.,side=0.,speed=.5,kind="home")
        @test LW.configured_stride_progress(ahead,.5)===nothing
        @test LW.configured_stride_progress(ahead,.1)=="shortfall"
        @test LW.configured_stride_progress(merge(ahead,(forward=1.25,)),.5)=="arrival"
        @test LW.configured_stride_progress(merge(ahead,(forward=0.,side=4.)),.5)=="shortfall"
        @test LW.configured_stride_progress(merge(ahead,(forward=.49,kind="ray")),.5)=="ray_end"
        stride=LW.configured_async_stride()
        stride.shifted_from=(0.,0.)
        stride.shifted_to=(0.,.5)
        projected=LW.configured_stride_accept!(stride,ahead,(0.,0.),90.,(0.,.5))
        @test projected.forward==4. && projected.side==.5
        @test LW.configured_stride_accept!(stride,merge(ahead,(kind="ray",)),(0.,0.),0.,(0.,.5))===nothing
        memory=LW.D("receipt"=>LW.D("now"=>2_000_000),"exploration_relations"=>LW.D(
            "pending"=>LW.D("now"=>2_000_000)))
        LW.configured_stride_gap!(stride,memory,1_000_000,2_000_000)
        @test LW.mb_prediction_outcome(memory,memory["receipt"],nothing,3_000_000)=="unknown"
        @test memory["exploration_relations"]["pending"]["now"]==1_000_000
        @test stride.shifted_from===stride.shifted_to===nothing
    end
end

function walk_summary(trial,replayed,actor)
    summary=lane_summary(trial,replayed,actor)
    stride=trial.strides[actor]
    @test stride.shifted_from===stride.shifted_to===nothing
    @test sum(values(stride.kinds))==stride.steps
    @test 0<=stride.gaps<=min(summary.late,stride.steps)
    @test stride.steps<=get(summary.actions,"walk",0)
    @test stride.steps==0 || (trial.continue_walk && stride.travel>0 && stride.gaps>0)
    @test stride.travel<=stride.steps*LW.RDLBody.BODY_ACTION.walk_distance
    merge(summary,(;continued=stride.steps,continued_distance=stride.travel,
        by_source=stride.kinds,stop_reasons=stride.stops,shifted=stride.gaps))
end

function test_walk_clocks(dir,normal_dir,output)
    archive=joinpath(dir,"joined-500.jls")
    input_path=joinpath(dir,"input.json")
    hash_file(file)=bytes2hex(open(sha256,file))
    @assert map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
    @assert hash_file(joinpath(normal_dir,"input.json"))==ASYNC_INPUT_HASHES[2]
    input=JSON3.read(read(input_path,String))
    BLAS.set_num_threads(1)
    header=(;day=501,hashes=ASYNC_INPUT_HASHES,julia=string(VERSION),seed=input.config.seed,
        actor_cpus,world_cpu=WORLD_CPU,threads=Threads.nthreads(),gc=Threads.ngcthreads(),
        blas=BLAS.get_num_threads(),deer=false,period_ms=PACED_NS/1e6,limits=LW.ASYNC_WALK_LIMITS)
    println(header)
    @assert Threads.ngcthreads()==1 && BLAS.get_num_threads()==1
    run_clock_mode(archive,input,:joined;warmup=true)
    run_clock_mode(archive,input,:uncapped;warmup=true,continue_walk=true)
    rows=NamedTuple[]
    for (mode,continue_walk) in ((:uncapped,false),(:uncapped,true),(:paced,true),(:paced,false))
        trial,replayed=run_clock_mode(archive,input,mode;continue_walk)
        @test trial.mixed_ticks>0
        @test replayed.completed.island.day==501 && length(replayed.trace)==DAY
        @test trial.mode==mode && trial.continue_walk==continue_walk
        @test replayed.daily.ground+replayed.daily.removed+sum(m["picked"] for m in values(replayed.daily.people))==1
        people=Dict(a=>walk_summary(trial,replayed,a) for a in LW.IDS)
        @test !continue_walk || sum(p.continued for p in values(people))>0
        timing=replayed.row
        row=(;mode,continue_walk,day_s=timing.day501_s,from_orientation_s=timing.from_orientation_s,
            total_s=timing.total_s,gc_s=timing.gc_s,compile_s=timing.compile_s,bytes=timing.bytes,
            pacing_sleep_s=trial.pace_ns/1e9,closing_wait_s=trial.boundary_wait_ns/1e9,
            events=replayed.events,mixed=trial.mixed_ticks,people,
            ground=replayed.daily.ground,removed=replayed.daily.removed)
        println((;mode,continue_walk,day_s=row.day_s,mixed=row.mixed))
        for a in LW.IDS
            println(a," ",people[a].actions," outside=",people[a].outside," continued=",people[a].continued,
                " ",people[a].by_source)
        end
        flush(stdout)
        life_write(output*"."*string(mode)*"."*string(continue_walk)*".json",row)
        push!(rows,row)
        replayed=nothing
    end
    @test map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
    (;header...,rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_async_walk_501.jl FIRST5_DIR REFERENCE_DIR NEW_REPORT")
    ispath(ARGS[3]) && error("choose a new report")
    let report
        @testset "501 thinking while walking" begin
            stride_checks()
            report=test_walk_clocks(ARGS...)
        end
        life_write(ARGS[3],report)
    end
end
