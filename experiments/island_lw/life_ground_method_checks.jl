# Local reference for the ground-method scan in daf273c2.
using Test, Serialization
isdefined(@__MODULE__,:LW) || include("four_actors.jl")
const D=LW.D

function full_ground_scan!(ground,loops)
    active=Set(m["model_ref"] for m in ground["models"])
    for loop in values(loops)
        filter!(kv->!startswith(first(kv),"ground_") || first(kv) in active,loop.methods)
    end
end

function compare_ground_cleanup!(index,ground,loops)
    old=Dict(goal=>(methods=copy(loop.methods),) for (goal,loop) in loops)
    full_ground_scan!(ground,old)
    LW.prune_ground_methods!(index,ground,loops)
    for (goal,loop) in loops
        expected=old[goal].methods
        @test collect(keys(loop.methods))==collect(keys(expected))
        @test all(loop.methods[k]===v for (k,v) in expected)
    end
end

function observe_band!(ground,second;seen=true,linked=true)
    now=second*1_000_000
    source=D("actor"=>"a","observation"=>"ob:$now","capture_us"=>now)
    cells=[D("angle"=>0,"distance"=>d) for d in (1,2,4)]
    groups=seen ? [D("appearance"=>"bare_ground","shape"=>"sampled_band_candidate",
        "sample_indices"=>[0,1,2],"pattern_ref"=>"band")] : Any[]
    result=linked ? D("actor"=>"a","source"=>ground["source"],"before_us"=>ground["capture_us"],
        "after_us"=>now,"yaw"=>0.,"right"=>0.,"forward"=>0.) : nothing
    LW.update_ground!(ground,D("source"=>source,"cells"=>cells),result,D("groups"=>groups))
end

@testset "Ground cleanup after observation and previous action" begin
    ground=LW.ground_memory("a")
    index=LW.GroundMethodIndex()
    loops=Dict(k=>LW.BasicLoop(k) for k in ("food","home","observed_processing"))
    for loop in values(loops), name in ("ground_99","ground_1","groundwork","mb_sim:ground_1")
        loop.methods[name]=LW.MethodNode(1,2,3)
    end
    observe_band!(ground,0;linked=false)
    compare_ground_cleanup!(index,ground,loops)
    @test index.refs==["ground_1"]
    @test all(!haskey(loop.methods,"ground_99") for loop in values(loops))
    observe_band!(ground,8;seen=false)
    @test only(ground["models"])["status"]=="not_currently_supported"
    compare_ground_cleanup!(index,ground,loops)
    @test all(haskey(loop.methods,"ground_1") for loop in values(loops))
    observe_band!(ground,9;seen=false)
    compare_ground_cleanup!(index,ground,loops)
    @test isempty(index.refs)
    observe_band!(ground,10)
    compare_ground_cleanup!(index,ground,loops)
    safe=D("energy"=>D("rows"=>[D("cost"=>1.) for _ in 1:5]))
    plan=LW.choose_method!(loops["food"],LW.ground_proposals(ground,safe),"prior")
    @test plan["method"]=="ground_2"
    observe_band!(ground,11;linked=false)
    @test only(ground["models"])["model_ref"]=="ground_3"
    # The previous operation still owns the old method until result resolution.
    @test haskey(loops["food"].methods,"ground_2")
    LW.resolve_method!(loops["food"],"prior",false,false)
    compare_ground_cleanup!(index,ground,loops)
    @test index.refs==["ground_3"] && !haskey(loops["food"].methods,"ground_2")
    for loop in values(loops)
        loop.methods["ground_3"]=LW.MethodNode(2,2,4)
    end
    observe_band!(ground,12)
    compare_ground_cleanup!(index,ground,loops)
    @test all(loop.methods["ground_3"].H==2 for loop in values(loops))
    # Save at a point with stale references, without persisting the scratch index.
    observe_band!(ground,13;linked=false)
    io=IOBuffer()
    serialize(io,(ground,loops))
    restored,tables=deserialize(seekstart(io))
    compare_ground_cleanup!(LW.GroundMethodIndex(),restored,tables)
    @test all(!haskey(loop.methods,"ground_3") for loop in values(tables))
    @test all(length(loop.methods)==2 for loop in values(tables))
end

# Optional isolated cost on the same unchanged tables, after first use.
full_ground_scan!(index,ground,loops)=full_ground_scan!(ground,loops)
function repeat_ground_cleanup!(cleanup!::F,tables,n) where F
    for i in 1:n, (index,ground,loops) in tables
        cleanup!(index,ground,loops)
    end
end

function ground_table_probe(dir,reference,out;iterations=2000)
    ispath(out) && error("choose a new output")
    archive=joinpath(dir,"joined-500.jls")
    prior=deserialize(reference)
    @assert prior.header.day==501 && bytes2hex(open(sha256,archive))==prior.header.hashes[1]
    x=deserialize(archive).state
    y=prior.reference.completed.state
    # In this replay both ground options are on. Each thinking actor records
    # one observation and runs one cleanup. Removals before initial sync are
    # handled by the full scan, so only an upper bound on deletes is inferred.
    work=map(LW.IDS) do a
        g=x[:ground_models][a]
        h=y[:ground_models][a]
        obs=y[:ground_views][a]["observations"]-x[:ground_views][a]["observations"]
        count_loops=length(x[:loops][a])
        @test keys(x[:loops][a])==keys(y[:loops][a])
        added=h["sequence"]-g["sequence"]
        removed=length(g["models"])+added-length(h["models"])
        @test obs>0 && added>=0 && removed>=0
        (;actor=a,obs,added,removed,initial=length(g["models"]),final=length(h["models"]),
            count_loops,old_scans=obs*count_loops,new_scans=count_loops,lookup_bound=removed*count_loops)
    end
    tables=[(LW.GroundMethodIndex(),x[:ground_models][a],x[:loops][a]) for a in LW.IDS]
    for args in tables
        compare_ground_cleanup!(args...)
    end
    entries=sum(length(loop.methods) for (_,_,loops) in tables for loop in values(loops))
    rows=NamedTuple[]
    on_test_cpu(prior.header.cpu) do
        repeat_ground_cleanup!(full_ground_scan!,tables,2)
        repeat_ground_cleanup!(LW.prune_ground_methods!,tables,2)
        for old in (true,false,false,true)
            GC.gc()
            run=old ? (@timed repeat_ground_cleanup!(full_ground_scan!,tables,iterations)) :
                      (@timed repeat_ground_cleanup!(LW.prune_ground_methods!,tables,iterations))
            @assert entries==sum(length(loop.methods) for (_,_,loops) in tables for loop in values(loops))
            push!(rows,(;full=old,seconds=run.time,bytes=run.bytes,gc_s=run.gctime))
        end
    end
    report=(;inferred_day501=work,stationary_day500=(;cpu=prior.header.cpu,entries,iterations,rows))
    println(report)
    life_write(out,report)
end

if !isempty(ARGS) && abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_ground_method_checks.jl [TRUSTED_FIRST5 TRUSTED_REFERENCE NEW_REPORT]")
    include("life_meadow_pipeline.jl")
    BLAS.set_num_threads(1)
    @testset "Day 500 ground method tables" ground_table_probe(ARGS...)
end
