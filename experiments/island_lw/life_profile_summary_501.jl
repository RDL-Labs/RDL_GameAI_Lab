# Offline summary of the local Profile sample file. Read trusted files only.
using Serialization, JSON3
function sample_summary(path)
    (;ips,lookup)=deserialize(path)
    totals=Dict{String,Int}()
    nearest=empty(totals)
    sites=empty(totals)
    caller=empty(totals)
    count!(d,k)=(d[k]=get(d,k,0)+1)
    normalize(name)=replace(replace(name,r"#\d+$"=>""),r"^#(?=[a-zA-Z_])"=>"")
    is_day(f)=endswith(f.file,"/simulation/day.jl") || (endswith(f.file,"day.jl") && occursin("lw_day",f.name))
    stack=eltype(ips)[]
    day_samples=0
    for ip in ips
        if ip!=0
            push!(stack,ip)
            continue
        end
        # Profile frames run from the innermost frame to its caller. Discard
        # loading, post-run checks and stacks without a day.jl frame.
        frames=[lookup[p] for p in stack if haskey(lookup,p) && !lookup[p].native]
        empty!(stack)
        anchor=findfirst(is_day,frames)
        isnothing(anchor) && continue
        day_samples+=1
        count!(caller,string(frames[anchor].line))
        seen=Set{String}()
        for f in @view frames[1:anchor]
            (is_day(f) || occursin("/src/lw/",f.file) || occursin("/src/common/",f.file)) || continue
            key=basename(f.file)*" "*normalize(f.name)
            if isempty(seen)
                count!(nearest,key)
                count!(sites,key*" L"*string(f.line))
            end
            key in seen || count!(totals,key)
            push!(seen,key)
        end
    end
    @assert day_samples==sum(values(nearest))==sum(values(caller))>0
    top(d)=map(first(sort!(collect(d);by=p->(-last(p),first(p))),30)) do (label,hits)
        (;label,hits)
    end
    (;samples=count(iszero,ips),day_samples,innermost=top(nearest),sites=top(sites),
        inclusive=top(totals),day_lines=top(caller))
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_profile_summary_501.jl TRUSTED_STACKS NEW_JSON")
    ispath(ARGS[2]) && error("choose a new output")
    report=sample_summary(ARGS[1])
    println("lw_day samples ",report.day_samples," / ",report.samples)
    foreach(println,first(report.inclusive,10))
    open(ARGS[2],"w") do io
        JSON3.pretty(io,report)
    end
end
