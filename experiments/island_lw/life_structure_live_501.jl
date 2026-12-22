# Paired diagnostic only. Retain the normal build and the old checkpoint.
include("life_probe_copy.jl")
function instrument_structures!(root)
    path=joinpath(root,"src/lw/perception/local_structures.jl")
    code=read(path,String)
    anchor="function local_structures("
    @assert count(anchor,code)==1
    wrapper="local_structures(args...;kwargs...)=Main.compare_live_map(args...;kwargs...)\n"
    write(path,replace(code,anchor=>wrapper*"function current_local_structures("))
end
load_life_probe(();before_load="instrument_structures!(trial_root)\n")
include("life_structure_checks.jl")
include("life_meadow_pipeline.jl")

const map_pairs=NamedTuple[]
const ground_cells=length(LW.ANGLES)*length(LW.GROUND_SAMPLE_DISTANCES)
const ground_edges=sum(count(>(i),LW.ground_neighbors(i)) for i in 1:ground_cells)

function time_map(build::F,ground,obstacles,max_link,compact) where F
    row=@timed build(ground,obstacles;max_link,compact)
    row.value,(;seconds=row.time,gc_s=row.gctime,bytes=row.bytes)
end

function compare_live_map(ground,obstacles;max_link=2.5,compact=false)
    # Alternate order. Check the entire map after both clocks have stopped.
    old_first=iseven(length(map_pairs))
    args=(ground,obstacles,max_link,compact)
    if old_first
        old,before=time_map(OriginalStructures.local_structures,args...)
        new,after=time_map(LW.current_local_structures,args...)
    else
        new,after=time_map(LW.current_local_structures,args...)
        old,before=time_map(OriginalStructures.local_structures,args...)
    end
    check_structure_map(old,new,ground,compact)
    @assert length(ground["cells"])==ground_cells
    edges=ground_edges+max(0,length(obstacles["samples"])-1)
    groups=length(new["groups"])
    # Count records examined during attachment only. Neither compact builder
    # attaches records. The old links list also contained clear-to-clear joins.
    old_visits=compact ? 0 : groups*edges
    new_visits=compact ? 0 : length(new["boundaries"])+
        sum(g->length(g["links"]),new["groups"];init=0)
    push!(map_pairs,(;before,after,old_first,compact,groups,edges,old_visits,new_visits))
    new
end

function live_structure_day(dir,reference,out)
    ispath(out) && error("choose a new output")
    control=deserialize(reference)
    base=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    archive=joinpath(dir,"joined-500.jls")
    path=joinpath(dir,"input.json")
    hashes=map(file->bytes2hex(open(sha256,file)),(archive,path))
    @assert hashes==Tuple(base.hashes)==control.header.hashes
    input=JSON3.read(read(path,String))
    cpu=base.human_cpu
    BLAS.set_num_threads(1)
    @assert Threads.nthreads()==Threads.ngcthreads()==1 && VERSION==VersionNumber(base.julia)
    @assert Base.JLOptions().opt_level==2 && Bool(Base.JLOptions().can_inline)
    @assert field_cpu_classes()[cpu]==base.human_class
    trial=on_test_cpu(cpu) do
        pipeline_replay(archive,input,cpu,nothing;warmup=true)
        empty!(map_pairs)
        pipeline_replay(archive,input,cpu,nothing)
    end
    check_pipeline_pair(control.reference,trial)
    @test isequal(control.reference.completed.state[:ground_models],trial.completed.state[:ground_models])
    @test !isempty(map_pairs)
    rows=map((:all,:before_first,:after_first)) do order
        batch=order==:all ? map_pairs : filter(r->r.old_first==(order==:before_first),map_pairs)
        total(key)=sum(p->getproperty(p,key),batch)
        function cost(build)
            times=[getproperty(p,build) for p in batch]
            (;seconds=sum(t->t.seconds,times),gc_s=sum(t->t.gc_s,times),bytes=sum(t->t.bytes,times))
        end
        (;order,calls=length(batch),compact=total(:compact),edges=total(:edges),groups=total(:groups),
            old_visits=total(:old_visits),new_visits=total(:new_visits),before=cost(:before),after=cost(:after))
    end
    println(rows)
    life_write(out,(;day=501,cpu,rows))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_structure_live_501.jl OLD_CHECKOUT FIRST5 REFERENCE NEW_JSON")
    @testset "Day 501: each map against 691fab2d" live_structure_day(ARGS[2:end]...)
end
