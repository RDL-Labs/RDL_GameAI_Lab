# 暫定固定: scene.symbol_requested_meeting=false（既定）。各自の呼び名を実物と
# 示す機会、教官への集合、共同注意、実演/返答/告知の進行だけを設定経路へ隔離。
# 日次開催はしない。本人の未解決な語の確認需要から共通選択で要請した場合のみ
# 会議を開く。初版は相手だけで修復する実行プランナーがないため保留/教官要請。
# 教材は要請者の実手持ちで、倉庫から出す場合も通常retrieveを実行する。
# 将来は発話/参加/教示の目的と費用を通常MBへ移す。教官の固定注視は公開の
# 発話者と展示だけを向き、他人の辞書や私有在庫は教官へ渡さない。
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
const SYMBOL_REQUESTED_RUNTIME_RULES=(arrival_radius=SYMBOL_MEETING_RULES.arrival_radius,
    arrival_tolerance=SYMBOL_MEETING_RULES.arrival_tolerance,
    view_turn_degrees=SYMBOL_MEETING_RULES.view_turn_degrees,
    max_demand=SYMBOL_MEETING_RULES.max_demand,records=SYMBOL_MEETING_RULES.records)

function configured_symbol_requested_runtime_record!(owner,event,now;kwargs...)
    counter=owner["counters"];counter[event]=get(counter,event,0)+1
    push!(owner["records"],D("event"=>event,"us"=>Int(now),(string(k)=>v for (k,v) in kwargs)...))
    length(owner["records"])>SYMBOL_REQUESTED_RUNTIME_RULES.records && popfirst!(owner["records"])
    nothing
end

function configured_symbol_requested_runtime_setup!(teacher,states,enabled;seed=1)
    enabled isa Bool || error("requested naming runtime flag must be Bool")
    if !enabled
        teacher!==nothing && haskey(teacher,"symbol_requested_runtime") && (teacher["symbol_requested_runtime"]["enabled"]=false)
        teacher===nothing || configured_symbol_requested_meeting_setup!(teacher,false)
        states===nothing || foreach(state->begin
            configured_symbol_repair_setup!(state,false);configured_symbol_requested_meeting_setup!(state,false)
            haskey(state,"symbol_requested_runtime") && (state["symbol_requested_runtime"]["enabled"]=false)
        end,values(states))
        return nothing
    end
    teacher!==nothing && configured_symbol_mb_enabled(teacher) || error("requested naming needs MB teacher")
    configured_symbol_requested_meeting_setup!(teacher,true)
    control=get!(() -> D("enabled"=>true,"stage"=>"idle","requester"=>nothing,"meeting"=>nothing,
        "show"=>nothing,"last_us"=>nothing,"sequence"=>0,"counters"=>D(),"records"=>Any[]),teacher,"symbol_requested_runtime")
    control["enabled"]=true
    for actor in IDS
        state=states[actor];configured_symbol_repair_setup!(state,true;seed)
        configured_symbol_requested_meeting_setup!(state,true)
        get!(() -> D("enabled"=>true,"phase"=>"idle","selection"=>nothing,"appearance"=>nothing,
            "display_kind"=>nothing,"reply_plan"=>nothing,"retrieved"=>false,"shown"=>Set{Any}(),
            "groups"=>D(),"counters"=>D(),"records"=>Any[]),state,"symbol_requested_runtime")["enabled"]=true
    end
    nothing
end
configured_symbol_requested_runtime_enabled(teacher)=teacher!==nothing &&
    get(get(teacher,"symbol_requested_runtime",D()),"enabled",false)

# An owner-side remembered agreement, not a global word registry.
function configured_symbol_requested_runtime_word(state,ref;group="home")
    group=="home" || return nothing
    own=get(state,"symbol_requested_runtime",nothing)
    own!==nothing && own["enabled"] || return nothing
    requested_group=get(own["groups"],String(ref),nothing);requested_group===nothing && return nothing
    configured_symbol_agreement_word(state,ref;group=requested_group)
end

function configured_symbol_requested_runtime_kind(state,foods,appearance;held_only=false)
    own_kind_refs=state["symbol_mb_language"]["kind_refs"]
    memory=state["symbol_mb_language"]["memory"];actor=state["actor"]
    for kind in sort!(collect(keys(own_kind_refs)))
        ref=own_kind_refs[kind];payload=get(memory["targets"],ref,nothing)
        payload!==nothing && get(payload,"appearance",nothing)==appearance || continue
        kind in foods.inventory[actor] && return kind
        !held_only && get(foods.personal[actor],kind,0)>0 && return kind
    end
    nothing
end

function configured_symbol_requested_runtime_abort!(teacher,states,now,reason)
    control=teacher["symbol_requested_runtime"];actor=control["requester"]
    if actor!==nothing
        own=states[actor]["symbol_requested_runtime"];selection=own["selection"]
        selection===nothing || configured_symbol_repair_finish!(states[actor],selection["id"])
        own["selection"]=nothing;own["phase"]="idle"
    end
    meeting=control["meeting"]
    if meeting!==nothing && meeting["status"]!="complete"
        meeting["status"]="cancelled"
        teacher["symbol_requested_meeting"]["active"]=nothing
    end
    configured_symbol_requested_runtime_record!(control,"interrupted",now;reason)
    control["stage"]="idle";control["requester"]=nothing;control["meeting"]=nothing;control["show"]=nothing
    nothing
end

function configured_symbol_requested_runtime_prepare!(teacher,states,maps,w,foods,now,day_us;
        eligible=a->true,night_start_us=day_us)
    participants=Set{String}();configured_symbol_requested_runtime_enabled(teacher) || return participants
    control=teacher["symbol_requested_runtime"]
    control["last_us"]===nothing || now>=control["last_us"] || error("requested naming clock rewind")
    control["last_us"]=Int(now)
    available=[a for a in IDS if div(now,day_us)>=1 && mod(now,day_us)<night_start_us && eligible(a) &&
        body_alive(w.bodies[a]) && body_demand(w.bodies[a])<=SYMBOL_REQUESTED_RUNTIME_RULES.max_demand]
    control["available"]=copy(available)
    for actor in available
        configured_symbol_mb_sync_food!(states[actor],maps[actor])
    end
    control["stage"]=="show" && (control["stage"]="idle";control["show"]=nothing)
    requester=control["requester"]
    if requester!==nothing
        meeting=control["meeting"]
        selection=states[requester]["symbol_requested_runtime"]["selection"]
        if meeting===nothing && states[requester]["symbol_repair"]["issues"][selection["issue_id"]]["status"]=="resolved"
            configured_symbol_requested_runtime_abort!(teacher,states,now,"already_resolved")
            requester=nothing
        end
    end
    if requester!==nothing
        meeting=control["meeting"]
        members=meeting===nothing ? [requester] : meeting["members"]
        if !all(a->a in available,members)
            configured_symbol_requested_runtime_abort!(teacher,states,now,"participant_unavailable")
        else
            own=states[requester]["symbol_requested_runtime"]
            kind=configured_symbol_requested_runtime_kind(states[requester],foods,own["appearance"];
                held_only=meeting!==nothing)
            if kind===nothing
                configured_symbol_requested_runtime_abort!(teacher,states,now,"exhibit_unavailable")
            else
                own["display_kind"]=kind
                union!(participants,members)
                return participants
            end
        end
    end
    # Only each owner's own evidence and inventory enter its repair choice.
    for actor in available
        state=states[actor];repair=state["symbol_repair"];own=state["symbol_requested_runtime"]
        for issue_id in sort!(collect(keys(repair["issues"])))
            issue=repair["issues"][issue_id]
            issue["status"]=="open" || continue
            appearance=get(issue,"appearance",nothing);appearance isa AbstractString || continue
            kind=configured_symbol_requested_runtime_kind(state,foods,appearance);kind===nothing && continue
            source="requested-runtime:$(actor):$(control["sequence"]+1):$now"
            selection=configured_symbol_repair_choose!(state,issue_id,source;teacher_available=true,peer_available=false)
            selection===nothing && continue
            control["sequence"]+=1
            configured_symbol_requested_runtime_record!(own,"repair_choice",now;method=selection["method"],word=selection["word"])
            if selection["method"]!="request_teacher"
                configured_symbol_repair_finish!(state,source)
                continue
            end
            own["selection"]=selection;own["appearance"]=String(appearance);own["display_kind"]=kind
            control["requester"]=actor;control["stage"]="request"
            push!(participants,actor);return participants
        end
    end
    # 暫定の公開提示機会: 実際の手持ちを自分の語で示す。毎日ではなく、
    # 自分の呼び名/外見/参加可能な近隣相手の組合せごとに一度だけ実行する。
    for actor in available
        peers=[p for p in available if p!=actor && hypot((w.positions[p].-w.positions[actor])...)<=PEER_WORK_STAGE_SIGHT.near]
        isempty(peers) && continue
        state=states[actor];own=state["symbol_requested_runtime"];channel=state["symbol_mb_language"]
        for kind in foods.inventory[actor]
            ref=get(channel["kind_refs"],Int(kind),nothing);ref===nothing && continue
            payload=channel["memory"]["targets"][ref];appearance=payload["appearance"]
            word=configured_symbol_requested_runtime_word(state,ref)
            word===nothing && (word=symbol_name!(channel["memory"],ref))
            signature=(String(appearance),String(word),Tuple(peers))
            signature in own["shown"] && continue
            control["show"]=(actor=actor,kind=Int(kind),word=word,appearance=appearance,
                signature=signature,peers=peers,ref=ref)
            control["stage"]="show";union!(participants,[actor;peers]);return participants
        end
    end
    participants
end

function configured_symbol_requested_runtime_target(teacher,actor)
    index=findfirst(==(actor),IDS);angle=360*(index-1)/length(IDS)
    origin=teacher["position"];radius=SYMBOL_REQUESTED_RUNTIME_RULES.arrival_radius
    (origin[1]+radius*sind(angle),origin[2]+radius*cosd(angle))
end

function configured_symbol_requested_runtime_plan!(teacher,state,w,foods,actor,yaw,rows,now,day_us;participating=false)
    participating && configured_symbol_requested_runtime_enabled(teacher) || return nothing
    control=teacher["symbol_requested_runtime"];own=state["symbol_requested_runtime"]
    base=D("configured_rule"=>"symbol_requested_meeting","configured_observation"=>true,
        "selection_mode"=>"configured","symbol_meeting"=>true)
    stage=control["stage"]
    if stage=="show"
        show=control["show"];own["phase"]=actor==show.actor ? "show" : "observe"
        return merge(base,D("action"=>"rest","method"=>"symbol_requested:"*own["phase"]))
    end
    position=w.positions[actor];target=configured_symbol_requested_runtime_target(teacher,actor)
    dx,dz=target[1]-position[1],target[2]-position[2];distance=hypot(dx,dz)
    tolerance=SYMBOL_REQUESTED_RUNTIME_RULES.arrival_tolerance
    if distance>tolerance+8eps(max(1.,abs.(target)...,abs.(position)...))
        viable=filter(row->row["cost"]!==nothing && row["clear"],rows);isempty(viable) && return nothing
        sn,cs=sincosd(yaw);forward,right=dx*sn+dz*cs,dx*cs-dz*sn
        row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
        own["phase"]="gather"
        plan=merge(base,D("action"=>"walk","method"=>"symbol_requested:gather","direction"=>parse(Int,row["ref"])))
        if distance<=1.25
            plan["approach_angle"]=atand(right,forward);plan["approach_span"]=min(.5,max(0.,distance-tolerance))
        end
        return plan
    end
    requester=control["requester"]
    if actor==requester && !(own["display_kind"] in foods.inventory[actor])
        own["phase"]="retrieve"
        return merge(base,D("action"=>"retrieve","method"=>"symbol_requested:retrieve","food_kind"=>own["display_kind"]))
    end
    focus=actor==requester ? teacher["position"] : w.positions[requester]
    delta=focus.-position;turn=wrap_angle(atand(delta[1],delta[2])-yaw)
    if abs(turn)>SYMBOL_REQUESTED_RUNTIME_RULES.view_turn_degrees
        own["phase"]="attend"
        return merge(base,D("action"=>"scan","method"=>"symbol_requested:attend","scan_angle"=>turn))
    end
    own["phase"]=stage
    merge(base,D("action"=>"rest","method"=>"symbol_requested:"*stage))
end

# World -> sensory boundary. The exact kind stays here, never in semantic input.
function configured_symbol_requested_runtime_observation(teacher,w,foods,observer,event,holder,kind,yaw,now;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    is_teacher=observer==teacher["actor"];position=is_teacher ? teacher["position"] : w.positions[observer]
    actor=get(event,"speaker",get(event,"actor",nothing));origin=actor==teacher["actor"] ? teacher["position"] : w.positions[actor]
    acoustic=ALPHABET_LANGUAGE_RULES
    heard=(is_teacher || w.hearing[observer]) && received_sound_strength(acoustic.volume,hypot((position.-origin)...);
        reference_distance=acoustic.reference_distance)>=acoustic.word_strength
    display_position=w.positions[holder];distance=hypot((position.-display_position)...)
    detail=local_visual_range(lighting,display_position,illumination,PEER_WORK_STAGE_SIGHT.near)
    visible=kind in foods.inventory[holder] && distance<=detail &&
        !any(o->segment_hit(position,display_position,o,0.),visual_obstacles)
    if visible && !is_teacher && observer!=holder
        sight=social_sight(w,observer,yaw[observer],now;visual_obstacles,illumination,lighting)
        visible=any(row->row["ref"]==holder && row["contact"],sight["peers"])
    end
    # Teacher's configured camera turns toward the actual public reply, while
    # normal participants use their current yaw. No hidden recognition lookup.
    actor_visible=actor==observer ||
        (hypot((position.-origin)...)<=local_visual_range(lighting,origin,illumination,PEER_WORK_STAGE_SIGHT.near) && !any(o->segment_hit(position,origin,o,0.),visual_obstacles))
    visible &= actor_visible
    text=get(event,"word",get(event,"text",""))
    (observer=observer,source=event["id"],actor=actor,us=Int(now),heard=heard,
        visible=visible,text=heard ? text : "",gesture=event["gesture"],
        display=visible ? event["display"] : nothing,
        appearance=visible ? RDLBody.FOOD_APPEARANCE[kind] : nothing)
end

function configured_symbol_requested_runtime_frame(teacher,states,w,foods,plans,yaw,now;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    configured_symbol_requested_runtime_enabled(teacher) || return nothing
    control=teacher["symbol_requested_runtime"];stage=control["stage"]
    stage=="idle" && return nothing
    observations=D();events=D();members=String[]
    if stage=="show"
        show=control["show"];holder=show.actor;kind=show.kind
        get(get(plans,holder,D()),"method",nothing)=="symbol_requested:show" || return nothing
        event=D("id"=>"requested-show:$holder:$now","speaker"=>holder,"text"=>show.word,
            "display"=>"held:$holder:$now","gesture"=>"show","us"=>Int(now))
        for actor in show.peers
            get(get(plans,actor,D()),"method",nothing)=="symbol_requested:observe" || continue
            observations[actor]=configured_symbol_requested_runtime_observation(teacher,w,foods,actor,event,holder,kind,yaw,now;visual_obstacles,illumination,lighting)
        end
        return (stage=stage,event=event,observations=observations,holder=holder,kind=kind,show=show,events=events,members=members)
    end
    holder=control["requester"];own=states[holder]["symbol_requested_runtime"];kind=own["display_kind"]
    kind in foods.inventory[holder] || return nothing
    if stage=="request"
        get(get(plans,holder,D()),"method",nothing)=="symbol_requested:request" || return nothing
        selection=own["selection"]
        event=D("id"=>selection["id"],"speaker"=>holder,"text"=>selection["word"],
            "display"=>"held-request:"*selection["id"],"gesture"=>"request_meeting","us"=>Int(now))
        observations[teacher["actor"]]=configured_symbol_requested_runtime_observation(teacher,w,foods,teacher["actor"],event,holder,kind,yaw,now;visual_obstacles,illumination,lighting)
        # Public attendance opportunity: currently present, awake, safe candidates
        # are supplied by prepare via their own participation status below.
        return (stage=stage,event=event,observations=observations,holder=holder,kind=kind,show=nothing,events=events,members=members)
    end
    meeting=control["meeting"];meeting===nothing && return nothing
    if stage=="present"
        event=configured_symbol_requested_meeting_presentation(meeting;now)
        event===nothing && return nothing
    elseif stage=="announce"
        event=get(meeting,"announcement",nothing)
        event===nothing && (event=D("id"=>meeting["proposal"]*":announcement","speaker"=>meeting["teacher"],
            "word"=>meeting["word"],"display"=>meeting["display"],"gesture"=>"announce","us"=>Int(now)))
    else
        event=nothing
    end
    for actor in meeting["members"]
        get(get(plans,actor,D()),"method",nothing)=="symbol_requested:"*stage || continue
        push!(members,actor)
        if stage=="reply"
            reply=get(states[actor]["symbol_requested_runtime"],"reply_plan",nothing);reply===nothing && continue
            events[actor]=merge(deepcopy(reply),D("us"=>Int(now),"status"=>"performed"))
            observations[actor]=configured_symbol_requested_runtime_observation(teacher,w,foods,teacher["actor"],events[actor],holder,kind,yaw,now;visual_obstacles,illumination,lighting)
        else
            observations[actor]=configured_symbol_requested_runtime_observation(teacher,w,foods,actor,event,holder,kind,yaw,now;visual_obstacles,illumination,lighting)
        end
    end
    (stage=stage,event=event,observations=observations,holder=holder,kind=kind,show=nothing,events=events,members=members)
end

function configured_symbol_requested_runtime_receipt!(state,plan,status,now)
    get(plan,"configured_rule",nothing)=="symbol_requested_meeting" || return nothing
    own=state["symbol_requested_runtime"]
    status=="performed" && plan["action"]=="retrieve" && (own["retrieved"]=true)
    configured_symbol_requested_runtime_record!(own,"action_"*plan["action"],now;status)
    nothing
end

function configured_symbol_requested_runtime_finish!(teacher,states,frame,receipts,now)
    frame===nothing && return false
    control=teacher["symbol_requested_runtime"];stage=frame.stage
    control["stage"]==stage || return false
    executed(actor,method)=begin
        receipt=get(receipts,actor,nothing)
        receipt!==nothing && receipt.action=="rest" && receipt.status=="performed" && receipt.method==method
    end
    if stage=="show"
        executed(frame.holder,"symbol_requested:show") || return false
        speaker=states[frame.holder];own=speaker["symbol_requested_runtime"];push!(own["shown"],frame.show.signature)
        symbol_mark_used!(speaker["symbol_mb_language"]["memory"],frame.show.word,frame.show.ref;source=frame.event["id"],role="spoken",now)
        configured_symbol_requested_runtime_record!(own,"self_named_show",now;word=frame.show.word,appearance=frame.show.appearance)
        for (actor,observation) in frame.observations
            executed(actor,"symbol_requested:observe") && observation.heard && observation.visible || continue
            state=states[actor];memory=state["symbol_mb_language"]["memory"];memory["pending"]===nothing || continue
            public_event=(id=frame.event["id"],speaker=frame.holder,text=frame.show.word,us=Int(now))
            configured_symbol_repair_listen!(state,public_event)
            ref,payload=configured_symbol_mb_object!(state,observation.appearance);payload["samples"]+=1;payload["last_us"]=Int(now)
            issue=configured_symbol_repair_compare!(state,public_event.id,Dict(ref=>1.);now)
            issue===nothing || issue["status"]!="open" || (issue["appearance"]=observation.appearance)
            configured_symbol_requested_runtime_record!(state["symbol_requested_runtime"],"show_observed",now;word=frame.show.word,reason=issue===nothing ? nothing : issue["reason"])
        end
        control["stage"]="idle";control["show"]=nothing
        return true
    elseif stage=="request"
        actor=frame.holder;executed(actor,"symbol_requested:request") || return false
        own=states[actor]["symbol_requested_runtime"];selection=own["selection"]
        receipt=(id=selection["id"],actor=actor,text=selection["word"],gesture="request_meeting",display=frame.event["display"],us=Int(now),status="performed")
        request=configured_symbol_repair_request!(states[actor],selection,teacher["actor"];now,receipt)
        request===nothing && return false
        members=copy(control["available"])
        actor in members || pushfirst!(members,actor)
        meeting=configured_symbol_requested_meeting_open!(teacher,request,frame.observations[teacher["actor"]];members,now)
        if meeting===nothing
            configured_symbol_requested_runtime_abort!(teacher,states,now,"request_unobserved")
            return false
        end
        control["meeting"]=meeting;control["stage"]="present"
        configured_symbol_requested_runtime_record!(control,"opened",now;requester=actor,word=meeting["word"],members)
        return true
    end
    meeting=control["meeting"]
    if stage=="present"
        for actor in frame.members
            executed(actor,"symbol_requested:present") || continue
            plan=configured_symbol_requested_meeting_present!(states[actor],meeting,frame.observations[actor];now)
            states[actor]["symbol_requested_runtime"]["reply_plan"]=plan
        end
        control["stage"]="reply"
    elseif stage=="reply"
        for actor in frame.members
            executed(actor,"symbol_requested:reply") && haskey(frame.events,actor) || continue
            own=states[actor]["symbol_requested_runtime"];plan=own["reply_plan"];plan===nothing && continue
            reply=configured_symbol_requested_meeting_perform!(states[actor],meeting,plan,frame.events[actor];now)
            if reply!==nothing
                accepted=configured_symbol_requested_meeting_reply!(teacher,meeting,reply,frame.observations[actor];now)
                already_confirmed=get(meeting["confirmations"],actor,nothing)==reply["id"]
                if reply["gesture"]=="point" && !accepted && !already_confirmed
                    # 暫定固定: public acknowledgement lost/obscured. A locally
                    # committed point cannot be silently replaced by another ID.
                    # Release rather than waiting until night with no executable
                    # next reply. Future replacement: public ACK/retransmission.
                    own["reply_plan"]=nothing
                    configured_symbol_requested_runtime_abort!(teacher,states,now,"reply_unobserved")
                    return true
                end
            end
            own["reply_plan"]=nothing
        end
        control["stage"]=meeting["status"]=="ready" ? "announce" : "present"
    elseif stage=="announce"
        announcement=configured_symbol_requested_meeting_announce(teacher,meeting;now)
        announcement===nothing && return false
        for actor in frame.members
            executed(actor,"symbol_requested:announce") || continue
            observation=frame.observations[actor]
            # Once emitted, repeats are the same public event; hearing is bound
            # to that actual emission. Do not retime a cached announcement.
            announcement["us"]==now || continue
            if configured_symbol_requested_meeting_hear!(states[actor],announcement,observation;now)
                group=configured_symbol_agreement_group(states[actor],meeting["group"])
                for ref in keys(group["relations"])
                    states[actor]["symbol_requested_runtime"]["groups"][ref]=meeting["group"]
                end
                actor==frame.holder && configured_symbol_repair_meeting_result!(states[actor],meeting["request_id"],announcement;now)
                configured_symbol_requested_runtime_record!(states[actor]["symbol_requested_runtime"],"agreement_heard",now;word=meeting["word"])
            end
        end
        # The room may not all hear it: retain their actual private state, then
        # release the configured meeting rather than repeating support forever.
        requester=control["requester"];selection=states[requester]["symbol_requested_runtime"]["selection"]
        choice=states[requester]["symbol_repair"]["choices"][selection["id"]]
        choice["finished"] || configured_symbol_repair_finish!(states[requester],selection["id"])
        states[requester]["symbol_requested_runtime"]["selection"]=nothing
        configured_symbol_requested_runtime_record!(control,"completed",now;word=meeting["word"],members=copy(meeting["members"]))
        control["stage"]="idle";control["requester"]=nothing;control["meeting"]=nothing
    end
    true
end

function configured_symbol_requested_runtime_snapshot(teacher)
    configured_symbol_requested_runtime_enabled(teacher) || return nothing
    control=teacher["symbol_requested_runtime"]
    D("enabled"=>true,"stage"=>control["stage"],"requester"=>control["requester"],
        "counters"=>copy(control["counters"]),"records"=>deepcopy(control["records"]),
        "meeting"=>control["meeting"]===nothing ? nothing : deepcopy(control["meeting"]))
end
function configured_symbol_requested_runtime_actor_snapshot(state)
    own=get(state,"symbol_requested_runtime",nothing);own!==nothing && own["enabled"] || return nothing
    D("enabled"=>true,"phase"=>own["phase"],"counters"=>copy(own["counters"]),"records"=>deepcopy(own["records"]),
        "groups"=>copy(own["groups"]),"issues"=>deepcopy(state["symbol_repair"]["issues"]),
        "repair_loop"=>loop_snapshot(state["symbol_repair"]["loop"]))
end

function configured_symbol_requested_runtime_repair_snapshot(state)
    configured_symbol_repair_enabled(state) || return nothing
    repair=state["symbol_repair"]
    D("enabled"=>true,"issues"=>deepcopy(repair["issues"]),"loop"=>loop_snapshot(repair["loop"]),
        "utterance_count"=>length(repair["utterances"]),"choice_count"=>length(repair["choices"]),
        "request_count"=>length(repair["requests"]),"records"=>deepcopy(repair["records"]))
end
