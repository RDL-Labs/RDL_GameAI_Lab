# Reconstruct from the island experiment seeds. The only checkpoint inputs
# on Actions are from the preceding job of the same trusted workflow.
using SHA
include("growth_longrun.jl")

function state_values!(io, x)
    # Hash values in schema order. Ignore array backing storage, sharing
    # offsets in Serialization and the bucket order of Dict. Both runs use
    # the same pinned Julia, source schema and little-endian architecture.
    if x isa Array && eltype(x) <: Union{Int,Int32,UInt8,Float32,Float64,NTuple{4,Float32}}
        write(io, size(x)...)
        write(io,x)
    elseif x isa AbstractArray
        write(io, size(x)...)
        for item in x
            state_values!(io,item)
        end
    elseif x isa AbstractDict
        write(io,length(x))
        for key in sort!(collect(keys(x)))
            state_values!(io,key)
            state_values!(io,x[key])
        end
    elseif x isa Symbol || x isa AbstractString || x isa NamedTuple
        label=x isa NamedTuple ? string(keys(x)) : string(x)
        write(io,sizeof(label),label)
        if x isa NamedTuple
            state_values!(io,Tuple(x))
        end
    elseif x===nothing
        write(io,UInt8(0))
    elseif isprimitivetype(typeof(x))
        write(io,x)
    else
        write(io,UInt8(1))
        for idx in 1:fieldcount(typeof(x))
            state_values!(io,getfield(x,idx))
        end
    end
end

function shore_fingerprint(path)
    saved=deserialize(path)
    run=saved.run
    island=run.trial.island_run
    @assert island.herd.world===island.pasture.world && run.rut.drives===run.encounters.drives
    bytes=IOBuffer()
    state_values!(bytes,(run,saved.metabolism))
    bytes2hex(sha256(take!(bytes)))
end

function shore_segment(source,out,from_day,days,expected)
    from_day>=0 && days>from_day && iszero(from_day%BREEDING_CHECKPOINT_DAYS) &&
        breeding_checkpoint_due(days) || throw(ArgumentError("expected half-year boundaries"))
    fresh=from_day==0
    summary=run_breeding(out;layout=:family,comparison=:early_stag_forage,days,
        resume=fresh ? nothing : source,resume_day=fresh ? nothing : from_day,
        copy_history=false,checkpoint=true,final_only=true)
    @assert summary.complete && summary.from_day==from_day && summary.days==days
    @assert summary.shore.gradient && summary.shore.recheck
    @assert summary.initial+summary.births==summary.alive+summary.deaths
    @assert countlines(joinpath(out,"days.jsonl"))==days-from_day
    fingerprint=shore_fingerprint(breeding_archive(out,days))
    println("Day $days simulation SHA-256 $fingerprint")
    if !isempty(expected)
        fingerprint==lowercase(expected) || error("simulation state mismatch on day $days")
        println("Day $days matches reference")
    end
    summary
end

if abspath(PROGRAM_FILE)==@__FILE__
    if length(ARGS)==2 && ARGS[1]=="fingerprint"
        println(shore_fingerprint(ARGS[2]))
    else
        length(ARGS)==4 || error("shore_segment.jl source new_output from_day end_day")
        shore_segment(ARGS[1],ARGS[2],parse(Int,ARGS[3]),parse(Int,ARGS[4]),
                      get(ENV,"EXPECTED_STATE_SHA256",""))
    end
end
