# 暫定固定・局所接続。configured_negotiation_repair_setup!(state,false) が既定。
# 言い方不明の問い声/身振り、意味不明の聞き返し、確認のscanと姿勢維持を初期能力とする。
# 教える/見送るは本人の関係・会話継続見込み・身体負担から共通選択。係数は仮設定。
# 語形は教師本人のMBのみ。公開motion/教師自身の発話を使い、学習者のprivate intent/refを読まない。
# 教示は同意/取引実行ではない。元通信結果は固定し、新しい本人の再発話でのみ交渉を進める。
# 通常LWはfacial_communication_repairの明示ON時のみ別runtimeが会話を進める。
# 将来は自発的な確認・共同注意・所要時間の見込みへ置換。記録は本人.negotiation_repair。
const NEGOTIATION_REPAIR_RULES=(
    expected_understanding=.55, # 語を教える初期見込み。SYMBOL_REPAIR_LOCAL.peer_expectedと同尺度。
    teaching_cost=.08, # 抽象的な教示費用。同peer_costの初期値、身体需要で増す。
    conversation_value=1., # 継続中の本人の対話が成立する効用の単位。取引利益の保証ではない。
    contact_window_seconds=3., # 問い声の直前に本人が交わした対話を想起する局所窓。
    horizon_seconds=3., # 局所での向き直りと短い実演の予測範囲、物理時計の書換えには使わない。
    records=SOCIAL_VOCABULARY_TRAINING_RULES.records)

include("communication_expression.jl")
include("facial_communication_repair.jl")

configured_negotiation_repair_enabled(state)=state!==nothing &&
    configured_negotiation_observation_enabled(state) && get(get(state,"negotiation_repair",D()),"enabled",false)

function configured_negotiation_repair_setup!(state,enabled=false)
    enabled isa Bool || error("negotiation repair flag must be Bool")
    if !enabled
        haskey(state,"negotiation_repair") && (state["negotiation_repair"]["enabled"]=false)
        return nothing
    end
    configured_negotiation_observation_enabled(state) || error("negotiation repair requires observational learning")
    control=get!(() -> D("enabled"=>true,"pending"=>nothing,"seen"=>D(),"records"=>Any[],
        "loop"=>BasicLoop(state["actor"]*":negotiation-teach";probabilistic=true,seed=state["loop"].seed)),
        state,"negotiation_repair")
    control["enabled"]=true
    nothing
end

function configured_negotiation_repair_record!(state,event,now;kwargs...)
    if isdefined(@__MODULE__,:configured_facial_runtime_enabled) && configured_facial_runtime_enabled(state)
        counts=get!(() -> D(),state["negotiation_repair"],"counts")
        counts[event]=get(counts,event,0)+1
    end
    item_push!(state["negotiation_repair"]["records"],D("event"=>event,"us"=>now,
        (String(k)=>v for (k,v) in kwargs)...),NEGOTIATION_REPAIR_RULES.records)
end

# Own inability produces a PUBLIC question and pose. The teacher does not get
# the private concept used by this motor adapter to generate the pose.
function configured_negotiation_repair_question!(learner,peer,source,now,form;
        motion=nothing,echo=nothing,reference=nothing)
    configured_negotiation_repair_enabled(learner) || return nothing
    control=learner["negotiation_repair"]
    reaction=(id="negotiation-question:"*String(source)*":"*learner["actor"],
        speaker=String(learner["actor"]),addressee=String(peer),us=Int(now),
        form=String(form),vocalization=:question,gesture=:puzzled,motion,echo,reference)
    prior=get(control["seen"],reaction.id,nothing)
    if prior!==nothing
        prior==reaction || error("conflicting negotiation question")
        return nothing
    end
    pending=control["pending"]
    # Same unresolved question is held, not re-emitted every failed response tick.
    if pending!==nothing && pending["status"]=="pending"
        return nothing
    end
    control["seen"][reaction.id]=reaction
    control["pending"]=D("reaction"=>reaction,"phase"=>"learner_look","status"=>"pending",
        "last_us"=>now,"last_result"=>nothing,"choice"=>nothing)
    configured_negotiation_repair_record!(learner,"question",now;reaction)
    reaction
end

function configured_negotiation_repair_failure!(speaker,listener,w,concept,source,now,outcome;
        attending=true,conversation=nothing)
    configured_negotiation_repair_enabled(speaker) || configured_negotiation_repair_enabled(listener) || return nothing
    # Deafness, sleep, bodily inability and interpreter-busy are not unknown meanings.
    haskey(w.bodies,speaker["actor"]) && haskey(w.bodies,listener["actor"]) &&
        body_alive(w.bodies[speaker["actor"]]) && body_alive(w.bodies[listener["actor"]]) || return nothing
    if outcome.status=="unexpressed" && configured_negotiation_repair_enabled(speaker)
        term=findfirst(row->row.concept==concept,SOCIAL_VOCABULARY_TRAINING_TERMS)
        term===nothing && return nothing
        face_dispatch=configured_facial_repair_enabled(speaker) ? configured_facial_repair_stage! :
            configured_negotiation_repair_question!
        face_dispatch(speaker,listener["actor"],source,now,"word_search";
            motion=SOCIAL_VOCABULARY_TRAINING_TERMS[term].motion,
            (configured_facial_repair_enabled(speaker) ? (;conversation) : (;))...)
    elseif outcome.status in ("unknown","unresolved") && attending &&
            configured_negotiation_repair_enabled(listener) && outcome.packet!==nothing
        face_dispatch=configured_facial_repair_enabled(listener) ? configured_facial_repair_stage! :
            configured_negotiation_repair_question!
        face_dispatch(listener,speaker["actor"],source,now,"meaning_question";
            echo=outcome.packet.text,reference=outcome.packet.id,
            (configured_facial_repair_enabled(listener) ? (;conversation) : (;))...)
    end
    nothing
end

function configured_negotiation_repair_visible(w,observer,peer,yaw,now;kwargs...)
    peers=social_sight(w,observer,yaw,now;max_distance=PEER_WORK_SIGHT_DISTANCE,peer_ids=(peer,),kwargs...)["peers"]
    any(row->row["ref"]==peer,peers)
end

function configured_negotiation_repair_scan(w,actor,peer,source)
    origin=w.positions[actor];target=w.positions[peer]
    D("actor"=>actor,"action"=>"scan","method"=>"negotiation_repair:look","target"=>peer,
        "yaw"=>atand(target[1]-origin[1],target[2]-origin[2]),"source"=>source,
        "configured_rule"=>"negotiation_repair_joint_attention")
end

# Teacher-only interpretation. The argument contains the public reaction, no
# learner state/ref/private intention. Misrecognition remains possible downstream.
function configured_negotiation_teaching_concept(teacher,reaction)
    if reaction.form=="word_search"
        index=findfirst(row->row.motion==reaction.motion,SOCIAL_VOCABULARY_TRAINING_TERMS)
        index===nothing && return nothing
        concept=SOCIAL_VOCABULARY_TRAINING_TERMS[index].concept
        return concept in ("exchange","accept","decline","wait") ? concept : nothing
    elseif reaction.form=="meaning_question"
        # Repeat one's OWN earlier utterance, not an omniscient meaning lookup.
        messages=get(get(teacher,"negotiation_language",D()),"messages",D())
        matches=[row for row in values(messages) if row["result"].packet!==nothing &&
            row["result"].packet.id==reaction.reference && row["result"].packet.text==reaction.echo &&
            row["result"].packet.speaker==teacher["actor"]]
        length(matches)==1 || return nothing
        concept=only(matches)["intent"]
        return concept in ("exchange","accept","decline","wait") ? concept : nothing
    end
    nothing
end

function configured_negotiation_teaching_choice!(teacher,reaction,w,now;relation=nothing)
    rules=NEGOTIATION_REPAIR_RULES;actor=teacher["actor"]
    relation_trace=relation===nothing ? nothing : social_relation_bias(relation,reaction.speaker,"give")
    relation_value=relation_trace===nothing ? 0. : relation_trace["weight"]
    demand=body_demand(w.bodies[actor])
    channel=get(teacher,"negotiation_language",D())
    # A recent active exchange with this peer is evidence of an own purpose.
    own_conversation=any(row->row["event"] in ("spoken","received") &&
        get(row,"peer",nothing)==reaction.speaker &&
        0<=reaction.us-get(row,"us",typemax(Int))<=round(Int,rules.contact_window_seconds*1e6),
        get(channel,"records",Any[]))
    continuation=own_conversation ? rules.conversation_value : 0.
    teach=OutcomeForecast(actor,now,rules.horizon_seconds,:communication,
        (OutcomeBranch(:understood,rules.expected_understanding;
            gains=(conversation=continuation,relation=max(0.,relation_value)),losses=(relation=max(0.,-relation_value),)),
         OutcomeBranch(:not_understood,1-rules.expected_understanding));
        costs=(effort=rules.teaching_cost,body=rules.teaching_cost*demand))
    hold=OutcomeForecast(actor,now,rules.horizon_seconds,:communication,(OutcomeBranch(:hold,1.),))
    comparison=compare_outcomes(teach,hold)
    candidates=Any[D("method"=>"teach","question"=>"communication_repair","priority"=>comparison.advantage),
        D("method"=>"hold","question"=>"communication_repair","priority"=>0.)]
    loop=teacher["negotiation_repair"]["loop"];source="teaching-choice:"*reaction.id
    choice=choose_method!(loop,candidates,source)
    # Choosing to explain is not proof of learning or a successful trade.
    resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
    record=D("selection"=>choice,"candidates"=>candidates,"teach"=>outcome_snapshot(teach),
        "hold"=>outcome_snapshot(hold),"comparison"=>comparison,"relation"=>relation_trace,"body_demand"=>demand)
    configured_negotiation_repair_record!(teacher,"choice",now;source,reaction=reaction.id,record)
    record
end

function configured_negotiation_repair_step!(learner,states,maps,w,yaw,now;
        attending=actor->true,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing,relations=nothing)
    result(status;plan=nothing,learned=false)=(;status,plan,learned)
    configured_negotiation_repair_enabled(learner) || return result("disabled")
    control=learner["negotiation_repair"];pending=control["pending"]
    pending===nothing && return result("idle")
    now isa Integer && !(now isa Bool) && now>=0 || error("invalid repair step time")
    now<pending["last_us"] && return result("stale")
    now==pending["last_us"] && return pending["last_result"]===nothing ? result("pending") : pending["last_result"]
    pending["status"]=="pending" || return result(pending["status"])
    reaction=pending["reaction"];actor=learner["actor"];peer=reaction.addressee
    finish(status;plan=nothing,learned=false,terminal=false)=begin
        response=result(status;plan,learned)
        pending["last_us"]=now;pending["last_result"]=response
        terminal && (pending["status"]=status)
        configured_negotiation_repair_record!(learner,status,now;source=reaction.id,phase=pending["phase"],plan)
        response
    end
    haskey(states,peer) && haskey(w.bodies,peer) && configured_negotiation_repair_enabled(states[peer]) ||
        return finish("no_teacher";terminal=true)
    teacher=states[peer]
    body_alive(w.bodies[actor]) && body_alive(w.bodies[peer]) && attending(actor) && attending(peer) ||
        return finish("blocked")
    # Nonlexical question cue uses the existing acoustic attenuation, not a known word.
    configured_social_training_audible(teacher,w,(speaker=actor,);attending=true) || return finish("unheard")
    visible(observer,target)=configured_negotiation_repair_visible(w,observer,target,yaw,now;
        illumination,visual_obstacles,lighting)
    if pending["phase"]=="learner_look"
        pending["phase"]="teacher_look"
        return finish("orienting";plan=configured_negotiation_repair_scan(w,actor,peer,reaction.id))
    elseif pending["phase"]=="teacher_look"
        pending["phase"]="decide"
        return finish("orienting";plan=configured_negotiation_repair_scan(w,peer,actor,reaction.id))
    end
    # The public question/pose is still being held; this is a new current view,
    # never a successful re-interpretation of a missed historical sensory event.
    visible(peer,actor) || return finish("unobserved";terminal=true)
    concept=configured_negotiation_teaching_concept(teacher,reaction)
    concept===nothing && return finish("no_meaning_evidence";terminal=true)
    ref=configured_social_training_ref(teacher,concept)
    ref!==nothing && configured_symbol_mb_known_expression(teacher,ref)!==nothing ||
        return finish("no_known_word";terminal=true)
    if pending["phase"]=="decide"
        relation=relations===nothing ? nothing : get(relations,peer,nothing)
        decision=configured_negotiation_teaching_choice!(teacher,reaction,w,now;relation)
        pending["choice"]=decision
        decision["selection"]["method"]=="teach" || return finish("deferred";terminal=true)
        pending["phase"]="demonstrate"
        return finish("teaching_selected")
    end
    pending["phase"]=="demonstrate" || error("unknown repair phase")
    visible(actor,peer) || return finish("unobserved";terminal=true)
    source="negotiation-lesson:"*reaction.id
    packet=configured_social_training_emit!(teacher,concept,source,now)
    packet===nothing && return finish("no_known_word";terminal=true)
    demo=configured_negotiation_demo(packet,concept)
    configured_negotiation_repair_record!(teacher,"demonstrated",now;source,peer=actor,text=packet.text,motion=String(demo.motion))
    observed=configured_negotiation_observe!(learner,maps[actor],w,yaw,packet,demo;
        attending=attending(actor),illumination,visual_obstacles,lighting)
    finish(observed.status;learned=observed.learned,terminal=true)
end
