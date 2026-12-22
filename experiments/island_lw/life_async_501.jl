include("life_async_actors.jl")

function lane_summary(trial,replayed,actor)
    lane=trial.lanes[actor]
    delays=sort(lane.delays)
    person=replayed.daily.people[actor]
    actions=person["actions"]
    @test !inflight(lane) && !isready(lane.outbox)
    @test sum(values(actions))==DAY
    stride=trial.strides[actor]
    @test sum(delays)==lane.waits==get(actions,"thinking_wait",0)+stride.steps
    @test all(>=(0),delays)
    @test length(delays)+lane.waits<=DAY
    @test trial.mode!=:joined || lane.waits==0
    (;actions,decisions=length(delays),late=count(>(0),delays),
        delay_p95=delays[cld(95length(delays),100)],longest=last(delays),
        work_s=lane.work_ns/1e9,outside=person["outside_s"],food_walk=person["food_walk_s"],
        food_trips=person["food_trips"],food_returns=person["food_returns"],
        picked=person["picked"],carried_back=person["carried_back"],end_position=person["end_position"],
        end_distance=person["end_distance"],body=person["body"])
end

function run_clock_mode(archive,input,mode;warmup=false,continue_walk=false)
    println("Starting ",mode," warmup=",warmup," continue_walk=",continue_walk)
    flush(stdout)
    with_actor_clock(mode;continue_walk) do trial
        Base.cumulative_compile_timing(true)
        try
            replayed=pipeline_replay(archive,input,WORLD_CPU,nothing;warmup)
            warmup && return nothing
            (trial,replayed)
        finally
            Base.cumulative_compile_timing(false)
        end
    end
end

function test_clocks(dir,normal_dir,output)
    archive=joinpath(dir,"joined-500.jls")
    input_path=joinpath(dir,"input.json")
    hash_file(file)=bytes2hex(open(sha256,file))
    @assert map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
    @assert hash_file(joinpath(normal_dir,"input.json"))==ASYNC_INPUT_HASHES[2]
    input=JSON3.read(read(input_path,String))
    original=JSON3.read(read(joinpath(normal_dir,"day-501.json"),String),Dict{String,Any})
    BLAS.set_num_threads(1)
    header=(;day=501,hashes=ASYNC_INPUT_HASHES,julia=string(VERSION),seed=input.config.seed,
        actor_cpus,world_cpu=WORLD_CPU,threads=Threads.nthreads(),gc=Threads.ngcthreads(),
        blas=BLAS.get_num_threads(),deer=false,period_ms=PACED_NS/1e6)
    println(header)
    @assert Threads.ngcthreads()==1 && BLAS.get_num_threads()==1
    run_clock_mode(archive,input,:joined;warmup=true)
    rows=NamedTuple[]
    reference=nothing
    for mode in (:joined,:uncapped,:paced)
        trial,replayed=run_clock_mode(archive,input,mode)
        if mode==:joined
            actual=JSON3.read(JSON3.write(replayed.daily),Dict{String,Any})
            for (key,item) in actual
                key=="elapsed_s" && continue
                @test isequal(item,original[key])
            end
            @test replayed.events==34146
            reference=replayed.trace
        else
            @test trial.mixed_ticks>0
        end
        @test replayed.completed.island.day==501
        @test length(replayed.trace)==DAY
        @test trial.mode==mode
        @test replayed.daily.ground+replayed.daily.removed+sum(m["picked"] for m in values(replayed.daily.people))==1
        people=Dict(a=>lane_summary(trial,replayed,a) for a in LW.IDS)
        changed=Dict(a=>count(t->!isequal(reference[t][i],replayed.trace[t][i]),1:DAY) for (i,a) in pairs(LW.IDS))
        timing=replayed.row
        row=(;mode,day_s=timing.day501_s,from_orientation_s=timing.from_orientation_s,
            total_s=timing.total_s,gc_s=timing.gc_s,compile_s=timing.compile_s,bytes=timing.bytes,
            pacing_sleep_s=trial.pace_ns/1e9,closing_wait_s=trial.boundary_wait_ns/1e9,
            events=replayed.events,mixed=trial.mixed_ticks,changed,people,
            ground=replayed.daily.ground,removed=replayed.daily.removed)
        println((;mode,day_s=row.day_s,pacing_sleep_s=row.pacing_sleep_s,mixed=row.mixed,changed))
        for a in LW.IDS
            println(a," ",people[a].actions," outside=",people[a].outside," decisions=",people[a].decisions)
        end
        flush(stdout)
        life_write(output*"."*string(mode)*".json",row)
        push!(rows,row)
        replayed=nothing
    end
    @test map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
    (;header...,rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_async_501.jl FIRST5_DIR REFERENCE_DIR NEW_REPORT")
    ispath(ARGS[3]) && error("choose a new report")
    let report
        @testset "501 independent actor clocks" begin
            report=test_clocks(ARGS...)
        end
        life_write(ARGS[3],report)
    end
end
