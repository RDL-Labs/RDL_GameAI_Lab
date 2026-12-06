# 暫定固定: scene.social_teaching_course=false が既定。
# 初期研修の4動作語は教官→先行者→次の受講者という時間割にする。
# 受講順IDS、昼冒頭の教材提示、日/題材あたり1機会を作者設定とする。
# 保留の再抽選・語彙配布・相手の私的語彙参照はしない。翌復習日は別の予定機会。
# 通常LWでは習う親を保持し、接近/scanも通常executorへ渡す。
# 最終planが双方とも聴取/実演できる授業の場合だけ発話/学習する。
# 身体・睡眠・作業・安全を優先。将来は自発的な受講/教示相手選択へ置換する。
# 記録/再開状態: processing_teacher.social_teaching_runtime、daily.social_teaching_course。
const SOCIAL_TEACHING_RUNTIME_TOPICS=("exchange","accept","decline","wait")

# 暫定固定: 既存 social_teaching_course（既定false）の受講契機・役割順は作者設定。
# 聞こえた授業を「習う」親へ登録し、教材場所は初期研修の既知位置として与える。
# 初期価値は加工の習う親と同尺度、見積りは旧授業窓120秒。身体中断は既存の
# 睡眠を起こす要求境界を借りる。将来は受講動機・場所・所要時間の経験推定へ置換。
const SOCIAL_LEARNING_PARENT_RULES=(strength=PROCESSING_TEACHING_RULES.parent_strength,
    forecast_seconds=SYMBOL_MEETING_RULES.duration_us/1_000_000,
    max_demand=HOUSE_IDLE_RULES.sleep_wake_demand,
    arrival_radius=SYMBOL_MEETING_RULES.arrival_radius,
    arrival_tolerance=SYMBOL_MEETING_RULES.arrival_tolerance,
    # 近接時の歩幅調整は既存camp trade/house移動と同尺度を暫定借用。
    close_approach_distance=1.25,approach_step=0.5)

function configured_teaching_parent_prepare!(control,states,maps,w,station,frame,now;awake=actor->true)
    parents=get!(() -> D(),control,"learning_parents")
    if frame!==nothing
        projected=configured_social_runtime_world(w,station)
        key="initial-learning:"*string(frame.day)
        for actor in control["settings"].actors
            previous=get(maps[actor],"social_learning_parent",nothing)
            previous!==nothing && get(previous,"day_key",nothing)==key && continue
            awake(actor) && body_alive(w.bodies[actor]) &&
                configured_social_training_audible(states[actor],projected,frame.event) || continue
            previous!==nothing && learning_parent_close!(maps[actor],now,"next_class")
            learning_parent_begin!(maps[actor],key,now;
                forecast_seconds=SOCIAL_LEARNING_PARENT_RULES.forecast_seconds,
                strength=SOCIAL_LEARNING_PARENT_RULES.strength)
            parent=maps[actor]["social_learning_parent"];parent["day_key"]=key
            parent["day"]=frame.day;parents[actor]=parent
        end
    elseif control["active"]===nothing
        for actor in control["settings"].actors
            learning_parent_close!(maps[actor],now,"public_lesson_ended")
        end
    end
end

configured_teaching_parent_engaged(station,map,actor,now)=configured_teaching_runtime_enabled(station) &&
    station["social_teaching_runtime"]["last_prepare"]==now &&
    actor in station["social_teaching_runtime"]["participants"] && learning_parent_active(map)!==nothing

function configured_teaching_parent_plan(station,map,actor,now,w,yaw,rows,frame)
    configured_teaching_parent_engaged(station,map,actor,now) || return nothing
    parent=learning_parent_active(map)
    control=station["social_teaching_runtime"]
    review=learning_parent_review!(map,now)
    # 暫定の継続/保留比較。親自身の残差だけを減点し、子候補の温度へ配らない。
    # 見積内では再抽選しない。見積超過で継続価値が保留以下ならこの受講を閉じる。
    if review.needs_review && review.score<=0
        learning_parent_close!(map,now,"forecast_reconsidered")
        # A deliberate withdrawal closes only the current pair's course. Defer
        # the public-question cleanup until execute!, where states are present.
        # Absence, approach and temporary bodily pauses create no withdrawal.
        if control["active"]!==nothing
            course=control["courses"][control["active"]];index=course["pair_index"]
            if course["status"]=="active" && actor in course["actors"][index:index+1]
                withdrawals=get!(() -> D(),control,"parent_withdrawals")
                withdrawals[actor]=D("actor"=>actor,"course"=>control["active"],
                    "parent_key"=>parent["key"],"us"=>now,"reason"=>"forecast_reconsidered")
            end
        end
        return nothing
    end
    index=findfirst(==(actor),control["settings"].actors)
    angle=360.0*(index-1)/length(control["settings"].actors)
    radius=SOCIAL_LEARNING_PARENT_RULES.arrival_radius
    # 教材位置に対する既知の受講位置。相手の未観測座標を追跡しない。
    target=station["position"].+(radius*sind(angle),radius*cosd(angle))
    dx,dz=target.-w.positions[actor];distance=hypot(dx,dz)
    plan=D("action"=>"rest","method"=>"social_teaching_course:attend",
        "configured_rule"=>"social_teaching_course","configured_observation"=>true,
        "selection_mode"=>"configured","social_vocabulary_training"=>true,
        "social_teaching_course"=>true,"learning_parent"=>true,"parent_goal"=>"learn",
        "parent_key"=>parent["key"],"learning_stage"=>"listen")
    if distance>SOCIAL_LEARNING_PARENT_RULES.arrival_tolerance
        sn,cs=sincosd(yaw);forward=dx*sn+dz*cs;right=dx*cs-dz*sn
        viable=filter(row->row["cost"]!==nothing && row["clear"],rows)
        if isempty(viable)
            merge!(plan,D("action"=>"scan","method"=>"social_teaching_course:look_for_access",
                "scan_angle"=>SYMBOL_MEETING_RULES.view_turn_degrees,"learning_stage"=>"look"))
        else
            row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),
                right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
            merge!(plan,D("action"=>"walk","method"=>"social_teaching_course:approach",
                "direction"=>parse(Int,row["ref"]),"learning_stage"=>"approach",
                "learning_target"=>D("forward"=>forward,"right"=>right,"distance"=>distance)))
        end
    elseif control["mode"]!="peer" && frame!==nothing && configured_teaching_runtime_direct_allowed(station,actor,frame)
        turn=wrap_angle(atand(station["position"][1]-w.positions[actor][1],
            station["position"][2]-w.positions[actor][2])-yaw)
        plan["social_teaching_course"]=false
        if abs(turn)>SYMBOL_MEETING_RULES.view_turn_degrees
            merge!(plan,D("action"=>"scan","method"=>"social_teaching_course:look",
                "scan_angle"=>clamp(turn,-90.,90.),"learning_stage"=>"look"))
        end
    end
    plan
end

configured_teaching_runtime_enabled(station)=station!==nothing &&
    get(get(station,"social_teaching_runtime",D()),"enabled",false)

# The classroom drives its existing public questions directly. Temporarily bypass
# facial staging, then restore the caller's independent ordinary-runtime switches.
function configured_teaching_runtime_scope!(operation,states,actors)
    previous=Dict(actor=>get(get(states[actor],"negotiation_repair",D()),"enabled",false) for actor in actors)
    previous_face=Dict(actor=>get(get(states[actor],"facial_communication",D()),"enabled",false) for actor in actors)
    try
        foreach(actor->configured_negotiation_repair_setup!(states[actor],true),actors)
        foreach(actor->configured_facial_repair_setup!(states[actor],false),actors)
        operation()
    finally
        for actor in actors
            haskey(states[actor],"negotiation_repair") &&
                (states[actor]["negotiation_repair"]["enabled"]=previous[actor])
            haskey(states[actor],"facial_communication") &&
                (states[actor]["facial_communication"]["enabled"]=previous_face[actor])
        end
    end
end

function configured_teaching_runtime_setup!(states,station,spec,day_us)
    enabled=get(spec,:social_teaching_course,false)
    enabled isa Bool || error("social teaching course flag must be Bool")
    if !enabled
        station!==nothing && haskey(station,"social_teaching_runtime") &&
            (station["social_teaching_runtime"]["enabled"]=false)
        return nothing
    end
    get(spec,:social_vocabulary_training,false) && get(spec,:negotiation_observation_learning,false) ||
        error("social teaching course requires social training and negotiation observation")
    states!==nothing && station!==nothing && length(IDS)>=2 || error("teaching course needs participants and station")
    settings=(actors=Tuple(IDS),day_us=Int(day_us),
        days=Int(get(spec,:social_vocabulary_training_days,SOCIAL_VOCABULARY_TRAINING_RULES.days)))
    control=get!(() -> D("enabled"=>true,"settings"=>settings,"courses"=>D(),"active"=>nothing,
        "mode"=>"inactive","participants"=>Set{String}(),"last_prepare"=>-1,"last_execute"=>-1),
        station,"social_teaching_runtime")
    control["settings"]==settings || error("teaching runtime settings changed across restore")
    control["enabled"]=true
    nothing
end

function configured_teaching_runtime_close!(course,states,now,reason)
    course["status"]=="active" || return nothing
    # Only this course's question may be closed. Ordinary trade questions survive.
    for actor in course["actors"]
        pending=get(get(states[actor],"negotiation_repair",D()),"pending",nothing)
        pending===nothing && continue
        reference=pending["reaction"].reference
        owned=any(index->reference==course["source"]*":pair:"*string(index)*":prompt",
            1:length(course["actors"])-1)
        if owned && pending["status"]=="pending"
            pending["status"]=reason
            configured_negotiation_repair_record!(states[actor],reason,now;source=pending["reaction"].id)
        end
    end
    course["status"]=reason
    item_push!(course["records"],D("event"=>reason,"us"=>now,"pair_index"=>course["pair_index"],
        "stage"=>course["stage"],"plan"=>nothing,"details"=>nothing),SOCIAL_TEACHING_COURSE_RULES.records)
    nothing
end

function configured_teaching_runtime_prepare!(station,states,w,frame,now;
        eligible=actor->true,awake=eligible,maps=nothing,night_start_us=SOCIAL_TEACHING_COURSE_RULES.day_us)
    configured_teaching_runtime_enabled(station) || return Set{String}()
    control=station["social_teaching_runtime"]
    control["last_prepare"]==now && return copy(control["participants"])
    control["last_prepare"]=now;empty!(control["participants"]);control["mode"]="inactive"
    active=control["active"]
    if active!==nothing
        course=control["courses"][active]
        if now>=course["finish_us"] || (frame===nothing && maps===nothing)
            configured_teaching_runtime_close!(course,states,now,"expired")
        end
        course["status"]=="active" || (control["active"]=nothing)
    end
    maps!==nothing && configured_teaching_parent_prepare!(control,states,maps,w,station,frame,now;awake)
    frame===nothing && control["active"]===nothing && return Set{String}()
    if control["active"]===nothing && frame!==nothing && frame.concept in SOCIAL_TEACHING_RUNTIME_TOPICS
        key=string(frame.day)*":"*frame.concept
        if haskey(control["courses"],key)
            # This episode is terminal; do not repeat its draw. Other public
            # topics and the retained classroom parent may still be available.
            control["mode"]="direct"
        else
            leader=first(control["settings"].actors)
            ref=configured_social_training_ref(states[leader],frame.concept)
            known=ref!==nothing && configured_symbol_mb_known_expression(states[leader],ref)!==nothing
            if known
                day_us=control["settings"].day_us
                finish_us=(frame.day-1)*day_us+min(day_us,night_start_us,
                    maps===nothing ? SYMBOL_MEETING_RULES.duration_us : day_us)
                course=configured_teaching_runtime_scope!(states,control["settings"].actors) do
                    configured_teaching_course_setup!(states,true;actors=control["settings"].actors,
                        concept=frame.concept,source="initial-teaching-runtime:"*key,start_us=now,finish_us)
                end
                control["courses"][key]=course;control["active"]=key
            else
                control["mode"]="seed"
            end
        end
    end
    control["active"]!==nothing && (control["mode"]="peer")
    projected=frame===nothing ? nothing : configured_social_runtime_world(w,station)
    for actor in control["settings"].actors
        if maps!==nothing
            parent=learning_parent_active(maps[actor])
            parent===nothing && continue
            if eligible(actor) && body_alive(w.bodies[actor]) && body_demand(w.bodies[actor])<=SOCIAL_LEARNING_PARENT_RULES.max_demand
                push!(control["participants"],actor)
            else
                learning_parent_pause!(maps[actor],now,"body_sleep_work_or_obligation")
            end
            continue
        end
        delta=w.positions[actor].-station["position"]
        eligible(actor) && body_alive(w.bodies[actor]) &&
            body_demand(w.bodies[actor])<=SYMBOL_MEETING_RULES.max_demand &&
            hypot(delta...)<=SOCIAL_VOCABULARY_RUNTIME_RULES.max_distance &&
            configured_social_training_audible(states[actor],projected,frame.event) &&
            push!(control["participants"],actor)
    end
    copy(control["participants"])
end

function configured_teaching_runtime_direct_allowed(station,actor,frame)
    configured_teaching_runtime_enabled(station) || return true
    frame===nothing && return false
    control=station["social_teaching_runtime"]
    control["mode"]=="peer" && return false
    frame.concept in SOCIAL_TEACHING_RUNTIME_TOPICS || return true
    control["mode"]=="seed" && actor==first(control["settings"].actors)
end

function configured_teaching_runtime_plan(station,actor,now;map=nothing,w=nothing,yaw=0.,rows=nothing,frame=nothing)
    configured_teaching_runtime_enabled(station) || return nothing
    map!==nothing && return configured_teaching_parent_plan(station,map,actor,now,w,yaw,rows,frame)
    control=station["social_teaching_runtime"]
    control["last_prepare"]==now && actor in control["participants"] || return nothing
    control["mode"] in ("seed","peer") || return nothing
    control["mode"]=="seed" && actor==first(control["settings"].actors) && return nothing
    D("action"=>"rest","method"=>"social_teaching_course:attend",
        "configured_rule"=>"social_teaching_course","configured_observation"=>true,
        "selection_mode"=>"configured","social_vocabulary_training"=>true,"social_teaching_course"=>true)
end

function configured_teaching_runtime_execute!(station,states,maps,w,yaw,plans,frame,now;
        camp_inside=actor->false,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing,relations=nothing)
    configured_teaching_runtime_enabled(station) || return nothing
    control=station["social_teaching_runtime"]
    control["last_execute"]==now && return nothing
    control["last_execute"]=now
    for actor in control["settings"].actors
        plan=get(plans,actor,nothing)
        parent=learning_parent_active(maps[actor])
        (plan!==nothing && get(plan,"learning_parent",false)) || parent===nothing || parent["mode"]=="paused" ||
            learning_parent_pause!(maps[actor],now,"final_plan_override")
    end
    if control["active"]!==nothing
        course=control["courses"][control["active"]];index=course["pair_index"]
        withdrawals=get(control,"parent_withdrawals",D())
        for actor in course["actors"][index:index+1]
            withdrawal=get(withdrawals,actor,nothing)
            withdrawal===nothing && continue
            withdrawal["course"]==control["active"] || continue
            course["status"]=="active" || break
            course["parent_withdrawal"]=deepcopy(withdrawal)
            configured_teaching_runtime_close!(course,states,now,"parent_reconsidered")
            delete!(withdrawals,actor)
            control["active"]=nothing;control["mode"]="inactive"
            return nothing
        end
    end
    # Direct instructor lessons also require the actual final classroom plan.
    for actor in control["settings"].actors
        plan=get(plans,actor,nothing)
        plan!==nothing && get(plan,"social_vocabulary_training",false) &&
            !get(plan,"social_teaching_course",false) && configured_teaching_runtime_direct_allowed(station,actor,frame) || continue
        configured_social_runtime_observe!(states[actor],maps[actor],w,station,frame,yaw[actor],now;
            participating=true,camp_inside=camp_inside(actor),illumination,visual_obstacles,lighting)
    end
    control["mode"]=="peer" && control["active"]!==nothing || return nothing
    course=control["courses"][control["active"]]
    course["status"]=="active" || return nothing
    attending=actor->get(plans,actor,nothing)!==nothing && get(plans[actor],"social_teaching_course",false) &&
        plans[actor]["action"] in ("rest","scan") &&
        actor in control["participants"]
    index=course["pair_index"]
    all(attending,course["actors"][index:index+1]) || return nothing
    teacher,learner=course["actors"][index:index+1]
    contact_distance=hypot((w.positions[teacher].-w.positions[learner])...)
    course["last_contact"]=D("us"=>now,"distance"=>contact_distance)
    # Geometric/acoustic execution availability, not a grant of known meaning.
    contact_distance<=PEER_WORK_SIGHT_DISTANCE &&
        configured_social_training_audible(states[learner],w,(speaker=teacher,)) &&
        configured_social_training_audible(states[teacher],w,(speaker=learner,)) || return nothing
    result=configured_teaching_runtime_scope!(states,course["actors"]) do
        configured_teaching_course_step!(course,states,maps,w,yaw,now;
            attending,illumination,visual_obstacles,lighting,relations)
    end
    if result.status in ("role_swapped","completed")
        parent=learning_parent_active(maps[learner])
        parent!==nothing && learning_parent_confirm!(maps[learner],parent["key"],now,
            D("source"=>course["source"]*":pair:"*string(index)*":use","self_use"=>true,"understood"=>true))
    end
    if result.plan!==nothing
        scan=result.plan;actor=scan["actor"]
        # The ordinary executor applies relative scan_angle, not absolute yaw.
        plan=plans[actor];merge!(plan,scan)
        plan["scan_angle"]=wrap_angle(scan["yaw"]-yaw[actor])
    end
    result
end

function configured_teaching_runtime_snapshot(station,day=nothing)
    station===nothing && return nothing
    control=get(station,"social_teaching_runtime",nothing);control===nothing && return nothing
    courses=D(key=>deepcopy(course) for (key,course) in control["courses"]
        if day===nothing || startswith(key,string(day)*":"))
    counts=D()
    for course in values(courses),record in course["records"]
        event=record["event"];counts[event]=get(counts,event,0)+1
    end
    parents=D(actor=>deepcopy(parent) for (actor,parent) in get(control,"learning_parents",D())
        if day===nothing || get(parent,"day",nothing)==day)
    D("enabled"=>control["enabled"],"day"=>day,"courses"=>courses,"counts"=>counts,"learning_parents"=>parents,
        "mode"=>control["mode"],"rule"=>"configured-initial-teaching-role-swap")
end
