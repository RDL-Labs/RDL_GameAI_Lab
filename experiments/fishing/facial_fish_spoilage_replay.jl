# Observer-only replay: keep original source/checkpoints immutable. No choices,
# RNG draws, meals, deadlines or world conditions are changed by these hooks.
using JSON3, Serialization, SHA
length(ARGS)==2 || error("usage: facial_fish_spoilage_replay.jl BASE FRESH_OUTPUT")
const fish_audit_base=abspath(ARGS[1])
const fish_audit_output=abspath(ARGS[2])
ispath(fish_audit_output) && error("fresh output required")
mkpath(fish_audit_output)
cp(joinpath(fish_audit_base,"source"),joinpath(fish_audit_output,"source"))
const fish_audit_source=joinpath(fish_audit_output,"source")
function fish_audit_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names if endswith(name,".jl")])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
const fish_audit_original_hash=fish_audit_hash(joinpath(fish_audit_source,"src"))
const fish_audit_actor=Ref("")
const fish_audit_start=Ref(0)
const fish_audit_stop_sec=Ref(0)
const fish_audit_rows=Any[]
const fish_audit_signatures=Dict{String,Any}()
struct FishAuditFinished <: Exception
    snapshot::Any
end
function fish_audit_record!(channel,signature,row)
    get(fish_audit_signatures,channel,nothing)==signature && return
    fish_audit_signatures[channel]=signature
    push!(fish_audit_rows,merge(Dict("channel"=>channel),row))
end
function fish_audit_desire!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested=false,processing=true,items=nothing)
    watched=a==fish_audit_actor[]
    before=watched ? Dict("us"=>now,"at_home"=>at_home,"position"=>collect(position),
        "requested_argument"=>requested,"eating_demand"=>food_eating_demand(gut,body_energy(body)),
        "physical_demand"=>body_demand(body),"can_ingest"=>gut===nothing || can_ingest(gut),
        "fish_facility_available"=>processing && food_facility_for(facilities,position,5)!==nothing,
        "inventory"=>copy(foods.inventory[a]),"stores"=>copy(stores),
        "prior_intent"=>deepcopy(get(get(map,"food_desire",Dict()),"intent",nothing)),
        "next_us"=>get(get(map,"food_desire",Dict()),"next_us",0)) : nothing
    plan=food_desire_plan!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested,processing,items)
    if watched
        before["effective_requested"]=requested && (gut===nothing || gut.macro_body===nothing || before["eating_demand"]>0)
        before["returned_plan"]=deepcopy(plan)
        state=get(map,"food_desire",Dict());records=get(state,"records",Any[])
        before["latest_decision"]=!isempty(records) && get(last(records),"us",-1)==now ? deepcopy(last(records)) : nothing
        signature=(at_home,requested,before["effective_requested"],before["can_ingest"],before["fish_facility_available"],
            copy(before["inventory"]),copy(before["stores"]),get(before["prior_intent"]===nothing ? Dict() : before["prior_intent"],"method",nothing),
            plan===nothing ? nothing : (get(plan,"action",nothing),get(plan,"method",nothing)),before["latest_decision"]===nothing ? nothing : now)
        fish_audit_record!("meal_gate",signature,before)
    end
    plan
end
function fish_audit_tick!(state,sec,now,plans,house_paused_ids,sleeping_ids)
    a=fish_audit_actor[];map=state[:mb_maps][a];foods=state[:foods];body=state[:w].bodies[a]
    house=get(map,"configured_house",Dict());plan=get(plans,a,Dict())
    signature=(get(house,"mode",nothing),copy(foods.inventory[a]),copy(foods.personal[a]),
        get(plan,"action",nothing),get(plan,"method",nothing),get(get(map,"food_desire",Dict()),"intent",nothing)===nothing,
        a in house_paused_ids,a in sleeping_ids)
    fish_audit_record!("post_tick",deepcopy(signature),Dict("us"=>now+1_000_000,"position"=>collect(state[:w].positions[a]),
        "inventory"=>copy(foods.inventory[a]),"stores"=>copy(foods.personal[a]),"house_mode"=>get(house,"mode",nothing),
        "house_demand_at_entry"=>get(house,"demand",nothing),"house_paused"=>a in house_paused_ids,
        "sleeping"=>a in sleeping_ids,"body"=>bodydict(body),"eating_demand"=>food_eating_demand(state[:guts][a],body_energy(body)),
        "action"=>get(plan,"action",nothing),"method"=>get(plan,"method",nothing)))
    if sec+1==fish_audit_stop_sec[]
        events=[deepcopy(e) for e in state[:events] if fish_audit_start[]<=e["us"]<(sec+1)*1_000_000]
        throw(FishAuditFinished(Dict("us"=>(sec+1)*1_000_000,"events"=>events,"body"=>bodydict(body),
            "inventory"=>copy(foods.inventory[a]),"stores"=>copy(foods.personal[a]),"counts"=>deepcopy(state[:counts][a]))))
    end
end
const fish_audit_day_path=joinpath(fish_audit_source,"src/lw/simulation/day.jl")
fish_audit_code=replace(read(fish_audit_day_path,String),"\r\n"=>"\n")
for (needle,replacement) in (
    "desire_plan=food_desire_plan!("=>"desire_plan=Main.fish_audit_desire!(",
    "        items!==nothing && item_audit!(items,w)\n"=>"        items!==nothing && item_audit!(items,w)\n        Main.fish_audit_tick!(@lw_capture(),sec,now,plans,house_paused_ids,sleeping_ids)\n")
    length(findall(needle,fish_audit_code))==1 || error("observer anchor missing or repeated")
    global fish_audit_code=replace(fish_audit_code,needle=>replacement)
end
write(fish_audit_day_path,fish_audit_code)
include(joinpath(fish_audit_source,"integrations/lightweight_julia/native.jl"))
const fish_audit_instrumented_hash=checkpoint_code_hash()
const fish_audit_expected=JSON3.read(read(joinpath(fish_audit_base,"run/result.json"),String),Dict{String,Any})
const fish_audit_summaries=Any[]
for (day,actor) in ((25,"npc_d"),(36,"npc_c"))
    case_dir=joinpath(fish_audit_output,"day-"*lpad(string(day),3,'0'));mkpath(case_dir)
    input=JSON3.read(read(joinpath(fish_audit_base,"input.json"),String),Dict{String,Any})
    input["config"]["days"]=day
    identity=deepcopy(input);delete!(identity["config"],"days")
    write(joinpath(case_dir,"input.json"),JSON3.write(input))
    original_path=joinpath(fish_audit_base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls")
    original=checkpoint_load(original_path,identity,fish_audit_original_hash,day)
    resume_path=joinpath(case_dir,"resume.jls")
    serialize(resume_path,merge(original,(code=fish_audit_instrumented_hash,)))
    fish_audit_actor[]=actor;fish_audit_start[]=(day-1)*Int(input["clock"]["day_us"])
    fish_audit_stop_sec[]=div(fish_audit_start[],1_000_000)+4000
    empty!(fish_audit_rows);empty!(fish_audit_signatures)
    after=nothing
    measured=@timed try
        native_main([joinpath(case_dir,"run"),"--spec",joinpath(case_dir,"input.json"),"--resume-from",resume_path])
        error("observer stop not reached")
    catch ex
        ex isa FishAuditFinished || rethrow()
        after=ex.snapshot
    end
    expected=[e for e in fish_audit_expected["events"] if fish_audit_start[]<=e["us"]<after["us"]]
    events_equal=after["events"]==expected
    report=Dict("day"=>day,"actor"=>actor,"start_us"=>fish_audit_start[],"stop_us"=>after["us"],
        "source_hash"=>fish_audit_original_hash,"instrumented_hash"=>fish_audit_instrumented_hash,
        "checkpoint_sha256"=>bytes2hex(sha256(read(original_path))),"elapsed_seconds"=>measured.time,
        "all_actor_event_prefix_equal"=>events_equal,"event_count"=>length(expected),
        "observations"=>copy(fish_audit_rows),"end"=>after,
        "limits"=>"Observer-only prefix replay through 4000 seconds; validates all actor action event prefixes, not every internal state/RNG. No final day consolidation is run.")
    write(joinpath(case_dir,"audit.json"),JSON3.write(report))
    events_equal || error("event prefix differs")
    summary=Dict("day"=>day,"actor"=>actor,"event_prefix_equal"=>events_equal,"elapsed_seconds"=>measured.time,"observations"=>length(fish_audit_rows))
    push!(fish_audit_summaries,summary);println(JSON3.write(summary));flush(stdout)
    GC.gc()
end
write(joinpath(fish_audit_output,"completed.json"),JSON3.write(Dict("completed"=>true,"cases"=>fish_audit_summaries)))
