# 暫定固定: scene.negotiation_observation_learning=false（既定）。ONでは通常交渉の
# 選択済み意図に既存教材と同じ公開ジェスチャーを添える。動作の意味分類も作者設定。
# 語形は話者のMBのみ。観察者は実視認・聴取した動作から自分の通信MBを作り、語と結ぶ。
# 私的intent/ref、取引成否、相手の在庫は学習器へ渡さない。将来は自主的な身振りと
# 観測した行動列からの分類へ置換する。記録は本人.negotiation_observation。
# 教官の研修期間とは独立。観察は同意・提示・受渡し・待機時計を生成しない。
function configured_negotiation_observation_setup!(state,enabled=false)
    enabled isa Bool || error("negotiation observation flag must be Bool")
    if !enabled
        haskey(state,"negotiation_observation") && (state["negotiation_observation"]["enabled"]=false)
        return nothing
    end
    configured_social_training_enabled(state) || error("negotiation observation requires social symbol MB")
    channel=get!(() -> D("enabled"=>true,"latest_us"=>nothing,"seen"=>D(),
        "counts"=>D(),"records"=>Any[]),state,"negotiation_observation")
    channel["enabled"]=true
    nothing
end

configured_negotiation_observation_enabled(state)=configured_social_training_enabled(state) &&
    get(get(state,"negotiation_observation",D()),"enabled",false)

# Public pose generation only; no meaning label is included in the observation.
function configured_negotiation_demo(event,concept)
    concept in ("exchange","accept","decline","wait") || return nothing
    term=only(row for row in SOCIAL_VOCABULARY_TRAINING_TERMS if row.concept==concept)
    (speaker=event.speaker,us=event.us,motion=term.motion)
end

function configured_negotiation_observe!(state,map,w,yaw,event,demo;attending=true,
        illumination=AmbientVision.illumination(w.seconds),visual_obstacles=w.obstacles,lighting=nothing)
    result(status;ref=nothing,learned=false)=(;status,ref,learned)
    configured_negotiation_observation_enabled(state) || return result("disabled")
    event===nothing && return result("unexpressed")
    actor=state["actor"]
    event.speaker==actor && return result("self")
    event.us isa Integer && !(event.us isa Bool) && event.us>=0 || error("invalid observation time")
    channel=state["negotiation_observation"]
    signature=(speaker=String(event.speaker),text=String(event.text),us=event.us,demo=demo)
    previous_us=channel["latest_us"]
    # Real-time sensory opportunities cannot be recovered from later positions.
    # A timestamp frontier + same-timestamp IDs survives save/restore, without a
    # lifetime history of missed views. It also rejects replay after cache eviction.
    previous_us!==nothing && event.us<previous_us && return result("stale")
    if previous_us===nothing || event.us>previous_us
        empty!(channel["seen"]);channel["latest_us"]=event.us
    end
    if haskey(channel["seen"],event.id)
        channel["seen"][event.id]==signature || error("conflicting negotiation observation")
        return result("duplicate")
    end
    channel["seen"][event.id]=signature
    finish(status;ref=nothing,learned=false)=begin
        channel["counts"][status]=get(channel["counts"],status,0)+1
        item_push!(channel["records"],D("event"=>status,"source"=>event.id,
            "peer"=>event.speaker,"text"=>event.text,"us"=>event.us,
            "motion"=>demo===nothing ? nothing : String(demo.motion),"ref"=>ref),
            SOCIAL_VOCABULARY_TRAINING_RULES.records)
        result(status;ref,learned)
    end
    attending || return finish("unattended")
    haskey(w.bodies,actor) && body_alive(w.bodies[actor]) &&
        haskey(w.bodies,event.speaker) && body_alive(w.bodies[event.speaker]) || return finish("unavailable")
    configured_social_training_audible(state,w,event;attending) || return finish("unheard")
    demo!==nothing && demo.speaker==event.speaker && demo.us==event.us || return finish("unobserved")
    # Reuse the near-field action perception distance, not far-field person visibility.
    peers=social_sight(w,actor,yaw,event.us;illumination,visual_obstacles,lighting,
        max_distance=PEER_WORK_SIGHT_DISTANCE,peer_ids=(event.speaker,))["peers"]
    any(row->row["ref"]==event.speaker,peers) || return finish("unobserved")
    source="negotiation-observe:"*String(event.id)
    memory=state["symbol_mb_language"]["memory"]
    # One public utterance, not one sample per polling tick or execution receipt.
    haskey(memory["observations"],(:observation,source)) && return finish("already_learned")
    ref=configured_social_training_evidence!(state,map,event,demo)
    ref===nothing && return finish("no_evidence")
    learned=symbol_observe!(memory,source,event.text,Dict(ref=>1.))
    finish(learned ? "learned" : "no_word";ref,learned)
end

function configured_negotiation_observe_context!(context,w,event,concept)
    context===nothing && return nothing
    event===nothing && return nothing
    demo=configured_negotiation_demo(event,concept)
    for actor in sort!(collect(keys(context.states)))
        actor==event.speaker && continue
        state=context.states[actor]
        configured_negotiation_observation_enabled(state) || continue
        configured_negotiation_observe!(state,context.maps[actor],w,context.yaw,event,demo;
            attending=context.attending(actor),illumination=context.illumination,
            lighting=context.lighting,visual_obstacles=context.visual_obstacles)
    end
    nothing
end
