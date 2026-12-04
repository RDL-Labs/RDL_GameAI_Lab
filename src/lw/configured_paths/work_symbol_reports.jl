# 暫定固定: camp_future_products=false と symbol_mb_language=false が既定。
# 両方ONの加工問答で、本人の実行結果を既存の行為/段階MBへ射影する。
# 質問機会・対象の約束・加工状態の意味接続は仮設定。語形や理解は固定せず、
# 本人が現在知る語/構成だけを使う。未知語・言語OFF時の正解区分fallbackなし。
# 将来は本人の想起・自己状態認識・質問意図のMBへ置換する。
# work_resultは約束ごとの最新実行証拠、語使用は共通symbol memory、問答は
# camp_trade.recordsへ記録。身体/世界の結果や元経験を再学習しない。

function configured_work_symbol_result!(state,action,outcome,operation,now;input=nothing,output=nothing)
    configured_symbol_mb_enabled(state) && action=="process_food" || return false
    meeting=get(get(state,"camp_trade",D()),"meeting",nothing)
    meeting===nothing && return false
    future=get(meeting,"future",nothing);preparation=get(meeting,"preparation",nothing)
    future!==nothing && future["supplier"]==state["actor"] && preparation!==nothing || return false
    input==preparation["input"] && now>=future["start_us"] || return false
    output===nothing || output==preparation["output"] || return false
    previous=get(future,"work_result",nothing)
    previous!==nothing && previous["us"]>=now && return false
    # A failed current execution invalidates the previous ongoing/completed cue.
    future["work_result"]=D("action"=>String(action),"outcome"=>String(outcome),
        "source"=>String(operation),"us"=>Int(now),"input"=>input)
    true
end

function configured_work_symbol_meaning(state,ref)
    channel=state["symbol_mb_language"]
    payload=get(channel["memory"]["targets"],ref,nothing)
    payload isa AbstractDict || return nothing
    descriptor=configured_symbol_diary_descriptor(state,ref)
    if descriptor===nothing && get(payload,"owner",nothing)==state["actor"]
        descriptor=get(payload,"descriptor",nothing)
    end
    descriptor isa AbstractDict && get(descriptor,"type",nothing)=="action_outcome" &&
        get(descriptor,"action",nothing)=="process_food" || return nothing
    outcome=get(descriptor,"outcome",nothing)
    outcome in ("processing","processed") ? String(outcome) : nothing
end

function configured_work_symbol_emit!(state,agreement_id,question_id,now)
    configured_symbol_mb_enabled(state) || return nothing
    meeting=get(get(state,"camp_trade",D()),"meeting",nothing)
    meeting===nothing && return nothing
    future=get(meeting,"future",nothing)
    future!==nothing && future["id"]==agreement_id && future["supplier"]==state["actor"] || return nothing
    result=get(future,"work_result",nothing)
    result!==nothing && future["start_us"]<=result["us"]<=now || return nothing
    outcome=result["outcome"]
    outcome in ("processing","processed") || return nothing
    previous=get(future,"work_packet",nothing)
    packet_id=String(question_id)*":reply"
    previous!==nothing && previous.id==packet_id && return previous
    memory=state["symbol_mb_language"]["memory"]
    # Resolve remembered episodes to their existing owner category, once. Old
    # experience supplies meaning, never evidence that this agreement completed.
    refs=sort!(unique(String[configured_symbol_mb_meaning_ref(state,ref) for ref in keys(memory["targets"])
        if configured_work_symbol_meaning(state,ref)==outcome]))
    for ref in refs
        expression=configured_symbol_mb_known_expression(state,ref)
        expression===nothing && continue
        packet=(id=packet_id,speaker=String(state["actor"]),text=String(expression),us=Int(now))
        symbol_mark_used!(memory,expression,ref;source=packet.id,role="spoken",now)
        future["work_packet"]=packet
        configured_camp_trade_record!(state,"work_spoken",now;peer=future["buyer"],
            text=expression,ref,source=packet.id,execution_source=result["source"])
        return packet
    end
    nothing
end

function configured_work_symbol_hear!(state,peer,packet,now)
    unresolved(status)=(status=status,ref=nothing,outcome=nothing,updated=false)
    configured_symbol_mb_enabled(state) || return unresolved("language_disabled")
    packet.speaker==peer && packet.us<=now || return unresolved("invalid_packet")
    trial=peer_work_state!(state)["trial"]
    trial!==nothing && trial["peer"]==peer || return unresolved("no_wait_trial")
    packet.us>=trial["start_us"] || return unresolved("stale")
    previous=get(trial,"last_work_packet",nothing)
    if previous!==nothing
        packet.id==previous.id && return unresolved("duplicate")
        packet.us<=previous.us && return unresolved("stale")
    end
    memory=state["symbol_mb_language"]["memory"]
    memory["pending"]===nothing || return unresolved("busy")
    source="work-heard:"*String(state["actor"])*":"*String(packet.id)
    haskey(memory["completed"],source) && return unresolved("duplicate")
    trial["last_work_packet"]=packet
    symbol_expression_valid(packet.text) || return unresolved("unknown")
    decision=symbol_begin!(memory,packet.text,source)
    decision===nothing && return unresolved("unknown")
    symbol_mark_used!(memory,decision.word,decision.ref;source=packet.id,role="heard",now)
    outcome=configured_work_symbol_meaning(state,decision.ref)
    # Hearing a word is not evidence that our interpretation is true. Neither
    # the supplier's ref nor its completion timer is available to this adapter.
    symbol_feedback!(memory,source,nothing)
    updated=outcome===nothing ? false : peer_work_interpreted_report!(state,peer,outcome,now)
    (status=outcome===nothing ? "unrelated_meaning" : "interpreted",
        ref=decision.ref,outcome=outcome,updated=updated)
end
