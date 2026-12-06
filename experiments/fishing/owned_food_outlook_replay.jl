# Local changed-source replay of D25/C36 from the original D24/C35 checkpoints.
# Only the four declared implementation files and observer hooks enter a fresh
# source copy. Original source, checkpoints and observer-only audit stay intact.
using JSON3, Serialization, SHA
2<=length(ARGS)<=3 || error("usage: owned_food_outlook_replay.jl BASE FRESH_OUTPUT [REPO]")
const owned_audit_base=abspath(ARGS[1])
const owned_audit_output=abspath(ARGS[2])
const owned_audit_repo=length(ARGS)==3 ? abspath(ARGS[3]) : normpath(joinpath(@__DIR__,"../.."))
const owned_audit_cases=((25,"npc_d"),(36,"npc_c"))
const owned_audit_overlay_paths=("src/lw/decision/food_desire.jl",
    "src/lw/decision/owned_food_outlook.jl","src/lw/decision/owned_food_review.jl",
    "src/lw/simulation/day.jl")
ispath(owned_audit_output) && error("fresh output required")
all(path->isfile(joinpath(owned_audit_repo,path)),owned_audit_overlay_paths) || error("implementation overlay incomplete")
mkpath(owned_audit_output)
cp(joinpath(owned_audit_base,"source"),joinpath(owned_audit_output,"source"))
const owned_audit_source=joinpath(owned_audit_output,"source")
function owned_audit_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names if endswith(name,".jl")])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
function owned_audit_unchanged_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names
        if !(replace(relpath(joinpath(folder,name),root),'\\'=>'/') in owned_audit_overlay_paths)])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
const owned_audit_original_hash=owned_audit_hash(joinpath(owned_audit_source,"src"))
const owned_audit_original_unchanged_hash=owned_audit_unchanged_hash(owned_audit_source)

# Deserialize and validate under the exact original definitions BEFORE changing
# the copied source. The child also checks input identity, Julia version and day.
# Its process boundary keeps original definitions out of the changed replay.
const owned_audit_validation_script=joinpath(owned_audit_output,"validate_original.jl")
const owned_audit_validation_path=joinpath(owned_audit_output,"original_validation.json")
write(owned_audit_validation_script,join([
    "using JSON3, Serialization, SHA",
    "include("*repr(joinpath(owned_audit_source,"integrations/lightweight_julia/native.jl"))*")",
    "expected_hash="*repr(owned_audit_original_hash),
    "checkpoint_code_hash()==expected_hash || error(\"original source hash changed before validation\")",
    "audit_base="*repr(owned_audit_base),
    "audit_rows=Any[]",
    "for (day,actor) in ((25,\"npc_d\"),(36,\"npc_c\"))",
    "    input=JSON3.read(read(joinpath(audit_base,\"input.json\"),String),Dict{String,Any})",
    "    identity=deepcopy(input);delete!(identity[\"config\"],\"days\")",
    "    path=joinpath(audit_base,\"checkpoints/day-\"*lpad(string(day-1),3,'0')*\".jls\")",
    "    saved=checkpoint_load(path,identity,expected_hash,day)",
    "    saved.day==day-1 || error(\"wrong prior-day checkpoint\")",
    "    haskey(saved.state[:mb_maps],actor) || error(\"missing watched actor\")",
    "    push!(audit_rows,Dict(\"day\"=>day,\"actor\"=>actor,\"checkpoint_day\"=>saved.day,\"checkpoint_sha256\"=>bytes2hex(sha256(read(path))),\"source_hash\"=>saved.code,\"validated\"=>true))",
    "end",
    "write("*repr(owned_audit_validation_path)*",JSON3.write(Dict(\"validated\"=>true,\"cases\"=>audit_rows)))"
],"\n")*"\n")
const owned_audit_validation_seconds=@elapsed open(joinpath(owned_audit_output,"original_validation.log"),"w") do output
    project=Base.active_project()
    command=project===nothing ? `$(Base.julia_cmd()) --startup-file=no $owned_audit_validation_script` :
        `$(Base.julia_cmd()) --startup-file=no --project=$(dirname(project)) $owned_audit_validation_script`
    run(pipeline(command;stdout=output,stderr=output))
end
const owned_audit_validation=JSON3.read(read(owned_audit_validation_path,String),Dict{String,Any})
owned_audit_validation["validated"] || error("original checkpoint validation failed")
owned_audit_hash(joinpath(owned_audit_source,"src"))==owned_audit_original_hash || error("source changed during original validation")

const owned_audit_overlay=Any[]
for relative in owned_audit_overlay_paths
    destination=joinpath(owned_audit_source,relative)
    prior=isfile(destination) ? bytes2hex(sha256(read(destination))) : nothing
    cp(joinpath(owned_audit_repo,relative),destination;force=true)
    push!(owned_audit_overlay,Dict("path"=>relative,"original_sha256"=>prior,"overlay_sha256"=>bytes2hex(sha256(read(destination)))))
end
const owned_audit_changed_hash=owned_audit_hash(joinpath(owned_audit_source,"src"))
owned_audit_unchanged_hash(owned_audit_source)==owned_audit_original_unchanged_hash || error("undeclared implementation overlay")
const owned_audit_actor=Ref("")
const owned_audit_start=Ref(0)
const owned_audit_stop_sec=Ref(0)
const owned_audit_rows=Any[]
const owned_audit_signatures=Dict{String,Any}()
struct OwnedFoodAuditFinished <: Exception
    snapshot::Any
end
function owned_audit_outlook(map;history=false)
    state=get(map,"owned_food_outlook",nothing)
    state===nothing && return nothing
    history && return deepcopy(state)
    snapshot=Dict{String,Any}(string(key)=>deepcopy(value) for (key,value) in state if key!="records")
    records=get(state,"records",Any[])
    snapshot["record_count"]=length(records)
    snapshot["latest_record"]=isempty(records) ? nothing : deepcopy(last(records))
    snapshot
end
function owned_audit_record!(channel,signature,row)
    get(owned_audit_signatures,channel,nothing)==signature && return
    owned_audit_signatures[channel]=deepcopy(signature)
    push!(owned_audit_rows,merge(Dict("channel"=>channel),row))
end
function owned_audit_desire!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested=false,processing=true,items=nothing)
    watched=a==owned_audit_actor[]
    before=watched ? Dict("us"=>now,"offset_seconds"=>div(now-owned_audit_start[],1_000_000),
        "at_home"=>at_home,"position"=>collect(position),"requested_argument"=>requested,
        "eating_demand"=>food_eating_demand(gut,body_energy(body)),"physical_demand"=>body_demand(body),
        "can_ingest"=>gut===nothing || can_ingest(gut),
        "fish_facility_available"=>processing && food_facility_for(facilities,position,5)!==nothing,
        "inventory"=>copy(foods.inventory[a]),"stores"=>copy(stores),
        "prior_intent"=>deepcopy(get(get(map,"food_desire",Dict()),"intent",nothing)),
        "next_us"=>get(get(map,"food_desire",Dict()),"next_us",0),
        "owned_food_outlook_before"=>owned_audit_outlook(map)) : nothing
    plan=food_desire_plan!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested,processing,items)
    if watched
        before["effective_requested"]=requested && (gut===nothing || gut.macro_body===nothing || before["eating_demand"]>0)
        before["returned_plan"]=deepcopy(plan)
        before["owned_food_outlook"]=owned_audit_outlook(map)
        before["owned_food_outlook_enabled"]=get(map,"owned_food_outlook_enabled",nothing)
        state=get(map,"food_desire",Dict());records=get(state,"records",Any[])
        before["latest_decision"]=!isempty(records) && get(last(records),"us",-1)==now ? deepcopy(last(records)) : nothing
        signature=(at_home,requested,before["effective_requested"],before["can_ingest"],before["fish_facility_available"],
            before["inventory"],before["stores"],get(before["prior_intent"]===nothing ? Dict() : before["prior_intent"],"method",nothing),
            plan===nothing ? nothing : (get(plan,"action",nothing),get(plan,"method",nothing)),
            before["latest_decision"]===nothing ? nothing : now,before["owned_food_outlook"])
        owned_audit_record!("meal_gate",signature,before)
    end
    plan
end
function owned_audit_tick!(state,sec,now,plans,house_paused_ids,sleeping_ids)
    a=owned_audit_actor[];map=state[:mb_maps][a];foods=state[:foods];body=state[:w].bodies[a]
    house=get(map,"configured_house",Dict());plan=get(plans,a,Dict());outlook=owned_audit_outlook(map)
    signature=(get(house,"mode",nothing),copy(foods.inventory[a]),copy(foods.personal[a]),
        get(plan,"action",nothing),get(plan,"method",nothing),get(get(map,"food_desire",Dict()),"intent",nothing)===nothing,
        a in house_paused_ids,a in sleeping_ids,outlook)
    owned_audit_record!("post_tick",signature,Dict("us"=>now+1_000_000,
        "offset_seconds"=>div(now+1_000_000-owned_audit_start[],1_000_000),"position"=>collect(state[:w].positions[a]),
        "inventory"=>copy(foods.inventory[a]),"stores"=>copy(foods.personal[a]),"house_mode"=>get(house,"mode",nothing),
        "house_demand_at_entry"=>get(house,"demand",nothing),"house_paused"=>a in house_paused_ids,
        "sleeping"=>a in sleeping_ids,"body"=>bodydict(body),"eating_demand"=>food_eating_demand(state[:guts][a],body_energy(body)),
        "action"=>get(plan,"action",nothing),"method"=>get(plan,"method",nothing),"owned_food_outlook"=>outlook))
    if sec+1==owned_audit_stop_sec[]
        events=[deepcopy(e) for e in state[:events] if owned_audit_start[]<=e["us"]<(sec+1)*1_000_000]
        owner_events=filter(e->get(e,"actor",nothing)==a,events)
        throw(OwnedFoodAuditFinished(Dict("us"=>(sec+1)*1_000_000,"all_actor_event_count"=>length(events),
            "events"=>owner_events,"body"=>bodydict(body),"inventory"=>copy(foods.inventory[a]),
            "stores"=>copy(foods.personal[a]),"counts"=>deepcopy(state[:counts][a]),
            "house"=>deepcopy(house),"food_desire"=>deepcopy(get(map,"food_desire",nothing)),
            "owned_food_outlook"=>owned_audit_outlook(map;history=true))))
    end
end

# The same two observer anchors as facial_fish_spoilage_replay.jl. These only
# copy observations and stop after the requested prefix; they draw no RNG.
const owned_audit_day_path=joinpath(owned_audit_source,"src/lw/simulation/day.jl")
owned_audit_code=replace(read(owned_audit_day_path,String),"\r\n"=>"\n")
for (needle,replacement) in (
    "desire_plan=food_desire_plan!("=>"desire_plan=Main.owned_audit_desire!(",
    "        items!==nothing && item_audit!(items,w)\n"=>"        items!==nothing && item_audit!(items,w)\n        Main.owned_audit_tick!(@lw_capture(),sec,now,plans,house_paused_ids,sleeping_ids)\n")
    length(findall(needle,owned_audit_code))==1 || error("observer anchor missing or repeated")
    global owned_audit_code=replace(owned_audit_code,needle=>replacement)
end
write(owned_audit_day_path,owned_audit_code)
owned_audit_unchanged_hash(owned_audit_source)==owned_audit_original_unchanged_hash || error("observer changed an undeclared file")
include(joinpath(owned_audit_source,"integrations/lightweight_julia/native.jl"))
const owned_audit_instrumented_hash=checkpoint_code_hash()
const owned_audit_summaries=Any[]
for (day,actor) in owned_audit_cases
    case_dir=joinpath(owned_audit_output,"day-"*lpad(string(day),3,'0'));mkpath(case_dir)
    input=JSON3.read(read(joinpath(owned_audit_base,"input.json"),String),Dict{String,Any})
    input["config"]["days"]=day
    identity=deepcopy(input);delete!(identity["config"],"days")
    write(joinpath(case_dir,"input.json"),JSON3.write(input))
    original_path=joinpath(owned_audit_base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls")
    original=checkpoint_load(original_path,identity,owned_audit_original_hash,day)
    original.day==day-1 || error("wrong prior-day checkpoint")
    validated=only(filter(row->row["day"]==day,owned_audit_validation["cases"]))
    bytes2hex(sha256(read(original_path)))==validated["checkpoint_sha256"] || error("original checkpoint changed since validation")
    initial_map=original.state[:mb_maps][actor]
    initial=Dict("owned_food_outlook"=>owned_audit_outlook(initial_map;history=true),
        "owned_food_outlook_enabled"=>get(initial_map,"owned_food_outlook_enabled",nothing),
        "house"=>deepcopy(get(initial_map,"configured_house",nothing)),
        "inventory"=>copy(original.state[:foods].inventory[actor]),"stores"=>copy(original.state[:foods].personal[actor]),
        "counts"=>deepcopy(original.state[:counts][actor]))
    resume_path=joinpath(case_dir,"resume.jls")
    serialize(resume_path,merge(original,(code=owned_audit_instrumented_hash,)))
    owned_audit_actor[]=actor;owned_audit_start[]=(day-1)*Int(input["clock"]["day_us"])
    owned_audit_stop_sec[]=div(owned_audit_start[],1_000_000)+4000
    empty!(owned_audit_rows);empty!(owned_audit_signatures)
    after=nothing
    measured=@timed try
        native_main([joinpath(case_dir,"run"),"--spec",joinpath(case_dir,"input.json"),"--resume-from",resume_path])
        error("observer stop not reached")
    catch ex
        ex isa OwnedFoodAuditFinished || rethrow()
        after=ex.snapshot
    end
    action_delta=Dict(key=>value-get(initial["counts"],key,0) for (key,value) in after["counts"] if value!=get(initial["counts"],key,0))
    report=Dict("day"=>day,"actor"=>actor,"start_us"=>owned_audit_start[],"stop_us"=>after["us"],
        "source_run"=>owned_audit_base,"source_hash"=>owned_audit_original_hash,"changed_hash"=>owned_audit_changed_hash,
        "instrumented_hash"=>owned_audit_instrumented_hash,"implementation_overlay"=>owned_audit_overlay,
        "unchanged_files_hash"=>owned_audit_original_unchanged_hash,"unchanged_files_verified"=>true,
        "checkpoint_validation"=>validated,"elapsed_seconds"=>measured.time,"validation_seconds"=>owned_audit_validation_seconds,
        "initial"=>initial,"observations"=>copy(owned_audit_rows),"action_counts"=>action_delta,"end"=>after,
        "limits"=>"Changed-source replay of 4000 seconds from validated original checkpoints; behavior may differ from baseline. Observer snapshots contain full current forecast and latest record; full bounded outlook history is retained at the end. No final-day consolidation or spoilage result. Elapsed time includes instrumentation/compilation and is not a performance comparison.")
    write(joinpath(case_dir,"audit.json"),JSON3.write(report))
    summary=Dict("day"=>day,"actor"=>actor,"elapsed_seconds"=>measured.time,"observations"=>length(owned_audit_rows),
        "all_actor_event_count"=>after["all_actor_event_count"],"owner_event_count"=>length(after["events"]),
        "action_counts"=>action_delta,"end_inventory"=>after["inventory"],"end_stores"=>after["stores"],
        "house_mode"=>get(after["house"],"mode",nothing))
    push!(owned_audit_summaries,summary);println(JSON3.write(summary));flush(stdout)
    GC.gc()
end
owned_audit_hash(joinpath(owned_audit_base,"source/src"))==owned_audit_original_hash || error("original source changed")
owned_audit_unchanged_hash(joinpath(owned_audit_base,"source"))==owned_audit_original_unchanged_hash || error("original non-overlay files changed")
write(joinpath(owned_audit_output,"completed.json"),JSON3.write(Dict("completed"=>true,"source_run"=>owned_audit_base,
    "source_hash"=>owned_audit_original_hash,"changed_hash"=>owned_audit_changed_hash,"instrumented_hash"=>owned_audit_instrumented_hash,
    "unchanged_files_hash"=>owned_audit_original_unchanged_hash,"unchanged_files_verified"=>true,
    "implementation_overlay"=>owned_audit_overlay,"original_validation"=>owned_audit_validation,"cases"=>owned_audit_summaries)))
