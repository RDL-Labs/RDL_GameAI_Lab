# 暫定固定: scene.symbol_consensus_meeting=false (既定)。日2以降の昼間に
# 教官が実物1個を示し、指し返し/質問/確認/合意発表の進行を担当する。
# 開催・参加機会・教材・注視・順序は設定経路。自律的な合意形成ではない。
# 他者の辞書やprivate MB参照は配らず、本人の実観測と公開返答だけを使う。
# 独立教材は食用に移動できず、期限なしの展示物として別台帳で保持する。
# 将来は教官の目的、参加動機、話題交渉、教材の通常受渡しへ置換する。
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
const SYMBOL_CONSENSUS_RULES=(window_us=1_800_000_000,cycle_us=10_000_000,
    prepare_seconds=2,present_second=2,reply_second=3,ack_second=4,announce_second=5,
    arrival_radius=.6,arrival_tolerance=.12,view_turn_degrees=30.,records=128,
    max_demand=HOUSE_IDLE_RULES.max_demand)

function configured_symbol_consensus_record!(state,event,now;kwargs...)
    counts=state["counters"];counts[event]=get(counts,event,0)+1
    push!(state["records"],D("event"=>event,"us"=>Int(now),(string(k)=>v for (k,v) in kwargs)...))
    length(state["records"])>SYMBOL_CONSENSUS_RULES.records && popfirst!(state["records"])
    nothing
end

function configured_symbol_consensus_setup!(teacher,states,enabled;day_us,seed=1)
    enabled isa Bool || error("symbol consensus flag must be Bool")
    if !enabled
        teacher!==nothing && haskey(teacher,"symbol_consensus") && (teacher["symbol_consensus"]["enabled"]=false)
        for state in values(states)
            haskey(state,"symbol_consensus") && (state["symbol_consensus"]["enabled"]=false)
        end
        return nothing
    end
    teacher!==nothing && configured_symbol_mb_enabled(teacher) || error("consensus requires MB teacher")
    for actor in IDS
        configured_symbol_mb_enabled(states[actor]) || error("consensus requires learner MB")
        get!(() -> D("enabled"=>true,"participating"=>false,"phase"=>"inactive",
            "proposal"=>nothing,"heard_cycle"=>nothing,"decision"=>nothing,
            "reply"=>nothing,"completed_proposal"=>nothing,"seen"=>Set{String}(),
            "counters"=>D(),"records"=>Any[]),states[actor],"symbol_consensus")["enabled"]=true
        configured_symbol_agreement_setup!(states[actor],true;group="home",members=IDS)
    end
    if !haskey(teacher,"symbol_consensus")
        position=teacher["position"];internal=first(IDS);display_world=world(true)
        for actor in IDS
            display_world.positions[actor]=position;display_world.inventory[actor]=actor==internal ? 1 : 0
        end
        stores=Dict(actor=>0 for actor in IDS)
        display_spec=(typed_food=true,initial_inventory_kinds=[actor==internal ? [Int(RDLBody.FRUIT_FOOD)] : Int[] for actor in IDS],
            food_batch_expiry=false,game_proficiency=false)
        display_foods=food_resources(display_spec,display_world,Any[],Int[],0,stores)
        control=D("enabled"=>true,"actor"=>teacher["actor"],"internal_actor"=>internal,
            "position"=>position,"facilities"=>teacher["facilities"],"world"=>display_world,
            "foods"=>display_foods,"stores"=>stores,"status"=>"complete","lesson_index"=>1,
            "last_tick_us"=>nothing,"day_us"=>Int(day_us),"day"=>-1,"round"=>1,
            "phase"=>"present","confirmed"=>D(),"announced"=>Set{String}(),
            "acknowledgements"=>D(),"seen"=>Set{String}(),"counters"=>D(),"records"=>Any[],
            "symbol_mb_language"=>teacher["symbol_mb_language"],
            "display"=>teacher["actor"]*":consensus-display")
        # The teacher names its own actual exhibit. This ref never enters a packet.
        ref,payload=configured_symbol_mb_object!(control,RDLBody.FOOD_APPEARANCE[RDLBody.FRUIT_FOOD])
        payload["samples"]+=1
        control["word"]=symbol_name!(control["symbol_mb_language"]["memory"],ref)
        control["proposal"]=control["actor"]*":name-round:1"
        teacher["symbol_consensus"]=control
    else
        teacher["symbol_consensus"]["enabled"]=true
    end
    configured_symbol_consensus_audit!(teacher)
    nothing
end

function configured_symbol_consensus_audit!(teacher)
    control=get(teacher,"symbol_consensus",nothing);control===nothing && return nothing
    sum(values(control["world"].inventory))==1 || error("consensus display quantity")
    inventory=control["foods"].inventory[control["internal_actor"]]
    length(inventory)==1 && only(inventory)==RDLBody.FRUIT_FOOD || error("consensus display custody")
    food_audit!(control["foods"],control["world"],Int[],0,control["stores"])
    food_age_audit!(control["foods"])
    nothing
end

configured_symbol_consensus_enabled(teacher)=teacher!==nothing && get(get(teacher,"symbol_consensus",D()),"enabled",false)
configured_symbol_consensus_window(now,day_us;night_start_us=day_us)=div(now,day_us)>=1 &&
    mod(now,day_us)<min(SYMBOL_CONSENSUS_RULES.window_us,night_start_us)

function configured_symbol_consensus_next_round!(control)
    control["round"]+=1;control["proposal"]=control["actor"]*":name-round:$(control["round"])"
    empty!(control["confirmed"]);empty!(control["announced"]);empty!(control["acknowledgements"])
    control["phase"]="present"
    nothing
end

# Owner-side recognition of an obsolete confirmation. This changes only that
# participant's willingness to attend/reply; it never resets the teacher by
# inspecting private memories. The fixed request role below is provisional
# classroom scaffolding, to be replaced by learned clarification dialogue.
function configured_symbol_consensus_requests_restart(state)
    own=get(state,"symbol_consensus",nothing)
    own===nothing && return false
    proposal=get(own,"proposal",nothing)
    proposal===nothing && return false
    group=configured_symbol_agreement_group(state,"home")
    group!==nothing && proposal in group["closed_proposals"]
end

function configured_symbol_consensus_prepare!(teacher,states,w,now,day_us;eligible=a->true,night_start_us=day_us)
    participants=Set{String}();configured_symbol_consensus_enabled(teacher) || return participants
    control=teacher["symbol_consensus"];day=div(now,day_us)+1
    previous=control["last_tick_us"]
    previous===nothing || now>=previous || error("consensus clock rewind")
    control["last_tick_us"]=Int(now);control["world"].seconds=now/1e6
    if control["day"]!=day
        # Completed rounds are rehearsed on the next day; incomplete public
        # confirmations persist. Existing private agreements are never erased.
        if control["day"]>=2 && all(actor->actor in control["announced"],IDS)
            configured_symbol_consensus_next_round!(control)
        end
        control["day"]=day
    end
    in_window=configured_symbol_consensus_window(now,day_us;night_start_us)
    for actor in IDS
        own=states[actor]["symbol_consensus"]
        active=in_window && (!(actor in control["announced"]) || configured_symbol_consensus_requests_restart(states[actor])) && eligible(actor) &&
            body_alive(w.bodies[actor]) && body_demand(w.bodies[actor])<=SYMBOL_CONSENSUS_RULES.max_demand
        if active && !own["participating"]
            configured_symbol_consensus_record!(own,"joined",now;day,proposal=control["proposal"])
        elseif !active && own["participating"]
            configured_symbol_consensus_record!(own,"released",now;day,reason=in_window ? "unavailable_or_complete" : "window_ended")
        end
        own["participating"]=active
        active ? push!(participants,actor) : (own["phase"]="inactive")
    end
    participants
end

function configured_symbol_consensus_target(teacher,actor)
    control=teacher["symbol_consensus"];index=findfirst(==(actor),IDS)
    angle=360*(index-1)/length(IDS);position=control["position"]
    (position[1]+SYMBOL_CONSENSUS_RULES.arrival_radius*sind(angle),
     position[2]+SYMBOL_CONSENSUS_RULES.arrival_radius*cosd(angle))
end

function configured_symbol_consensus_plan!(teacher,state,w,actor,yaw,rows,now,day_us;participating=false)
    participating && configured_symbol_consensus_enabled(teacher) &&
        configured_symbol_consensus_window(now,day_us) || return nothing
    control=teacher["symbol_consensus"];own=state["symbol_consensus"]
    base=D("configured_rule"=>"symbol_consensus_meeting","configured_observation"=>true,
        "selection_mode"=>"configured","symbol_consensus"=>true,"symbol_meeting"=>true)
    position=w.positions[actor];target=configured_symbol_consensus_target(teacher,actor)
    dx,dz=target[1]-position[1],target[2]-position[2];distance=hypot(dx,dz)
    roundoff=8eps(max(1.,abs(target[1]),abs(target[2]),abs(position[1]),abs(position[2])))
    if distance>SYMBOL_CONSENSUS_RULES.arrival_tolerance+roundoff
        viable=filter(row->row["cost"]!==nothing && row["clear"],rows);isempty(viable) && return nothing
        sn,cs=sincosd(yaw);forward,right=dx*sn+dz*cs,dx*cs-dz*sn
        row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
        own["phase"]="gather"
        plan=merge(base,D("action"=>"walk","method"=>"symbol_consensus:gather","direction"=>parse(Int,row["ref"])))
        if distance<=1.25
            plan["approach_angle"]=atand(right,forward)
            plan["approach_span"]=min(.5,max(0.,distance-SYMBOL_CONSENSUS_RULES.arrival_tolerance))
        end
        return plan
    end
    delta=control["position"].-position;turn=wrap_angle(atand(delta[1],delta[2])-yaw)
    if abs(turn)>SYMBOL_CONSENSUS_RULES.view_turn_degrees
        own["phase"]="attend"
        return merge(base,D("action"=>"scan","method"=>"symbol_consensus:attend","scan_angle"=>turn))
    end
    phase_second=div(mod(now,SYMBOL_CONSENSUS_RULES.cycle_us),1_000_000)
    phase=phase_second==SYMBOL_CONSENSUS_RULES.present_second ? "listen" :
        phase_second==SYMBOL_CONSENSUS_RULES.reply_second ? "reply" :
        phase_second==SYMBOL_CONSENSUS_RULES.ack_second ? "ack" :
        phase_second==SYMBOL_CONSENSUS_RULES.announce_second ? "announce" : "wait"
    own["phase"]=phase
    merge(base,D("action"=>"rest","method"=>"symbol_consensus:"*phase))
end

function configured_symbol_consensus_heard(w,actor,origin)
    w.hearing[actor] || return false
    position=w.positions[actor];rules=ALPHABET_LANGUAGE_RULES
    received_sound_strength(rules.volume,hypot(position[1]-origin[1],position[2]-origin[2]);
        reference_distance=rules.reference_distance)>=rules.word_strength
end

# Pre-action sensor frame. A projected robot shows one actual private exhibit,
# exactly through the existing demonstration sensor. Its teaching camera can
# turn to each public reply (fixed attention), with common near/occlusion/light
# limits. It never inspects a learner's private dictionary to confirm a reply.
function configured_symbol_consensus_frame(teacher,states,maps,w,plans,yaw,now;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    configured_symbol_consensus_enabled(teacher) || return nothing
    control=teacher["symbol_consensus"]
    control["last_tick_us"]==now || return nothing
    second=div(mod(now,SYMBOL_CONSENSUS_RULES.cycle_us),1_000_000)
    stage=second==SYMBOL_CONSENSUS_RULES.present_second ? "present" :
        second==SYMBOL_CONSENSUS_RULES.reply_second ? "reply" :
        second==SYMBOL_CONSENSUS_RULES.ack_second ? "ack" :
        second==SYMBOL_CONSENSUS_RULES.announce_second ? "announce" : nothing
    stage===nothing && return nothing
    stage=="announce" && !all(actor->haskey(control["confirmed"],actor),IDS) && return nothing
    cycle=div(now,SYMBOL_CONSENSUS_RULES.cycle_us)
    event=(id="$(control["proposal"]):$cycle:$stage",speaker=control["actor"],text=control["word"],
        proposal=control["proposal"],display=control["display"],stage=stage,us=Int(now),
        confirmation_ids=stage=="announce" ? copy(control["confirmed"]) : D())
    observations=D();replies=D();teacher_received=Set{String}()
    required="symbol_consensus:"*(stage=="present" ? "listen" : stage)
    for actor in IDS
        get(get(plans,actor,D()),"method",nothing)==required || continue
        packet=configured_processing_teacher_view(control,w,actor,yaw,now;visual_obstacles,illumination,lighting)
        heard=configured_symbol_consensus_heard(w,actor,control["position"])
        observations[actor]=(packet=packet,heard=heard)
        stage=="reply" || continue
        own=states[actor]["symbol_consensus"]
        own["proposal"]==event.proposal && own["heard_cycle"]==cycle || continue
        decision=own["decision"];point=nothing
        restart_requested=configured_symbol_consensus_requests_restart(states[actor])
        if !restart_requested && decision!==nothing && packet!==nothing
            memory=states[actor]["symbol_mb_language"]["memory"]
            payload=get(memory["targets"],decision.ref,nothing)
            payload!==nothing && get(payload,"appearance",nothing)==packet["appearance"] && (point=event.display)
        end
        reply=(id=event.id*":"*actor,actor=actor,text=event.text,
            gesture=point===nothing ? "question" : "point",display=point,us=Int(now))
        replies[actor]=restart_requested ? merge(reply,(request="restart_confirmation",)) : reply
        position=w.positions[actor];origin=control["position"];distance=hypot(position[1]-origin[1],position[2]-origin[2])
        detail=local_visual_range(lighting,position,illumination,PEER_WORK_STAGE_SIGHT.near)
        acoustic=ALPHABET_LANGUAGE_RULES
        teacher_heard=received_sound_strength(acoustic.volume,distance;reference_distance=acoustic.reference_distance)>=acoustic.word_strength
        teacher_heard && distance<=detail && !any(o->segment_hit(position,origin,o,0.),visual_obstacles) && push!(teacher_received,actor)
    end
    isempty(observations) && return nothing
    (event=event,cycle=cycle,observations=observations,replies=replies,teacher_received=teacher_received)
end

function configured_symbol_consensus_finish!(teacher,states,frame,receipts,now)
    frame===nothing && return false
    control=teacher["symbol_consensus"];event=frame.event
    event.us==now || error("consensus frame mismatch")
    event.id in control["seen"] && return false
    event.proposal==control["proposal"] || error("consensus frame mismatch")
    push!(control["seen"],event.id)
    required="symbol_consensus:"*(event.stage=="present" ? "listen" : event.stage)
    restart_speakers=String[]
    for actor in IDS
        haskey(frame.observations,actor) || continue
        receipt=get(receipts,actor,nothing)
        receipt!==nothing && receipt.action=="rest" && receipt.status=="performed" && receipt.method==required || continue
        own=states[actor]["symbol_consensus"];event.id in own["seen"] && continue
        push!(own["seen"],event.id)
        observation=frame.observations[actor]
        if observation.packet===nothing || !observation.heard
            configured_symbol_consensus_record!(own,"unobserved",now;stage=event.stage,heard=observation.heard,visible=observation.packet!==nothing)
            continue
        end
        if event.stage=="present"
            ref,payload=configured_symbol_mb_object!(states[actor],observation.packet["appearance"])
            payload["samples"]+=1;payload["last_us"]=Int(now)
            memory=states[actor]["symbol_mb_language"]["memory"];source="consensus-meaning:"*event.id*":"*actor
            decision=symbol_begin!(memory,event.text,source)
            decision===nothing ? symbol_observe_expression!(memory,source,event.text,Dict(ref=>1.)) :
                symbol_feedback!(memory,source,Dict(ref=>1.))
            own["proposal"]=event.proposal;own["heard_cycle"]=frame.cycle;own["decision"]=decision
            configured_symbol_consensus_record!(own,"present_observed",now;word=event.text,proposal=event.proposal,ref)
        elseif event.stage=="reply" && haskey(frame.replies,actor)
            reply=frame.replies[actor];own["reply"]=reply
            configured_symbol_consensus_record!(own,reply.gesture=="point" ? "point_reply" : "question",now;word=reply.text,display=reply.display)
            if reply.gesture=="question" && get(reply,:request,nothing)=="restart_confirmation"
                configured_symbol_consensus_record!(own,"restart_requested",now;proposal=event.proposal,reply=reply.id)
                # Only the actually executed public request, heard and seen by
                # the teacher's sensor, can cause a new round. The controller
                # does not consult the learner's closed proposals or word links.
                if actor in frame.teacher_received
                    push!(restart_speakers,actor)
                    configured_symbol_consensus_record!(control,"public_restart_received",now;
                        actor,reply=reply.id,proposal=event.proposal)
                end
            elseif reply.gesture=="point"
                symbol_mark_used!(states[actor]["symbol_mb_language"]["memory"],own["decision"].word,own["decision"].ref;
                    source=reply.id,role="spoken",now)
                public_receipt=merge(reply,(status="performed",))
                configured_symbol_agreement_confirm!(states[actor],"home",event.proposal,own["decision"];now,receipt=public_receipt)
                if actor in frame.teacher_received && reply.text==control["word"] && reply.display==control["display"]
                    control["confirmed"][actor]=reply.id;control["acknowledgements"][actor]=reply.id
                    configured_symbol_consensus_record!(control,"public_reply_confirmed",now;actor,reply=reply.id)
                end
            end
        elseif event.stage=="ack"
            haskey(control["acknowledgements"],actor) && configured_symbol_consensus_record!(own,"teacher_ack_observed",now;
                reply=control["acknowledgements"][actor],word=event.text)
        elseif event.stage=="announce"
            announcement=(id=event.id,observer=actor,display=event.display,heard=true,us=Int(now))
            accepted=configured_symbol_agreement_announce!(states[actor],"home",event.proposal,event.text,event.confirmation_ids;
                source=event.id,now,receipt=announcement)
            if accepted
                agreement_group=configured_symbol_agreement_group(states[actor],"home")
                agreement_ref=agreement_group["confirmations"][event.confirmation_ids[actor]].ref
                symbol_mark_used!(states[actor]["symbol_mb_language"]["memory"],event.text,agreement_ref;
                    source=event.id,role="heard",now)
                own["completed_proposal"]=event.proposal;push!(control["announced"],actor)
                configured_symbol_consensus_record!(own,"agreement_observed",now;word=event.text,proposal=event.proposal)
            end
        end
    end
    if !isempty(restart_speakers)
        previous_proposal=control["proposal"]
        configured_symbol_consensus_next_round!(control)
        configured_symbol_consensus_record!(control,"round_restarted",now;
            previous_proposal,proposal=control["proposal"],speakers=copy(restart_speakers))
    else
        control["phase"]=all(actor->actor in control["announced"],IDS) ? "complete" :
            all(actor->haskey(control["confirmed"],actor),IDS) ? "announce" : "present"
    end
    true
end

function configured_symbol_consensus_receipt!(state,plan,status,now)
    get(plan,"configured_rule",nothing)=="symbol_consensus_meeting" || return nothing
    own=state["symbol_consensus"];key="action_"*plan["action"]
    own["counters"][key]=get(own["counters"],key,0)+1
    nothing
end

function configured_symbol_consensus_actor_snapshot(state)
    own=get(state,"symbol_consensus",nothing)
    own!==nothing && own["enabled"] || return nothing
    D("enabled"=>own["enabled"],"participating"=>own["participating"],"phase"=>own["phase"],
        "proposal"=>own["proposal"],"completed_proposal"=>own["completed_proposal"],
        "counters"=>copy(own["counters"]),"records"=>deepcopy(own["records"]))
end
function configured_symbol_consensus_snapshot(teacher)
    configured_symbol_consensus_enabled(teacher) || return nothing
    control=teacher["symbol_consensus"]
    D("enabled"=>control["enabled"],"actor"=>control["actor"],"day"=>control["day"],"round"=>control["round"],
        "phase"=>control["phase"],"proposal"=>control["proposal"],"word"=>control["word"],
        "confirmed"=>copy(control["confirmed"]),"announced"=>sort!(collect(control["announced"])),
        "display_quantity"=>sum(values(control["world"].inventory)),"display_kind"=>Int(RDLBody.FRUIT_FOOD),
        "counters"=>copy(control["counters"]),"records"=>deepcopy(control["records"]))
end
