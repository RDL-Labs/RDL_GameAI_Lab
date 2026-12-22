using SHA, Test
include("life_probe_copy.jl")

const actor_cpus=[2,0,1,3] # A on the serial controller, B/C/D on the other P cores
function actor_affinity(mask)
    thread=ccall((:GetCurrentThread,"kernel32"),stdcall,Ptr{Cvoid},())
    prior=ccall((:SetThreadAffinityMask,"kernel32"),stdcall,UInt,(Ptr{Cvoid},UInt),thread,mask)
    iszero(prior) && error("cannot set benchmark affinity")
    prior
end
# A do block in the large day function would otherwise close over every
# scratch name also assigned outside the block (plan, target, view, ...).
function actor_locals(text)
    names=Set{Symbol}()
    function collect_lhs(lhs)
        lhs isa Symbol && push!(names,lhs)
        lhs isa Expr && lhs.head==:tuple && foreach(collect_lhs,lhs.args)
    end
    function walk(ex)
        ex isa Expr || return
        ex.head in (:tuple,:parameters,:generator,:comprehension,:(->),:quote) && return
        ex.head==:(=) && collect_lhs(ex.args[1])
        foreach(walk,ex.args)
    end
    walk(Meta.parse("begin\n"*text*"\nend"))
    "local "*join(sort!(collect(names)),",")
end
