# 暫定固定・局所専用。通常LWにはincludeしない（既定OFF）。
# Caller loads LW, trade_observation, voice_dialogue and reply_trade adapters.
# 語句の役割、直近の獲得経験の報告文型、発話機会の単位を仮置きする。
# 初期経験・接触・語句はfixtureで宣言。相手の在庫/意図は参照しない。
# 将来は通常の経験想起、発話生成、時間を使う会話に置換する。
const SOCIAL_REPORT_LOCAL = (
    history_limit=64, acquisition_role="report:acquired", request_role="request-intent",
    utterance_us=3_000_000, volume=1., quantity_hypothesis=1,
    # Abstract selection utility; use the existing voice effort calibration.
    report_cost=VOICE_DIALOGUE.reply_cost, relation_gain=1., experience_gain=1.,
)

configured_report_memory() = LW.D("experiences"=>Any[], "heard"=>LW.D(), "handled"=>LW.D())
function configured_report_experience!(memory, id, kind, quantity, now)
    kind in LW.RDLBody.FOOD_KIND_IDS || throw(ArgumentError("unknown experience kind"))
    quantity>0 || throw(ArgumentError("acquisition must be positive"))
    row=(id=String(id),kind=Int(kind),quantity=Int(quantity),us=Int(now))
    prior=findfirst(r->r.id==row.id,memory["experiences"])
    if prior!==nothing
        memory["experiences"][prior]==row || error("conflicting report experience")
        return false
    end
    push!(memory["experiences"],row)
    length(memory["experiences"])>SOCIAL_REPORT_LOCAL.history_limit && popfirst!(memory["experiences"])
    true
end

function configured_report_word(vocabulary, appearance)
    for word in sort!(collect(keys(vocabulary.evidence)))
        prediction=observed_word_prediction(vocabulary,word)
        prediction.status=="provisional" && prediction.appearance==appearance && return word
    end
    nothing # No author-name/catalog fallback for unknown vocabulary.
end

function configured_report_emit!(memory, vocabulary, relation, loop, now)
    scores=Pair{String,Float64}["silent"=>0.]
    topics=Dict{String,Any}()
    report_word=configured_report_word(vocabulary,SOCIAL_REPORT_LOCAL.acquisition_role)
    if report_word!==nothing && !isempty(memory["experiences"])
        experience=last(memory["experiences"])
        food_word=configured_report_word(vocabulary,LW.RDLBody.FOOD_APPEARANCE[experience.kind])
        if food_word!==nothing
            for peer in sort!(collect(keys(relation["peers"])))
                profile=LW.social_relation_profile(relation,peer)
                relational_value=profile["familiarity"]+profile["aid_credit"]+profile["benefit"]
                score=SOCIAL_REPORT_LOCAL.relation_gain*relational_value+
                    SOCIAL_REPORT_LOCAL.experience_gain*log1p(experience.quantity)-SOCIAL_REPORT_LOCAL.report_cost
                method="report:$peer:$(experience.id)"
                push!(scores,method=>score)
                topics[method]=(peer=peer,experience=experience,text=food_word*" "*report_word,
                    relation_value=relational_value,source_refs=profile["source_refs"])
            end
        end
    end
    choice=voice_select!(loop,scores,"report-choice:$(relation["actor"]):$now")
    choice.method=="silent" && return (choice=choice,event=nothing,addressee=nothing)
    topic=topics[choice.method]
    # Addressee/topic are sender-side records, NOT acoustic observation fields.
    event=(id="report:$(relation["actor"]):$now",source=relation["actor"],text=topic.text,
        volume=SOCIAL_REPORT_LOCAL.volume,start_us=now,duration_us=SOCIAL_REPORT_LOCAL.utterance_us)
    (choice=choice,event=event,addressee=topic.peer,topic=topic)
end

function configured_report_interpret(vocabulary, text, map, role)
    matches=voice_word_matches(vocabulary,text)
    known=filter(m->m.prediction.status=="provisional",matches)
    any(m->m.prediction.appearance==role,known) || return nothing
    # Recall only the owner's experienced foods, never every possible desire.
    kinds=Int[]
    for kind in LW.trade_request_recall(map)
        any(m->m.prediction.appearance==LW.RDLBody.FOOD_APPEARANCE[kind],known) && push!(kinds,kind)
    end
    length(kinds)==1 ? only(kinds) : nothing
end

function configured_report_food_interest(body,gut,stock,map,kitchen,kind)
    after=copy(stock);after[kind]+=SOCIAL_REPORT_LOCAL.quantity_hypothesis
    weights=LW.food_trade_weights(body,gut;map,kitchen)
    material=weights[kind]*(log1p(after[kind])-log1p(stock[kind]))
    use_model=LW.trade_use_model(map,kitchen,body,gut,Set{Int}())
    use_delta=LW.trade_use_delta(stock,after,0,0,weights,use_model)
    valuation=LW.trade_valuation_context(body,gut,get(map,"food_security",nothing),LW.D(),nothing)
    gradient=LW.trade_compound_gradient(stock,after,material+use_delta.correction,valuation)
    # This is interest in obtaining food, NOT a claim of an affordable trade.
    (kind=kind,gradient=gradient,use_before=use_delta.before,use_after=use_delta.after)
end

function configured_report_receive!(f,listener,event,memory;now=event.start_us)
    event.start_us<=now<event.start_us+event.duration_us || return (heard=(status="inactive",),identity=nothing,interest=nothing,request=nothing)
    if haskey(memory["handled"],event.id)
        prior=memory["handled"][event.id]
        prior.event==event || error("conflicting report event")
        return prior.result
    end
    interest=Ref{Any}(nothing)
    response_interest=function (known,words)
        words===nothing && return nothing
        kind=configured_report_interpret(f.voices[listener].vocabulary,words.text,f.maps[listener],SOCIAL_REPORT_LOCAL.acquisition_role)
        kind===nothing && return nothing
        interest[]=configured_report_food_interest(f.w.bodies[listener],nothing,f.foods.personal[listener],
            f.maps[listener],f.kitchen(listener),kind)
        interest[].gradient["total"]
    end
    heard=voice_listener_step!(f.w,listener,f.voices[listener],event;now_us=now,response_interest)
    identity=nothing;request=nothing
    if hasproperty(heard,:words) && heard.words!==nothing && !isempty(heard.words.text)
        identity=reply_visual_identity(f.w,listener,heard.cue,f.roster,f.headings,
            LW.configured_peer_identity_memory(listener,f.roster);now)
        speaker=identity.status=="recognized" ? identity.inferred_peer : nothing
        # Hearsay retains text and inferred speaker. It does not write observed
        # stocks, transfer receipts or the speaker's acquisition experience.
        observation=(id=event.id,us=now,text=heard.words.text,speaker=speaker,motion=nothing,
            objects=Any[],appearances=String[])
        remember_utterance_context!(f.relations[listener],f.voices[listener].vocabulary,observation)
        memory["heard"][event.id]=(text=heard.words.text,inferred_speaker=speaker,
            kind=interest[]===nothing ? nothing : interest[].kind,source="heard_report",current_quantity=nothing)
        if identity.status=="recognized" && interest[]!==nothing && heard.response.method=="interested"
            food_word=configured_report_word(f.voices[listener].vocabulary,LW.RDLBody.FOOD_APPEARANCE[interest[].kind])
            request_word=configured_report_word(f.voices[listener].vocabulary,SOCIAL_REPORT_LOCAL.request_role)
            if food_word!==nothing && request_word!==nothing
                request=(id=event.id*":request:$listener",source=listener,text=food_word*" "*request_word,
                    volume=SOCIAL_REPORT_LOCAL.volume,start_us=now+event.duration_us,
                    duration_us=SOCIAL_REPORT_LOCAL.utterance_us)
            end
        end
    end
    result=(heard=heard,identity=identity,interest=interest[],request=request)
    memory["handled"][event.id]=(event=event,result=result)
    result
end

function configured_report_supply!(f,supplier,request;now=request.start_us)
    request.start_us<=now<request.start_us+request.duration_us || return nothing
    receipts=get!(() -> LW.D(),f.states[supplier],"local_report_requests")
    if haskey(receipts,request.id)
        receipts[request.id]==request || error("conflicting report request")
        return nothing
    end
    receipts[request.id]=request
    # 暫定固定: report speaker is already attending to a live follow-up request.
    # No sleep/work interruption or second autonomous attention choice here.
    cue=voice_observation(f.w,request.source,supplier,request.text;volume=request.volume,attending=true,event_id=request.id)
    (cue===nothing || isempty(cue.text)) && return nothing
    kind=configured_report_interpret(f.voices[supplier].vocabulary,cue.text,f.maps[supplier],SOCIAL_REPORT_LOCAL.request_role)
    kind===nothing && return nothing
    identity=reply_visual_identity(f.w,supplier,cue,f.roster,f.headings,
        LW.configured_peer_identity_memory(supplier,f.roster);now)
    identity.status=="recognized" || return nothing
    observation=(id=request.id,us=now,text=cue.text,speaker=identity.inferred_peer,
        motion=nothing,objects=Any[],appearances=String[])
    remember_utterance_context!(f.relations[supplier],f.voices[supplier].vocabulary,observation)
    view=LW.item_visible(f.s,f.w,(0.,0.),supplier,identity.bearing,now;open_stores=false,foods=f.foods)
    filter!(==(identity.handle),view["trade_partners"])
    relation=reply_relation_projection(f.relations[supplier],identity)
    LW.item_social_observe!(f.states[supplier],view;relation)
    # Reuse the public request/owner-stock route. Requesting a known food in
    # return does not assert that the requester owns it. World execution checks.
    plan=LW.item_social_plan!(f.states[supplier],view,f.w.bodies[supplier],nothing,
        f.foods.personal[supplier],now;map=f.maps[supplier],kitchen=f.kitchen(supplier),relation,
        supply_request=(partner=identity.handle,kind=kind,known_kinds=LW.trade_request_recall(f.maps[supplier])))
    reply_relation_record!(f.relations[supplier],relation)
    plan
end
