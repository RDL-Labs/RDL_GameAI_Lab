# Paired diagnostic in a disposable LW, followed by two whole-day replays
# in reverse order. The ordinary measurements have no dispatch or clocks here.
include("life_probe_copy.jl")
function instrument_matching!(root)
    path=joinpath(root,"src/lw/perception/local_structures.jl")
    code=read(path,String)
    anchor="function update_structures!("
    @assert count(anchor,code)==1
    hook="update_structures!(s,ob,r)=Main.compare_live_update!(s,ob,r)\n"
    write(path,replace(code,anchor=>hook*"function current_update_structures!("))
end
load_life_probe(();before_load="instrument_matching!(trial_root)\n")
include("life_structure_match_checks.jl")
include("life_compiler_day_501.jl")

const match_mode=Ref(:paired)
const prior_memories=IdDict{LW.D,LW.D}()
const match_pairs=NamedTuple[]

function time_structure_update!(apply!::F,state,ob,receipt) where F
    row=@timed apply!(state,ob,receipt)
    @assert row.value===state
    (;seconds=row.time,gc_s=row.gctime,bytes=row.bytes)
end

function compare_live_update!(state,ob,receipt)
    match_mode[]===:after && return LW.current_update_structures!(state,ob,receipt)
    match_mode[]===:before && return OriginalStructureUpdate.update_structures!(state,ob,receipt)
    # Keep an independent copy of each actor's structure memory across ticks.
    # Only the current observation and the movement receipt are shared inputs.
    prior=get!(prior_memories,state) do
        deepcopy(state)
    end
    old_first=iseven(length(match_pairs))
    if old_first
        before=time_structure_update!(OriginalStructureUpdate.update_structures!,prior,ob,receipt)
        after=time_structure_update!(LW.current_update_structures!,state,ob,receipt)
    else
        after=time_structure_update!(LW.current_update_structures!,state,ob,receipt)
        before=time_structure_update!(OriginalStructureUpdate.update_structures!,prior,ob,receipt)
    end
    @test isequal(prior,state)
    push!(match_pairs,(;old_first,before,after))
    state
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

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_structure_match_live_501.jl OLD_CHECKOUT FIRST5 REFERENCE NEW_JSON")
    @testset "Day 501: structure memory against eaeeeeef" live_match_day(ARGS[2:end]...)
end
