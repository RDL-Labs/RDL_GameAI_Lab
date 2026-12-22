# Three-pass control from 822f73be. No island snapshot needed for the unit checks.
using Test, Random
include("four_actors.jl")

function prune_three!(methods,memory)
    filter!(methods) do p
        name=first(p)
        !(startswith(name,"mb_route:") || startswith(name,"mb_recheck:") || startswith(name,"mb_abandon:")) ||
            (memory["routes"]["active"]!==nothing && (name=="mb_route:"*memory["routes"]["active"]["id"] ||
              name=="mb_recheck:"*memory["routes"]["active"]["id"] || name=="mb_abandon:"*memory["routes"]["active"]["id"]))
    end
    filter!(p->!startswith(first(p),"mb_chunk:") || haskey(memory["chunks"],first(p)[10:end]),methods)
    filter!(p->!startswith(first(p),"mb_sim:") || haskey(memory["edges"],first(p)[8:end]),methods)
end

# Optional cost isolation on the real food/home tables before day 501. The
# initial cleanup is checked but not timed. No new experience or draws here.
function repeat_cleanup!(prune!::F,tables,iterations) where F
    for i in 1:iterations, (methods,memory) in tables
        prune!(methods,memory)
    end
end
function method_table_probe(dir,out;iterations=2000)
    ispath(out) && error("choose a new output")
    archive=joinpath(dir,"joined-500.jls")
    baseline=JSON3.read(read(joinpath(@__DIR__,"life_meadow_pipeline_501.json"),String))
    @assert bytes2hex(open(sha256,archive))==baseline.hashes[1]
    state=deserialize(archive).state
    tables=[(copy(state[:loops][a][goal].methods),state[:mb_maps][a]) for a in LW.IDS for goal in ("food","home")]
    original=sum(length(first(pair)) for pair in tables)
    for (methods,memory) in tables
        expected=prune_three!(copy(methods),memory)
        LW.mb_prune_methods!(methods,memory)
        @test collect(keys(methods))==collect(keys(expected))
        @test all(methods[k]===v for (k,v) in expected)
    end
    retained=sum(length(first(pair)) for pair in tables)
    rows=NamedTuple[]
    on_test_cpu(baseline.human_cpu) do
        repeat_cleanup!(prune_three!,tables,2)
        repeat_cleanup!(LW.mb_prune_methods!,tables,2)
        for old in (true,false,false,true)
            GC.gc()
            run=old ? (@timed repeat_cleanup!(prune_three!,tables,iterations)) :
                      (@timed repeat_cleanup!(LW.mb_prune_methods!,tables,iterations))
            @assert retained==sum(length(first(pair)) for pair in tables)
            push!(rows,(;passes=old ? 3 : 1,seconds=run.time,bytes=run.bytes,gc_s=run.gctime))
        end
    end
    report=(;cpu=baseline.human_cpu,original,retained,iterations,tables=length(tables),rows)
    println(report)
    life_write(out,report)
end

@testset "Remembered methods keep their identity and order" begin
    D=LW.D
    ids=["food:87","home:87","home:870","87","", "森:入口"]
    names=[prefix*id for prefix in ("mb_route:","mb_recheck:","mb_abandon:","mb_chunk:","mb_sim:") for id in ids]
    append!(names,["survey","ground_a","mb_route","mb_similar:a","mb_other:home:87","move:mb_chunk:87"])
    rng=Xoshiro(501)
    memory=D("routes"=>D("active"=>nothing),"edges"=>D("87"=>1,"森:入口"=>1),"chunks"=>D("home:87"=>1))
    for id in (nothing,"home:87","森:入口","")
        memory["routes"]["active"]=id===nothing ? nothing : D("id"=>id)
        methods=Dict(name=>LW.MethodNode(i/8,2,i) for (i,name) in enumerate(shuffle(rng,names)))
        expected=copy(methods)
        for round in 1:2
            prune_three!(expected,memory)
            @test LW.mb_prune_methods!(methods,memory)===methods
            @test collect(keys(methods))==collect(keys(expected))
            @test all(methods[k]===v for (k,v) in expected)
            @test all(haskey(methods,k) for k in ("survey","ground_a","mb_route","mb_similar:a","mb_other:home:87","move:mb_chunk:87"))
            if round==1
                memory["routes"]["active"]=nothing
                for key in ("mb_route:home:87","mb_chunk:missing","mb_sim:home:87","mb_local:1")
                    methods[key]=expected[key]=LW.MethodNode(1,2,3)
                end
            end
        end
    end
end

if !isempty(ARGS) && abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_method_checks.jl [TRUSTED_FIRST5 NEW_REPORT]")
    include("life_meadow_pipeline.jl")
    BLAS.set_num_threads(1)
    @testset "Day 500 method tables" method_table_probe(ARGS...)
end
