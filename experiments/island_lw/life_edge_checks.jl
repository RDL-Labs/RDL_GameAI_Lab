# Run with a trusted 9a362211 checkout and matching 392/393 saves.
# Run as a standalone process. Only the disposable four-person LW is modified.
using Test
const search_calls=zeros(Int,2)
const use_old_search=Ref(false)
const trace_search=Ref(false)
const search_trace=Any[]
const traced=Ref(0)
const expanded=Ref(0)

function search_source(root)
    file=joinpath(root,"src/lw/learning/mb_map.jl")
    code=read(file,String)
    start=first(only(findall("function mb_search(",code)))
    stop=first(only(findall("function mb_outgoing(",code)))
    code[start:prevind(code,stop)]
end

function install_search_comparison(root,before)
    old=search_source(before)
    extra=replace(old,"function mb_search("=>"function mb_search_old(")
    for (name,code) in (("trace_old",old),("trace_new",search_source(root)))
        @assert count("item=popfirst!(queue)",code)==1
        extra*=replace(code,
            "function mb_search("=>"function $name(",
            "item=popfirst!(queue)"=>"item=popfirst!(queue); push!(Main.search_trace,item)")
    end
    # Only the waking caller is switched. Its first_allowed predicate reads
    # observed movement without draws, learning or other mutations.
    file=joinpath(root,"src/lw/learning/mb_map.jl")
    code=read(file,String)
    # Isolate edge costs from subsequent changes to waking retrieval.
    code=replace(code,wake_source(root)=>wake_source(before))
    @assert count("search=mb_search(",code)==1
    write(file,replace(code,"search=mb_search("=>"search=Main.compare_search(")*"\n"*extra)
end

function compare_search(args...;kwargs...)
    if trace_search[]
        empty!(search_trace)
        old=LW.trace_old(args...;kwargs...)
        order=copy(search_trace)
        empty!(search_trace)
        new=LW.trace_new(args...;kwargs...)
        @test isequal(old,new)
        @test isequal(order,search_trace)
        @test length(order)==new.expanded
        traced[]+=1
        expanded[]+=new.expanded
        return new
    end
    if use_old_search[]
        search_calls[1]+=1
        return LW.mb_search_old(args...;kwargs...)
    end
    search_calls[2]+=1
    LW.mb_search(args...;kwargs...)
end

function compare_edge_runs(dir,out,reference)
    ispath(out) && error("use an unused output path")
    ref=deserialize(reference)
    for label in ("cached1","full1","full2","cached2","trace")
        trace_search[]=label=="trace"
        use_old_search[]=startswith(label,"full")
        fill!(search_calls,0)
        result=profile_life(dir,joinpath(out,label),true)
        if !trace_search[]
            @assert search_calls[use_old_search[] ? 1 : 2]>0
            @test search_calls[use_old_search[] ? 2 : 1]==0
        end
        @test keys(ref)==keys(result)
        for k in keys(ref)
            @test isequal(result[k],ref[k])
        end
    end
    @test traced[]>0
    println(JSON3.write((;including_warmup=traced[],expanded=expanded[])))
end
