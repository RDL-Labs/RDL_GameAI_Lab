# Local experiment, no deer. Tomorrow's grass can be forecast only while
# nobody eats or edits today's meadow. People do harvest acorns and fruit.
include("life_district_field_cost.jl")
include("life_ground_compare.jl")
using LinearAlgebra

mutable struct NextMeadow{V}
    vegetation::V
    grown::Float64
    decayed::Float64
    exposed::NTuple{3,Float64}
end

# Take the snapshot on the human thread. Even finish_pasture_day! writes
# vegetation.cells in place. Share only constant terrain, land and capacity.
function start_meadow(ground,cpu)
    source=ground.vegetation
    vegetation=Deer.IslandVegetation(source.map,source.land,source.capacity,
        copy(source.cells),copy(source.rng),source.day,deepcopy(source.clouds))
    preview=NextMeadow(vegetation,ground.grown,ground.decayed,ground.exposed)
    grass=copy(ground.world.grass)
    Threads.@spawn :default on_test_cpu(cpu) do
        @assert Threads.threadpool()==:default
        started=time_ns()
        thread_cpu=field_cpu_seconds()
        sky=Deer.advance_island_meadow!(preview,grass,vegetation.day+1)
        cpu_s=field_cpu_seconds()-thread_cpu
        finished=time_ns()
        @assert test_cpu()==cpu
        (;preview,grass,sky,cpu,thread=Threads.threadid(),started,finished,cpu_s)
    end
end

# The future is installed only at next dawn. Preserve existing array aliases.
# No new sky draw. Age actual acorn lots only after end-of-day reconciliation.
function install_meadow!(ground,decay,forecast)
    (;preview,grass,sky)=forecast
    today=ground.vegetation
    tomorrow=preview.vegetation
    @assert today.map===tomorrow.map && today.day==ground.acorns.day==tomorrow.day-1
    copyto!(today.cells,tomorrow.cells)
    copyto!(ground.world.grass,grass)
    copy!(today.rng,tomorrow.rng)
    today.clouds=tomorrow.clouds
    today.day=tomorrow.day
    ground.grown=ground.world.grown=preview.grown
    ground.decayed=preview.decayed
    ground.exposed=preview.exposed
    Deer.age_acorns!(ground.acorns,decay,today,sky)
end

# Time from a fresh day-500 reload through completion of the environment
# needed for day 502. Do not save the intermediate state as a day-501 archive.
function pipeline_replay(archive,input,human_cpu,worker_cpu;warmup=false)
    @assert (worker_cpu===nothing || Threads.threadpool()==:interactive) && test_cpu()==human_cpu
    joined=deserialize(archive)
    @assert !joined.island.deer_enabled && joined.island.day==500
    @assert LW.island_life_check_resume(joined,input,Deer)==5
    saved=joined.saved
    ground=Deer.ground_forage(saved.model.forage)
    @assert saved.acorn_decay!==nothing
    base_events=length(joined.state[:events])
    metrics=Dict(a=>life_day_metrics() for a in LW.IDS)
    trace=Any[]
    sizehint!(trace,DAY)
    task=Ref{Union{Nothing,Task}}(nothing)
    start_people=Ref(UInt64(0))
    launched=Ref(UInt64(0))
    function progress(phase,us)
        phase=="orientation" || return
        @assert iszero(start_people[]) && ground.vegetation.day==501
        start_people[]=time_ns()
        if worker_cpu!==nothing
            task[]=start_meadow(ground,worker_cpu)
        end
        launched[]=time_ns()
    end
    function observe_tick(stamp,w,previous,receipts,activity,cargo)
        life_measure!(metrics,joined.trips,stamp,w,previous,receipts,activity,cargo)
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if length(trace)%4320==0
            println("501: ",length(trace),"/",DAY," on CPU ",test_cpu())
            flush(stdout)
        end
        if warmup && length(trace)==240
            throw(FieldStop())
        end
    end
    GC.gc()
    gc_start=Base.gc_num()
    cpu_start=field_cpu_seconds()
    compile_start=first(Base.cumulative_compile_time_ns())
    started=time_ns()
    finished=try
        LW.island_life_continue!(joined,input;ecology=Deer,progress,observe_tick)
    catch err
        task[]===nothing || wait(task[])
        warmup && err isa FieldStop || rethrow()
        # Exercise installation on this disposable warm-up copy as well.
        if task[]===nothing
            Deer.prepare_forage_day!(ground,502;acorn_decay=saved.acorn_decay)
        else
            install_meadow!(ground,saved.acorn_decay,fetch(task[]))
        end
        return nothing
    end
    day_end=time_ns()
    forecast=task[]===nothing ? nothing : fetch(task[])
    merged=time_ns()
    @assert finished.island.day==501 && saved.run.elapsed==501 && length(trace)==DAY
    @test (forecast===nothing)==(worker_cpu===nothing)
    # life_row audits the live lots against the closing ledger. Do this
    # before either path ages the lots, and time reporting separately.
    completed=merge(finished,(scene_sha=joined.scene_sha,trips=joined.trips))
    daily=life_row(completed,metrics,joined.trips,joined.local_food,0.)
    dawn_start=time_ns()
    if forecast===nothing
        Deer.prepare_forage_day!(ground,502;acorn_decay=saved.acorn_decay)
    else
        install_meadow!(ground,saved.acorn_decay,forecast)
    end
    stopped=time_ns()
    compile_s=(first(Base.cumulative_compile_time_ns())-compile_start)/1e9
    cpu_s=field_cpu_seconds()-cpu_start
    gc=Base.GC_Diff(Base.gc_num(),gc_start)
    @test test_cpu()==human_cpu
    @test ground.vegetation.day==ground.acorns.day==502
    @test finished.island.tick==501*DAY
    @test forecast===nothing || (forecast.thread!=Threads.threadid() && forecast.started<day_end)
    seconds(a,b)=(b-a)/1e9
    row=(;mode=forecast===nothing ? "serial" : "ahead",human_cpu,worker_cpu,
        total_s=seconds(started,stopped),day501_s=seconds(started,day_end),
        to_orientation_s=seconds(started,start_people[]),start_worker_s=seconds(start_people[],launched[]),
        from_orientation_s=seconds(start_people[],day_end),wait_s=seconds(day_end,merged),
        report_s=seconds(merged,dawn_start),dawn502_s=seconds(dawn_start,stopped),
        human_thread_cpu_s=cpu_s,compile_s,
        worker_s=forecast===nothing ? 0. : seconds(forecast.started,forecast.finished),
        overlap_s=forecast===nothing ? 0. : seconds(forecast.started,min(forecast.finished,day_end)),
        worker_cpu_s=forecast===nothing ? 0. : forecast.cpu_s,gc_s=gc.total_time/1e9,bytes=gc.allocd)
    balance=Deer.acorn_balance(ground.acorns;picked=finished.island.acorns.picked)
    # Keep island arrays out of the next timed GC root set. Hash the large
    # isbits arrays only after the timer stops.
    vegetation=ground.vegetation
    world=(;grass=bytes2hex(sha256(reinterpret(UInt8,ground.world.grass))),
        vegetation=bytes2hex(sha256(reinterpret(UInt8,vegetation.cells))),
        growth=(ground.grown,ground.decayed,ground.exposed,ground.remaining,ground.world.grown),
        weather_rng=vegetation.rng,clouds=state_digest(vegetation.clouds),
        acorns=state_digest(saved.acorn_decay),
        stock=Dict(k=>p.remaining for (k,p) in ground.acorns.patches),
        herd_rng=saved.run.trial.island_run.herd.rng)
    (;row,completed=merge(completed,(saved=nothing,)),daily,trace,balance,world,
        cells=length(vegetation.cells),events=length(finished.state[:events])-base_events)
end

function check_pipeline_pair(reference,trial)
    @test isequal(reference.trace,trial.trace)
    @test isequal(reference.daily,trial.daily)
    @test isequal(reference.balance,trial.balance)
    a,b=reference.completed,trial.completed
    check_human_ground_save(a,b,501)
    @test a.island==b.island
    for key in keys(reference.world)
        @test isequal(reference.world[key],trial.world[key])
    end
    nothing
end

function pipeline_test(dir,normal_dir,human_cpu,worker_cpu)
    @assert Threads.nthreads(:interactive)==Threads.nthreads(:default)==1
    @assert Threads.threadpool()==:interactive && human_cpu!=worker_cpu
    classes=field_cpu_classes()
    @assert classes[human_cpu]==maximum(values(classes)) && haskey(classes,worker_cpu)
    archive=joinpath(dir,"joined-500.jls")
    input_file=joinpath(dir,"input.json")
    signature(path)=bytes2hex(open(sha256,path))
    hashes=map(signature,(archive,input_file))
    recorded=JSON3.read(read(joinpath(@__DIR__,"life_camp_501.json"),String)).completion
    @assert hashes==(recorded.source_sha,recorded.input_sha)
    input=JSON3.read(read(input_file,String))
    original=JSON3.read(read(joinpath(normal_dir,"day-501.json"),String),Dict{String,Any})
    @assert signature(joinpath(normal_dir,"input.json"))==hashes[2]
    BLAS.set_num_threads(1)
    @assert BLAS.get_num_threads()==1
    header=(;hashes,day=501,seed=input.config.seed,actors=LW.IDS,deer=false,
        human_cpu,worker_cpu,human_class=classes[human_cpu],worker_class=classes[worker_cpu],
        julia=string(VERSION),gc_threads=Threads.ngcthreads(),blas_threads=BLAS.get_num_threads())
    println(header)
    flush(stdout)
    on_test_cpu(human_cpu) do
        # Warm both paths including the worker. Re-read the source after each.
        for cpu in (nothing,worker_cpu)
            pipeline_replay(archive,input,human_cpu,cpu;warmup=true)
        end
        println("Warmup complete")
        flush(stdout)
        reference=nothing
        rows=NamedTuple[]
        for cpu in (nothing,worker_cpu,worker_cpu,nothing)
            Base.cumulative_compile_timing(true)
            trial=try
                pipeline_replay(archive,input,human_cpu,cpu)
            finally
                Base.cumulative_compile_timing(false)
            end
            println(trial.row)
            flush(stdout)
            if reference===nothing
                reference=trial
                actual=JSON3.read(JSON3.write(trial.daily),Dict{String,Any})
                for (key,value) in actual
                    key=="elapsed_s" && continue
                    @test isequal(value,original[key])
                end
                @test length(trial.completed.state[:events])==recorded.events
            else
                check_pipeline_pair(reference,trial)
            end
            push!(rows,trial.row)
            trial=nothing
        end
        @test map(signature,(archive,input_file))==hashes
        (;header...,ticks=length(reference.trace),events=reference.events,
            cells=reference.cells,world_fields=keys(reference.world),
            people=Dict(a=>reference.daily.people[a]["actions"] for a in LW.IDS),rows)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==5 || error("life_meadow_pipeline.jl FIRST5_DIR REFERENCE_DIR HUMAN_CPU WORKER_CPU NEW_REPORT")
    ispath(ARGS[5]) && error("choose a new report path")
    let report
        @testset "Human day 501 and island dawn 502" begin
            report=pipeline_test(ARGS[1],ARGS[2],parse(Int,ARGS[3]),parse(Int,ARGS[4]))
        end
        life_write(ARGS[5],report)
    end
end
