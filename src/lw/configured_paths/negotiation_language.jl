# 暫定固定: social_vocabulary_training=false（既定）では従来の非言語取引。
# ONでは選択済み行動→本人の通信MB（exchange/accept/decline/wait）を射影。
# 語形・理解は本人の学習に従う。未知/聞こえない/誤解を元actionで補完しない。
# 公開された物品・数量の提示と相手の同定は既存取引のショートカットを維持。
# 将来は自発的な発話意図/条件表現/確認へ置換する。合意≠所有権移転。
# 記録はincidental_items.negotiation_language。使用だけを共通睡眠保持へ渡す。
# 同じ発話/待機episodeをポーリングで増殖させず、待機時計/H/加工進捗は触らない。
configured_negotiation_language_enabled(state)=state!==nothing && configured_social_training_enabled(state)
include("negotiation_observation.jl")
include("negotiation_teaching.jl")
include("social_teaching_course.jl")

function configured_negotiation_language_state!(state)
    get!(() -> D("messages"=>D(),"records"=>Any[],"counts"=>D(),
        "offers"=>D(),"execution"=>nothing),state,"negotiation_language")
end
function configured_negotiation_language_record!(state,event,now;kwargs...)
    channel=configured_negotiation_language_state!(state)
    channel["counts"][event]=get(channel["counts"],event,0)+1
    item_push!(channel["records"],D("event"=>event,"us"=>now,
        (String(k)=>v for (k,v) in kwargs)...),SOCIAL_VOCABULARY_TRAINING_RULES.records)
end

function configured_negotiation_message!(speaker,listener,w,concept,source,now;attending=true,observation_context=nothing,conversation=nothing)
    sender_enabled=configured_negotiation_language_enabled(speaker)
    listener_enabled=configured_negotiation_language_enabled(listener)
    result(enabled,understood,status;packet=nothing,concept=nothing)=
        (;enabled,understood,status,packet,concept)
    !sender_enabled && !listener_enabled && return result(false,true,"disabled")
    concept in ("exchange","accept","decline","wait") || error("invalid negotiation intent")
    peer=listener["actor"];channel=configured_negotiation_language_state!(speaker)
    message_key=String(source)*":"*peer
    prior=get(channel["messages"],message_key,nothing)
    if prior!==nothing
        prior["intent"]==concept || error("conflicting negotiation message")
        return prior["result"]
    end
    # Result payloads are bounded, but an old operation/episode must not emit a
    # new sensory event merely because its payload was evicted. Keep only its ID
    # and intent as a durable replay tombstone (not a lexical memory/experience).
    retired=get(channel,"retired_messages",nothing)
    if retired!==nothing && haskey(retired,message_key)
        retired[message_key]==concept || error("conflicting retired negotiation message")
        return result(true,false,"stale_message")
    end
    speaker_capable=haskey(w.bodies,speaker["actor"]) && body_alive(w.bodies[speaker["actor"]])
    listener_capable=haskey(w.bodies,peer) && body_alive(w.bodies[peer])
    packet=sender_enabled && speaker_capable ? configured_social_training_emit!(speaker,concept,source,now) : nothing
    interpreted=packet===nothing || !listener_enabled ? nothing :
        configured_social_training_hear!(listener,w,packet;attending=attending && listener_capable)
    heard=interpreted===nothing ? nothing : interpreted.concept
    status=packet===nothing ? "unexpressed" : !listener_enabled ? "language_disabled" :
        interpreted.status!="interpreted" ? interpreted.status : heard==concept ? "understood" : "misinterpreted"
    outcome=result(true,status=="understood",status;packet,concept=heard)
    # Intention is audit-only. The listener receives only event id/speaker/text/time.
    configured_negotiation_language_record!(speaker,packet===nothing ? "unexpressed" : "spoken",now;
        source,peer,intent=concept,text=packet===nothing ? nothing : packet.text,status)
    if packet!==nothing && listener_enabled
        configured_negotiation_language_record!(listener,"received",now;
            source,peer=speaker["actor"],text=packet.text,status=interpreted.status,
            interpreted_concept=heard,interpreted_ref=interpreted.ref)
        heard=="wait" && (configured_negotiation_language_state!(listener)["heard_wait"]=
            D("source"=>source,"peer"=>speaker["actor"],"us"=>now))
    end
    channel["messages"][message_key]=D("intent"=>concept,"us"=>now,"result"=>outcome)
    if length(channel["messages"])>SOCIAL_VOCABULARY_TRAINING_RULES.records
        oldest=first(sort!(collect(keys(channel["messages"]));by=k->(channel["messages"][k]["us"],k)))
        get!(() -> D(),channel,"retired_messages")[oldest]=channel["messages"][oldest]["intent"]
        delete!(channel["messages"],oldest)
    end
    # Freeze this message's interpretation first. Seeing a new gesture may teach
    # a word for the next interaction, but cannot retroactively authorize this one.
    configured_negotiation_observe_context!(observation_context,w,packet,concept)
    if configured_negotiation_repair_enabled(speaker) || configured_negotiation_repair_enabled(listener)
        configured_negotiation_repair_failure!(speaker,listener,w,concept,source,now,outcome;attending,conversation)
    end
    isdefined(@__MODULE__,:configured_facial_runtime_usage!) &&
        configured_facial_runtime_usage!(speaker,listener,concept,source,now,outcome)
    outcome
end

# A public contract is not recognition of an exchange intent. Low-level fixtures
# and pre-language checkpoint offers cannot bypass the recipient's interpretation.
function configured_negotiation_view(state,view)
    view===nothing && return nothing
    configured_negotiation_language_enabled(state) || return view
    offers=get(get(state,"negotiation_language",D()),"offers",D())
    projected=copy(view)
    projected["incoming"]=filter(get(view,"incoming",Any[])) do offer
        known=get(offers,offer["id"],nothing)
        known!==nothing && known["proposer"]==offer["proposer"]
    end
    projected
end

function configured_negotiation_execute!(items,foods,w,stores,home,states,actor,op,action,now;
        attending=actor->true,future_agreement_id=nothing,observation_context=nothing,kwargs...)
    function execute()
        receipt=item_execute!(items,foods,w,stores,home,actor,op,action,now;kwargs...)
        if states!==nothing && receipt["status"]=="offered"
            meeting=get(get(states[actor],"camp_trade",D()),"meeting",nothing)
            future=meeting===nothing ? nothing : get(meeting,"future",nothing)
            expected_give=zeros(Int,length(RDLBody.FOOD_KIND_IDS));expected_want=copy(expected_give)
            if future!==nothing
                expected_give[future["payment"]]=1;expected_want[future["output"]]=1
            end
            if action=="item_offer" && future!==nothing && future["buyer"]==actor &&
                    future_agreement_id==future["id"] && get(kwargs,:target,nothing)==future["supplier"] &&
                    get(kwargs,:give_food,Int[])==expected_give && get(kwargs,:want_food,Int[])==expected_want &&
                    isempty(get(kwargs,:give_items,Int[])) && isempty(get(kwargs,:want_items,Int[]))
                future["sent"]=true;future["offer_id"]=receipt["offer_id"]
            end
        end
        receipt
    end
    states===nothing && return execute()
    action in ("item_offer","item_counter","item_accept","item_decline") || return execute()
    state=states[actor]
    signature=(action,future_agreement_id,deepcopy(D(String(k)=>v for (k,v) in kwargs)))
    previous=get(get(state,"negotiation_language",D()),"execution",nothing)
    # Cache lookup precedes world-offer lookup: an unresolved offer may since
    # have closed, but replaying that operation is still the same observation.
    if previous!==nothing && previous["us"]==now
        previous["op"]==op && previous["signature"]==signature || error("conflicting negotiation execution")
        return deepcopy(previous["receipt"])
    end
    previous===nothing || now>previous["us"] || error("stale negotiation execution")
    target=get(kwargs,:target,nothing);offer_id=get(kwargs,:offer_id,nothing)
    offer=offer_id===nothing ? nothing : get(items["offers"],offer_id,nothing)
    peer=action in ("item_offer","item_counter") ? target : offer===nothing ? nothing : offer["proposer"]
    # The existing executor remains the authority on invalid/stale physical ops.
    peer===nothing && return execute()
    haskey(states,peer) || return execute()
    enabled=configured_negotiation_language_enabled(state) || configured_negotiation_language_enabled(states[peer])
    enabled || return execute()
    channel=configured_negotiation_language_state!(state)
    concept=action in ("item_offer","item_counter") ? "exchange" : action=="item_accept" ? "accept" : "decline"
    allowed=action=="item_offer" || (offer!==nothing && offer["target"]==actor &&
        (!configured_negotiation_language_enabled(state) ||
         haskey(get(get(state,"negotiation_language",D()),"offers",D()),offer_id)))
    speech=if !allowed
        (understood=false,status="unrecognized_offer")
    elseif !attending(actor) || !body_alive(w.bodies[actor]) || !body_alive(w.bodies[peer])
        (understood=false,status="unavailable_participant")
    else
        configured_negotiation_message!(state,states[peer],w,concept,"negotiation:$actor:$op",now;
            attending=attending(peer),observation_context,
            conversation=isdefined(@__MODULE__,:configured_facial_runtime_conversation) ?
                configured_facial_runtime_conversation(state,peer;offer) : nothing)
    end
    receipt=if speech.understood
        execute()
    else
        # No world-side rejection, closed offer, transfer, or success notice.
        D("actor"=>actor,"operation"=>String(op),"action"=>action,"us"=>now,
            "status"=>"unavailable","reason"=>"language_"*speech.status,
            "item_id"=>get(kwargs,:item_id,0),"target"=>target,"offer_id"=>offer_id)
    end
    if receipt["status"]=="offered"
        offered=items["offers"][receipt["offer_id"]]
        known=configured_negotiation_language_state!(states[peer])["offers"]
        for id in collect(keys(known));known[id]["expires_us"]<=now && delete!(known,id);end
        known[offered["id"]]=D("proposer"=>actor,"expires_us"=>offered["expires_us"])
    end
    channel["execution"]=D("op"=>op,"us"=>now,"signature"=>signature,"receipt"=>deepcopy(receipt))
    receipt
end

function configured_negotiation_wait!(state,states,w,plan,now;attending=actor->true,observation_context=nothing)
    state===nothing && return nothing
    plan===nothing && return nothing
    states===nothing && return nothing
    method=get(plan,"method","")
    method in ("observe_peer_work","agreed_product_wait","configured_trade_work_wait",
        "configured_trade_reply_wait","camp_trade_wait","agreed_product_response") || return nothing
    meeting=get(get(state,"camp_trade",D()),"meeting",nothing)
    trial=get(get(state,"peer_work",D()),"trial",nothing)
    waiting=get(state,"configured_work_wait",D())
    peer=get(plan,"target",meeting===nothing ? get(waiting,"target",nothing) : meeting["peer"])
    (peer===nothing || !haskey(states,peer)) && return nothing
    configured_negotiation_language_enabled(state) || configured_negotiation_language_enabled(states[peer]) || return nothing
    attending(state["actor"]) && body_alive(w.bodies[state["actor"]]) && body_alive(w.bodies[peer]) || return nothing
    episode=get(plan,"offer_id",nothing)
    if episode===nothing
        episode=meeting!==nothing ? get(meeting,"agreement_id",get(meeting,"offer_id",get(meeting,"call_event",get(meeting,"created_us",0)))) :
            trial!==nothing ? trial["start_us"] : get(waiting,"entries",get(waiting,"day",0))
    end
    source="negotiation-wait:$(state["actor"]):$peer:$episode"
    configured_negotiation_message!(state,states[peer],w,"wait",source,now;attending=attending(peer),observation_context,
        conversation="wait:"*string(episode))
end

function configured_negotiation_snapshot(state)
    channel=get(state,"negotiation_language",nothing)
    observation=get(state,"negotiation_observation",nothing)
    repair=get(state,"negotiation_repair",nothing)
    channel===nothing && observation===nothing && repair===nothing && return nothing
    snapshot=channel===nothing ? D() : deepcopy(channel)
    observation===nothing || (snapshot["observational_learning"]=deepcopy(observation))
    repair===nothing || (snapshot["repair_learning"]=D("enabled"=>repair["enabled"],
        "pending"=>deepcopy(repair["pending"]),"records"=>deepcopy(repair["records"])))
    snapshot
end
