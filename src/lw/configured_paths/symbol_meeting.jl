# 暫定固定: scene.symbol_meeting=false（既定）。初日教官研修を優先し、
# 2日目以降の朝だけ、参加可能な個体を拠点へ歩かせ、順番に実物を提示する。
# 集合座標・順番・時間・注視は作者の設定で、社会的動機からの会議ではない。
# 将来は誘い/参加/話題/終了を本人MBの見込みへ置換する。辞書は配布しない。
# 食品の提示は実手持ちだけ。倉庫からは通常retrieve、片付けは通常deposit。
# 作業・身体要求等で片付けられない場合は通常生活へ戻し、保持を強制しない。
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
const SYMBOL_MEETING_RULES=(duration_us=120_000_000,gather_us=20_000_000,
    slot_us=8_000_000,presentation_delay_us=2_000_000,cleanup_us=8_000_000,arrival_radius=.55,
    arrival_tolerance=.12,view_turn_degrees=45.,records=128,
    max_demand=HOUSE_IDLE_RULES.max_demand)

function configured_symbol_meeting_setup!(state,enabled)
    enabled isa Bool || error("symbol meeting flag must be Bool")
    enabled && !configured_symbol_mb_enabled(state) && error("symbol meeting requires owner MB language")
    if enabled
        get!(() -> D("enabled"=>true,"day"=>-1,"phase"=>"inactive",
            "participating"=>false,"retrieved"=>false,"last_event"=>nothing,"last_event_us"=>-1,
            "counters"=>D(),"records"=>Any[]),state,"symbol_meeting")["enabled"]=true
    elseif haskey(state,"symbol_meeting")
        state["symbol_meeting"]["enabled"]=false
    end
    nothing
end
configured_symbol_meeting_enabled(state)=get(get(state,"symbol_meeting",D()),"enabled",false)
function configured_symbol_meeting_record!(state,event,now;kwargs...)
    meeting=state["symbol_meeting"];counter=meeting["counters"]
    counter[event]=get(counter,event,0)+1
    push!(meeting["records"],D("event"=>event,"us"=>Int(now),(string(k)=>v for (k,v) in kwargs)...))
    length(meeting["records"])>SYMBOL_MEETING_RULES.records && popfirst!(meeting["records"])
    nothing
end
configured_symbol_meeting_window(now,day_us)=div(now,day_us)>=1 &&
    mod(now,day_us)<min(day_us,SYMBOL_MEETING_RULES.duration_us)

# The normal action receipt remains in pending until this tick's observation
# resolves its forecast. It is not unfinished work: keep it intact and allow
# that normal resolution before considering a meeting plan. Only an action
# without an execution receipt still blocks participation at this stage.
function configured_symbol_meeting_pending_busy(pending,actor)
    trial=get(pending,actor,nothing)
    trial===nothing && return false
    get(trial,:status,"unexecuted")=="unexecuted"
end

function configured_symbol_meeting_prepare!(states,maps,w,foods,home,now,day_us;eligible=a->true)
    participants=Set{String}()
    for actor in IDS
        state=states[actor];configured_symbol_meeting_enabled(state) || continue
        meeting=state["symbol_meeting"];day=div(now,day_us)+1
        if meeting["day"]!=day
            meeting["day"]=day;meeting["participating"]=false;meeting["retrieved"]=false
            meeting["phase"]="inactive"
        end
        active=configured_symbol_meeting_window(now,day_us) && eligible(actor) &&
            body_alive(w.bodies[actor]) && body_demand(w.bodies[actor])<=SYMBOL_MEETING_RULES.max_demand
        if active
            if !meeting["participating"]
                configured_symbol_meeting_record!(state,"joined",now;day)
            end
            meeting["participating"]=true;push!(participants,actor)
        elseif meeting["participating"]
            meeting["participating"]=false;meeting["phase"]="inactive"
            configured_symbol_meeting_record!(state,"released",now;day,
                reason=configured_symbol_meeting_window(now,day_us) ? "unavailable" : "window_ended")
        end
    end
    participants
end

function configured_symbol_meeting_target(home,actor)
    index=findfirst(==(actor),IDS)
    angle=360*(index-1)/length(IDS)
    (Float64(home[1])+SYMBOL_MEETING_RULES.arrival_radius*sind(angle),
     Float64(home[2])+SYMBOL_MEETING_RULES.arrival_radius*cosd(angle))
end
function configured_symbol_meeting_plan!(state,map,w,foods,home,actor,yaw,rows,now,day_us;participating=false)
    participating && configured_symbol_meeting_enabled(state) &&
        configured_symbol_meeting_window(now,day_us) || return nothing
    meeting=state["symbol_meeting"];local_us=mod(now,day_us)
    base=D("configured_rule"=>"symbol_meeting","configured_observation"=>true,
        "selection_mode"=>"configured","symbol_meeting"=>true)
    position=w.positions[actor]
    target=configured_symbol_meeting_target(home,actor)
    dx,dz=target[1]-position[1],target[2]-position[2];distance=hypot(dx,dz)
    arrival_roundoff=8eps(max(1.,abs(target[1]),abs(target[2]),abs(position[1]),abs(position[2])))
    if distance>SYMBOL_MEETING_RULES.arrival_tolerance+arrival_roundoff
        viable=filter(row->row["cost"]!==nothing && row["clear"],rows)
        isempty(viable) && return nothing
        sn,cs=sincosd(yaw);forward,right=dx*sn+dz*cs,dx*cs-dz*sn
        row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),
            right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
        meeting["phase"]="gather"
        plan=merge(base,D("action"=>"walk","method"=>"symbol_meeting:gather","direction"=>parse(Int,row["ref"])))
        if distance<=1.25
            plan["approach_angle"]=atand(right,forward)
            plan["approach_span"]=min(.5,max(0.,distance-SYMBOL_MEETING_RULES.arrival_tolerance))
        end
        return plan
    end
    if local_us>=SYMBOL_MEETING_RULES.duration_us-SYMBOL_MEETING_RULES.cleanup_us
        meeting["phase"]="cleanup"
        if meeting["retrieved"] && !isempty(foods.inventory[actor])
            return merge(base,D("action"=>"deposit","method"=>"symbol_meeting:deposit"))
        end
        return merge(base,D("action"=>"rest","method"=>"symbol_meeting:finished"))
    end
    configured_symbol_mb_sync_food!(state,map)
    known=state["symbol_mb_language"]["kind_refs"]
    if isempty(foods.inventory[actor])
        available=sort!([kind for kind in keys(known) if foods.personal[actor][kind]>0])
        if !isempty(available)
            # 暫定の教材順。自分が知り、自分が所有する物だけを日ごとに回す。
            kind=available[mod1(meeting["day"],length(available))]
            meeting["phase"]="retrieve"
            return merge(base,D("action"=>"retrieve","method"=>"symbol_meeting:retrieve","food_kind"=>kind))
        end
    end
    if local_us<SYMBOL_MEETING_RULES.gather_us
        meeting["phase"]="gather_wait"
        return merge(base,D("action"=>"rest","method"=>"symbol_meeting:gather_wait"))
    end
    slot=div(local_us-SYMBOL_MEETING_RULES.gather_us,SYMBOL_MEETING_RULES.slot_us)
    speaker=IDS[mod1(slot+1,length(IDS))]
    if actor!=speaker
        delta=w.positions[speaker].-position
        turn=wrap_angle(atand(delta[1],delta[2])-yaw)
        if abs(turn)>SYMBOL_MEETING_RULES.view_turn_degrees
            meeting["phase"]="attend"
            return merge(base,D("action"=>"scan","method"=>"symbol_meeting:attend","scan_angle"=>turn))
        end
        meeting["phase"]="listen"
        return merge(base,D("action"=>"rest","method"=>"symbol_meeting:listen","symbol_speaker"=>speaker))
    end
    # 暫定: 各発話の前に2秒の準備を置き、前tickの視線変更を実行できるようにする。
    if mod(local_us-SYMBOL_MEETING_RULES.gather_us,SYMBOL_MEETING_RULES.slot_us)<SYMBOL_MEETING_RULES.presentation_delay_us
        meeting["phase"]="prepare"
        return merge(base,D("action"=>"rest","method"=>"symbol_meeting:prepare"))
    end
    # A slot holds the same visible display; only its first successfully shown
    # frame is one utterance. Later frames do not repeatedly add word support.
    held=[i for i in eachindex(foods.inventory[actor]) if haskey(known,Int(foods.inventory[actor][i]))]
    isempty(held) && return merge(base,D("action"=>"rest","method"=>"symbol_meeting:no_object"))
    index=held[mod1(meeting["day"]+div(slot,length(IDS)),length(held))]
    meeting["phase"]="show"
    merge(base,D("action"=>"rest","method"=>"symbol_meeting:show",
        "symbol_food_index"=>index,"symbol_slot"=>slot,"symbol_day"=>meeting["day"]))
end

# A food is intentionally shown, not inferred from all private stock. Geometry
# remains at the sensor boundary and only its appearance reaches the observer.
function configured_symbol_meeting_frame(states,maps,w,foods,plans,yaw,now;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    speakers=[actor for actor in IDS if haskey(plans,actor) &&
        get(plans[actor],"method",nothing)=="symbol_meeting:show"]
    isempty(speakers) && return nothing
    length(speakers)==1 || error("symbol meeting has more than one speaker")
    speaker=only(speakers);plan=plans[speaker];state=states[speaker]
    id="symbol-meeting:$(plan["symbol_day"]):$(plan["symbol_slot"]):$speaker"
    state["symbol_meeting"]["last_event"]==id && return nothing
    index=plan["symbol_food_index"]
    1<=index<=length(foods.inventory[speaker]) || return nothing
    kind=Int(foods.inventory[speaker][index])
    word=configured_alphabet_word(state,maps[speaker],kind)
    word===nothing && return nothing
    event=(id=id,speaker=speaker,text=word,us=Int(now))
    observations=D()
    for listener in IDS
        listener==speaker && continue
        listener_plan=get(plans,listener,D())
        get(listener_plan,"method",nothing)=="symbol_meeting:listen" &&
            get(listener_plan,"symbol_speaker",nothing)==speaker || continue
        sight=social_sight(w,listener,yaw[listener],now;visual_obstacles,illumination,lighting)
        position=w.positions[listener];origin=w.positions[speaker]
        distance=hypot(position[1]-origin[1],position[2]-origin[2])
        detail_range=local_visual_range(lighting,origin,illumination,PEER_WORK_STAGE_SIGHT.near)
        visible=distance<=detail_range && any(row->row["ref"]==speaker && row["contact"],sight["peers"])
        acoustic=ALPHABET_LANGUAGE_RULES
        strength=received_sound_strength(acoustic.volume,distance;
            reference_distance=acoustic.reference_distance)
        heard=w.hearing[listener] && strength>=acoustic.word_strength
        observations[listener]=(heard=heard,appearance=visible ? RDLBody.FOOD_APPEARANCE[kind] : nothing)
    end
    # Private execution bookkeeping; never included in the public event packet.
    speaker_ref=get(state["symbol_mb_language"]["kind_refs"],kind,nothing)
    (event=event,observations=observations,speaker_ref=speaker_ref)
end

function configured_symbol_meeting_finish!(states,frame,receipts,now)
    frame===nothing && return false
    event=frame.event;event.us==now || error("symbol meeting frame time")
    speaker=event.speaker;state=states[speaker];meeting=state["symbol_meeting"]
    receipt=get(receipts,speaker,nothing)
    receipt!==nothing && receipt.action=="rest" && receipt.status=="performed" &&
        receipt.method=="symbol_meeting:show" || return false
    (meeting["last_event"]==event.id || meeting["last_event_us"]>now) && return false
    meeting["last_event"]=event.id;meeting["last_event_us"]=Int(now)
    frame.speaker_ref===nothing || symbol_mark_used!(state["symbol_mb_language"]["memory"],event.text,frame.speaker_ref;
        source=event.id,role="spoken",now)
    configured_symbol_meeting_record!(state,"spoken",now;id=event.id,text=event.text)
    for listener in IDS
        haskey(frame.observations,listener) || continue
        receipt=get(receipts,listener,nothing)
        receipt!==nothing && receipt.action=="rest" && receipt.status=="performed" &&
            receipt.method=="symbol_meeting:listen" || continue
        observer=states[listener];own=observer["symbol_meeting"]
        (own["last_event"]==event.id || own["last_event_us"]>now) && continue
        own["last_event"]=event.id;own["last_event_us"]=Int(now)
        observation=frame.observations[listener]
        if !observation.heard || observation.appearance===nothing
            configured_symbol_meeting_record!(observer,"unobserved",now;id=event.id,
                heard=observation.heard,visible=observation.appearance!==nothing)
            continue
        end
        # The actual visible feature forms/recalls the listener's own MB. It
        # does not grant food kind, taste, usefulness or the speaker's private ID.
        ref,payload=configured_symbol_mb_object!(observer,observation.appearance)
        payload["samples"]+=1;payload["last_us"]=Int(now)
        active=Dict(ref=>1.);memory=observer["symbol_mb_language"]["memory"]
        source="meeting-meaning:"*event.id
        decision=symbol_begin!(memory,event.text,source)
        if decision===nothing
            symbol_observe_expression!(memory,event.id,event.text,active)
        else
            symbol_feedback!(memory,source,active)
        end
        configured_symbol_meeting_record!(observer,"learned",now;id=event.id,
            speaker,text=event.text,ref,interpreted=decision===nothing ? nothing : decision.ref)
    end
    true
end

function configured_symbol_meeting_receipt!(state,plan,status,now)
    get(plan,"configured_rule",nothing)=="symbol_meeting" || return
    meeting=state["symbol_meeting"]
    action=plan["action"]
    status=="performed" && action=="retrieve" && (meeting["retrieved"]=true)
    status=="performed" && action=="deposit" && (meeting["retrieved"]=false)
    counts=meeting["counters"];key="action_"*action
    counts[key]=get(counts,key,0)+1
    nothing
end
function configured_symbol_meeting_snapshot(state)
    configured_symbol_meeting_enabled(state) || return nothing
    meeting=state["symbol_meeting"]
    D("enabled"=>true,"day"=>meeting["day"],"phase"=>meeting["phase"],
        "participating"=>meeting["participating"],"counters"=>copy(meeting["counters"]),
        "records"=>deepcopy(meeting["records"]))
end
function configured_symbol_meeting_snapshot_merge!(snapshot,state)
    configured_symbol_meeting_enabled(state) && (snapshot["symbol_meeting"]=configured_symbol_meeting_snapshot(state))
    snapshot
end
