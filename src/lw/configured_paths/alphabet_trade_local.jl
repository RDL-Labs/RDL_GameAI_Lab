# 暫定固定・局所専用（明示includeのみ、通常LWではOFF）。
# request/offer/accept/decline/? は公開ジェスチャーの固定役割。二物体の
# 一対一取引機会と初期好みはfixture。将来は会話目的・数量・役割の経験へ置換。
# 品物の文字は本人の観測語彙から逆引きし、発明表/共通品目名へfallbackしない。
const ALPHABET_TRADE_LOCAL=(request_cost=VOICE_DIALOGUE.reply_cost,
    reply_cost=VOICE_DIALOGUE.reply_cost,accept_cost=VOICE_DIALOGUE.reply_cost,
    start_us=10_000_000,step_us=1_000_000)

function configured_alphabet_learned_word(memory,appearance)
    matches=Any[]
    for word in keys(memory.evidence)
        length(word)==1 && only(word) in ALPHABET_GESTURE_LOCAL.alphabet || continue
        prediction=observed_word_prediction(memory,word)
        prediction.status=="provisional" && prediction.appearance==appearance || continue
        push!(matches,(word=word,share=prediction.share,samples=prediction.samples))
    end
    isempty(matches) && return nothing
    first(sort!(matches;by=p->(-p.share,-p.samples,p.word)))
end
function configured_alphabet_trade_decode(memory,observation,role)
    observation===nothing && return nothing
    observation.motion==role || return nothing
    word=observation.text
    length(word)==1 && only(word) in ALPHABET_GESTURE_LOCAL.alphabet || return nothing
    prediction=observed_word_prediction(memory,word)
    prediction.status=="provisional" ? prediction.appearance : nothing
end
function configured_alphabet_trade_view(f,actor)
    LW.item_visible(f.items,f.w,(0.,0.),actor,f.headings[actor],0;
        open_stores=false,illumination=1.)
end
function configured_alphabet_trade_gain(view,preferences,give,want)
    # Preferences are private initial fixture experience, NOT world item value.
    subjective_values=Dict(Int(row["ref"])=>get(preferences,configured_alphabet_appearance(row),0.)
        for row in Iterators.flatten((view["own"]["held"],view["own"]["stored"],view["visible"])))
    empty_food=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS))
    LW.item_social_gain(view["own"],empty_food,subjective_values,zero.(empty_food),
        give,want,empty_food,empty_food;visible=view["visible"])
end
function configured_alphabet_trade_match(rows,appearance;holder=nothing)
    appearance===nothing && return nothing
    matches=filter(row->configured_alphabet_appearance(row)==appearance &&
        (holder===nothing || get(row,"holder",nothing)==holder),rows)
    # This local fixture has one of each. Ambiguity remains unresolved, not a
    # lookup of a hidden true object ID. General quantity negotiation is deferred.
    length(matches)==1 ? only(matches) : nothing
end

function configured_alphabet_trade!(f;episode="trade",request_audio=true,reply_audio=true)
    signature=(request_audio=request_audio,reply_audio=reply_audio)
    if haskey(f.sessions,episode)
        previous=f.sessions[episode]
        previous.signature==signature || error("conflicting local trade episode")
        return deepcopy(previous.result)
    end
    # 暫定固定: one timed encounter per fixture. A retry of the same encounter is
    # supported; continuing a new encounter needs a fresh world-time schedule.
    isempty(f.sessions) || throw(ArgumentError("one local trade episode per fixture"))
    log=LW.D("status"=>"started","messages"=>Any[],"choices"=>Any[])
    finish(status)=begin
        log["status"]=status
        f.sessions[episode]=(signature=signature,result=deepcopy(log))
        log
    end
    function send(source,listener,word,role,tag;audio=true)
        event=alphabet_event("$episode:$tag",source,audio ? word : "";motion=role)
        observed=configured_alphabet_observe(f.items,f.w,listener,f.headings[listener],event)
        push!(log["messages"],(source=source,listener=listener,event=event,observed=observed))
        observed
    end
    function choose(actor,scores,tag)
        decision=voice_select!(f.trade_loops[actor],scores,"$episode:$tag")
        push!(log["choices"],(actor=actor,stage=tag,scores=Dict(scores),decision=decision))
        decision.method
    end
    requester,supplier=f.requester,f.supplier
    request_view=configured_alphabet_trade_view(f,requester)
    candidates=Dict{String,Any}();scores=Pair{String,Float64}["hold"=>0.]
    for row in request_view["visible"]
        row["holder"]==supplier || continue
        appearance=configured_alphabet_appearance(row)
        expression=configured_alphabet_learned_word(f.minds[requester].vocabulary,appearance)
        expression===nothing && continue
        gain=configured_alphabet_trade_gain(request_view,f.preferences[requester],Int[],[row["ref"]])
        gain===nothing && continue
        key="request:$(row["ref"])"
        candidates[key]=(expression=expression,appearance=appearance)
        # Interest in acquiring it; price is not known until the reply.
        push!(scores,key=>gain-ALPHABET_TRADE_LOCAL.request_cost)
    end
    selected=choose(requester,scores,"request")
    selected=="hold" && return finish(isempty(candidates) ? "no_request_candidate" : "request_held")
    topic=candidates[selected]
    request=send(requester,supplier,topic.expression.word,:request,"request";audio=request_audio)
    wanted=configured_alphabet_trade_decode(f.minds[supplier].vocabulary,request,:request)
    if wanted===nothing
        send(supplier,requester,"",:question,"request-unknown")
        return finish("request_unknown")
    end
    supplier_view=configured_alphabet_trade_view(f,supplier)
    supply=configured_alphabet_trade_match(supplier_view["own"]["held"],wanted)
    if supply===nothing
        send(supplier,requester,"",:decline,"not-held")
        return finish("interpreted_item_not_held")
    end
    offer_word=configured_alphabet_learned_word(f.minds[supplier].vocabulary,wanted)
    prices=Dict{String,Any}();scores=Pair{String,Float64}["hold"=>0.]
    for row in supplier_view["visible"]
        row["holder"]==requester || continue
        expression=configured_alphabet_learned_word(f.minds[supplier].vocabulary,configured_alphabet_appearance(row))
        expression===nothing && continue
        gain=configured_alphabet_trade_gain(supplier_view,f.preferences[supplier],[supply["ref"]],[row["ref"]])
        gain===nothing && continue
        key="counter:$(row["ref"])"
        prices[key]=(expression=expression,ref=Int(row["ref"]))
        push!(scores,key=>gain-ALPHABET_TRADE_LOCAL.reply_cost)
    end
    selected=choose(supplier,scores,"reply")
    if selected=="hold"
        send(supplier,requester,"",:decline,"reply-held")
        return finish(isempty(prices) ? "no_expressible_payment" : "reply_held")
    end
    price=prices[selected]
    offer=send(supplier,requester,offer_word.word,:offer,"offer-word";audio=reply_audio)
    payment=send(supplier,requester,price.expression.word,:request,"payment-word";audio=reply_audio)
    receive_appearance=configured_alphabet_trade_decode(f.minds[requester].vocabulary,offer,:offer)
    pay_appearance=configured_alphabet_trade_decode(f.minds[requester].vocabulary,payment,:request)
    if receive_appearance===nothing || pay_appearance===nothing
        send(requester,supplier,"",:question,"reply-unknown")
        return finish("reply_unknown")
    end
    # Only requester-local decoded appearances and currently observed objects
    # bind the two legs. No access to supplier's production or selected refs.
    request_view=configured_alphabet_trade_view(f,requester)
    receive_item=configured_alphabet_trade_match(request_view["visible"],receive_appearance;holder=supplier)
    pay_item=configured_alphabet_trade_match(request_view["own"]["held"],pay_appearance)
    (receive_item===nothing || pay_item===nothing) && return finish("interpreted_terms_unavailable")
    gain=configured_alphabet_trade_gain(request_view,f.preferences[requester],[pay_item["ref"]],[receive_item["ref"]])
    gain===nothing && return finish("terms_unavailable")
    selected=choose(requester,["hold"=>0.,"accept"=>gain-ALPHABET_TRADE_LOCAL.accept_cost],"accept")
    if selected=="hold"
        send(requester,supplier,"",:decline,"decline")
        return finish("price_declined")
    end
    consent=send(requester,supplier,"",:accept,"consent")
    (consent===nothing || consent.motion!=:accept) && return finish("consent_unobserved")

    # Register the physical offer ONLY AFTER lexical interpretation. Incoming's
    # exact object IDs cannot substitute for unknown words during the dialogue.
    now=ALPHABET_TRADE_LOCAL.start_us
    offered=LW.item_execute!(f.items,nothing,f.w,f.stores,(0.,0.),supplier,"$episode:offer",
        "item_offer",now;target=requester,give_items=[supply["ref"]],want_items=[price.ref])
    log["offer"]=offered
    offered["status"]=="offered" || return finish("world_offer_unavailable")
    incoming=only(configured_alphabet_trade_view(f,requester)["incoming"])
    # Final public-object confirmation, not comparison against intended meanings.
    terms_match=incoming["give_items"]==[receive_item["ref"]] && incoming["want_items"]==[pay_item["ref"]]
    receipt=LW.item_execute!(f.items,nothing,f.w,f.stores,(0.,0.),requester,"$episode:finish",
        terms_match ? "item_accept" : "item_decline",now+ALPHABET_TRADE_LOCAL.step_us;offer_id=offered["offer_id"])
    log["receipt"]=receipt
    finish(terms_match ? receipt["status"] : "public_terms_differ")
end
