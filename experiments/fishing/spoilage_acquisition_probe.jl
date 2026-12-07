# Observer-only acquisition audit. Remove learned fish retention ONLY in a
# counterfactual FISHING score calculation; keep actual choices, beliefs and RNG
# intact. Other candidate priorities stay fixed, so probability changes are
# conditional effects, not a full re-evaluation without retention learning.
using JSON3, Serialization, SHA
length(ARGS)==2 || error("usage: spoilage_acquisition_probe.jl BASE FRESH_OUTPUT")
const probe_base=abspath(ARGS[1]);const probe_output=abspath(ARGS[2])
ispath(probe_output) && error("fresh output required")
mkpath(probe_output);cp(joinpath(probe_base,"source"),joinpath(probe_output,"source"))
const probe_source=joinpath(probe_output,"source")
function probe_source_hash(root)
    paths=sort([joinpath(folder,file) for (folder,_,files) in walkdir(root) for file in files if endswith(file,".jl")])
    bytes2hex(sha256(join([relpath(file,root)*":"*bytes2hex(sha256(read(file))) for file in paths],"\n")))
end
const original_hash=probe_source_hash(joinpath(probe_source,"src"))
const probe_rows=Any[]
const probe_day=30
const probe_seconds=4000
const probe_start=Ref(0)
struct AcquisitionProbeFinished <: Exception
    events::Any
end
function probe_acquisition!(map,visible,loop,now,owned,body,gut,rows,probabilities,relation_keys)
    any(row->row["technique"]=="fishing",rows) || return
    body!==nothing && owned!==nothing || return
    before_storage=deepcopy(get(get(map,"food_conditions",D()),"storage",D()))
    rng_signature=rand(copy(loop.rng),UInt64,4)
    counter_map=copy(map)
    conditions=copy(get(map,"food_conditions",D()));storage=copy(get(conditions,"storage",D()))
    for kind in (5,7,8);delete!(storage,string(kind));end
    conditions["storage"]=storage;counter_map["food_conditions"]=conditions
    counter_rows=deepcopy(rows);changes=Any[]
    for (index,row) in enumerate(rows)
        row["technique"]=="fishing" && haskey(row,"expected_extra_waste") || continue
        observed=only(filter(v->v["ref"]==row["ref"],visible))
        function waste_for(owner_map)
            forecast=food_expiry_forecast(owner_map,body,gut;now,delay_seconds=row["seconds"])
            forecast["risk"][5]=1-(1-forecast["risk"][5])*max(.05,1-.5get(observed,"condition",0))
            additional=copy(owned);additional[5]+=1
            waste=max(0.,food_expected_waste(additional,forecast)-food_expected_waste(owned,forecast))
            (;waste,capacity=forecast["capacity"],risk=forecast["risk"][5])
        end
        actual=waste_for(map);counter=waste_for(counter_map)
        @assert isapprox(actual.waste,row["expected_extra_waste"];atol=1e-12)
        counter_rows[index]["priority"]+=2*(actual.waste-counter.waste)
        counter_rows[index]["expected_extra_waste"]=counter.waste
        push!(changes,D("index"=>index,"method"=>row["method"],"gradient"=>row["gradient"],
            "seconds"=>row["seconds"],"actual"=>actual,"without_learned_retention"=>counter,
            "actual_priority"=>row["priority"],"counter_priority"=>counter_rows[index]["priority"]))
    end
    isempty(changes) && return
    counter_probabilities=relational_candidate_distribution(loop,counter_rows,relation_keys)
    fish_indices=findall(row->row["technique"]=="fishing",rows)
    for change in changes
        index=change["index"]
        change["actual_probability"]=probabilities[index]
        change["counter_probability"]=counter_probabilities[index]
    end
    @assert map["food_conditions"]["storage"]==before_storage
    @assert rng_signature==rand(copy(loop.rng),UInt64,4)
    push!(probe_rows,D("actor"=>map["actor"],"us"=>now,"offset_seconds"=>(now-probe_start[])/1e6,
        "fish_storage"=>D(kind=>get(before_storage,kind,nothing) for kind in ("5","7","8")),
        "owned"=>collect(owned),"actual_fishing_mass"=>sum(probabilities[fish_indices]),
        "counter_fishing_mass"=>sum(counter_probabilities[fish_indices]),"changes"=>changes,
        "method_H"=>get(get(get(map["acquisition"],"methods",D()),"fishing",D()),"H",0.)))
end
function probe_tick!(state,sec)
    (sec+1)*1_000_000==probe_start[]+probe_seconds*1_000_000 || return
    events=[deepcopy(event) for event in state[:events] if probe_start[]<=event["us"]<probe_start[]+probe_seconds*1_000_000]
    throw(AcquisitionProbeFinished(events))
end
function insert_once(file,needle,replacement)
    code=replace(read(file,String),"\r\n"=>"\n")
    length(findall(needle,code))==1 || error("missing/ambiguous observer anchor")
    write(file,replace(code,needle=>replacement))
end
const decision_path=joinpath(probe_source,"src/lw/decision/acquisition.jl")
const decision_anchor="probabilities=relational_candidate_distribution(loop,rows,relation_keys);u=rand(loop.rng);"
insert_once(decision_path,decision_anchor,
    "probabilities=relational_candidate_distribution(loop,rows,relation_keys);Main.probe_acquisition!(map,visible,loop,now,owned,body,gut,rows,probabilities,relation_keys);u=rand(loop.rng);")
const tick_anchor="        items!==nothing && item_audit!(items,w)\n"
insert_once(joinpath(probe_source,"src/lw/simulation/day.jl"),tick_anchor,
    tick_anchor*"        Main.probe_tick!(@lw_capture(),sec)\n")
include(joinpath(probe_source,"integrations/lightweight_julia/native.jl"))
const instrumented_hash=checkpoint_code_hash()
const input=JSON3.read(read(joinpath(probe_base,"input.json"),String),Dict{String,Any})
input["config"]["days"]=probe_day
const probe_identity=deepcopy(input);delete!(probe_identity["config"],"days")
const checkpoint_path=joinpath(probe_base,"checkpoints/day-029.jls")
const original=checkpoint_load(checkpoint_path,probe_identity,original_hash,probe_day)
@assert original.day==29
serialize(joinpath(probe_output,"resume.jls"),merge(original,(code=instrumented_hash,)))
write(joinpath(probe_output,"input.json"),JSON3.write(input))
probe_start[]=(probe_day-1)*input["clock"]["day_us"]
observed_events=nothing
measurement=@timed try
    native_main([joinpath(probe_output,"run"),"--spec",joinpath(probe_output,"input.json"),"--resume-from",joinpath(probe_output,"resume.jls")])
    error("observer stop missing")
catch exception
    exception isa AcquisitionProbeFinished || rethrow()
    global observed_events=exception.events
end
# Stream-like JSON3 view avoids retaining another fully converted 30-day world.
const prior_result=JSON3.read(read(joinpath(probe_base,"run/result.json"),String))
const expected_events=[JSON3.read(JSON3.write(event),Dict{String,Any}) for event in prior_result.events
    if probe_start[]<=event.us<probe_start[]+probe_seconds*1_000_000]
@assert observed_events==expected_events
@assert !isempty(probe_rows)
@assert probe_source_hash(joinpath(probe_base,"source/src"))==original_hash
const report=D("source_run"=>probe_base,"day"=>probe_day,"prefix_seconds"=>probe_seconds,
    "original_code_hash"=>original_hash,"instrumented_code_hash"=>instrumented_hash,
    "checkpoint_sha256"=>bytes2hex(sha256(read(checkpoint_path))),
    "all_actor_event_prefix_equal"=>true,"events_compared"=>length(expected_events),
    "measurement_seconds"=>measurement.time,"decisions"=>probe_rows,
    "scope"=>"Same real decision inputs. Remove learned fish retention only when pricing FISHING rows; keep every other candidate priority, anxiety, body, skills and H fixed. Initial retention and sensory cues remain. Probability differences are CONDITIONAL fishing-score effects, not a full re-evaluation of all alternatives or food security. No alternative is executed; original RNG is unchanged. All real events in 4000-second day30 prefix match original. No full internal-state equality or all-30-day causal comparison claimed.")
write(joinpath(probe_output,"probe.json"),JSON3.write(report))
write(joinpath(probe_output,"completed.json"),JSON3.write(D("completed"=>true,"events_equal"=>true,"decisions"=>length(probe_rows))))
println(JSON3.write(D("completed"=>true,"events"=>length(expected_events),"decisions"=>length(probe_rows),"seconds"=>measurement.time)))
