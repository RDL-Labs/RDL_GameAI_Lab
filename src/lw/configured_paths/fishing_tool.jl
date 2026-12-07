# Temporary shared-tool teaching scaffold. Enabled only by an explicit
# scene.fishing_rod_item_id; absent by default. The rod's use and the communal
# home location are initial knowledge, not an autonomous learned convention.
# Replace this adapter with learned prerequisite/borrowing relations later.
# Decisions below consume the actor's item observation and own inventory only.
# All movement, pickup, retrieval and return use ordinary world executors.
const CONFIGURED_FISHING_TOOL_RULES=(contact_distance=1.25,record_limit=64)

function configured_fishing_tool_setup!(map,spec)
    id=get(spec,:fishing_rod_item_id,nothing)
    id===nothing && return nothing
    check(id isa Integer && !(id isa Bool) && id>0,"fishing_rod_item_id")
    state=get!(map,"configured_fishing_tool") do
        D("item_id"=>Int(id),"home"=>collect(spec.home),"availability"=>"unknown",
          "blocked"=>false,"held"=>false,"stored"=>false,"left_home"=>false,
          "used"=>false,"last_seen"=>nothing,"records"=>Any[],"counts"=>D())
    end
    check(state["item_id"]==id,"fishing_tool_knowledge_identity")
    state
end

function configured_fishing_tool_record!(state,event,now;kwargs...)
    counts=state["counts"];counts[event]=get(counts,event,0)+1
    push!(state["records"],merge(D("event"=>event,"us"=>now),D(string(k)=>v for (k,v) in kwargs)))
    length(state["records"])>CONFIGURED_FISHING_TOOL_RULES.record_limit && popfirst!(state["records"])
    nothing
end

configured_fishing_tool_state(map)=get(map,"configured_fishing_tool",nothing)
function configured_fishing_tool_blocked(map)
    state=configured_fishing_tool_state(map)
    state!==nothing && state["blocked"] && !state["held"]
end
function configured_fishing_tool_held(map)
    state=configured_fishing_tool_state(map)
    state!==nothing && state["held"]
end
function configured_fishing_tool_return_pending(map;at_home=false,fishing=false,returning=false)
    state=configured_fishing_tool_state(map)
    state!==nothing && at_home && (state["held"] || state["stored"]) &&
        (!fishing || returning)
end

function configured_fishing_tool_observe!(map,view,now;at_home=false)
    state=configured_fishing_tool_state(map)
    (state===nothing || view===nothing) && return state
    id=state["item_id"];own=get(view,"own",D())
    held=any(r->r["ref"]==id,get(own,"held",Any[]))
    stored=any(r->r["ref"]==id,get(own,"stored",Any[]))
    state["held"]=held;state["stored"]=stored
    held && !at_home && (state["left_home"]=true)
    seen=findfirst(r->r["ref"]==id,get(view,"visible",Any[]))
    prior=state["availability"]
    if held || stored
        state["availability"]=held ? "held" : "stored"
        state["blocked"]=false
        state["last_seen"]=nothing
    elseif seen!==nothing
        row=view["visible"][seen]
        free=get(row,"holder",nothing)===nothing && row["location"]==Int(ITEM_GROUND)
        # Remember observed carrying conditions as scalar snapshots, too. A
        # rejected pickup may become possible after unloading or recovery even
        # though the shared rod itself has not moved. No world state is read.
        own_load=get(view,"own_load",nothing);capacity=get(view,"carry_capacity",nothing)
        signature=Any[row["location"],get(row,"holder",nothing),
            own_load===nothing ? nothing : (get(own_load,"mass",nothing),get(own_load,"size",nothing),get(own_load,"count",nothing)),
            capacity===nothing ? nothing : (get(capacity,"mass",nothing),get(capacity,"size",nothing))]
        changed=state["last_seen"]!=signature
        state["last_seen"]=signature
        state["availability"]=free ? "observed_free" : "observed_busy"
        # A failed pickup is not retried every tick just because the same
        # observation remains. New availability evidence can reopen it.
        (!free || changed) && (state["blocked"]=!free)
    elseif at_home
        state["availability"]="not_observed_at_home"
        state["blocked"]=true
        state["last_seen"]=nothing
    end
    prior!=state["availability"] && configured_fishing_tool_record!(state,"observation_changed",now;
        availability=state["availability"])
    state
end

function configured_fishing_tool_action(action,role;kwargs...)
    merge(D("action"=>action,"method"=>"fishing_tool_"*role,
        "configured_rule"=>"shared_fishing_tool","configured_observation"=>true,
        "fishing_tool"=>true,"tool_role"=>role,"food_acquisition_success"=>false),
        D(string(k)=>v for (k,v) in kwargs))
end

# This teaching shortcut may replace navigation for its own prerequisite, or
# postpone an idle return home by one ordinary drop. It must not replace a
# selected bodily response, conversation, lesson or other task with fetching.
function configured_fishing_tool_can_replace(plan;returning_tool=false)
    any(get(plan,key,false) for key in ("learning_parent","trade_learning_parent",
        "social_vocabulary_training","facial_communication_repair","symbol_meeting","safety")) && return false
    get(plan,"social_peer",nothing)!==nothing && return false
    action=get(plan,"action",nothing)
    action in ("walk","run","scan","fish","rest") || return false
    rule=get(plan,"configured_rule",nothing)
    if rule!==nothing
        return returning_tool ? rule in ("personal_house_idle","fire_rest","quiet_night") :
            rule=="fishing_training_trial" && action=="fish"
    end
    get(plan,"configured_observation",false) && return false
    action!="rest" || returning_tool
end

# The same feasible direction observations used by ordinary movement. The
# destination is either a currently seen rod or the taught communal home;
# no unseen holder position is requested from the physical item world.
function configured_fishing_tool_approach(rows,forward,right,distance)
    viable=filter(r->r["cost"]!==nothing && get(r,"clear",true),rows)
    isempty(viable) && return configured_fishing_tool_action("scan","prepare")
    row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),
        right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
    configured_fishing_tool_action("walk","prepare";direction=parse(Int,row["ref"]),
        fishing_tool_target=D("forward"=>forward,"right"=>right,"distance"=>distance))
end

function configured_fishing_tool_plan!(map,view,position,yaw,rows,now;
        fishing=false,returning=false,at_home=false)
    state=configured_fishing_tool_observe!(map,view,now;at_home)
    state===nothing && return nothing
    id=state["item_id"]
    if configured_fishing_tool_return_pending(map;at_home,fishing,returning)
        # Retrieval is needed only if some other ordinary action stored the
        # loan. Returning it means dropping it into the shared physical world.
        return configured_fishing_tool_action(state["held"] ? "item_drop" : "item_retrieve","return";item_id=id)
    end
    (!fishing || returning || state["held"] || state["blocked"]) && return nothing
    if state["stored"] && at_home
        return configured_fishing_tool_action("item_retrieve","prepare";item_id=id)
    end
    seen=view===nothing ? nothing : findfirst(r->r["ref"]==id,get(view,"visible",Any[]))
    if seen!==nothing
        row=view["visible"][seen]
        free=get(row,"holder",nothing)===nothing && row["location"]==Int(ITEM_GROUND)
        free || return nothing
        if row["distance"]<=CONFIGURED_FISHING_TOOL_RULES.contact_distance
            return configured_fishing_tool_action("item_pickup","prepare";item_id=id)
        end
        return configured_fishing_tool_approach(rows,row["forward"],row["right"],row["distance"])
    end
    # An unknown tool can be sought at its taught location. An actual home
    # observation with no rod, or a visible other holder, already blocked it.
    dx=state["home"][1]-position[1];dz=state["home"][2]-position[2]
    sn,cs=sincosd(yaw)
    configured_fishing_tool_approach(rows,dx*sn+dz*cs,dx*cs-dz*sn,hypot(dx,dz))
end

function configured_fishing_tool_result!(map,plan,receipt,now)
    state=configured_fishing_tool_state(map)
    state===nothing && return nothing
    action=get(plan,"action",nothing)
    status=receipt isa AbstractDict ? get(receipt,"status",nothing) : receipt
    if action=="fish" && state["held"] && status in ("fishing","picked_up","no_catch")
        state["used"]=true
    end
    get(plan,"fishing_tool",false) || return nothing
    if action in ("item_pickup","item_retrieve","item_drop")
        if status in ("picked_up","retrieved")
            state["held"]=true;state["stored"]=false;state["blocked"]=false
            state["availability"]="held";state["last_seen"]=nothing
        elseif status=="dropped"
            state["held"]=false;state["stored"]=false;state["blocked"]=false
            state["left_home"]=false;state["used"]=false
            state["availability"]="observed_free";state["last_seen"]=Any[Int(ITEM_GROUND),nothing]
        elseif status=="unavailable"
            state["blocked"]=true
        end
        configured_fishing_tool_record!(state,"tool_operation",now;action,status,
            reason=receipt isa AbstractDict ? get(receipt,"reason",nothing) : nothing)
    end
    nothing
end

function configured_fishing_tool_snapshot(map)
    state=configured_fishing_tool_state(map)
    state===nothing ? nothing : deepcopy(state)
end
