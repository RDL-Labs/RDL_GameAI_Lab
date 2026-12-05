# 暫定接続: alphabet_language=falseでは既存の意味付きcamp経路を維持。
# ON時の数量・加工約束・返答の文型は暫定固定。social_vocabulary_training=true
# （既定OFF）なら買う/売るの役割も本人が習ったrequest/offerの語で送り、聞き手の
# MBから解釈する。語を知らなければ役割metadataで補完しない。意図をrequest/offerへ
# 射影する対応は仮設定で、将来は本人の経験からの発話構成へ置換する。
# Dispatcher retains owner-local plans separately; only word packets cross the
# interpretation boundary. Private kind IDs are never an unknown-word fallback.
include("alphabet_language.jl")
include("negotiation_language.jl")

configured_alphabet_expressible(state,map,kind)=!configured_alphabet_enabled(state) ||
    configured_alphabet_word(state,map,kind)!==nothing

# Candidate naming is not use. Retain each exact owner-side production ref in
# private scratch data; mark it only once the complete utterance is emitted.
# No ref is added to the public packet or reconstructed by another draw.
function configured_alphabet_spoken_ref!(uses,state,word,kind)
    (uses===nothing || !configured_symbol_mb_enabled(state) || word===nothing || kind===nothing) && return nothing
    ref=get(state["symbol_mb_language"]["kind_refs"],Int(kind),nothing)
    ref===nothing || push!(uses,(word=String(word),ref=String(ref)))
    nothing
end
function configured_alphabet_mark_spoken!(state,uses,source,now)
    configured_symbol_mb_enabled(state) || return nothing
    memory=state["symbol_mb_language"]["memory"]
    for use in unique(uses)
        symbol_mark_used!(memory,use.word,use.ref;source,role="spoken",now)
    end
    nothing
end

function configured_alphabet_count_packet(state,map,counts;uses=nothing)
    packet=Any[]
    for kind in sort!(collect(keys(counts)))
        word=configured_alphabet_word(state,map,kind)
        if word!==nothing
            push!(packet,D("word"=>word,"quantity"=>counts[kind]))
            configured_alphabet_spoken_ref!(uses,state,word,kind)
        end
    end
    packet
end
function configured_alphabet_read_counts(state,map,packet;complete=false,cache=nothing,use_source=nothing,use_us=nothing,use_peer=nothing)
    decoded=Dict{Int,Int}()
    for row in packet
        kind=configured_alphabet_kind(state,map,row["word"];cache,use_source,use_us,use_peer)
        kind===nothing && complete && return nothing
        kind===nothing || (decoded[kind]=get(decoded,kind,0)+Int(row["quantity"]))
    end
    decoded
end
function configured_alphabet_encode_call!(state,map,event,now)
    configured_alphabet_enabled(state) || return true
    word=configured_alphabet_word(state,map,event["kind"])
    word===nothing && return false
    uses=NamedTuple{(:word,:ref),Tuple{String,String}}[]
    configured_alphabet_spoken_ref!(uses,state,word,event["kind"])
    processing=Any[]
    for (input,claim) in get(event,"processing_inputs",Dict{Int,Any}())
        input_word=configured_alphabet_word(state,map,input)
        output_word=configured_alphabet_word(state,map,claim["output"])
        if input_word!==nothing && output_word!==nothing
            push!(processing,D("input_word"=>input_word,"output_word"=>output_word))
            configured_alphabet_spoken_ref!(uses,state,input_word,input)
            configured_alphabet_spoken_ref!(uses,state,output_word,claim["output"])
        end
    end
    direction=get(event,"direction","buy")
    packet=D("role"=>direction,"word"=>word,
        "offered"=>configured_alphabet_count_packet(state,map,event["offered"];uses),
        "processing"=>processing)
    haskey(event,"row") && (packet["quantity"]=event["row"]["quantity"])
    if configured_social_training_enabled(state)
        delete!(packet,"role")
        concept=direction=="buy" ? "request" : direction=="sell" ? "offer" : nothing
        role_packet=concept===nothing ? nothing : configured_social_training_emit!(state,concept,
            "alphabet-call-role:$(event["id"])",now)
        if role_packet===nothing
            configured_alphabet_record!(state,"expression_unavailable",now;call_id=event["id"],stage="call_role")
            return false
        end
        packet["role_word"]=role_packet.text
        packet["id"]=role_packet.id;packet["speaker"]=role_packet.speaker;packet["us"]=role_packet.us
    end
    event["alphabet_packet"]=packet
    configured_alphabet_mark_spoken!(state,uses,"alphabet-call:$(event["id"]):$(state["actor"])",now)
    configured_alphabet_record!(state,"call_spoken",now;call_id=event["id"],word,role=direction,packet=deepcopy(packet))
    true
end
function configured_alphabet_decode_call(state,map,event,now)
    packet=get(event,"alphabet_packet",nothing)
    if packet===nothing
        configured_alphabet_enabled(state) || return event
        configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],reason="unencoded")
        return nothing
    end
    configured_alphabet_enabled(state) || return nothing
    direction=if configured_social_training_enabled(state)
        if !all(key->haskey(packet,key),("role_word","id","speaker","us"))
            configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],reason="unencoded_role")
            return nothing
        end
        # The camp dispatcher already checked hearing/reach. Interpret only the
        # audible word; never import the speaker's role or private concept/ref.
        role_packet=(id=packet["id"],speaker=packet["speaker"],text=packet["role_word"],us=packet["us"])
        interpretation=configured_social_training_interpret!(state,role_packet)
        role_direction=interpretation.concept=="request" ? "buy" : interpretation.concept=="offer" ? "sell" : nothing
        if role_direction===nothing
            configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],
                reason="unknown_role",role_word=packet["role_word"],status=interpretation.status)
            return nothing
        end
        role_direction
    else
        # A learner-disabled receiver cannot infer a new word packet's role.
        # An ordinary old packet continues through exactly the old path.
        haskey(packet,"role") || return nothing
        packet["role"]
    end
    if direction=="sell" && !haskey(packet,"quantity")
        configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],reason="missing_sale_quantity")
        return nothing
    end
    meaning_cache=Dict{String,Any}()
    use_source="alphabet-call-heard:$(event["id"]):$(state["actor"])"
    kind=configured_alphabet_kind(state,map,packet["word"];cache=meaning_cache,use_source,use_us=now,use_peer=event["caller"])
    if kind===nothing
        configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],word=packet["word"])
        return nothing
    end
    # Whitelist routing metadata. Copying the original event would retain hidden
    # kind/offered/processing_inputs/row even if the obvious kind were overwritten.
    observed=D(key=>event[key] for key in ("id","caller","created_us","expires_us","addressee"))
    observed["direction"]=direction;observed["kind"]=kind
    observed["offered"]=configured_alphabet_read_counts(state,map,packet["offered"];cache=meaning_cache,use_source,use_us=now,use_peer=event["caller"])
    processing=Dict{Int,Any}()
    for row in packet["processing"]
        input=configured_alphabet_kind(state,map,row["input_word"];cache=meaning_cache,use_source,use_us=now,use_peer=event["caller"])
        output=configured_alphabet_kind(state,map,row["output_word"];cache=meaning_cache,use_source,use_us=now,use_peer=event["caller"])
        input!==nothing && output!==nothing && (processing[input]=D("input"=>input,"output"=>output))
    end
    observed["processing_inputs"]=processing
    direction=="sell" && (observed["row"]=D("kind"=>kind,"quantity"=>packet["quantity"]))
    configured_alphabet_record!(state,"call_understood",now;call_id=event["id"],word=packet["word"],interpreted_kind=kind,role=direction)
    observed
end

function configured_alphabet_reply_projection!(speaker,speaker_map,listener,listener_map,reply,call,observed_call,now)
    !haskey(call,"alphabet_packet") && !configured_alphabet_enabled(speaker) &&
        !configured_alphabet_enabled(listener) && return reply
    configured_alphabet_enabled(speaker) && configured_alphabet_enabled(listener) || return nothing
    wanted=reply["wanted"]
    wanted_word=wanted===nothing ? nothing : configured_alphabet_word(speaker,speaker_map,wanted)
    supply=reply["supply"]
    input_word=configured_alphabet_word(speaker,speaker_map,supply["input"])
    output_word=configured_alphabet_word(speaker,speaker_map,supply["output"])
    delivered_word=configured_alphabet_word(speaker,speaker_map,reply["delivered"])
    if (wanted!==nothing && wanted_word===nothing) || any(isnothing,(input_word,output_word,delivered_word))
        configured_alphabet_record!(speaker,"expression_unavailable",now;call_id=call["id"],stage="reply")
        return nothing
    end
    uses=NamedTuple{(:word,:ref),Tuple{String,String}}[]
    for (word,kind) in ((wanted_word,wanted),(input_word,supply["input"]),
            (output_word,supply["output"]),(delivered_word,reply["delivered"]))
        configured_alphabet_spoken_ref!(uses,speaker,word,kind)
    end
    packet=D("wanted_word"=>wanted_word,"input_word"=>input_word,"output_word"=>output_word,
        "delivered_word"=>delivered_word,"mode"=>supply["mode"],
        "offered"=>configured_alphabet_count_packet(speaker,speaker_map,reply["offered"];uses))
    # Numeric duration/cost/quality are explicit claimed terms, not the owner's
    # ingredient IDs, salt reference, recipe or stock.
    for key in ("cost","ticks","quality");haskey(supply,key) && (packet[key]=supply[key]);end
    configured_alphabet_mark_spoken!(speaker,uses,"alphabet-reply:$(call["id"]):$(speaker["actor"])",now)
    configured_alphabet_record!(speaker,"reply_spoken",now;call_id=call["id"],peer=listener["actor"],packet=deepcopy(packet))
    meaning_cache=Dict{String,Any}()
    use_source="alphabet-reply-heard:$(call["id"]):$(speaker["actor"]):$(listener["actor"])"
    wanted_kind=wanted_word===nothing ? nothing : configured_alphabet_kind(listener,listener_map,wanted_word;cache=meaning_cache,use_source,use_us=now,use_peer=speaker["actor"])
    input=configured_alphabet_kind(listener,listener_map,input_word;cache=meaning_cache,use_source,use_us=now,use_peer=speaker["actor"])
    output=configured_alphabet_kind(listener,listener_map,output_word;cache=meaning_cache,use_source,use_us=now,use_peer=speaker["actor"])
    delivered=configured_alphabet_kind(listener,listener_map,delivered_word;cache=meaning_cache,use_source,use_us=now,use_peer=speaker["actor"])
    offered=configured_alphabet_read_counts(listener,listener_map,packet["offered"];complete=true,cache=meaning_cache,use_source,use_us=now,use_peer=speaker["actor"])
    if (wanted_word!==nothing && wanted_kind===nothing) || any(isnothing,(input,output,delivered,offered))
        configured_alphabet_record!(listener,"reply_unknown",now;call_id=call["id"],peer=speaker["actor"],packet=deepcopy(packet))
        return nothing
    end
    interpreted_supply=D("input"=>input,"output"=>output,"mode"=>packet["mode"])
    for key in ("cost","ticks","quality");haskey(packet,key) && (interpreted_supply[key]=packet[key]);end
    interpreted=D("peer"=>reply["peer"],"wanted"=>wanted_kind,"offered"=>offered,
        "supply"=>interpreted_supply,"delivered"=>delivered,"alphabet_packet"=>packet)
    # Dispatcher-only owner-side values: never used to infer words or caller terms.
    interpreted["owner_reply"]=reply
    interpreted["owner_call_offered"]=copy(observed_call["offered"])
    interpreted["gradient"]=reply["gradient"] # supplier's own future-consent score
    configured_alphabet_record!(listener,"reply_understood",now;call_id=call["id"],peer=speaker["actor"],
        interpreted_kind=delivered,interpreted_payment=wanted_kind)
    interpreted
end

function configured_alphabet_sell_reply!(seller,buyer,event,observed,states,maps,world,foods,now;gut=nothing)
    # Separate actual seller custody from the buyer's provisional interpretation.
    # Existing surplus helper uses one kind for both, so it is not called in this
    # optional language path. Other sale evaluation/meeting rules remain the same.
    owner_row=event["row"];row=observed["row"]
    foods.personal[seller][owner_row["kind"]]>=owner_row["quantity"] || return nothing
    seller_channel=configured_camp_trade_state!(states[seller])
    seller_channel["meeting"]===nothing && configured_camp_trade_state!(states[buyer])["meeting"]===nothing || return nothing
    kind=row["kind"];kind in trade_request_recall(maps[buyer]) || return nothing
    body=world.bodies[buyer];stock=foods.personal[buyer]
    weight=food_trade_weight(body,gut,kind;map=maps[buyer]);weight>0 || return nothing
    after=copy(stock);after[kind]+=row["quantity"]
    valuation=trade_valuation_context(body,gut,get(maps[buyer],"food_security",nothing),D(),nothing)
    gradient=trade_compound_gradient(stock,after,weight*(log1p(after[kind])-log1p(stock[kind])),valuation)
    gradient["total"]>0 || return nothing
    word=configured_alphabet_word(states[buyer],maps[buyer],kind)
    word===nothing && return nothing
    uses=NamedTuple{(:word,:ref),Tuple{String,String}}[]
    configured_alphabet_spoken_ref!(uses,states[buyer],word,kind)
    configured_alphabet_mark_spoken!(states[buyer],uses,"alphabet-sale-reply:$(event["id"]):$buyer",now)
    configured_alphabet_record!(states[buyer],"sale_reply_spoken",now;call_id=event["id"],peer=seller,word)
    understood=configured_alphabet_kind(states[seller],maps[seller],word;
        use_source="alphabet-sale-reply-heard:$(event["id"]):$buyer:$seller",use_us=now,use_peer=buyer)
    if understood===nothing
        configured_alphabet_record!(states[seller],"reply_unknown",now;call_id=event["id"],peer=buyer,word)
        return nothing
    end
    configured_alphabet_record!(states[seller],"sale_reply_understood",now;call_id=event["id"],peer=buyer,word,interpreted_kind=understood)
    configured_trade_opportunity_cancel!(states[buyer],now)
    configured_camp_trade_state!(states[buyer])["outgoing"]=nothing
    expiry=now+CAMP_TRADE_CALL_RULES.lifetime_us
    configured_camp_trade_state!(states[buyer])["meeting"]=D("peer"=>seller,"initiator"=>true,"kind"=>kind,
        "announced"=>Dict(kind=>row["quantity"]),"expires_us"=>expiry,"created_us"=>now,"evaluated"=>false,
        "call_event"=>event["id"],"call_owner"=>seller,"alphabet_language"=>true)
    configured_camp_trade_state!(states[seller])["meeting"]=D("peer"=>buyer,"initiator"=>false,"kind"=>nothing,
        "announced"=>Dict{Int,Int}(),"expires_us"=>expiry,"created_us"=>now,"evaluated"=>false,
        "call_event"=>event["id"],"call_owner"=>seller,"alphabet_language"=>true)
    configured_camp_trade_record!(states[buyer],"sell_reply",now;peer=seller,kind,gradient)
    gradient
end
