# Observer-only replay. Patch a new copy, never the frozen source or checkpoints.
using JSON3, Serialization, SHA
length(ARGS)==2 || error("usage: camp_call_no_reply_audit.jl BASE_RUN FRESH_OUTPUT")
const audit_base=abspath(ARGS[1]);const audit_out=abspath(ARGS[2])
ispath(audit_out) && error("fresh output required")
mkpath(audit_out);cp(joinpath(audit_base,"source"),joinpath(audit_out,"source"))
cp(joinpath(audit_base,"input.json"),joinpath(audit_out,"input.json"))
cp(@__FILE__,joinpath(audit_out,"runner.jl"))
const audit_root=joinpath(audit_out,"source/src")
function audit_patch(path,changes)
    source=replace(read(path,String),"\r\n"=>"\n")
    for (before,after) in changes
        length(findall(before,source))==1 || error("expected one hook in $path: $before")
        source=replace(source,before=>after)
    end
    write(path,source)
end
const audit_support=raw"""
const CALL_AUDIT=Dict{String,Any}()
const CALL_AUDIT_ATTEMPT=Ref{Any}(nothing)
const CALL_AUDIT_DAY=Ref{Any}(nothing)
function call_audit_note!(key,value)
    CALL_AUDIT_ATTEMPT[]===nothing || (CALL_AUDIT_ATTEMPT[][key]=deepcopy(value))
    nothing
end
call_audit_fail!(reason)=(call_audit_note!("reason",reason);nothing)
function call_audit_flags(actor,states,maps,world,foods,now,in_camp,sleeping,busy)
    env=CALL_AUDIT_DAY[]
    social=env.states[actor];incidental=states[actor]
    relation=env.relations===nothing ? nothing : env.relations[actor]
    focus=get(maps[actor],"task_focus",D())
    Dict{String,Any}("in_camp"=>in_camp(actor),"hearing"=>world.hearing[actor],
        "sleeping"=>sleeping(actor),"busy"=>busy(actor),"alive"=>body_alive(world.bodies[actor]),
        "meeting"=>get(get(incidental,"camp_trade",D()),"meeting",nothing)!==nothing,
        "pending_action"=>haskey(env.pending,actor),
        "focus_working"=>configured_camp_trade_working(maps[actor]),
        "focus_action"=>get(get(focus,"plan",D()),"action",nothing),
        "processing_progress"=>get(foods.progress,actor,(0,0)),
        "social_pending"=>get(social,"pending",nothing)!==nothing,
        "item_social_pending"=>get(get(incidental,"social",D()),"pending",nothing)!==nothing,
        "work_wait"=>get(get(incidental,"configured_work_wait",D()),"target",nothing)!==nothing,
        "aid_delivery"=>relation!==nothing && get(relation,"aid_delivery",nothing)!==nothing,
        "item_offer"=>env.items!==nothing && any(o->now<o["expires_us"] && (o["target"]==actor || o["proposer"]==actor),values(env.items["offers"])),
        "stock"=>copy(foods.personal[actor]),"held"=>copy(foods.inventory[actor]),
        "recall"=>trade_request_recall(maps[actor]),"position"=>world.positions[actor])
end
function call_audit_window!(event,states,maps,world,foods,now,in_camp,sleeping,busy)
    CALL_AUDIT_ATTEMPT[]=nothing
    record=get!(CALL_AUDIT,event["id"]) do
        Dict{String,Any}("id"=>event["id"],"caller"=>event["caller"],
            "direction"=>get(event,"direction","buy"),"kind"=>event["kind"],
            "created_us"=>event["created_us"],"expires_us"=>event["expires_us"],
            "offered"=>deepcopy(event["offered"]),"processing_inputs"=>deepcopy(get(event,"processing_inputs",nothing)),
            "addressee"=>event["addressee"],"row"=>deepcopy(get(event,"row",nothing)),
            "peers"=>Dict{String,Any}())
    end
    for actor in sort!(collect(keys(states)))
        actor==event["caller"] && continue
        flags=call_audit_flags(actor,states,maps,world,foods,now,in_camp,sleeping,busy)
        peer=get!(record["peers"],actor) do
            Dict{String,Any}("first_window"=>deepcopy(flags),"ticks"=>0,"in_camp_ticks"=>0,
                "awake_free_in_camp_ticks"=>0,"after_heard_awake_free_ticks"=>0,"attempt"=>nothing)
        end
        peer["ticks"]+=1;peer["in_camp_ticks"]+=flags["in_camp"]
        available=flags["in_camp"] && flags["hearing"] && !flags["sleeping"] && !flags["busy"] && !flags["meeting"] && flags["alive"]
        peer["awake_free_in_camp_ticks"]+=available
        peer["after_heard_awake_free_ticks"]+=available && actor in event["heard"]
    end
end
function call_audit_heard!(event,actor,states,maps,world,foods,now,in_camp,sleeping,busy)
    record=CALL_AUDIT[event["id"]]
    flags=call_audit_flags(actor,states,maps,world,foods,now,in_camp,sleeping,busy)
    flags["us"]=now
    flags["caller_state"]=call_audit_flags(event["caller"],states,maps,world,foods,now,in_camp,sleeping,busy)
    flags["reason"]=flags["sleeping"] ? "sleeping" :
        event["addressee"]!==nothing && event["addressee"]!=actor ? "different_addressee" :
        flags["busy"] ? "busy" : flags["meeting"] ? "meeting" : !flags["alive"] ? "not_alive" : "evaluating"
    caller_flags=flags["caller_state"]
    if flags["reason"]=="evaluating" && get(event,"direction","buy")=="sell" &&
        (caller_flags["sleeping"] || caller_flags["busy"] || !caller_flags["alive"])
        flags["reason"]="seller_unavailable"
    end
    record["peers"][actor]["attempt"]=flags
    CALL_AUDIT_ATTEMPT[]=flags
end
"""
const audit_calls_path=joinpath(audit_root,"lw/configured_paths/camp_trade_calls.jl")
audit_patch(audit_calls_path,[
    "event[\"created_us\"]<now && in_camp(caller) || continue"=>
        "event[\"created_us\"]<now && in_camp(caller) || continue\n        call_audit_window!(event,states,maps,world,foods,now,in_camp,sleeping,busy)",
    "push!(event[\"heard\"],peer)"=>
        "call_audit_heard!(event,peer,states,maps,world,foods,now,in_camp,sleeping,busy)\n            push!(event[\"heard\"],peer)",
    "kind in trade_request_recall(map) || return nothing"=>
        "kind in trade_request_recall(map) || return call_audit_fail!(\"requested_kind_not_recalled\")",
    "isempty(supplies) && return nothing"=>
        "call_audit_note!(\"supplies\",supplies)\n    call_audit_note!(\"open_terms\",open_terms)\n    isempty(supplies) && return call_audit_fail!(\"no_supply\")",
    "available===nothing && return nothing"=>
        "available===nothing && return call_audit_fail!(\"supplier_processing_without_payment\")",
    "return (wanted=nothing,gradient=D(\"total\"=>0.,\"stage\"=>\"terms_pending\"),supply=supplies[available])"=>
        "call_audit_note!(\"reason\",\"terms_pending_reply\")\n        return (wanted=nothing,gradient=D(\"total\"=>0.,\"stage\"=>\"terms_pending\"),supply=supplies[available])",
    "    best\nend\nconfigured_camp_trade_busy"=>
        "    call_audit_note!(\"reason\",best===nothing ? \"no_positive_payment_candidate\" : \"valued_reply\")\n    call_audit_note!(\"best\",best)\n    best\nend\nconfigured_camp_trade_busy"
])
write(audit_calls_path,audit_support*"\n"*read(audit_calls_path,String))
audit_patch(joinpath(audit_root,"lw/configured_paths/camp_surplus_local.jl"),[
    "foods.personal[seller][kind]>=row[\"quantity\"] || return nothing"=>
        "foods.personal[seller][kind]>=row[\"quantity\"] || return call_audit_fail!(\"seller_stock_missing\")",
    "kind in trade_request_recall(maps[buyer]) || return nothing"=>
        "kind in trade_request_recall(maps[buyer]) || return call_audit_fail!(\"sale_kind_not_recalled\")",
    "weight>0 || return nothing"=>
        "call_audit_note!(\"weight_without_kitchen\",weight)\n    weight>0 || return call_audit_fail!(\"sale_weight_nonpositive\")",
    "gradient[\"total\"]>0 || return nothing"=>
        "call_audit_note!(\"gradient\",gradient)\n    gradient[\"total\"]>0 || return call_audit_fail!(\"sale_gradient_nonpositive\")\n    call_audit_note!(\"reason\",\"sale_reply\")"
])
audit_patch(joinpath(audit_root,"lw/simulation/day.jl"),[
    "            configured_camp_trade_tick!(incidental_items,mb_maps,w,foods,guts,relations,now,camp_inside,"=>
        "            CALL_AUDIT_DAY[]=(;pending,states,relations,items)\n            configured_camp_trade_tick!(incidental_items,mb_maps,w,foods,guts,relations,now,camp_inside,"
])
# Flush diagnostics after each already-existing daily save; no persistent state additions.
audit_patch(joinpath(audit_root,"lw/simulation/checkpoint.jl"),[
    "        mv(temp,path)"=>
        "        mv(temp,path)\n        write(joinpath(dirname(dir),\"audit.json\"),JSON3.write(CALL_AUDIT))\n        println(\"AUDIT day=\",day,\" calls=\",length(CALL_AUDIT));flush(stdout)"
])
include(joinpath(audit_out,"source/integrations/lightweight_julia/native.jl"))
const audit_timing=@timed native_main([joinpath(audit_out,"run"),"--spec",joinpath(audit_out,"input.json"),"--checkpoint-dir",joinpath(audit_out,"checkpoints")])
function audit_state_hash(value)
    buffer=IOBuffer();serialize(buffer,value);bytes2hex(sha256(take!(buffer)))
end
audit_comparisons=Any[]
for audit_day in 1:10
    name="day-"*lpad(audit_day,3,'0')*".jls"
    original=deserialize(joinpath(audit_base,"checkpoints",name))
    replay=deserialize(joinpath(audit_out,"checkpoints",name))
    original_hash=audit_state_hash(original.state);replay_hash=audit_state_hash(replay.state)
    different_fields=String[]
    if original_hash!=replay_hash
        for key in keys(original.state)
            audit_state_hash(original.state[key])==audit_state_hash(replay.state[key]) || push!(different_fields,string(key))
        end
    end
    push!(audit_comparisons,(day=audit_day,original_hash,replay_hash,serialized_state_equal=original_hash==replay_hash,different_fields=sort(different_fields)))
end
write(joinpath(audit_out,"verification.json"),JSON3.write(audit_comparisons))
write(joinpath(audit_out,"completed.json"),JSON3.write((calls=length(CALL_AUDIT),seconds=audit_timing.time,bytes=audit_timing.bytes,gctime=audit_timing.gctime)))
println("Completed calls=",length(CALL_AUDIT)," checkpoint byte matches=",count(r->r.serialized_state_equal,audit_comparisons));flush(stdout)
