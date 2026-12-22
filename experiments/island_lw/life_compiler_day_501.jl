# Full-day follow-up to life_compiler_501.jl. Compare the serial pipeline
# against the existing daily report, and both new repetitions with each other.
const DAY_PROBE_START=time_ns()
include("life_meadow_pipeline.jl")

# Serializing a Dict can rearrange its slots. Capture the live order before
# serialization to check that method cleanup leaves the same traversal order.
method_order_501(trial)=Dict((actor,family)=>collect(keys(loop.methods))
    for actor in LW.IDS for (family,loop) in trial.completed.state[:loops][actor])

function compiler_day(dir,normal_dir;save_reference=nothing,compare_reference=nothing)
    save_reference!==nothing && ispath(save_reference) && error("choose a new reference")
    baseline=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    cpu=baseline.human_cpu
    @assert Threads.nthreads()==1 && Threads.ngcthreads()==1 && VERSION==VersionNumber(baseline.julia)
    @assert field_cpu_classes()[cpu]==baseline.human_class
    BLAS.set_num_threads(1)
    archive=joinpath(dir,"joined-500.jls")
    path=joinpath(dir,"input.json")
    digest(file)=bytes2hex(open(sha256,file))
    hashes=map(digest,(archive,path))
    @assert hashes==Tuple(baseline.hashes)
    @assert digest(joinpath(normal_dir,"input.json"))==hashes[2]
    original=JSON3.read(read(joinpath(normal_dir,"day-501.json"),String),Dict{String,Any})
    input=JSON3.read(read(path,String))
    header=(;hashes,day=501,julia=string(VERSION),cpu,threads=Threads.nthreads(),
        gc=Threads.ngcthreads(),blas=BLAS.get_num_threads(),opt_level=Int(Base.JLOptions().opt_level),
        inline=Bool(Base.JLOptions().can_inline),deer=false)
    println(header)
    flush(stdout)
    on_test_cpu(cpu) do
        pipeline_replay(archive,input,cpu,nothing;warmup=true)
        ready_s=(time_ns()-DAY_PROBE_START)/1e9
        println("Warmup complete ",ready_s)
        flush(stdout)
        # Only use local, trusted evidence from the same Julia version. Keep
        # comparison I/O outside the timing just like the ordinary checks.
        expected_order=nothing
        reference=if compare_reference===nothing
            nothing
        else
            control=deserialize(compare_reference)
            @assert control.header==header
            expected_order=get(control,:method_order,nothing)
            control.reference
        end
        rows=NamedTuple[]
        for i in 1:2
            Base.cumulative_compile_timing(true)
            trial=try
                pipeline_replay(archive,input,cpu,nothing)
            finally
                Base.cumulative_compile_timing(false)
            end
            println(trial.row)
            flush(stdout)
            @test trial.events==baseline.events
            @test length(trial.trace)==baseline.ticks
            actual=JSON3.read(JSON3.write(trial.daily),Dict{String,Any})
            for (key,value) in actual
                key=="elapsed_s" && continue
                @test isequal(value,original[key])
            end
            if reference===nothing
                reference=trial
                expected_order=method_order_501(trial)
            else
                check_pipeline_pair(reference,trial)
                if expected_order!==nothing
                    same_order=method_order_501(trial)==expected_order
                    @test same_order
                end
                for key in (:mb_maps,:pending,:ground_models,:ground_views)
                    same=isequal(reference.completed.state[key],trial.completed.state[key])
                    @test same
                end
                for a in LW.IDS, (family,x) in reference.completed.state[:loops][a]
                    y=trial.completed.state[:loops][a][family]
                    same=isequal(LW.loop_snapshot(x),LW.loop_snapshot(y))
                    @test same
                    @test isequal(x.trial,y.trial) && isequal(x.receipt,y.receipt)
                end
            end
            push!(rows,trial.row)
        end
        @assert map(digest,(archive,path))==hashes
        save_reference!==nothing && serialize(save_reference,(;header,reference,method_order=expected_order))
        (;header...,ready_s,ticks=length(reference.trace),events=reference.events,
            people=Dict(a=>reference.daily.people[a]["actions"] for a in LW.IDS),rows)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (3,5) || error("life_compiler_day_501.jl FIRST5_DIR NORMAL_DIR NEW_REPORT [save|compare REFERENCE]")
    ispath(ARGS[3]) && error("choose a new report")
    let result
        @testset "501 full day, serial" begin
            mode=length(ARGS)==3 ? "repeat" : ARGS[4]
            mode in ("repeat","save","compare") || error("unknown reference mode")
            result=compiler_day(ARGS[1],ARGS[2];save_reference=mode=="save" ? ARGS[5] : nothing,
                compare_reference=mode=="compare" ? ARGS[5] : nothing)
        end
        life_write(ARGS[3],result)
    end
end
