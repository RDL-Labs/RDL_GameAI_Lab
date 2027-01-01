# 暫定固定: scene.personal_house_idle=false (既定)。用事のない拠点内の
# 休息を自宅へ移し、到着後だけ高レベル認知を省略する。所有する家の座標は
# 初期知識のショートカット。身体・呼びかけ・未決処理は継続監視する。
# 将来は帰宅MBと注意配分の学習へ置換。mb_map.configured_house に記録。
const HOUSE_IDLE_RULES=(max_demand=.35,wake_increase=.10,sleep_wake_demand=.80,
    records=64,arrival_fraction=.8,direct_range=1.25)

# The arrival area is inside the doorway, not the wider rain/sleep area.
# Allow only the rounding error of coordinates at the last partial stride.
function house_arrived(house,position)
    dist=hypot(house.x-position[1],house.z-position[2])
    roundoff=8eps(max(1.,abs(house.x),abs(house.z),abs(position[1]),abs(position[2])))
    dist<=house.radius*HOUSE_IDLE_RULES.arrival_fraction+roundoff
end

# 暫定固定: scene.house_storage_actors=[] が既定。壁付き局所村の個人食料庫。
# 既存の広場経由の荷下ろし意図だけを、自宅へ運ぶ用事に引き継ぐ。
# 休息先の抽選と入庫を分離し、移動は本人の通常の帰宅・入口観測を使う。
# configured_house.records と home_activity の実入庫に記録。将来は本人の
# 保管先MBから直接の持ち帰りと広場経由を比較する形に置換する。
function configured_house_stores(spec,houses,entry_enabled,shared)
    actors=get(spec,:house_storage_actors,())
    check((actors isa Tuple || actors isa AbstractVector) && allunique(actors) &&
        (isempty(actors) || (entry_enabled && !shared &&
            all(a->haskey(houses,a) && houses[a].owner==houses[a].storage_owner==a,actors))),
        "house_storage_requires_own_village_house")
    Dict(a=>houses[a] for a in actors)
end

function food_store_access(house_stores,actor,position,camp_access)
    store=get(house_stores,actor,nothing)
    store===nothing ? camp_access : house_arrived(store,position)
end

function configured_house_delivery(state,loaded,returning,at_camp,at_store,routine_enabled)
    loaded && (state["mode"]=="delivering" || (routine_enabled && returning && (at_camp || at_store)))
end

# 暫定固定 personal_house_idle の既存の最終接近。従来の開放型住居では
# 1.25 LW 以内から中心へ直進していた。壁ありの局所試験では通常の
# 通行判定を通った一歩だけを許し、遮られたら直前の候補を残す。
# 入口の正解を渡さない。帰宅MBへの移行時にこの補正も置き換える。
function configured_house_approach!(plan,target,house,w,actor,heading,ground,check_path)
    angle=rad2deg(atan(target["right"],target["forward"]))
    span=min(RDLBody.BODY_ACTION.walk_distance,max(0.,target["distance"]-house.radius*HOUSE_IDLE_RULES.arrival_fraction))
    if check_path
        origin=w.positions[actor]
        direction=sincos(deg2rad(mod(heading+angle+180,360)-180))
        movement_clear(w,origin,origin.+span.*direction,ground) || return false
    end
    plan["approach_angle"]=angle
    plan["approach_span"]=span
    true
end
configured_house_state()=D("mode"=>"active","day"=>-1,"demand"=>0.,
    "idle_ticks"=>0,"sleep_ticks"=>0,"travel_ticks"=>0,"entries"=>0,"wakeups"=>D(),"records"=>Any[])
configured_house_state!(map)=get!(configured_house_state,map,"configured_house")
function configured_house_transition!(state,mode,reason,now)
    state["mode"]==mode && return
    haskey(state,"entry_route") && configured_close_entry!(state,"interrupted",reason)
    push!(state["records"],D("us"=>now,"from"=>state["mode"],"to"=>mode,"reason"=>reason))
    length(state["records"])>HOUSE_IDLE_RULES.records && popfirst!(state["records"])
    state["mode"]=mode
end
function configured_house_wake!(state,now,day_us,demand;inside,notice=false,busy=false,danger=false,sleeping=false)
    reason=notice ? "communication" : busy ? "pending_work" : danger ? "danger" : !inside && state["mode"]=="idle" ? "left_house" :
        sleeping ? (demand>=HOUSE_IDLE_RULES.sleep_wake_demand ? "body" : nothing) :
        state["day"]!=div(now,day_us) ? "new_day" :
        state["mode"]!="delivering" && demand>min(HOUSE_IDLE_RULES.max_demand,state["demand"]+HOUSE_IDLE_RULES.wake_increase) ? "body" : nothing
    if reason!==nothing
        reason=="new_day" && (state["day"]=div(now,day_us))
        if state["mode"]!="active" || sleeping
            state["wakeups"][reason]=get(state["wakeups"],reason,0)+1
            configured_house_transition!(state,"active",reason,now)
        end
        return true
    end
    false
end
function configured_house_obligation(social,incidental,relation,items,actor,now;include_camp=true)
    get(social,"pending",nothing)!==nothing && return true
    if incidental!==nothing
        include_camp && configured_camp_trade_busy(incidental) && return true
        get(get(incidental,"social",D()),"pending",nothing)!==nothing && return true
        get(get(incidental,"configured_work_wait",D()),"target",nothing)!==nothing && return true
    end
    relation!==nothing && get(relation,"aid_delivery",nothing)!==nothing && return true
    items!==nothing && any(o->now<o["expires_us"] && (o["target"]==actor || o["proposer"]==actor),values(items["offers"]))
end
function configured_house_plan!(state,house,position,yaw,now,day_us,rows;
        eligible=false,blocked=false,demand=0.,entry_context=nothing,delivery=false)
    blocked && return nothing
    (delivery || eligible || state["mode"] in ("travelling","idle")) || return nothing
    # The demand limit gates optional rest, not an already chosen deposit.
    delivery || demand<=HOUSE_IDLE_RULES.max_demand || return nothing
    if delivery && state["mode"]!="delivering"
        state["day"]=div(now,day_us);state["demand"]=demand
        configured_house_transition!(state,"delivering","carry_to_storage",now)
    elseif state["mode"]=="active"
        state["day"]=div(now,day_us);state["demand"]=demand
        configured_house_transition!(state,"travelling","chores_finished",now)
    end
    dx,dz=house.x-position[1],house.z-position[2];distance=hypot(dx,dz)
    if house_arrived(house,position)
        # Only the ordinary deposit executor transfers cargo. Keep thinking
        # until it has succeeded. This is not a second camp-confirmation trial.
        delivery && return D("action"=>"deposit","method"=>"personal_house_deposit",
            "configured_rule"=>"personal_house_storage","configured_observation"=>true)
        if state["mode"]!="idle"
            state["entries"]+=1
            configured_house_transition!(state,"idle","arrived",now)
        end
        return D("action"=>"rest","method"=>"personal_house_rest","configured_rule"=>"personal_house_idle","configured_observation"=>true)
    end
    sn,cs=sincosd(yaw);forward=dx*sn+dz*cs;right=dx*cs-dz*sn
    target=D("forward"=>forward,"right"=>right,"distance"=>distance)
    focus=entry_context!==nothing && distance-house.radius<=RHO_DEFAULT_CLEARANCE ?
        configured_house_focus(entry_context,target,house.radius,position,yaw;house_id=get(house,:id,nothing),route_state=state,now) : nothing
    opening=focus===nothing ? nothing : focus.choice
    stride=focus===nothing ? nothing : get(focus,:stride,nothing)
    if stride===nothing && haskey(state,"entry_route")
        configured_close_entry!(state,"handed_off","left_local_approach")
    end
    if stride!==nothing
        direction=argmin(abs.(ANGLES.-stride.angle))-1
    elseif opening===nothing
        viable=filter(r->r["cost"]!==nothing && r["clear"],rows)
        isempty(viable) && return nothing
        row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
        direction=parse(Int,row["ref"])
    else
        # Preserve the coarse reporting bin, not its one-unit clearance gate.
        direction=argmin(abs.(ANGLES.-opening.candidate.angle))-1
    end
    state["travel_ticks"]+=1
    plan=D("action"=>"walk","direction"=>direction,"method"=>"personal_house_return",
        "configured_rule"=>delivery ? "personal_house_storage" : "personal_house_idle","configured_observation"=>true,
        "house_target"=>target)
    if focus!==nothing
        plan["entry_view"]=focus.view
        plan["entry_focus"]=(;distance,count=focus.count,rays=length(focus.view["samples"]),
            opening=opening===nothing ? nothing : opening.candidate,
            score=opening===nothing ? nothing : opening.field.expected)
        if focus.recall!==nothing
            plan["entry_focus"]=merge(plan["entry_focus"],(recall=focus.recall,))
        end
        if stride!==nothing
            plan["entry_stride"]=stride
            plan["approach_angle"]=stride.angle
            plan["approach_span"]=stride.span
        elseif opening!==nothing
            plan["approach_angle"]=opening.candidate.angle
            plan["approach_span"]=RDLBody.BODY_ACTION.walk_distance*(1-entry_context.world.bodies[entry_context.actor].damage)
        end
    end
    plan
end
function configured_house_idle_tick!(state,w,actor,counts,events,previous,phase,now)
    w.bodies[actor],_,_,_=step(w.bodies[actor],"rest",w.inventory[actor])
    counts[actor]["rest"]=get(counts[actor],"rest",0)+1
    state["idle_ticks"]+=1
    sig=(phase,"personal_house_idle")
    if get(previous,actor,nothing)!=sig
        push!(events,D("us"=>now,"actor"=>actor,"phase"=>phase,"purpose_family"=>nothing,
            "action"=>"rest","status"=>"performed","method"=>"personal_house_idle","selection_mode"=>"configured",
            "configured_rule"=>"personal_house_idle","target"=>nothing,"direction"=>nothing,"route"=>nothing,"landmark_color"=>nothing))
        previous[actor]=sig
    end
end
