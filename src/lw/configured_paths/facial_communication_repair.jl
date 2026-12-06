# 暫定固定・局所のみ。configured_facial_repair_setup!(state,false) が既定。
# 通信失敗→困惑様の顔、確認された後の問い声/身振りを初期能力として与える。
# 顔の幾何特徴だけを相手へ公開し、原因・意図・語彙参照は本人に保持する。
# 相手の確認/注視/保留は、自分の公開会話履歴と現在の顔観測から共通選択。
# 係数は主観効用の暫定値。将来は表出と解釈、確認の経験へ置換する。
# 通常dayは別のopt-in runtimeがscan/ρを実行。局所driverも同じ段階を使う。
# 相手IDは既存の会話相手対応の近似を使い、人物同定学習の統合とは扱わない。
# 記録先: state.facial_communication。clear!は会話終了後にだけ明示的に呼ぶ。
const FACIAL_COMMUNICATION_REPAIR_RULES=(
    confirmation_expectation=NEGOTIATION_REPAIR_RULES.expected_understanding,
    confirmation_cost=NEGOTIATION_REPAIR_RULES.teaching_cost,
    inspection_cost=NEGOTIATION_REPAIR_RULES.teaching_cost/2,
    contact_window_seconds=NEGOTIATION_REPAIR_RULES.contact_window_seconds,
    records=NEGOTIATION_REPAIR_RULES.records,
    fine_rho=1.)

configured_facial_repair_enabled(state)=configured_negotiation_repair_enabled(state) &&
    get(get(state,"facial_communication",D()),"enabled",false)

function configured_facial_repair_setup!(state,enabled=false)
    enabled isa Bool || error("facial repair flag must be Bool")
    if !enabled
        haskey(state,"facial_communication") && (state["facial_communication"]["enabled"]=false)
        return nothing
    end
    configured_negotiation_repair_enabled(state) || error("facial repair requires negotiation repair")
    face_control=get!(() -> D("enabled"=>true,"pending"=>nothing,"records"=>Any[],
        "loop"=>BasicLoop(state["actor"]*":facial-confirmation";probabilistic=true,seed=state["loop"].seed)),
        state,"facial_communication")
    face_control["enabled"]=true
    nothing
end

function configured_facial_repair_record!(state,event,now;kwargs...)
    if isdefined(@__MODULE__,:configured_facial_runtime_enabled) && configured_facial_runtime_enabled(state)
        counts=get!(() -> D(),state["facial_communication"],"counts")
        counts[event]=get(counts,event,0)+1
    end
    item_push!(state["facial_communication"]["records"],D("event"=>event,"us"=>now,
        (String(key)=>value for (key,value) in kwargs)...),FACIAL_COMMUNICATION_REPAIR_RULES.records)
end

function configured_facial_repair_stage!(learner,peer,source,now,form;
        motion=nothing,echo=nothing,reference=nothing,conversation=nothing)
    configured_facial_repair_enabled(learner) || return nothing
    if isdefined(@__MODULE__,:configured_facial_runtime_enabled) && configured_facial_runtime_enabled(learner)
        conversation=something(conversation,configured_facial_runtime_conversation(learner,peer))
        configured_facial_runtime_stage_allowed!(learner,peer,now,conversation) || return nothing
    end
    face_control=learner["facial_communication"]
    # Repeated unavailable operations cannot reopen a held/deferred episode.
    face_control["pending"]===nothing || return nothing
    face_display=(id="communication-face:"*String(source)*":"*learner["actor"],
        speaker=String(learner["actor"]),us=Int(now),face=configured_communication_face(:puzzled))
    face_request=(form=String(form),motion,echo,reference)
    face_control["pending"]=D("display"=>face_display,"request"=>face_request,
        "peer"=>String(peer),"source"=>String(source),"phase"=>"face","status"=>"pending",
        "last_us"=>now,"last_result"=>nothing,"decision_signature"=>nothing)
    configured_facial_repair_record!(learner,"face_held",now;display=face_display)
    isdefined(@__MODULE__,:configured_facial_runtime_staged!) && configured_facial_runtime_staged!(learner,conversation)
    nothing
end

function configured_facial_repair_clear!(state)
    configured_facial_repair_enabled(state) || return nothing
    face_pending=state["facial_communication"]["pending"]
    face_pending===nothing || face_pending["status"]!="pending" ||
        error("cannot clear an active facial repair episode")
    state["facial_communication"]["pending"]=nothing
    nothing
end

# Only whitelist one's own spoken/heard public text and time. The stored status
# of an outgoing message contains the listener's interpretation: never read it.
function configured_facial_conversation_evidence(teacher,peer,now)
    face_window=round(Int,FACIAL_COMMUNICATION_REPAIR_RULES.contact_window_seconds*1e6)
    any(get(get(teacher,"negotiation_language",D()),"records",Any[])) do face_row
        face_event=get(face_row,"event",nothing)
        face_time=get(face_row,"us",nothing)
        # Incoming status is the observer's OWN hearing result, unlike an
        # outgoing status, which must never expose the other actor's reading.
        face_heard=face_event=="spoken" || (face_event=="received" &&
            get(face_row,"status",nothing) in ("interpreted","unknown","unresolved"))
        face_heard && face_time isa Integer && 0<=face_time<=now &&
            get(face_row,"peer",nothing)==peer && get(face_row,"text",nothing)!==nothing &&
            now-face_time<=face_window
    end
end

function configured_facial_confirmation_candidates(teacher,observed,peer,now)
    face_rules=FACIAL_COMMUNICATION_REPAIR_RULES
    face_conversation=configured_facial_conversation_evidence(teacher,peer,now)
    face_candidates=Any[D("method"=>"hold","question"=>"facial_confirmation","priority"=>0.)]
    observed["visible"] || return (;candidates=face_candidates,conversation=face_conversation,face_signal=nothing)
    face_shape=observed["shape_deviation"]
    face_shape===nothing && return (;candidates=face_candidates,conversation=face_conversation,face_signal=nothing)
    face_features=observed["features"]
    # A knit brow/uneven mouth invites clarification; it is not a diagnosis of
    # unknown words, rejection, hunger, or the correct semantic target.
    face_components=(face_features.brow_knit,face_features.mouth_curve)
    face_detail=all(value->value!==nothing,face_components)
    face_signal=face_detail ? max(face_features.brow_knit,abs(face_features.mouth_curve)) : nothing
    face_continuation=face_conversation ? NEGOTIATION_REPAIR_RULES.conversation_value : 0.
    if face_detail
        push!(face_candidates,D("method"=>"confirm","question"=>"facial_confirmation",
            "priority"=>face_signal*face_continuation*face_rules.confirmation_expectation-face_rules.confirmation_cost))
    elseif observed["rho"]<face_rules.fine_rho
        push!(face_candidates,D("method"=>"inspect","question"=>"facial_confirmation",
            "priority"=>face_shape*face_continuation*face_rules.confirmation_expectation-face_rules.inspection_cost))
    end
    (;candidates=face_candidates,conversation=face_conversation,face_signal)
end

function configured_facial_repair_step!(learner,states,maps,w,yaw,now;
        rho=0.,attending=actor->true,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing,relations=nothing)
    face_result(status;plan=nothing,learned=false)=(;status,plan,learned)
    configured_facial_repair_enabled(learner) || return face_result("disabled")
    face_pending=learner["facial_communication"]["pending"]
    face_pending===nothing && return face_result("idle")
    now isa Integer && !(now isa Bool) && now>=0 || error("invalid facial repair time")
    now<face_pending["last_us"] && return face_result("stale")
    now==face_pending["last_us"] && return face_pending["last_result"]===nothing ?
        face_result("pending") : face_pending["last_result"]
    face_pending["status"]=="pending" || return face_result(face_pending["status"])
    function face_finish(status;plan=nothing,learned=false,terminal=false)
        face_response=face_result(status;plan,learned)
        face_pending["last_us"]=now;face_pending["last_result"]=face_response
        terminal && (face_pending["status"]=status)
        configured_facial_repair_record!(learner,status,now;plan,learned)
        face_response
    end
    face_actor=learner["actor"];face_peer=face_pending["peer"]
    haskey(states,face_peer) && configured_facial_repair_enabled(states[face_peer]) ||
        return face_finish("no_teacher";terminal=true)
    face_teacher=states[face_peer]
    haskey(w.bodies,face_actor) && haskey(w.bodies,face_peer) &&
        body_alive(w.bodies[face_actor]) && body_alive(w.bodies[face_peer]) &&
        attending(face_actor) && attending(face_peer) || return face_finish("blocked")
    face_expected_question="negotiation-question:"*face_pending["source"]*":"*face_actor
    face_existing_question=learner["negotiation_repair"]["pending"]
    if face_pending["phase"]=="repair"
        face_existing_question===nothing && return face_finish("repair_missing";terminal=true)
        face_existing_question["reaction"].id==face_expected_question || return face_finish("repair_busy")
        face_step=configured_negotiation_repair_step!(learner,states,maps,w,yaw,now;
            attending,illumination,visual_obstacles,lighting,relations)
        face_terminal=get(learner["negotiation_repair"]["pending"],"status","pending")!="pending"
        return face_finish(face_step.status;plan=face_step.plan,learned=face_step.learned,terminal=face_terminal)
    end
    if face_existing_question!==nothing && face_existing_question["status"]=="pending" &&
            face_existing_question["reaction"].id!=face_expected_question
        return face_finish("repair_busy")
    end
    face_observed=configured_communication_face_observe(w,face_peer,face_actor,yaw,now,
        face_pending["display"].face;rho,illumination,visual_obstacles,lighting)
    configured_facial_repair_record!(face_teacher,"observed",now;observation=face_observed)
    face_observed["visible"] || return face_finish("unobserved")
    face_observed["shape_deviation"]===nothing && return face_finish("unresolved_face")
    face_evaluation=configured_facial_confirmation_candidates(face_teacher,face_observed,face_actor,now)
    length(face_evaluation.candidates)>1 || return face_finish("insufficient_detail")
    face_signature=(face_observed["features"],face_observed["shape_deviation"],face_observed["rho"],face_evaluation.conversation)
    face_signature==face_pending["decision_signature"] && return face_finish("awaiting_observation_change")
    # A confirmation is only useful here if both can hear the ensuing question.
    configured_social_training_audible(learner,w,(speaker=face_peer,);attending=true) &&
        configured_social_training_audible(face_teacher,w,(speaker=face_actor,);attending=true) || return face_finish("unheard")
    face_pending["decision_signature"]=face_signature
    face_loop=face_teacher["facial_communication"]["loop"]
    face_source=face_pending["display"].id*":confirm:"*string(now)
    face_choice=choose_method!(face_loop,face_evaluation.candidates,face_source)
    resolve_method!(face_loop,face_source,nothing,nothing;creditable=false,goal_H_increment=0.)
    configured_facial_repair_record!(face_teacher,"choice",now;source=face_source,
        selection=face_choice,candidates=face_evaluation.candidates,conversation=face_evaluation.conversation,
        face_signal=face_evaluation.face_signal)
    face_method=face_choice["method"]
    face_method=="hold" && return face_finish("deferred";terminal=true)
    if face_method=="inspect"
        face_plan=configured_negotiation_repair_scan(w,face_peer,face_actor,face_source)
        face_plan["method"]="facial_repair:inspect";face_plan["rho"]=FACIAL_COMMUNICATION_REPAIR_RULES.fine_rho
        face_plan["configured_rule"]="facial_repair_attention"
        return face_finish("inspecting";plan=face_plan)
    end
    face_method=="confirm" || error("invalid facial repair selection")
    # Generic PUBLIC query contains neither the observer's guessed meaning nor
    # the learner's private failure. The learner supplies its own public response.
    face_query=(id=face_source,speaker=face_peer,addressee=face_actor,us=now,vocalization=:question)
    configured_facial_repair_record!(face_teacher,"clarification",now;query=face_query)
    face_request=face_pending["request"]
    configured_negotiation_repair_question!(learner,face_peer,face_pending["source"],now,face_request.form;
        motion=face_request.motion,echo=face_request.echo,reference=face_request.reference)
    face_question=learner["negotiation_repair"]["pending"]
    face_question!==nothing && face_question["reaction"].id==face_expected_question ||
        return face_finish("repair_busy")
    face_pending["phase"]="repair"
    face_finish("questioned")
end
