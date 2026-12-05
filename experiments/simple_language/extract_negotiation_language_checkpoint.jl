using JSON3, Serialization, SHA

# Observer utility for trusted local, completed day-NNN.jls files. Loading the
# run's frozen native entry defines its serialized types only: native_main,
# lw_day, snapshot constructors and policy/learning functions are never called.
# Existing day-end JSON-compatible snapshots are copied by reference into a new
# observer document. No saved state is changed or written back.
function negotiation_checkpoint_document(checkpoint,run)
    payload=deserialize(checkpoint)
    payload.format=="lw-daily-v1" || error("unexpected checkpoint format")
    payload.julia==string(VERSION) || error("use the checkpoint Julia version")
    payload.code==checkpoint_code_hash() || error("frozen source/checkpoint mismatch")
    identity=JSON3.read(read(joinpath(run,"input.json"),String),Dict{String,Any})
    pop!(identity["config"],"days",nothing)
    identity==payload.identity || error("checkpoint input mismatch")
    original=payload.state[:daily]
    length(original)==payload.day || error("checkpoint daily length mismatch")
    daily=Any[]
    for snapshot in original
        actors=Dict{String,Any}()
        for (actor,owner) in snapshot["incidental_items"]
            actors[actor]=Dict(key=>owner[key] for key in ("alphabet_language","negotiation_language") if haskey(owner,key))
        end
        push!(daily,Dict("incidental_items"=>actors,
            "social_vocabulary_training"=>get(snapshot,"social_vocabulary_training",nothing),
            "portable_items"=>get(snapshot,"portable_items",nothing)))
    end
    isempty(daily) && error("no completed days")
    document=Dict{String,Any}(last(daily));document["daily"]=daily
    document["checkpoint_extraction"]=Dict("path"=>checkpoint,"day"=>payload.day,
        "source_code_hash"=>payload.code,"scope"=>"existing day-end language/trade snapshots only; no simulation or readout recalculation")
    document
end

function negotiation_checkpoint_main(args=ARGS)
    length(args)==2 || error("usage: extract_negotiation_language_checkpoint.jl RUN_ROOT DAY")
    run=abspath(args[1]);day=parse(Int,args[2]);day>0 || error("positive completed day required")
    filename="day-"*lpad(day,3,'0')
    checkpoint=joinpath(run,"checkpoints",filename*".jls")
    isfile(checkpoint) || error("completed checkpoint not present: $checkpoint")
    isfile(checkpoint*".tmp") && error("checkpoint still has a write-in-progress file")
    checkpoint_hash=bytes2hex(sha256(read(checkpoint)))
    native=joinpath(run,"source","integrations","lightweight_julia","native.jl")
    isfile(native) || error("frozen native entry missing")
    Base.include(Main,native)
    document=Base.invokelatest(negotiation_checkpoint_document,checkpoint,run)
    bytes2hex(sha256(read(checkpoint)))==checkpoint_hash || error("checkpoint changed during extraction")
    document["checkpoint_extraction"]["sha256"]=checkpoint_hash
    output=joinpath(run,"analysis","negotiation-"*filename*"-snapshot.json")
    mkpath(dirname(output));write(output,JSON3.write(document))
    println(JSON3.write(Dict("snapshot"=>output,"days"=>length(document["daily"]),
        "checkpoint_sha256"=>checkpoint_hash,"checkpoint_unchanged"=>true)))
    output
end
abspath(PROGRAM_FILE)==abspath(@__FILE__) && negotiation_checkpoint_main()
