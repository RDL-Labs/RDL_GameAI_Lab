# 暫定固定: scene.facial_communication_repair=false（既定）。通常LWの自由な二者だけを
# 短い会話へ予約し、双方の向き直り/姿勢維持を通常executorへ渡す。位置からのscanは
# 既存の共同注視と同じ近接会話の近似。確認/教示/保留の抽選は既存共通選択のまま。
# 睡眠・身体要求・実行中作業・研修・他の会話を奪わず、元提示の期限を延長しない。
# 将来は本人の注意/会話継続見込みへ置換する。incidental_items内に保存し、日次/最終へ
# 全compact episodeと累積件数を出す。監査用の意味/ref/結果を確認判断へ戻さない。
const FACIAL_COMMUNICATION_RUNTIME_RULES=(
    max_demand=SYMBOL_MEETING_RULES.max_demand,
    contact_distance=PEER_WORK_SIGHT_DISTANCE,
    lifetime_us=CAMP_TRADE_CALL_RULES.lifetime_us,
    turn_degrees=90.)

configured_facial_runtime_enabled(state)=state!==nothing &&
    get(get(get(state,"facial_communication",D()),"runtime",D()),"enabled",false)
configured_facial_runtime_state(state)=state["facial_communication"]["runtime"]
function configured_facial_runtime_count!(runtime,event)
    runtime["counts"][event]=get(runtime["counts"],event,0)+1
end

function configured_facial_runtime_setup!(states,spec)
    enabled=get(spec,:facial_communication_repair,false)
    enabled isa Bool || error("facial communication repair flag must be Bool")
    if !enabled
        states===nothing && return nothing
        for state in values(states)
            configured_facial_runtime_enabled(state) || continue
            configured_facial_runtime_state(state)["enabled"]=false
            configured_facial_repair_setup!(state,false)
            configured_negotiation_repair_setup!(state,false)
        end
        return nothing
    end
    get(spec,:social_vocabulary_training,false) && get(spec,:negotiation_observation_learning,false) ||
        error("facial communication repair requires social vocabulary and negotiation observation")
    states!==nothing || error("facial communication repair needs participants")
    for state in values(states)
        configured_negotiation_repair_setup!(state,true)
        configured_facial_repair_setup!(state,true)
        runtime=get!(() -> D("enabled"=>true,"counts"=>D(),"episodes"=>D(),
            "last_prepare"=>-1,"last_execute"=>-1,"last_action"=>-1,
            "plan"=>nothing,"learner"=>nothing,"episode"=>nothing,"rho"=>0.),
            state["facial_communication"],"runtime")
        runtime["enabled"]=true
    end
    nothing
end

# Public contract/meeting identifiers group repeated failures without inferring
# meaning. Without a public contract, an uninterrupted same-peer exchange is one
# episode. A real quiet gap permits a new conversation; a polling tick does not.
function configured_facial_runtime_conversation(state,peer;offer=nothing,episode=nothing)
    episode!==nothing && return string(episode)
    offer!==nothing && return "offer:"*string(get(offer,"root_id",offer["id"]))
    meeting=get(get(state,"camp_trade",D()),"meeting",nothing)
    if meeting!==nothing && get(meeting,"peer",nothing)==peer
        key=get(meeting,"agreement_id",get(meeting,"call_event",nothing))
        key!==nothing && return "meeting:"*string(key)
    end
    "contact:"*String(peer)
end

function configured_facial_runtime_stage_allowed!(state,peer,now,conversation)
    configured_facial_runtime_enabled(state) || return true
    pending=state["facial_communication"]["pending"]
    pending===nothing && return true
    key=something(conversation,"contact:"*String(peer))
    same=get(pending,"conversation_key","contact:"*pending["peer"])==key
    quiet=now-get(pending,"last_failure_us",pending["display"].us)>
        FACIAL_COMMUNICATION_RUNTIME_RULES.lifetime_us
    if pending["status"]=="pending" || (same && !quiet)
        pending["last_failure_us"]=now
        configured_facial_runtime_count!(configured_facial_runtime_state(state),"suppressed_failure")
        return false
    end
    configured_facial_repair_clear!(state)
    true
end

function configured_facial_runtime_staged!(state,conversation)
    configured_facial_runtime_enabled(state) || return nothing
    pending=state["facial_communication"]["pending"];runtime=configured_facial_runtime_state(state)
    key=something(conversation,"contact:"*pending["peer"])
    pending["conversation_key"]=key;pending["last_failure_us"]=pending["display"].us
    pending["runtime_episode"]=pending["display"].id
    pending["runtime_rho"]=0.
    runtime["episodes"][pending["display"].id]=D("id"=>pending["display"].id,
        "origin"=>"ordinary","learner"=>state["actor"],"peer"=>pending["peer"],
        "source"=>pending["source"],"conversation_key"=>key,"form"=>pending["request"].form,
        "created_us"=>pending["display"].us,"status"=>"pending","finished_us"=>nothing,
        "question_source"=>nothing,"lesson_source"=>nothing,"learned_ref"=>nothing,
        "learned_word"=>nothing,"learned_us"=>nothing,"first_fresh_use"=>nothing,
        "first_successful_use"=>nothing,"counts"=>D())
    configured_facial_runtime_count!(runtime,"episodes")
    nothing
end

function configured_facial_runtime_episode(state)
    pending=state["facial_communication"]["pending"]
    pending===nothing && return nothing
    get(configured_facial_runtime_state(state)["episodes"],get(pending,"runtime_episode",nothing),nothing)
end

function configured_facial_runtime_finish!(state,now,status)
    configured_facial_runtime_enabled(state) || return nothing
    pending=state["facial_communication"]["pending"]
    pending===nothing && return nothing
    episode=configured_facial_runtime_episode(state)
    episode===nothing && return nothing
    episode["finished_us"]!==nothing && return nothing
    pending["status"]=String(status);episode["status"]=String(status);episode["finished_us"]=now
    question=get(state["negotiation_repair"],"pending",nothing)
    expected="negotiation-question:"*pending["source"]*":"*state["actor"]
    if question!==nothing && question["reaction"].id==expected && question["status"]=="pending"
        question["status"]=String(status)
        configured_negotiation_repair_record!(state,status,now;source=expected)
    end
    configured_facial_runtime_count!(configured_facial_runtime_state(state),"finished")
    configured_facial_runtime_count!(configured_facial_runtime_state(state),String(status))
    nothing
end

function configured_facial_runtime_hold_plan(actor,learner,episode,w,yaw,peer)
    delta=w.positions[peer].-w.positions[actor]
    turn=wrap_angle(atand(delta[1],delta[2])-yaw[actor])
    plan=D("actor"=>actor,"action"=>"rest","method"=>"facial_repair:attend",
        "configured_rule"=>"facial_communication_repair","configured_observation"=>true,
        "selection_mode"=>"configured","facial_communication_repair"=>true,
        "facial_learner"=>learner,"facial_episode"=>episode,"target"=>peer)
    if abs(turn)>sqrt(eps(Float64))
        plan["action"]="scan";plan["method"]="facial_repair:orient"
        plan["scan_angle"]=clamp(turn,-FACIAL_COMMUNICATION_RUNTIME_RULES.turn_degrees,
            FACIAL_COMMUNICATION_RUNTIME_RULES.turn_degrees)
    end
    plan
end

# Scheduler ownership only: each person preserves their existing commitments.
# These partner identifiers never become evidence for the facial/meaning choice.
function configured_facial_runtime_pair_free(state,peer,now;social=nothing,items=nothing)
    camp=get(state,"camp_trade",D())
    meeting=get(camp,"meeting",nothing)
    meeting!==nothing && get(meeting,"peer",nothing)!=peer && return false
    outgoing=get(camp,"outgoing",nothing)
    if outgoing!==nothing && now<get(outgoing,"expires_us",now)
        addressee=get(outgoing,"addressee",nothing)
        addressee!==nothing && addressee!=peer && return false
    end
    item_pending=get(get(state,"social",D()),"pending",nothing)
    item_pending!==nothing && get(item_pending,"target",nothing)!=peer && return false
    waiting=get(get(state,"configured_work_wait",D()),"target",nothing)
    waiting!==nothing && waiting!=peer && return false
    # General request/aid operations are separate work, not this item dialogue.
    social!==nothing && get(social,"pending",nothing)!==nothing && return false
    if items!==nothing
        actor=state["actor"]
        for offer in values(items["offers"])
            now<offer["expires_us"] || continue
            partner=offer["proposer"]==actor ? offer["target"] : offer["target"]==actor ? offer["proposer"] : nothing
            partner!==nothing && partner!=peer && return false
        end
    end
    true
end

function configured_facial_runtime_prepare!(states,w,yaw,now;eligible=actor->true,
        pair_available=(actor,peer)->true,occupied=(),
        illumination=AmbientVision.illumination(w.seconds),visual_obstacles=w.obstacles,lighting=nothing)
    participants=Set{String}()
    states===nothing && return participants
    active=[actor for actor in sort!(collect(keys(states))) if configured_facial_runtime_enabled(states[actor])]
    isempty(active) && return participants
    if all(actor->configured_facial_runtime_state(states[actor])["last_prepare"]==now,active)
        return Set(actor for actor in active if configured_facial_runtime_state(states[actor])["plan"]!==nothing)
    end
    for actor in active
        runtime=configured_facial_runtime_state(states[actor]);runtime["last_prepare"]=now
        runtime["plan"]=nothing;runtime["learner"]=nothing;runtime["episode"]=nothing
    end
    learners=sort!([actor for actor in active if
        get(states[actor]["facial_communication"],"pending",nothing)!==nothing];
        by=actor->(states[actor]["facial_communication"]["pending"]["display"].us,actor))
    for learner in learners
        state=states[learner];pending=state["facial_communication"]["pending"]
        pending["status"]=="pending" || continue
        pending["display"].us<now || continue # never recover a past sensory opportunity in its own tick
        peer=pending["peer"]
        if !(peer in active)
            configured_facial_runtime_finish!(state,now,"no_teacher");continue
        end
        if any(actor->actor in occupied,(learner,peer))
            configured_facial_runtime_finish!(state,now,"interrupted_occupied");continue
        end
        if any(actor->!eligible(actor) || !body_alive(w.bodies[actor]) ||
                body_demand(w.bodies[actor])>FACIAL_COMMUNICATION_RUNTIME_RULES.max_demand,(learner,peer))
            configured_facial_runtime_finish!(state,now,"interrupted_unavailable");continue
        end
        if any(actor->actor in participants,(learner,peer))
            configured_facial_runtime_finish!(state,now,"participant_busy");continue
        end
        expected_question="negotiation-question:"*pending["source"]*":"*learner
        pair_busy=false
        for actor in (learner,peer)
            partner=actor==learner ? peer : learner
            question=get(get(states[actor],"negotiation_repair",D()),"pending",nothing)
            own_question=actor==learner && question!==nothing && question["reaction"].id==expected_question
            pair_busy|=!configured_facial_runtime_pair_free(states[actor],partner,now) ||
                !pair_available(actor,partner) ||
                (question!==nothing && question["status"]=="pending" && !own_question)
        end
        if pair_busy
            configured_facial_runtime_finish!(state,now,"participant_busy");continue
        end
        if hypot((w.positions[learner].-w.positions[peer])...)>FACIAL_COMMUNICATION_RUNTIME_RULES.contact_distance
            configured_facial_runtime_finish!(state,now,"contact_lost");continue
        end
        if now-pending["display"].us>=FACIAL_COMMUNICATION_RUNTIME_RULES.lifetime_us
            configured_facial_runtime_finish!(state,now,"conversation_expired");continue
        end
        # A recent own conversation can motivate looking toward its participant.
        # Otherwise the held face must actually be seen before the peer joins.
        if pending["phase"]=="face" && !get(pending,"runtime_joined",false)
            sight=configured_communication_face_observe(w,peer,learner,yaw,now,pending["display"].face;
                rho=pending["runtime_rho"],illumination,visual_obstacles,lighting)
            if sight["visible"] && sight["shape_deviation"]!==nothing
                configured_facial_runtime_episode(state)["noticed_us"]=now
            end
            if !(sight["visible"] && sight["shape_deviation"]!==nothing) &&
                    !configured_facial_conversation_evidence(states[peer],learner,now)
                configured_facial_runtime_finish!(state,now,"unnoticed");continue
            end
            pending["runtime_joined"]=true
        end
        for actor in (learner,peer)
            partner=actor==learner ? peer : learner
            runtime=configured_facial_runtime_state(states[actor])
            runtime["rho"]=pending["runtime_rho"]
            runtime["learner"]=learner;runtime["episode"]=pending["runtime_episode"]
            runtime["plan"]=configured_facial_runtime_hold_plan(actor,learner,pending["runtime_episode"],w,yaw,partner)
            push!(participants,actor)
        end
    end
    participants
end

function configured_facial_runtime_plan(state,now)
    configured_facial_runtime_enabled(state) || return nothing
    runtime=configured_facial_runtime_state(state)
    runtime["last_prepare"]==now || return nothing
    runtime["plan"]===nothing ? nothing : deepcopy(runtime["plan"])
end

function configured_facial_runtime_execute!(states,maps,w,yaw,plans,now;
        relations=nothing,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing)
    states===nothing && return nothing
    for learner in sort!(collect(keys(states)))
        state=states[learner];configured_facial_runtime_enabled(state) || continue
        runtime=configured_facial_runtime_state(state)
        runtime["learner"]==learner && runtime["last_prepare"]==now || continue
        runtime["last_execute"]==now && continue
        runtime["last_execute"]=now
        pending=state["facial_communication"]["pending"]
        pending!==nothing && pending["status"]=="pending" || continue
        peer=pending["peer"];episode=configured_facial_runtime_episode(state)
        participating=actor->haskey(plans,actor) && get(plans[actor],"facial_communication_repair",false) &&
            get(plans[actor],"facial_episode",nothing)==episode["id"] && plans[actor]["action"] in ("scan","rest")
        if !all(participating,(learner,peer))
            configured_facial_runtime_finish!(state,now,"interrupted_final_plan");continue
        end
        # Turns happen in the normal executor first; the new view is next tick.
        any(actor->plans[actor]["action"]=="scan",(learner,peer)) && continue
        if pending["phase"]=="face"
            observed=configured_communication_face_observe(w,peer,learner,yaw,now,pending["display"].face;
                rho=pending["runtime_rho"],illumination,visual_obstacles,lighting)
            observed["visible"] && observed["shape_deviation"]!==nothing &&
                !haskey(episode,"noticed_us") && (episode["noticed_us"]=now)
        end
        step=configured_facial_repair_step!(state,states,maps,w,yaw,now;rho=pending["runtime_rho"],
            attending=participating,relations,illumination,visual_obstacles,lighting)
        configured_facial_runtime_count!(runtime,"steps")
        episode["counts"][step.status]=get(episode["counts"],step.status,0)+1
        episode["last_status"]=step.status;episode["last_us"]=now
        if step.status=="questioned"
            episode["question_source"]="negotiation-question:"*pending["source"]*":"*learner
        end
        step.status in ("inspecting","questioned","teaching_selected") &&
            configured_facial_runtime_count!(runtime,step.status)
        if step.plan!==nothing
            actor=step.plan["actor"];plan=plans[actor]
            merge!(plan,step.plan)
            plan["scan_angle"]=wrap_angle(step.plan["yaw"]-yaw[actor])
            plan["facial_rho_after"]=get(step.plan,"rho",pending["runtime_rho"])
            configured_facial_runtime_state(states[actor])["plan"]=deepcopy(plan)
        end
        if step.learned
            question=state["negotiation_repair"]["pending"]["reaction"]
            lesson="negotiation-lesson:"*question.id
            evidence=findlast(row->get(row,"source",nothing)==lesson && get(row,"event",nothing)=="learned",
                get(get(state,"negotiation_observation",D()),"records",Any[]))
            if evidence!==nothing
                observation=state["negotiation_observation"]["records"][evidence]
                episode["lesson_source"]=lesson;episode["learned_ref"]=observation["ref"]
                episode["learned_word"]=observation["text"];episode["learned_us"]=now
            end
        end
        question_source=get(episode,"question_source",nothing)
        if question_source!==nothing && any(row->get(row,"event",nothing)=="demonstrated" &&
                get(row,"source",nothing)=="negotiation-lesson:"*question_source,
                states[peer]["negotiation_repair"]["records"])
            get!(episode,"demonstrated_us",now)
        end
        step.status in ("unobserved","unresolved_face","insufficient_detail","awaiting_observation_change",
            "unheard","repair_busy","blocked") && configured_facial_runtime_finish!(state,now,step.status)
        pending["status"]!="pending" && configured_facial_runtime_finish!(state,now,step.status)
    end
    nothing
end

function configured_facial_runtime_action_result!(state,plan,status,now)
    configured_facial_runtime_enabled(state) && get(plan,"facial_communication_repair",false) || return nothing
    runtime=configured_facial_runtime_state(state)
    runtime["last_prepare"]==now && runtime["episode"]==get(plan,"facial_episode",nothing) || return nothing
    runtime["last_action"]==now && return nothing
    runtime["last_action"]=now
    configured_facial_runtime_count!(runtime,"action_"*String(plan["action"])*"_"*String(status))
    if status=="performed" && plan["action"]=="scan" && haskey(plan,"facial_rho_after")
        runtime["rho"]=plan["facial_rho_after"]
    end
    nothing
end

# Called after all actual scan receipts, never when merely proposing attention.
function configured_facial_runtime_after_actions!(states)
    states===nothing && return nothing
    for state in values(states)
        configured_facial_runtime_enabled(state) || continue
        pending=state["facial_communication"]["pending"]
        pending!==nothing && pending["status"]=="pending" || continue
        peer=pending["peer"]
        haskey(states,peer) && configured_facial_runtime_enabled(states[peer]) || continue
        peer_runtime=configured_facial_runtime_state(states[peer])
        peer_runtime["episode"]==get(pending,"runtime_episode",nothing) || continue
        pending["runtime_rho"]=peer_runtime["rho"]
    end
    nothing
end

function configured_facial_runtime_usage!(speaker,listener,concept,source,now,outcome)
    configured_facial_runtime_enabled(speaker) || return nothing
    outcome.packet===nothing && return nothing
    any(prefix->startswith(String(source),prefix),("negotiation:","negotiation-wait:","future-proposal:","future-consent:")) || return nothing
    ref=configured_social_training_ref(speaker,concept);ref===nothing && return nothing
    runtime=configured_facial_runtime_state(speaker)
    for episode in values(runtime["episodes"])
        episode["learned_us"]!==nothing && now>episode["learned_us"] &&
            ref==episode["learned_ref"] && outcome.packet.text==episode["learned_word"] &&
            source!=episode["source"] || continue
        receipt=D("source"=>source,"us"=>now,"text"=>outcome.packet.text,"ref"=>ref,
            "peer"=>listener["actor"],"understood"=>outcome.understood,
            "interpreted_concept"=>outcome.concept,"status"=>outcome.status)
        if episode["first_fresh_use"]===nothing
            episode["first_fresh_use"]=receipt;configured_facial_runtime_count!(runtime,"fresh_use")
        end
        if outcome.understood && episode["first_successful_use"]===nothing
            episode["first_successful_use"]=receipt;configured_facial_runtime_count!(runtime,"successful_use")
        end
    end
    nothing
end

function configured_facial_runtime_snapshot(states)
    states===nothing && return nothing
    actors=D()
    for actor in sort!(collect(keys(states)))
        state=states[actor];configured_facial_runtime_enabled(state) || continue
        runtime=configured_facial_runtime_state(state)
        actors[actor]=D("counts"=>deepcopy(runtime["counts"]),
            "episodes"=>[deepcopy(row) for row in sort!(collect(values(runtime["episodes"]));by=row->(row["created_us"],row["id"]))],
            "rho"=>runtime["rho"],"facial_counts"=>deepcopy(get(state["facial_communication"],"counts",D())),
            "repair_counts"=>deepcopy(get(state["negotiation_repair"],"counts",D())))
    end
    isempty(actors) ? nothing : D("enabled"=>true,"actors"=>actors,"rule"=>"configured-ordinary-facial-repair")
end
