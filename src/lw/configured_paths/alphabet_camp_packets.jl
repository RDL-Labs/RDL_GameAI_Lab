# 暫定接続: alphabet_language=falseでは既存の意味付きcamp経路を維持。
# ON時の役割（買う/売る/返答）と数量・加工約束の文型は固定。字形と食品外見は
# 各自の観測語彙で解釈する。将来は役割/文型/会話開始自体も経験へ置換する。
# Dispatcher retains owner-local plans separately; only word packets cross the
# interpretation boundary. Private kind IDs are never an unknown-word fallback.
include("alphabet_language.jl")

configured_alphabet_expressible(state,map,kind)=!configured_alphabet_enabled(state) ||
    configured_alphabet_word(state,map,kind)!==nothing

function configured_alphabet_count_packet(state,map,counts)
    packet=Any[]
    for kind in sort!(collect(keys(counts)))
        word=configured_alphabet_word(state,map,kind)
        word===nothing || push!(packet,D("word"=>word,"quantity"=>counts[kind]))
    end
    packet
end
function configured_alphabet_read_counts(state,map,packet;complete=false,cache=nothing)
    decoded=Dict{Int,Int}()
    for row in packet
        kind=configured_alphabet_kind(state,map,row["word"];cache)
        kind===nothing && complete && return nothing
        kind===nothing || (decoded[kind]=get(decoded,kind,0)+Int(row["quantity"]))
    end
    decoded
end
function configured_alphabet_encode_call!(state,map,event,now)
    configured_alphabet_enabled(state) || return true
    word=configured_alphabet_word(state,map,event["kind"])
    word===nothing && return false
    processing=Any[]
    for (input,claim) in get(event,"processing_inputs",Dict{Int,Any}())
        input_word=configured_alphabet_word(state,map,input)
        output_word=configured_alphabet_word(state,map,claim["output"])
        input_word!==nothing && output_word!==nothing &&
            push!(processing,D("input_word"=>input_word,"output_word"=>output_word))
    end
    packet=D("role"=>get(event,"direction","buy"),"word"=>word,
        "offered"=>configured_alphabet_count_packet(state,map,event["offered"]),
        "processing"=>processing)
    haskey(event,"row") && (packet["quantity"]=event["row"]["quantity"])
    event["alphabet_packet"]=packet
    configured_alphabet_record!(state,"call_spoken",now;call_id=event["id"],word,role=packet["role"],packet=deepcopy(packet))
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
    meaning_cache=Dict{String,Any}()
    kind=configured_alphabet_kind(state,map,packet["word"];cache=meaning_cache)
    if kind===nothing
        configured_alphabet_record!(state,"call_unknown",now;call_id=event["id"],word=packet["word"])
        return nothing
    end
    # Whitelist routing metadata. Copying the original event would retain hidden
    # kind/offered/processing_inputs/row even if the obvious kind were overwritten.
    observed=D(key=>event[key] for key in ("id","caller","created_us","expires_us","addressee"))
    observed["direction"]=packet["role"];observed["kind"]=kind
    observed["offered"]=configured_alphabet_read_counts(state,map,packet["offered"];cache=meaning_cache)
    processing=Dict{Int,Any}()
    for row in packet["processing"]
        input=configured_alphabet_kind(state,map,row["input_word"];cache=meaning_cache)
        output=configured_alphabet_kind(state,map,row["output_word"];cache=meaning_cache)
        input!==nothing && output!==nothing && (processing[input]=D("input"=>input,"output"=>output))
    end
    observed["processing_inputs"]=processing
    packet["role"]=="sell" && (observed["row"]=D("kind"=>kind,"quantity"=>packet["quantity"]))
    configured_alphabet_record!(state,"call_understood",now;call_id=event["id"],word=packet["word"],interpreted_kind=kind,role=packet["role"])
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
    packet=D("wanted_word"=>wanted_word,"input_word"=>input_word,"output_word"=>output_word,
        "delivered_word"=>delivered_word,"mode"=>supply["mode"],
        "offered"=>configured_alphabet_count_packet(speaker,speaker_map,reply["offered"]))
    # Numeric duration/cost/quality are explicit claimed terms, not the owner's
    # ingredient IDs, salt reference, recipe or stock.
    for key in ("cost","ticks","quality");haskey(supply,key) && (packet[key]=supply[key]);end
    configured_alphabet_record!(speaker,"reply_spoken",now;call_id=call["id"],peer=listener["actor"],packet=deepcopy(packet))
    meaning_cache=Dict{String,Any}()
    wanted_kind=wanted_word===nothing ? nothing : configured_alphabet_kind(listener,listener_map,wanted_word;cache=meaning_cache)
    input=configured_alphabet_kind(listener,listener_map,input_word;cache=meaning_cache)
    output=configured_alphabet_kind(listener,listener_map,output_word;cache=meaning_cache)
    delivered=configured_alphabet_kind(listener,listener_map,delivered_word;cache=meaning_cache)
    offered=configured_alphabet_read_counts(listener,listener_map,packet["offered"];complete=true,cache=meaning_cache)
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
    configured_alphabet_record!(states[buyer],"sale_reply_spoken",now;call_id=event["id"],peer=seller,word)
    understood=configured_alphabet_kind(states[seller],maps[seller],word)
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
