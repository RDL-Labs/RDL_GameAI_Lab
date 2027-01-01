isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
# 暫定固定: scene.camp_trade_calls=false. Whole-camp semantic announcements,
# known voice/identity and a common meeting area are shortcuts. The legacy
# one-call/day rule applies only when trade_opportunity is disabled.
# Optional alphabet packets use private learned words; the flag-OFF legacy path
# retains semantic announcements. Camp audibility/roles/identity remain shortcuts.
# Future: recognition, attention, learned roles and meeting-place MBs.
# State lives inside incidental_items and is serialized by existing checkpoints.
include("alphabet_camp_packets.jl")
const CAMP_TRADE_CALL_RULES=(lifetime_us=128_000_000,records=128,offered_quantity=1)
function configured_camp_trade_state!(state)
    get!(() -> D("last_day"=>-1,"outgoing"=>nothing,"meeting"=>nothing,
        "calls"=>0,"heard"=>0,"replied"=>0,"ignored"=>0,"sleep_ignored"=>0,
        "expired"=>0,"negotiated"=>0,"address_H"=>D(),"records"=>Any[]),state,"camp_trade")
end
function configured_camp_trade_record!(state,event,now;kwargs...)
    totals=get!(()->D(),configured_camp_trade_state!(state),"event_counts")
    totals[event]=get(totals,event,0)+1
    records=configured_camp_trade_state!(state)["records"]
    push!(records,D("event"=>event,"us"=>now,(string(k)=>v for (k,v) in kwargs)...))
    length(records)>CAMP_TRADE_CALL_RULES.records && popfirst!(records)
end
function configured_camp_trade_address!(state,kind,now)
    # Peers are retrieved from successful exchanges, not the world's actor list.
    peers=unique([m["partner"] for m in get(state,"exchange_relations",Any[])])
    filter!(p->!trade_peer_sleeping(state,p),peers)
    support=item_exchange_supplier_support(state,kind,peers)
    residual=configured_camp_trade_state!(state)["address_H"]
    loop=get!(() -> BasicLoop(state["actor"]*":camp-address";probabilistic=true,seed=state["loop"].seed),state,"camp_address_loop")
    candidates=Any[D("method"=>"broadcast","priority"=>0.,"question"=>"communication_opportunity")]
    append!(candidates,[D("method"=>peer,"priority"=>support[peer]-get(residual,"$kind:$peer",0.),"question"=>"communication_opportunity") for peer in sort!(collect(keys(support)))])
    probabilities=method_distribution(loop,candidates)
    source="camp-address:$(state["actor"]):$now"
    plan=choose_method!(loop,candidates,source)
    resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
    (peer=plan["method"]=="broadcast" ? nothing : plan["method"],support=support,
        probabilities=D(c["method"]=>probabilities[i] for (i,c) in enumerate(candidates)))
end
function configured_camp_trade_call!(state,map,body,gut,stock,now,day_us;kitchen=nothing,relation=nothing,allow_start=true,processing_requests=false,items=nothing,surplus_calls=false)
    channel=configured_camp_trade_state!(state)
    opportunity_enabled=configured_trade_opportunity_enabled(state)
    opportunity_enabled && state["trade_opportunity"]["pending"]!==nothing && return nothing
    allow_start && (opportunity_enabled || channel["last_day"]!=div(now,day_us)) && channel["outgoing"]===nothing && channel["meeting"]===nothing || return nothing
    desire=trade_request_desire(body,gut,stock;map,kitchen,relation)
    if desire!==nothing && !configured_alphabet_expressible(state,map,desire.kind)
        configured_alphabet_record!(state,"expression_unavailable",now;stage="request",kind=desire.kind)
        desire=nothing
    end
    if surplus_calls || opportunity_enabled || configured_alphabet_enabled(state)
        rows=surplus_calls ? configured_surplus_candidates(map,body,gut,stock;state,relation,kitchen,items) : Any[]
        filter!(row->configured_alphabet_expressible(state,map,row["kind"]),rows)
        choices=Any[D("method"=>"hold","priority"=>0.)]
        desire!==nothing && push!(choices,D("method"=>"buy","priority"=>desire.gradient["total"]))
        append!(choices,[D("method"=>"sell:$i","priority"=>row["gradient"]["total"]) for (i,row) in enumerate(rows)])
        if opportunity_enabled
            for choice in choices
                choice["method"]=="hold" && continue
                sale=startswith(choice["method"],"sell:")
                kind=sale ? rows[parse(Int,split(choice["method"],":")[2])]["kind"] : desire.kind
                choice["opportunity_key"]="$(sale ? "sell" : "buy"):$kind"
                choice["benefit"]=choice["priority"]
                choice["priority"]=configured_trade_opportunity_score(state,choice["opportunity_key"],choice["benefit"]).priority
            end
            # 成果見込みが手間・未解消差を超えないものは開始動機にならない。
            filter!(c->c["method"]=="hold" || c["priority"]>0.,choices)
        end
        for choice in choices;choice["question"]="communication_opportunity";end
        loop=get!(() -> BasicLoop(state["actor"]*":camp-intent";probabilistic=true,seed=state["loop"].seed),state,"camp_intent_loop")
        source="camp-intent:$(state["actor"]):$now"
        selected=choose_method!(loop,choices,source)
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        channel["last_day"]=div(now,day_us)
        if selected["method"]=="hold"
            opportunity_enabled && (state["trade_opportunity"]["ready_home"]=true)
            configured_camp_trade_record!(state,"call_skipped",now)
            return nothing
        elseif startswith(selected["method"],"sell:")
            row=rows[parse(Int,split(selected["method"],":")[2])]
            public_row=D(k=>v for (k,v) in row if k!="evaluation_model")
            event=D("id"=>source,"caller"=>state["actor"],"direction"=>"sell","kind"=>row["kind"],"row"=>public_row,
                "offered"=>Dict(row["kind"]=>row["quantity"]),"created_us"=>now,"expires_us"=>now+CAMP_TRADE_CALL_RULES.lifetime_us,
                "addressee"=>nothing,"expected_reply"=>0.,"heard"=>Set{String}(),"replies"=>Any[])
            configured_alphabet_encode_call!(state,map,event,now) || return nothing
            channel["outgoing"]=event;channel["calls"]+=1
            opportunity_enabled && configured_trade_opportunity_begin!(state,"sell:$(row["kind"])",row["gradient"]["total"],event;evaluation_model=row["evaluation_model"],stock)
            configured_camp_trade_record!(state,"sell_call",now;kind=row["kind"],quantity=row["quantity"],gradient=row["gradient"],forecast=public_row)
            return event
        end
    end
    desire===nothing && return nothing
    security=get(map,"food_security",food_security(relation))
    need=trade_food_need(body,gut,stock;security)
    offered=Dict{Int,Int}()
    for kind in trade_request_recall(map)
        kind==desire.kind && continue
        stock[kind]>0 || continue
        after=copy(stock);after[kind]-=CAMP_TRADE_CALL_RULES.offered_quantity
        trade_food_need(body,gut,after;security)<=need && (offered[kind]=CAMP_TRADE_CALL_RULES.offered_quantity)
    end
    address=configured_camp_trade_address!(state,desire.kind,now)
    event=D("id"=>"camp-call:$(state["actor"]):$now","caller"=>state["actor"],"kind"=>desire.kind,
        "offered"=>offered,"created_us"=>now,"expires_us"=>now+CAMP_TRADE_CALL_RULES.lifetime_us,
        "addressee"=>address.peer,"expected_reply"=>address.peer===nothing ? 0. : address.support[address.peer]/(1+address.support[address.peer]),"heard"=>Set{String}(),"replies"=>Any[])
    # Public conditional request: "I can cook ingredient X myself". No peer read.
    processing_requests && (event["processing_inputs"]=trade_request_processing_inputs(map,body,gut,kitchen,desire.kind;items))
    configured_alphabet_encode_call!(state,map,event,now) || return nothing
    channel["last_day"]=div(now,day_us);channel["outgoing"]=event;channel["calls"]+=1
    opportunity_enabled && configured_trade_opportunity_begin!(state,"buy:$(desire.kind)",desire.gradient["total"],event;
        evaluation_model=desire.evaluation_model,stock,object_weights=food_trade_weights(body,gut;map,kitchen))
    configured_camp_trade_record!(state,"call",now;kind=desire.kind,offered=copy(offered),addressee=address.peer,
        gradient=desire.gradient,support=address.support,probabilities=address.probabilities)
    event
end
function configured_camp_trade_interest(event,state,map,body,gut,stock,now;kitchen=nothing,relation=nothing,processing_requests=false,items=nothing,open_terms=false)
    kind=event["kind"]
    kind in trade_request_recall(map) || return nothing
    supplies=Any[]
    stock[kind]>0 && push!(supplies,D("input"=>kind,"output"=>kind,"mode"=>"direct","cost"=>0.))
    if processing_requests
        for input in trade_request_recall(map)
            input!=kind && stock[input]>0 || continue
            advertised=get(get(event,"processing_inputs",Dict{Int,Any}()),input,nothing)
            advertised!==nothing && advertised["output"]==kind && push!(supplies,D("input"=>input,"output"=>kind,"mode"=>"recipient_processing","cost"=>0.))
            forecast=trade_request_processing(map,body,gut,kitchen,input,kind;items)
            forecast===nothing || push!(supplies,merge(forecast,D("mode"=>"supplier_processing")))
        end
    end
    isempty(supplies) && return nothing
    # 暫定固定(open_terms=true): owned supply permits
    # discussion without payment. This is not consent or a transfer; ordinary
    # negotiation must still evaluate both sides. Future: learned willingness.
    # Recipient processing transfers only owned material; it is not unpaid work
    # by the supplier. Supplier preparation still needs its own consent.
    if open_terms && isempty(event["offered"])
        available=findfirst(s->s["mode"] in ("direct","recipient_processing"),supplies)
        available===nothing && return nothing
        return (wanted=nothing,gradient=D("total"=>0.,"stage"=>"terms_pending"),supply=supplies[available])
    end
    security=get(map,"food_security",food_security(relation))
    context=social_observed_context(relation,event["caller"],D("need"=>body_demand(body)))
    trace=relation===nothing ? nothing : social_relation_bias(relation,event["caller"],"trade_offer";situation=context,H=0.)
    valuation=trade_valuation_context(body,gut,security,context,trace)
    weights=food_trade_weights(body,gut;map,kitchen)
    best=nothing
    # The caller disclosed only these possible payments, not their whole stock.
    for supply in supplies, wanted in sort!(collect(keys(event["offered"])))
        wanted in trade_request_recall(map) || continue
        after=copy(stock);after[supply["input"]]-=1;after[wanted]+=1
        material=sum(weights[k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
        gradient=trade_compound_gradient(stock,after,material,valuation)
        if supply["cost"]>0
            gradient["processing_cost"]=-supply["cost"];gradient["total"]-=supply["cost"]
        end
        gradient["total"]>0 || continue
        (best===nothing || gradient["total"]>best.gradient["total"]) && (best=(wanted=wanted,gradient=gradient,supply=supply))
    end
    best
end
configured_camp_trade_busy(state)=state!==nothing && haskey(state,"camp_trade") &&
    (state["camp_trade"]["outgoing"]!==nothing || state["camp_trade"]["meeting"]!==nothing)

# Use the same near-centre criterion as the observed home in day.jl. This is
# private to one call, never an observation for navigation or a transfer permit.
const CAMP_TRADE_NEAR=1.25
function camp_trade_event(channel)
    meeting=channel["meeting"]
    meeting!==nothing && return get(meeting,"call_event",nothing)
    pending=channel["outgoing"]
    pending===nothing ? nothing : pending["id"]
end

function camp_trade_place!(state,home)
    channel=configured_camp_trade_state!(state)
    event=camp_trade_event(channel)
    place=get(channel,"place_cue",nothing)
    if event===nothing || (place!==nothing && place["event"]!=event)
        pop!(channel,"place_cue",nothing)
        place=nothing
    end
    if home!==nothing
        near=home["distance"]<=CAMP_TRADE_NEAR
        if near && event!==nothing
            channel["place_cue"]=D("event"=>event,"right"=>home["right"],"forward"=>home["forward"])
        else
            pop!(channel,"place_cue",nothing)
        end
        return near
    end
    place!==nothing
end

function camp_trade_peer(state,sight)
    sight===nothing && return nothing
    meeting=configured_camp_trade_state!(state)["meeting"]
    meeting===nothing && return nothing
    for row in sight["peers"]
        row["ref"]==meeting["peer"] && return row
    end
    nothing
end

# Advance the observed vectors by the actor's own executed step. A moving
# partner is only a direction for the next look, never evidence of contact.
# The stationary place can be retained while still estimated inside.
function camp_trade_motion!(state,sight,now,dx,dz,before_yaw,after_yaw)
    channel=configured_camp_trade_state!(state)
    event=camp_trade_event(channel)
    place=get(channel,"place_cue",nothing)
    if event===nothing || (place!==nothing && place["event"]!=event)
        pop!(channel,"place_cue",nothing)
        place=nothing
    end
    event===nothing && return
    sn,cs=sincosd(before_yaw)
    right=dx*cs-dz*sn
    forward=dx*sn+dz*cs
    st,ct=sincosd(after_yaw-before_yaw)
    function advance(r,f)
        ((r-right)*ct-(f-forward)*st,(f-forward)*ct+(r-right)*st)
    end
    if place!==nothing
        r,f=advance(place["right"],place["forward"])
        if hypot(r,f)<=CAMP_TRADE_NEAR
            place["right"]=r
            place["forward"]=f
        else
            pop!(channel,"place_cue",nothing)
        end
    end
    meeting=channel["meeting"]
    meeting===nothing && return
    pop!(meeting,"next_look",nothing)
    row=camp_trade_peer(state,sight)
    row===nothing && return
    sr,cf=sincosd(row["angle"])
    r,f=advance(row["distance"]*sr,row["distance"]*cf)
    iszero(hypot(r,f)) && return
    meeting["next_look"]=D("peer"=>row["ref"],"capture_us"=>now,"angle"=>atand(r,f))
end

function camp_trade_look(state,now)
    meeting=configured_camp_trade_state!(state)["meeting"]
    meeting===nothing && return nothing
    cue=get(meeting,"next_look",nothing)
    # One LW tick, as in food pursuit. No re-use after a gap in observations.
    cue!==nothing && cue["peer"]==meeting["peer"] && now==cue["capture_us"]+1_000_000 || return nothing
    cue["angle"]
end

function configured_camp_trade_wait(state,sight;look=nothing)
    row=camp_trade_peer(state,sight)
    # Keep the existing observation action and its cost. Never inherit the
    # generic 60 degree turn when there is no partner to look towards.
    angle=row===nothing ? something(look,0.) : row["angle"]
    D("action"=>"scan","direction"=>0,"method"=>"camp_trade_wait","scan_angle"=>angle,
        "configured_observation"=>true)
end

function configured_camp_trade_working(map)
    focus=get(map,"task_focus",D())
    get(focus,"active",false) && get(get(focus,"plan",D()),"action",nothing) in ("fish","process_food")
end
function configured_camp_trade_tick!(states,maps,world,foods,guts,relations,now,in_camp,sleeping,busy;
        kitchen_for=a->nothing,processing_requests=false,items=nothing,open_terms=false,future_products=false,
        observation_context=nothing)
    # Snapshot delivery before any current-tick actions; callers' newly created
    # announcements are heard on the next tick regardless of actor iteration order.
    function interrupt_meeting!(actor,meeting,reason)
        call_event=get(meeting,"call_event",nothing)
        caller=get(meeting,"call_owner",nothing)
        if caller!==nothing && call_event!==nothing
            trial=get(get(states[caller],"trade_opportunity",D()),"pending",nothing)
            trial!==nothing && trial["event"]==call_event &&
                configured_trade_opportunity_cancel!(states[caller],now;reason)
        end
        for participant in (actor,meeting["peer"])
            participant_channel=configured_camp_trade_state!(states[participant])
            participant_meeting=participant_channel["meeting"]
            participant_meeting===nothing && continue
            same_call=call_event===nothing ? get(participant_meeting,"call_event",nothing)===nothing &&
                participant_meeting["peer"]==(participant==actor ? meeting["peer"] : actor) :
                get(participant_meeting,"call_event",nothing)==call_event
            participant_meeting===meeting || same_call || continue
            call_event===nothing && configured_trade_opportunity_cancel!(states[participant],now;reason)
            participant_channel["meeting"]=nothing
            configured_camp_trade_record!(states[participant],reason,now;call_event)
        end
    end
    for actor in sort!(collect(keys(states)))
        channel=configured_camp_trade_state!(states[actor])
        meeting=channel["meeting"]
        # Saved meetings predating call/offer binding cannot safely attribute a
        # later result. Retire them without claiming a failed or paid exchange.
        if meeting!==nothing && get(meeting,"call_event",nothing)===nothing
            interrupt_meeting!(actor,meeting,"legacy_unbound_meeting")
            meeting=nothing
        end
        # These are already delivered, owner-specific results, including normal
        # offer expiry. Never infer an exchange outcome from a missing offer.
        if meeting!==nothing && items!==nothing
            for notice in Iterators.reverse(get(items["notices"],actor,Any[]))
                configured_camp_trade_result!(states,actor,notice,now;items)
                channel["meeting"]===nothing && break
            end
            meeting=channel["meeting"]
        end
        if meeting!==nothing && haskey(meeting,"future") && items!==nothing
            future=meeting["future"];id=get(future,"offer_id",nothing)
            if id!==nothing && !haskey(items["offers"],id)
                interrupt_meeting!(actor,meeting,"offer_result_unobserved")
                meeting=nothing
            end
        end
        if meeting!==nothing
            other=configured_camp_trade_state!(states[meeting["peer"]])["meeting"]
            if other===nothing || other["peer"]!=actor || get(other,"call_event",nothing)!=get(meeting,"call_event",nothing) ||
                    !body_alive(world.bodies[actor]) || !body_alive(world.bodies[meeting["peer"]])
                interrupt_meeting!(actor,meeting,"peer_ended")
            end
        end
        for key in ("outgoing",)
            pending=channel[key]
            pending===nothing && continue
            if now>=pending["expires_us"]
                configured_trade_opportunity_finish!(states[actor],false,now;reason="expired_$key",event_id=pending["id"])
                if key=="outgoing" && pending["addressee"]!==nothing
                    address_key="$(pending["kind"]):$(pending["addressee"])"
                    channel["address_H"][address_key]=get(channel["address_H"],address_key,0.)+pending["expected_reply"]
                end
                channel[key]=nothing;channel["expired"]+=1
                configured_camp_trade_record!(states[actor],"expired_$key",now)
            end
        end
    end
    future_products && configured_future_questions!(states,world,foods,now,in_camp,sleeping)
    processing_requests && configured_camp_processing_ready!(states,foods,now)
    for caller in sort!(collect(keys(states)))
        channel=configured_camp_trade_state!(states[caller]);event=channel["outgoing"]
        event===nothing && continue
        event["created_us"]<now && in_camp(caller) || continue
        for peer in sort!(collect(keys(states)))
            (peer==caller || peer in event["heard"] || !in_camp(peer) || !world.hearing[peer]) && continue
            push!(event["heard"],peer)
            listener=configured_camp_trade_state!(states[peer]);listener["heard"]+=1
            if sleeping(peer)
                listener["sleep_ignored"]+=1;continue
            end
            # Directed speech is heard by everyone, but addressed to one person.
            if (event["addressee"]!==nothing && event["addressee"]!=peer) || busy(peer) || listener["meeting"]!==nothing || !body_alive(world.bodies[peer])
                listener["ignored"]+=1;continue
            end
            observed_event=configured_alphabet_decode_call(states[peer],maps[peer],event,now)
            if observed_event===nothing
                listener["ignored"]+=1;continue
            end
            if get(observed_event,"direction","buy")=="sell"
                if sleeping(caller) || busy(caller) || !body_alive(world.bodies[caller])
                    listener["ignored"]+=1;continue
                end
                response=if haskey(event,"alphabet_packet")
                    configured_alphabet_sell_reply!(caller,peer,event,observed_event,states,maps,world,foods,now;
                        gut=guts===nothing ? nothing : guts[peer])
                else
                    configured_surplus_reply!(caller,peer,event["row"],states,maps,world,foods,now;
                        gut=guts===nothing ? nothing : guts[peer],announced=true,call_event=event["id"])
                end
                if response===nothing
                    listener["ignored"]+=1;continue
                end
                listener["replied"]+=1;channel["outgoing"]=nothing
                break
            end
            interest=configured_camp_trade_interest(observed_event,states[peer],maps[peer],world.bodies[peer],guts===nothing ? nothing : guts[peer],foods.personal[peer],now;
                kitchen=kitchen_for(peer),relation=relations===nothing ? nothing : relations[peer],processing_requests,items,open_terms)
            if interest===nothing
                listener["ignored"]+=1;continue
            end
            supply=interest.supply
            delivered=supply["mode"]=="recipient_processing" ? supply["input"] : supply["output"]
            reply=D("peer"=>peer,"wanted"=>interest.wanted,"offered"=>supply["mode"]=="supplier_processing" ? Dict{Int,Int}() : Dict(delivered=>1),"gradient"=>interest.gradient,"supply"=>supply,"delivered"=>delivered)
            reply=configured_alphabet_reply_projection!(states[peer],maps[peer],states[caller],maps[caller],reply,event,observed_event,now)
            if reply===nothing
                listener["ignored"]+=1;continue
            end
            listener["replied"]+=1
            push!(event["replies"],reply)
            configured_camp_trade_record!(states[peer],"reply",now;caller,kind=observed_event["kind"],wanted=interest.wanted,gradient=interest.gradient,supply)
        end
        get(event,"direction","buy")=="sell" && continue
        filter!(reply->begin
            peer=reply["peer"]
            in_camp(peer) && !sleeping(peer) && !busy(peer) && configured_camp_trade_state!(states[peer])["meeting"]===nothing && body_alive(world.bodies[peer])
        end,event["replies"])
        if !isempty(event["replies"]) && !sleeping(caller) && !busy(caller) && body_alive(world.bodies[caller])
            # First willing reply is a declared temporary partner-selection rule.
            reply=first(event["replies"]);peer=reply["peer"]
            owner_reply=haskey(reply,"alphabet_packet") ? reply["owner_reply"] : reply
            configured_trade_opportunity_cancel!(states[peer],now)
            configured_camp_trade_state!(states[peer])["outgoing"]=nothing
            channel["address_H"]["$(event["kind"]):$peer"]=0.
            channel["meeting"]=D("peer"=>peer,"initiator"=>true,"kind"=>haskey(reply,"alphabet_packet") ? reply["delivered"] : event["kind"],"announced"=>copy(reply["offered"]),"created_us"=>now,"evaluated"=>false,"call_event"=>event["id"],"call_owner"=>caller)
            owner_announced=haskey(reply,"alphabet_packet") ? reply["owner_call_offered"] : event["offered"]
            configured_camp_trade_state!(states[peer])["meeting"]=D("peer"=>caller,"initiator"=>false,"kind"=>owner_reply["wanted"],"announced"=>copy(owner_announced),"created_us"=>now,"evaluated"=>false,"call_event"=>event["id"],"call_owner"=>caller)
            if haskey(reply,"alphabet_packet")
                channel["meeting"]["alphabet_language"]=true
                configured_camp_trade_state!(states[peer])["meeting"]["alphabet_language"]=true
            end
            if processing_requests && reply["supply"]["mode"]!="direct"
                channel["meeting"]["goal_kind"]=event["kind"]
                channel["meeting"]["kind"]=reply["delivered"]
                channel["meeting"]["supply"]=copy(reply["supply"])
                if reply["supply"]["mode"]=="supplier_processing"
                    supplier_meeting=configured_camp_trade_state!(states[peer])["meeting"]
                    supplier_meeting["preparation"]=copy(owner_reply["supply"])
                    if future_products && !configured_future_begin!(states,maps,world,foods,guts,relations,caller,peer,reply,now;kitchen_for,observation_context)
                        channel["meeting"]=nothing;supplier_meeting=nothing
                        configured_camp_trade_state!(states[peer])["meeting"]=nothing
                        configured_trade_opportunity_cancel!(states[caller],now;reason="future_terms_declined")
                    end
                end
            end
            channel["outgoing"]=nothing
            channel["meeting"]!==nothing && configured_camp_trade_record!(states[caller],"meeting",now;peer)
        end
    end
end
function configured_camp_trade_view(state,view,now)
    view===nothing && return nothing
    meeting=configured_camp_trade_state!(state)["meeting"]
    meeting===nothing && return view
    out=copy(view)
    out["trade_partners"]=filter(==(meeting["peer"]),view["trade_partners"])
    out["announced_food_offers"]=D(meeting["peer"]=>copy(meeting["announced"]))
    out
end

# Temporary known communal meeting point, using the ordinary movement executor.
function configured_camp_trade_approach(state,home,position,yaw,rows;sight=nothing,look=nothing)
    meeting=configured_camp_trade_state!(state)["meeting"]
    meeting===nothing && return nothing
    dx,dz=home[1]-position[1],home[2]-position[2];distance=hypot(dx,dz)
    sn,cs=sincosd(yaw);forward=dx*sn+dz*cs;right=dx*cs-dz*sn
    # 既存camp_trade_callsの暫定集合経路。初期既知の中心への接近を残し、
    # 中心付近では実観測の相手へ接近する。未観測相手の真の座標は参照しない。
    # 将来は共通の人物目標MBへ置換。距離/接触の世界条件は変更しない。
    camp_trade_approach_from_bearing(state,forward,right,distance,rows;sight,look)
end

# The local RGB-D experiment supplies a perceived vector instead of a world pose.
function camp_trade_approach_from_bearing(state,forward,right,distance,rows;sight=nothing,look=nothing)
    method="camp_trade_meeting"
    if distance<=CAMP_TRADE_NEAR
        peer=camp_trade_peer(state,sight)
        peer===nothing && return nothing
        peer["contact"] && return nothing
        distance=peer["distance"];forward=distance*cosd(peer["angle"]);right=distance*sind(peer["angle"])
        method="camp_trade_peer_approach"
    end
    viable=filter(r->r["cost"]!==nothing && r["clear"],rows)
    isempty(viable) && return configured_camp_trade_wait(state,sight;look)
    row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
    D("action"=>"walk","direction"=>parse(Int,row["ref"]),"method"=>method,
        "configured_rule"=>"camp_trade_calls","configured_observation"=>true,
        "camp_trade_target"=>D("forward"=>forward,"right"=>right,"distance"=>distance))
end
function configured_camp_trade_plan!(state,view,body,gut,stock,now;processing_items=nothing,kwargs...)
    view=configured_negotiation_view(state,view)
    channel=configured_camp_trade_state!(state);meeting=channel["meeting"]
    meeting!==nothing && trade_peer_sleeping(state,meeting["peer"]) && return nothing
    if meeting!==nothing && haskey(meeting,"future")
        return configured_future_plan!(state,meeting,view,body,now)
    end
    incoming=view!==nothing && !isempty(get(view,"incoming",Any[]))
    if meeting===nothing || incoming
        return item_social_plan!(state,view,body,gut,stock,now;kwargs...)
    end
    meeting["initiator"] && !meeting["evaluated"] && view!==nothing && meeting["peer"] in view["trade_partners"] || return nothing
    isempty(meeting["announced"]) && return nothing # A promised product is not owned stock.
    supply=get(meeting,"supply",nothing)
    if supply!==nothing && supply["mode"]=="recipient_processing"
        trade_request_processing(get(kwargs,:map,nothing),body,gut,get(kwargs,:kitchen,nothing),meeting["kind"],meeting["goal_kind"];items=processing_items)===nothing && return nothing
    end
    mind=item_social_state!(state);previous= mind["next_us"]
    plan=item_social_plan!(state,view,body,gut,stock,now;requested_food=meeting["kind"],kwargs...)
    if mind["next_us"]!=previous
        meeting["evaluated"]=true;channel["negotiated"]+=1
        configured_camp_trade_record!(state,"proposal_evaluated",now;peer=meeting["peer"],selected=plan===nothing ? nothing : get(plan,"action",nothing))
    end
    if meeting["evaluated"] && (plan===nothing || !(get(plan,"action",nothing) in ("item_offer","item_counter")))
        channel["meeting"]=nothing
        configured_trade_opportunity_cancel!(state,now;reason="proposal_not_selected")
    end
    plan
end
function configured_camp_trade_result!(states,actor,receipt,now;items=nothing)
    channel=configured_camp_trade_state!(states[actor]);meeting=channel["meeting"]
    meeting===nothing && return
    if startswith(string(get(receipt,"reason",nothing)),"language_")
        # Failure to communicate is neither a refusal nor a material outcome.
        # A live physical offer is still pending; do not close it from this cue.
        offer_id=get(receipt,"offer_id",nothing)
        items!==nothing && offer_id!==nothing && haskey(items["offers"],offer_id) && return
        peer=meeting["peer"]
        for participant in (actor,peer)
            own=configured_camp_trade_state!(states[participant])
            current=own["meeting"]
            current===nothing && continue
            current["peer"]==(participant==actor ? peer : actor) || continue
            configured_camp_trade_record!(states[participant],"communication_unresolved",now;
                peer=current["peer"],reason=receipt["reason"])
            configured_trade_opportunity_cancel!(states[participant],now;reason="communication_unresolved")
            own["meeting"]=nothing
        end
        return
    end
    call_event=get(meeting,"call_event",nothing)
    call_event===nothing && return
    peer=meeting["peer"];status=get(receipt,"status",nothing)
    status in ("offered","countered","exchanged","declined","expired","unavailable") || return
    status=="declined" && get(receipt,"reason",nothing)=="countered" && return
    action=get(receipt,"action",nothing)
    action===nothing || action in ("item_offer","item_counter","item_accept","item_decline") || return
    get(receipt,"actor",actor)==actor || return
    receipt_us=get(receipt,"us",nothing)
    receipt_us!==nothing && get(meeting,"created_us",0)<=receipt_us<=now || return
    if haskey(receipt,"proposer")
        ((receipt["proposer"]==actor && receipt["target"]==peer) ||
            (receipt["proposer"]==peer && receipt["target"]==actor)) || return
    end
    offer_id=get(receipt,"offer_id",nothing)
    bound_root=get(meeting,"root_id",nothing)
    if status in ("offered","countered")
        action in ("item_offer","item_counter") && get(receipt,"target",nothing)==peer && offer_id!==nothing || return
        offered=items===nothing ? nothing : get(items["offers"],offer_id,nothing)
        root_id=offered===nothing ? (action=="item_counter" ? bound_root : offer_id) : get(offered,"root_id",offer_id)
        root_id===nothing && return
        bound_root!==nothing && root_id!=bound_root && return
        bound_root===nothing && !get(meeting,"initiator",false) && return
        if get(meeting,"alphabet_language",false)
            # One cumulative bind per physical negotiation root. Later counter
            # offers retain the same root and receive separate, deduplicated
            # observations. Only the executing actor records this receipt.
            if bound_root===nothing
                configured_alphabet_record!(states[actor],"meeting_bind",now;
                    peer,call_event,offer_id,root_id,status)
            elseif offer_id!=get(meeting,"offer_id",nothing)
                configured_alphabet_record!(states[actor],"meeting_counter",now;
                    peer,call_event,offer_id,root_id,status)
            end
        end
        # Bind the call to this negotiation before either participant can act.
        # Only offer identity metadata is consulted; no peer stock is read.
        for participant in (actor,peer)
            participant_meeting=configured_camp_trade_state!(states[participant])["meeting"]
            participant_meeting===nothing && continue
            get(participant_meeting,"call_event",nothing)==call_event || continue
            participant_meeting["offer_id"]=offer_id;participant_meeting["root_id"]=root_id
            haskey(participant_meeting,"future") && (participant_meeting["future"]["offer_id"]=offer_id)
            trial=get(get(states[participant],"trade_opportunity",D()),"pending",nothing)
            if trial!==nothing && trial["event"]==call_event
                trial["offer_id"]=offer_id;trial["root_id"]=root_id
            end
        end
        return
    end
    function own_notice(participant)
        items===nothing && return nothing
        for notice in Iterators.reverse(get(items["notices"],participant,Any[]))
            get(notice,"offer_id",nothing)==offer_id && get(notice,"status",nothing)==status || continue
            get(notice,"reason",nothing)=="countered" && continue
            get(meeting,"created_us",0)<=get(notice,"us",-1)<=now || continue
            return notice
        end
        nothing
    end
    actor_notice=own_notice(actor)
    evidence=actor_notice===nothing ? receipt : actor_notice
    if bound_root===nothing
        # An initial proposal can fail before an offer exists. That operation is
        # still tied to the initiating participant and this meeting's peer.
        status=="unavailable" && action=="item_offer" && offer_id===nothing &&
            get(meeting,"initiator",false) && get(receipt,"target",nothing)==peer || return
    else
        offer_id!==nothing && (offer_id==get(meeting,"offer_id",nothing) || get(evidence,"root_id",nothing)==bound_root) || return
        # A failed counter/accept can leave the original offer live. It is not
        # terminal merely because this particular operation was unavailable.
        status=="unavailable" && items!==nothing && haskey(items["offers"],offer_id) && return
    end
    for participant in (actor,peer)
        participant_result=participant==actor ? evidence : own_notice(participant)
        configured_trade_opportunity_finish!(states[participant],status=="exchanged",now;
            reason=status,result=participant_result,event_id=call_event)
    end
    configured_camp_trade_record!(states[actor],"outcome",now;peer,status,call_event,offer_id,root_id=bound_root)
    if get(meeting,"alphabet_language",false)
        # Bounded detailed records may age out during a long run; the vocabulary
        # event counter remains cumulative. Clearing both meetings below makes
        # the same terminal receipt idempotent without a growing root-ID set.
        configured_alphabet_record!(states[actor],"trade_outcome_"*status,now;
            peer,call_event,offer_id,root_id=bound_root)
    end
    for participant in (actor,peer)
        participant_channel=configured_camp_trade_state!(states[participant])
        participant_meeting=participant_channel["meeting"]
        participant_meeting!==nothing && get(participant_meeting,"call_event",nothing)==call_event &&
            (participant_channel["meeting"]=nothing)
    end
end

# 暫定実行順: camp_trade_calls有効時、加工中も提示を評価する。
# 返答の1tickだけ加工を休止し進捗保持。将来は並行発話へ置換。
function configured_processing_reply(state,items,w,foods,home,actor,yaw,now;map,gut,kitchen,relation,visual_obstacles,open_stores,illumination,lighting=nothing)
    recipe,done=get(foods.progress,actor,(0,0))
    recipe==0 && return nothing
    any(o->o["target"]==actor && now<o["expires_us"],values(items["offers"])) || return nothing
    view=item_visible(items,w,home,actor,yaw,now;visual_obstacles,open_stores,foods,illumination,lighting)
    isempty(view["incoming"]) && return nothing
    configured_camp_trade_plan!(state,view,w.bodies[actor],gut,foods.personal[actor],now;map,kitchen,relation,allow_start=false)
end
