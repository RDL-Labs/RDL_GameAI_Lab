# Separate diagnostic. Copies, clock reads and checks must stay out of the
# regular full-day timing in life_compiler_day_501.jl.
include("life_probe_copy.jl")
load_life_probe("prune_ground_methods!(ground_index,ground_models[a],loops[a])",
    "Main.check_live_cleanup(ground_index,ground_models[a],loops[a])")
include("life_ground_method_checks.jl")
include("life_meadow_pipeline.jl")

const ground_pairs=NamedTuple[]
copy_tables(loops)=Dict(k=>(methods=copy(loop.methods),) for (k,loop) in loops)
function cleanup_ns!(cleanup!::F,index,ground,loops) where F
    start=time_ns()
    cleanup!(index,ground,loops)
    Int(time_ns()-start)
end
function check_live_cleanup(index,ground,loops)
    # Both implementations get identical copies. Neither touches MethodNode
    # fields. The regular call still updates the actor after this instrument.
    old=copy_tables(loops)
    new=copy_tables(loops)
    scratch=LW.GroundMethodIndex(index.sequence,copy(index.refs))
    changed=index.sequence!=ground["sequence"] || length(index.refs)!=length(ground["models"])
    if iseven(length(ground_pairs))
        before=cleanup_ns!(full_ground_scan!,scratch,ground,old)
        after=cleanup_ns!(LW.prune_ground_methods!,scratch,ground,new)
    else
        after=cleanup_ns!(LW.prune_ground_methods!,scratch,ground,new)
        before=cleanup_ns!(full_ground_scan!,scratch,ground,old)
    end
    for (key,loop) in old
        other=new[key].methods
        @assert length(loop.methods)==length(other)
        @assert all(p===q for (p,q) in zip(loop.methods,other))
    end
    entries=sum(length(loop.methods) for loop in values(loops))
    deleted=entries-sum(length(loop.methods) for loop in values(old))
    push!(ground_pairs,(;changed,first=index.sequence<0,entries,deleted,tables=length(loops),before,after))
end

function live_cleanup_day(dir,out)
    ispath(out) && error("choose a new report")
    archive=joinpath(dir,"joined-500.jls")
    path=joinpath(dir,"input.json")
    base=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    @assert Tuple(base.hashes)==map(file->bytes2hex(open(sha256,file)),(archive,path))
    input=JSON3.read(read(path,String))
    cpu=base.human_cpu
    BLAS.set_num_threads(1)
    trial=on_test_cpu(cpu) do
        pipeline_replay(archive,input,cpu,nothing;warmup=true)
        empty!(ground_pairs)
        pipeline_replay(archive,input,cpu,nothing)
    end
    @test trial.events==base.events && length(trial.trace)==base.ticks
    groups=map((:all,:changed,:unchanged)) do group
        rows=filter(r->group==:all || r.changed==(group==:changed),ground_pairs)
        (;group,calls=length(rows),old_scans=sum(r.tables for r in rows),
            new_scans=sum(r.first ? r.tables : 0 for r in rows),old_entries=sum(r.entries for r in rows),
            deleted=sum(r.deleted for r in rows),before_s=sum(r.before for r in rows)/1e9,
            after_s=sum(r.after for r in rows)/1e9)
    end
    @test first(groups).new_scans==sum(length(trial.completed.state[:loops][a]) for a in LW.IDS)
    println(groups)
    life_write(out,(;day=501,cpu,groups))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_ground_live_501.jl TRUSTED_FIRST5 NEW_REPORT")
    @testset "Ground methods before every cleanup on day 501" live_cleanup_day(ARGS...)
end
