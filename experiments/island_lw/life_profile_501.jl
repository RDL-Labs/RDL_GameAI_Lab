# Serial replay of a trusted summer checkpoint. The sampling pass has no
# timing hooks in LW. Phase timers run in a separate, disposable build.
using Test, Profile
const sample_mode=first(ARGS)=="sample"
const focus_mode=first(ARGS)=="focus"
if focus_mode
    include("life_profile_focus_501.jl")
elseif !sample_mode
    first(ARGS)=="time" || error("choose sample, time or focus")
    include("life_profile_spans_501.jl")
end
include("life_compiler_day_501.jl")

function check_profile_trial(control,trial)
    ref=control.reference
    check_pipeline_pair(ref,trial)
    @test method_order_501(trial)==control.method_order
    for key in (:mb_maps,:pending,:ground_models,:ground_views)
        @test isequal(ref.completed.state[key],trial.completed.state[key])
    end
    for a in LW.IDS, (family,x) in ref.completed.state[:loops][a]
        y=trial.completed.state[:loops][a][family]
        @test isequal(LW.loop_snapshot(x),LW.loop_snapshot(y))
        @test isequal(x.trial,y.trial) && isequal(x.receipt,y.receipt)
    end
end

function sample_stacks(out)
    ips,frames=Profile.flatten(Profile.retrieve(include_meta=false)...)
    # Keep frame addresses and absolute paths local. No Julia code objects.
    lookup=Dict(id=>(;name=String(f.func),file=replace(String(f.file),'\\'=>'/'),
        line=Int(f.line),native=f.from_c) for (id,f) in frames)
    @assert !isempty(ips)
    serialize(out,(;ips,lookup))
    (;samples=count(iszero,ips),delay_s=0.005)
end

function profile_501(dir,reference,out)
    raw=out*".stacks"
    (ispath(raw) || ispath(out)) && error("choose a new output")
    base=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    cpu=base.human_cpu
    BLAS.set_num_threads(1)
    archive=joinpath(dir,"joined-500.jls")
    path=joinpath(dir,"input.json")
    signature()=map(file->bytes2hex(open(sha256,file)),(archive,path))
    input=JSON3.read(read(path,String))
    @assert signature()==Tuple(base.hashes)
    @assert Threads.nthreads()==Threads.ngcthreads()==1 && VERSION==VersionNumber(base.julia)
    @assert Base.JLOptions().opt_level==2 && Bool(Base.JLOptions().can_inline)
    @assert field_cpu_classes()[cpu]==base.human_class
    on_test_cpu(cpu) do
        pipeline_replay(archive,input,cpu,nothing;warmup=true)
        println("240 s warmup complete");flush(stdout)
        control=deserialize(reference)
        @assert control.header.hashes==signature() && control.header.cpu==cpu && control.header.day==501
        sample_mode && Profile.init(n=10_000_000,delay=.005)
        rows=NamedTuple[]
        # Exercise late-day code paths on the first full replay as well.
        for pass in 1:(sample_mode || focus_mode ? 2 : 3)
            sample=sample_mode && pass==2
            sample_mode || clear_spans!(pass)
            sample && Profile.clear()
            Base.cumulative_compile_timing(true)
            trial=try
                if sample
                    Profile.@profile pipeline_replay(archive,input,cpu,nothing)
                else
                    pipeline_replay(archive,input,cpu,nothing)
                end
            finally
                Base.cumulative_compile_timing(false)
            end
            println(trial.row);flush(stdout)
            data=sample ? sample_stacks(raw) : sample_mode ? nothing : collect_spans(trial)
            check_profile_trial(control,trial)
            push!(rows,(;pass,timing=trial.row,data))
        end
        @test signature()==control.header.hashes
        life_write(out,(;control.header...,mode=first(ARGS),rows))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_profile_501.jl sample|time|focus TRUSTED_FIRST5 TRUSTED_REFERENCE NEW_JSON")
    @testset "Day 501 profile and replay" profile_501(ARGS[2:end]...)
end
