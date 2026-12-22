# Shared by the ground and structure memory diagnostics. Each probe loads
# its own instrumented temporary LW and verified old updater before this.
include("life_compiler_day_501.jl")

const match_mode=Ref(:paired)
const prior_memories=IdDict{LW.D,LW.D}()
const match_pairs=NamedTuple[]

function time_memory_update!(apply!::F,state,inputs...) where F
    row=@timed apply!(state,inputs...)
    @assert row.value===state
    (;seconds=row.time,gc_s=row.gctime,bytes=row.bytes)
end

function matched_update_costs()
    @test !isempty(match_pairs)
    map((:all,:before_first,:after_first)) do order
        batch=order==:all ? match_pairs : filter(r->r.old_first==(order==:before_first),match_pairs)
        function cost(build)
            times=[getproperty(p,build) for p in batch]
            (;seconds=sum(t->t.seconds,times),gc_s=sum(t->t.gc_s,times),bytes=sum(t->t.bytes,times))
        end
        (;order,calls=length(batch),before=cost(:before),after=cost(:after))
    end
end

function live_match_day(dir,reference,out)
    ispath(out) && error("choose a new output")
    control=deserialize(reference)
    base=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    archive=joinpath(dir,"joined-500.jls")
    path=joinpath(dir,"input.json")
    signature()=map(file->bytes2hex(open(sha256,file)),(archive,path))
    hashes=signature()
    @assert hashes==Tuple(base.hashes)
    input=JSON3.read(read(path,String))
    cpu=base.human_cpu
    BLAS.set_num_threads(1)
    @assert Threads.nthreads()==Threads.ngcthreads()==1 && VERSION==VersionNumber(base.julia)
    @assert Base.JLOptions().opt_level==2 && Bool(Base.JLOptions().can_inline)
    @assert field_cpu_classes()[cpu]==base.human_class
    @assert control.header==(;hashes,day=501,julia=string(VERSION),cpu,threads=Threads.nthreads(),
        gc=Threads.ngcthreads(),blas=BLAS.get_num_threads(),opt_level=Int(Base.JLOptions().opt_level),
        inline=Bool(Base.JLOptions().can_inline),deer=false)
    rows=NamedTuple[]
    on_test_cpu(cpu) do
        pipeline_replay(archive,input,cpu,nothing;warmup=true)
        empty!(prior_memories)
        empty!(match_pairs)
        for mode in (:paired,:after,:before)
            match_mode[]=mode
            Base.cumulative_compile_timing(true)
            trial=try
                pipeline_replay(archive,input,cpu,nothing)
            finally
                Base.cumulative_compile_timing(false)
            end
            check_pipeline_pair(control.reference,trial)
            @test method_order_501(trial)==control.method_order
            for key in (:mb_maps,:pending,:ground_models,:ground_views)
                @test isequal(control.reference.completed.state[key],trial.completed.state[key])
            end
            if mode===:paired
                push!(rows,(;mode,actors=length(prior_memories),updates=matched_update_costs()))
                empty!(prior_memories)
                empty!(match_pairs)
            else
                @test isempty(match_pairs) && isempty(prior_memories)
                push!(rows,(;mode,timing=trial.row))
            end
            println(last(rows))
            flush(stdout)
        end
    end
    @test signature()==control.header.hashes
    life_write(out,(;control.header...,rows))
end
