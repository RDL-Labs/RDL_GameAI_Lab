# 暫定固定: scene.social_vocabulary_training=false（既定）。既存教官設備が
# 5日間、各日の昼冒頭120秒だけ拠点名/取引動作を公開実演する設定経路。
# 教材順・発音・ジェスチャー分類・短い注視機会は作者設定。通常生活を5日
# 停止せず、睡眠/作業/安全/身体要求は呼出し側のeligibleと優先順位で守る。
# 教官位置へ歩かせず、範囲内でscan/restのみ。支持/H/語の生成は既存の
# 社会語彙学習へ委譲し、未視認/未知は知識で補わない。加工設備の時計や
# statusは変更しない。将来は教示への関心・呼びかけ・共同注意へ置換する。
# 各人のsocial_vocabulary_runtimeに日別成立/不成立を保存する。既定OFFでは
# 状態を新設せず、復元後のsetupでも学習/観測済みID/日別件数を消さない。
const SOCIAL_VOCABULARY_RUNTIME_RULES=(
    max_distance=12., # social_sight既定の人間視距離上限と同じ、世界長単位。
    frame_us=1_000_000) # 通常LWと同じ1秒の公開frame。語の支持単位ではない。

function configured_social_runtime_setup!(states,station,spec,day_us)
    enabled=get(spec,:social_vocabulary_training,false)
    enabled isa Bool || error("social vocabulary runtime flag must be Bool")
    observation_enabled=get(spec,:negotiation_observation_learning,false)
    observation_enabled isa Bool || error("negotiation observation flag must be Bool")
    !observation_enabled || enabled || error("negotiation observation requires social vocabulary training")
    if !enabled
        if states!==nothing
            for state in values(states)
                haskey(state,"social_vocabulary_runtime") && (state["social_vocabulary_runtime"]["enabled"]=false)
                configured_social_training_setup!(state,false)
                configured_negotiation_observation_setup!(state,false)
            end
        end
        station!==nothing && haskey(station,"social_vocabulary_runtime") &&
            (station["social_vocabulary_runtime"]["enabled"]=false)
        return nothing
    end
    states!==nothing && station!==nothing || error("social vocabulary runtime requires learners and teacher")
    days=get(spec,:social_vocabulary_training_days,SOCIAL_VOCABULARY_TRAINING_RULES.days)
    camp_name=get(spec,:social_vocabulary_camp_name,"ひだまり")
    configured_social_training_settings(days,0,day_us)
    symbol_valid_word(camp_name) || error("invalid social vocabulary camp name")
    settings=(days=Int(days),day_us=Int(day_us),camp_name=String(camp_name))
    control=get!(() -> D("enabled"=>true,"settings"=>settings),station,"social_vocabulary_runtime")
    control["settings"]==settings || error("social vocabulary runtime settings changed across restore")
    control["enabled"]=true
    for actor in sort!(collect(keys(states)))
        state=states[actor];state["actor"]==actor || error("social vocabulary runtime owner mismatch")
        configured_social_training_setup!(state,true;days,day_us)
        configured_negotiation_observation_setup!(state,observation_enabled)
        runtime=get!(() -> D("enabled"=>true,"days"=>D(),"participating"=>false,
            "last_prepare"=>nothing,"last_observe"=>nothing),state,"social_vocabulary_runtime")
        runtime["enabled"]=true
    end
    nothing
end

configured_social_runtime_enabled(state)=configured_social_training_enabled(state) &&
    get(get(state,"social_vocabulary_runtime",D()),"enabled",false)

# Scheduled teaching must preserve real unfinished work even with task_focus OFF.
function configured_social_runtime_working(foods,map,actor)
    foods===nothing && return configured_camp_trade_working(map)
    get(foods.progress,actor,(0,0))[1]>0 ||
        get(get(foods.game.fishing,actor,D()),"active",nothing)!==nothing ||
        configured_camp_trade_working(map)
end

function configured_social_runtime_frame(station,now,day_us,days,camp_name;night_start_us=day_us)
    station!==nothing && get(get(station,"social_vocabulary_runtime",D()),"enabled",false) || return nothing
    now isa Integer && !(now isa Bool) && now>=0 || error("social vocabulary runtime time")
    now<Base.checked_mul(day_us,days) || return nothing
    local_us=mod(now,day_us)
    local_us<min(day_us,night_start_us,SYMBOL_MEETING_RULES.duration_us) || return nothing
    day=div(now,day_us)+1
    topics=day<=length(SOCIAL_VOCABULARY_TRAINING_DAYS) ?
        SOCIAL_VOCABULARY_TRAINING_DAYS[day] : Tuple(term.concept for term in SOCIAL_VOCABULARY_TRAINING_TERMS)
    slot=div(local_us,SYMBOL_MEETING_RULES.slot_us)
    concept=topics[mod1(slot+1,length(topics))]
    term=only(filter(row->row.concept==concept,SOCIAL_VOCABULARY_TRAINING_TERMS))
    frame_us=SOCIAL_VOCABULARY_RUNTIME_RULES.frame_us
    tick=div(mod(local_us,SYMBOL_MEETING_RULES.slot_us),frame_us)
    # Stable public identity/time. Polling again never retimes the same emission.
    event_us=(day-1)*day_us+slot*SYMBOL_MEETING_RULES.slot_us+tick*frame_us
    event=(id="social-course-runtime:$day:$slot:$tick",speaker=String(station["actor"]),
        text=String(concept=="camp" ? camp_name : term.text),us=Int(event_us))
    demo=(motion=term.motion,speaker=event.speaker,us=event.us)
    # concept is scheduler/audit metadata only; observe! receives event + demo.
    (;day=Int(day),slot=Int(slot),concept=String(concept),event,demo)
end

function configured_social_runtime_world(w,station)
    positions=copy(w.positions);positions[station["actor"]]=station["position"]
    bodies=copy(w.bodies);bodies[station["actor"]]=station["world"].bodies[station["internal_actor"]]
    (;positions,bodies,hearing=w.hearing,seconds=w.seconds,obstacles=w.obstacles)
end

function configured_social_runtime_day!(state,day)
    get!(() -> D("accepted"=>D(),"missed"=>D(),"attention_ticks"=>0),
        state["social_vocabulary_runtime"]["days"],string(day))
end
function configured_social_runtime_miss!(state,day,reason)
    missed=configured_social_runtime_day!(state,day)["missed"]
    missed[reason]=get(missed,reason,0)+1
    nothing
end
function configured_social_runtime_finished(state,frame)
    daily=get(state["social_vocabulary_runtime"]["days"],string(frame.day),nothing)
    daily!==nothing && get(daily["accepted"],frame.concept,0)>=SOCIAL_VOCABULARY_TRAINING_RULES.rounds
end

function configured_social_runtime_prepare!(states,w,station,frame,now;eligible=actor->true)
    participants=Set{String}()
    states===nothing && return participants
    projected=frame===nothing ? nothing : configured_social_runtime_world(w,station)
    for actor in IDS
        state=states[actor];configured_social_runtime_enabled(state) || continue
        runtime=state["social_vocabulary_runtime"]
        if frame===nothing
            runtime["participating"]=false;continue
        end
        if runtime["last_prepare"]==frame.event.id
            runtime["participating"] && push!(participants,actor)
            continue
        end
        runtime["last_prepare"]=frame.event.id;runtime["participating"]=false
        configured_teaching_runtime_direct_allowed(station,actor,frame) || continue
        configured_social_runtime_finished(state,frame) && continue
        delta=w.positions[actor].-station["position"]
        reason=!eligible(actor) ? "unavailable" :
            !body_alive(w.bodies[actor]) || body_demand(w.bodies[actor])>SYMBOL_MEETING_RULES.max_demand ? "body" :
            hypot(delta...)>SOCIAL_VOCABULARY_RUNTIME_RULES.max_distance ? "far" :
            !configured_social_training_audible(state,projected,frame.event) ? "unheard" : nothing
        if reason!==nothing
            configured_social_runtime_miss!(state,frame.day,reason);continue
        end
        runtime["participating"]=true;push!(participants,actor)
    end
    participants
end

function configured_social_runtime_plan!(state,w,station,frame,yaw,now;participating=false)
    participating && frame!==nothing && configured_social_runtime_enabled(state) || return nothing
    configured_social_runtime_finished(state,frame) && return nothing
    actor=state["actor"];position=w.positions[actor]
    delta=station["position"].-position
    turn=wrap_angle(atand(delta[1],delta[2])-(yaw isa AbstractDict ? yaw[actor] : yaw))
    day_record=configured_social_runtime_day!(state,frame.day);day_record["attention_ticks"]+=1
    plan=D("configured_rule"=>"social_vocabulary_training","configured_observation"=>true,
        "selection_mode"=>"configured","social_vocabulary_training"=>true)
    if abs(turn)>SYMBOL_MEETING_RULES.view_turn_degrees
        merge!(plan,D("action"=>"scan","method"=>"social_vocabulary_training:look",
            "scan_angle"=>clamp(turn,-90.,90.)))
    else
        merge!(plan,D("action"=>"rest","method"=>"social_vocabulary_training:observe"))
    end
    plan
end

function configured_social_runtime_observe!(state,map,w,station,frame,yaw,now;
        participating=false,camp_inside=false,visual_obstacles=w.obstacles,
        illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    inactive(status)=(status=status,ref=nothing,learned=false)
    participating && frame!==nothing && configured_social_runtime_enabled(state) || return inactive("not_attending")
    runtime=state["social_vocabulary_runtime"]
    runtime["last_observe"]==frame.event.id && return inactive("duplicate")
    configured_social_runtime_finished(state,frame) && return inactive("daily_sample_limit")
    runtime["last_observe"]=frame.event.id
    frame.event.us==now || return inactive("not_current_frame")
    if frame.concept=="camp" && camp_inside && get(map,"current_us",nothing)==now
        place=get!(mb_place_state,map,"place_mb")
        !place["complete"] && mb_place_collect!(place,map,now)
    end
    projected=configured_social_runtime_world(w,station)
    result=configured_social_training_observe!(state,map,projected,yaw,frame.event,frame.demo;
        attending=true,illumination,lighting,visual_obstacles,peer_ids=(station["actor"],))
    if result.learned
        accepted=configured_social_runtime_day!(state,frame.day)["accepted"]
        accepted[frame.concept]=get(accepted,frame.concept,0)+1
    elseif result.status!="duplicate"
        configured_social_runtime_miss!(state,frame.day,result.status)
    end
    result
end

function configured_social_runtime_snapshot(state,day=nothing)
    runtime=get(state,"social_vocabulary_runtime",nothing);runtime===nothing && return nothing
    daily=day===nothing ? deepcopy(runtime["days"]) : deepcopy(get(runtime["days"],string(day),D()))
    known=D()
    for term in SOCIAL_VOCABULARY_TRAINING_TERMS
        ref=configured_social_training_ref(state,term.concept);ref===nothing && continue
        expression=configured_symbol_mb_known_expression(state,ref)
        expression===nothing || (known[term.concept]=expression)
    end
    D("enabled"=>runtime["enabled"],"day"=>day,"daily"=>daily,"known_words"=>known,
        "participating"=>runtime["participating"],"rule"=>"configured-five-day-social-vocabulary")
end
