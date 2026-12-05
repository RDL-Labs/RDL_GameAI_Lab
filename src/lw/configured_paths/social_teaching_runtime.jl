# 暫定固定: scene.social_teaching_course=false が既定。
# 初期研修の4動作語は教官→先行者→次の受講者という時間割にする。
# 受講順IDS、既存の昼冒頭の研修窓、日/題材あたり1機会を作者設定とする。
# 保留の再抽選・語彙配布・相手の私的語彙参照はしない。翌復習日は別の予定機会。
# 通常LWの最終planが双方とも授業の場合だけ発話/学習し、scanは通常executorへ渡す。
# 身体・睡眠・作業・安全を優先。将来は自発的な受講/教示相手選択へ置換する。
# 記録/再開状態: processing_teacher.social_teaching_runtime、daily.social_teaching_course。
const SOCIAL_TEACHING_RUNTIME_TOPICS=("exchange","accept","decline","wait")

configured_teaching_runtime_enabled(station)=station!==nothing &&
    get(get(station,"social_teaching_runtime",D()),"enabled",false)

# The classroom only drives classroom questions. Do not leave repair hooks ON
# for ordinary trades outside the lesson, where no scheduler handles them yet.
function configured_teaching_runtime_scope!(operation,states,actors)
    previous=Dict(actor=>get(get(states[actor],"negotiation_repair",D()),"enabled",false) for actor in actors)
    try
        foreach(actor->configured_negotiation_repair_setup!(states[actor],true),actors)
        operation()
    finally
        for actor in actors
            haskey(states[actor],"negotiation_repair") &&
                (states[actor]["negotiation_repair"]["enabled"]=previous[actor])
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
        eligible=actor->true,night_start_us=SOCIAL_TEACHING_COURSE_RULES.day_us)
    configured_teaching_runtime_enabled(station) || return Set{String}()
    control=station["social_teaching_runtime"]
    control["last_prepare"]==now && return copy(control["participants"])
    control["last_prepare"]=now;empty!(control["participants"]);control["mode"]="inactive"
    active=control["active"]
    if active!==nothing
        course=control["courses"][active]
        if now>=course["finish_us"] || frame===nothing
            configured_teaching_runtime_close!(course,states,now,"expired")
        end
        course["status"]=="active" || (control["active"]=nothing)
    end
    frame===nothing && return Set{String}()
    if control["active"]===nothing
        frame.concept in SOCIAL_TEACHING_RUNTIME_TOPICS || return Set{String}()
        key=string(frame.day)*":"*frame.concept
        haskey(control["courses"],key) && return Set{String}()
        leader=first(control["settings"].actors)
        ref=configured_social_training_ref(states[leader],frame.concept)
        known=ref!==nothing && configured_symbol_mb_known_expression(states[leader],ref)!==nothing
        if known
            day_us=control["settings"].day_us
            finish_us=(frame.day-1)*day_us+min(day_us,night_start_us,SYMBOL_MEETING_RULES.duration_us)
            course=configured_teaching_runtime_scope!(states,control["settings"].actors) do
                configured_teaching_course_setup!(states,true;actors=control["settings"].actors,
                    concept=frame.concept,source="initial-teaching-runtime:"*key,start_us=now,finish_us)
            end
            control["courses"][key]=course;control["active"]=key
        else
            control["mode"]="seed"
        end
    end
    control["active"]!==nothing && (control["mode"]="peer")
    projected=configured_social_runtime_world(w,station)
    for actor in control["settings"].actors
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

function configured_teaching_runtime_plan(station,actor,now)
    configured_teaching_runtime_enabled(station) || return nothing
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
    D("enabled"=>control["enabled"],"day"=>day,"courses"=>courses,"counts"=>counts,
        "mode"=>control["mode"],"rule"=>"configured-initial-teaching-role-swap")
end
