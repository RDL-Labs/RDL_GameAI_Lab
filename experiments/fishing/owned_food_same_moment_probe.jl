# Counterfactual owner-food choices at exact original replay moments. Original
# world/RNG/meal functions remain active; changed functions receive one copied
# argument graph. Full replay event equality checks the observer boundary.
using JSON3, Serialization, SHA
2<=length(ARGS)<=3 || error("usage: owned_food_same_moment_probe.jl BASE FRESH_OUTPUT [BASELINE_AUDIT]")
const owned_probe_base=abspath(ARGS[1])
const owned_probe_output=abspath(ARGS[2])
const owned_probe_repo=normpath(joinpath(@__DIR__,"../.."))
const owned_probe_baseline=length(ARGS)==3 ? abspath(ARGS[3]) : joinpath(dirname(owned_probe_base),"facial-fish-spoilage-local-20261206")
const owned_probe_cases=((25,"npc_d",(2601,2603,2604)),(36,"npc_c",(1426,1427,2813,2814)))
ispath(owned_probe_output) && error("fresh output required")
mkpath(owned_probe_output)
cp(joinpath(owned_probe_base,"source"),joinpath(owned_probe_output,"source"))
const owned_probe_source=joinpath(owned_probe_output,"source")
function owned_probe_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names if endswith(name,".jl")])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
# This must precede adding helpers or observer instrumentation.
const owned_probe_original_hash=owned_probe_hash(joinpath(owned_probe_source,"src"))
const owned_probe_helper_hashes=Dict{String,String}()
for relative in ("src/lw/decision/owned_food_outlook.jl","src/lw/decision/owned_food_review.jl")
    destination=joinpath(owned_probe_source,relative)
    ispath(destination) && error("original source already contains probe helper")
    cp(joinpath(owned_probe_repo,relative),destination)
    owned_probe_helper_hashes[relative]=bytes2hex(sha256(read(destination)))
end

const owned_probe_actor=Ref("")
const owned_probe_start=Ref(0)
const owned_probe_stop_sec=Ref(0)
const owned_probe_offsets=Ref{Tuple}(())
const owned_probe_rows=Any[]
struct OwnedProbeFinished <: Exception
    snapshot::Any
end
function owned_probe_latest_choice(map,now)
    rows=get(get(map,"food_desire",Dict()),"records",Any[])
    !isempty(rows) && get(last(rows),"us",-1)==now ? deepcopy(last(rows)) : nothing
end
function owned_probe_desire!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested=false,processing=true,items=nothing)
    offset=div(now-owned_probe_start[],1_000_000)
    watched=a==owned_probe_actor[] && offset in owned_probe_offsets[]
    probe=nothing
    if watched
        # ONE deepcopy preserves aliases, including stores === foods.personal[a]
        # and any map/loop references. The real RNG is never drawn by the probe.
        cloned_map,cloned_loop,cloned_foods,cloned_gut,cloned_body,cloned_stores,cloned_items=
            deepcopy((map,loop,foods,gut,body,stores,items))
        store_alias=stores===foods.personal[a]
        store_alias && cloned_stores!==cloned_foods.personal[a] && error("copied owner-store alias lost")
        cloned_map["owned_food_outlook_enabled"]=true
        changed_plan=owned_probe_plan!(cloned_map,cloned_loop,cloned_foods,a,cloned_gut,cloned_body,
            at_home,cloned_stores,facilities,position,now;requested,processing,items=cloned_items)
        outlook=get(cloned_map,"owned_food_outlook",Dict())
        probe=Dict("actor"=>a,"us"=>now,"offset_seconds"=>offset,"at_home"=>at_home,
            "position"=>collect(position),"requested_argument"=>requested,
            "effective_requested"=>requested && (gut===nothing || gut.macro_body===nothing || food_eating_demand(gut,body_energy(body))>0),
            "eating_demand"=>food_eating_demand(gut,body_energy(body)),"physical_demand"=>body_demand(body),
            "can_ingest"=>gut===nothing || can_ingest(gut),
            "fish_facility_available"=>processing && food_facility_for(facilities,position,5)!==nothing,
            "inventory"=>copy(foods.inventory[a]),"stores"=>copy(stores),"owner_store_alias_preserved"=>!store_alias || cloned_stores===cloned_foods.personal[a],
            "prior_intent"=>deepcopy(get(get(map,"food_desire",Dict()),"intent",nothing)),
            "house"=>deepcopy(get(map,"configured_house",nothing)),
            "changed"=>Dict("plan"=>deepcopy(changed_plan),"latest_decision"=>owned_probe_latest_choice(cloned_map,now),
                "owned_food_outlook"=>deepcopy(get(outlook,"forecast",nothing)),"next_us"=>get(outlook,"next_us",nothing)))
    end
    # The untouched original method controls the actual replay.
    baseline_plan=food_desire_plan!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested,processing,items)
    if watched
        probe["baseline"]=Dict("plan"=>deepcopy(baseline_plan),"latest_decision"=>owned_probe_latest_choice(map,now))
        push!(owned_probe_rows,probe)
    end
    baseline_plan
end
function owned_probe_tick!(state,sec,now,plans,house_paused_ids,sleeping_ids)
    sec+1==owned_probe_stop_sec[] || return
    a=owned_probe_actor[];map=state[:mb_maps][a];foods=state[:foods]
    events=[deepcopy(event) for event in state[:events] if owned_probe_start[]<=event["us"]<(sec+1)*1_000_000]
    throw(OwnedProbeFinished(Dict("us"=>(sec+1)*1_000_000,"events"=>events,
        "inventory"=>copy(foods.inventory[a]),"stores"=>copy(foods.personal[a]),
        "house"=>deepcopy(get(map,"configured_house",nothing)),"counts"=>deepcopy(state[:counts][a]))))
end
const owned_probe_day_path=joinpath(owned_probe_source,"src/lw/simulation/day.jl")
owned_probe_day_code=replace(read(owned_probe_day_path,String),"\r\n"=>"\n")
for (needle,replacement) in (
    "desire_plan=food_desire_plan!("=>"desire_plan=Main.owned_probe_desire!(",
    "        items!==nothing && item_audit!(items,w)\n"=>"        items!==nothing && item_audit!(items,w)\n        Main.owned_probe_tick!(@lw_capture(),sec,now,plans,house_paused_ids,sleeping_ids)\n")
    length(findall(needle,owned_probe_day_code))==1 || error("observer anchor missing or repeated")
    global owned_probe_day_code=replace(owned_probe_day_code,needle=>replacement)
end
write(owned_probe_day_path,owned_probe_day_code)
include(joinpath(owned_probe_source,"integrations/lightweight_julia/native.jl"))
include(joinpath(owned_probe_source,"src/lw/decision/owned_food_outlook.jl"))
include(joinpath(owned_probe_source,"src/lw/decision/owned_food_review.jl"))

# Freeze only the current two decision functions under new names. No original
# function is redefined and no helper changes are injected into the real maps.
const owned_probe_current_desire=replace(read(joinpath(owned_probe_repo,"src/lw/decision/food_desire.jl"),String),"\r\n"=>"\n")
function owned_probe_function_block(code,start_marker,end_marker)
    length(findall(start_marker,code))==1 && length(findall(end_marker,code))==1 || error("decision extraction marker missing or repeated")
    first_index=first(findfirst(start_marker,code));end_index=first(findfirst(end_marker,code))
    first_index<end_index || error("decision extraction order")
    code[first_index:prevind(code,end_index)]
end
owned_probe_candidate_code=owned_probe_function_block(owned_probe_current_desire,
    "function food_desire_candidates(","function food_desire_plan!(")
owned_probe_candidate_code=replace(owned_probe_candidate_code,"function food_desire_candidates("=>"function owned_probe_candidates(";count=1)
owned_probe_plan_code=owned_probe_function_block(owned_probe_current_desire,
    "function food_desire_plan!(","function food_desire_result!(")
owned_probe_plan_code=replace(owned_probe_plan_code,"function food_desire_plan!("=>"function owned_probe_plan!(";count=1)
owned_probe_plan_code=replace(owned_probe_plan_code,"food_desire_candidates("=>"owned_probe_candidates(")
const owned_probe_functions_path=joinpath(owned_probe_output,"counterfactual_functions.jl")
write(owned_probe_functions_path,owned_probe_candidate_code*"\n"*owned_probe_plan_code)
include_string(Main,read(owned_probe_functions_path,String),owned_probe_functions_path)
const owned_probe_functions_hash=bytes2hex(sha256(read(owned_probe_functions_path)))
const owned_probe_instrumented_hash=checkpoint_code_hash()
const owned_probe_summaries=Any[]
for (day,actor,offsets) in owned_probe_cases
    case_name="day-"*lpad(string(day),3,'0');case_dir=joinpath(owned_probe_output,case_name);mkpath(case_dir)
    input=JSON3.read(read(joinpath(owned_probe_base,"input.json"),String),Dict{String,Any})
    input["config"]["days"]=day
    identity=deepcopy(input);delete!(identity["config"],"days")
    write(joinpath(case_dir,"input.json"),JSON3.write(input))
    checkpoint_path=joinpath(owned_probe_base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls")
    original=checkpoint_load(checkpoint_path,identity,owned_probe_original_hash,day)
    original.day==day-1 || error("wrong prior-day checkpoint")
    resume_path=joinpath(case_dir,"resume.jls")
    serialize(resume_path,merge(original,(code=owned_probe_instrumented_hash,)))
    owned_probe_actor[]=actor;owned_probe_start[]=(day-1)*Int(input["clock"]["day_us"])
    owned_probe_stop_sec[]=div(owned_probe_start[],1_000_000)+4000;owned_probe_offsets[]=offsets
    empty!(owned_probe_rows);after=nothing
    measured=@timed try
        native_main([joinpath(case_dir,"run"),"--spec",joinpath(case_dir,"input.json"),"--resume-from",resume_path])
        error("observer stop not reached")
    catch ex
        ex isa OwnedProbeFinished || rethrow()
        after=ex.snapshot
    end
    baseline_path=joinpath(owned_probe_baseline,case_name,"audit.json")
    baseline=JSON3.read(read(baseline_path,String),Dict{String,Any})
    baseline["source_hash"]==owned_probe_original_hash || error("baseline source mismatch")
    baseline["checkpoint_sha256"]==bytes2hex(sha256(read(checkpoint_path))) || error("baseline checkpoint mismatch")
    events_equal=after["events"]==baseline["end"]["events"]
    expected_offsets=collect(offsets);observed_offsets=[row["offset_seconds"] for row in owned_probe_rows]
    end_summary=copy(after);delete!(end_summary,"events")
    report=Dict("day"=>day,"actor"=>actor,"source_run"=>owned_probe_base,"baseline_audit"=>baseline_path,
        "source_hash"=>owned_probe_original_hash,"instrumented_hash"=>owned_probe_instrumented_hash,
        "checkpoint_sha256"=>bytes2hex(sha256(read(checkpoint_path))),"helper_hashes"=>owned_probe_helper_hashes,
        "counterfactual_functions_sha256"=>owned_probe_functions_hash,"elapsed_seconds"=>measured.time,
        "start_us"=>owned_probe_start[],"stop_us"=>after["us"],"all_actor_event_prefix_equal"=>events_equal,
        "event_count"=>length(after["events"]),"expected_offsets"=>expected_offsets,"observed_offsets"=>observed_offsets,
        "missing_offsets"=>setdiff(expected_offsets,observed_offsets),"probes"=>copy(owned_probe_rows),"end"=>end_summary,
        "limits"=>"Each counterfactual starts from a deepcopy of the exact original decision arguments, preserving aliases and RNG state. Its state and plan are discarded after recording. Original replay events are compared exactly with the prior observer-only baseline; full internal-state equality is not claimed. No day-end spoilage or performance conclusion from this 4000-second prefix.")
    write(joinpath(case_dir,"probes.json"),JSON3.write(report))
    events_equal || error("original event prefix changed by probe")
    sort(observed_offsets)==sort(expected_offsets) || error("expected same-moment probes missing or repeated; inspect probes.json")
    summary=Dict("day"=>day,"actor"=>actor,"all_actor_event_prefix_equal"=>events_equal,
        "event_count"=>length(after["events"]),"probe_count"=>length(owned_probe_rows),
        "missing_offsets"=>report["missing_offsets"],"elapsed_seconds"=>measured.time)
    push!(owned_probe_summaries,summary);println(JSON3.write(summary));flush(stdout)
    GC.gc()
end
owned_probe_hash(joinpath(owned_probe_base,"source/src"))==owned_probe_original_hash || error("original source changed")
write(joinpath(owned_probe_output,"completed.json"),JSON3.write(Dict("completed"=>true,
    "source_hash"=>owned_probe_original_hash,"instrumented_hash"=>owned_probe_instrumented_hash,
    "counterfactual_functions_sha256"=>owned_probe_functions_hash,"helper_hashes"=>owned_probe_helper_hashes,"cases"=>owned_probe_summaries)))
