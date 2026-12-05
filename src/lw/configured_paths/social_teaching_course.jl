# 暫定固定・初期研修用の局所課程。setup!(states,false) が既定。
# 教える順番、題材、音声→聞き返し→実演→本人の再発話→役割交代は教材設定。
# 最初の教え手も公開教材などで既知語を持つ必要があり、本課程は語を配布しない。
# 音声導入では身振りを出さず、聞き返し後に共通repairで実際に見せる。
# 教える/保留は共通選択のまま。保留を成功するまで抽選し直さない。
# scanはcallerが実行する。時刻/身体/取引は操作せず、受諾の練習を物の同意にしない。
# 通常LWはsocial_teaching_runtimeから駆動。courseとstates/mapsを一緒に保存・復元する。
# 将来は自発的な教示目的と相手選択へ置換。記録先はcourse.recordsと本人の通信/語彙MB。
const SOCIAL_TEACHING_COURSE_RULES=(
    days=SOCIAL_VOCABULARY_TRAINING_RULES.days,
    day_us=SOCIAL_VOCABULARY_TRAINING_RULES.day_us,
    records=SOCIAL_VOCABULARY_TRAINING_RULES.records)

function configured_teaching_course_setup!(states,enabled=false;actors=Tuple(IDS),concept="accept",
        source="initial-teaching-course",start_us=0,
        finish_us=SOCIAL_TEACHING_COURSE_RULES.days*SOCIAL_TEACHING_COURSE_RULES.day_us)
    enabled isa Bool || error("teaching course flag must be Bool")
    enabled || return D("enabled"=>false)
    course_actors=String.(collect(actors))
    length(course_actors)>=2 && length(Set(course_actors))==length(course_actors) ||
        error("teaching course requires distinct participants")
    concept in ("exchange","accept","decline","wait") || error("unsupported teaching topic")
    start_us isa Integer && !(start_us isa Bool) && start_us>=0 &&
        finish_us isa Integer && !(finish_us isa Bool) && finish_us>start_us || error("invalid teaching course calendar")
    source isa AbstractString && !isempty(source) || error("teaching course source required")
    # Validate all prerequisites before enabling any participant.
    all(actor->actor in IDS && haskey(states,actor) &&
        states[actor]["actor"]==actor && configured_negotiation_observation_enabled(states[actor]),course_actors) ||
        error("teaching course requires participant vocabulary and observation setup")
    # Course IDs are durable operation IDs, not vocabulary. Reusing an episode
    # would replay old cached speech/pending repair; resume the saved course instead.
    any(actor->String(source) in get(states[actor],"teaching_course_episodes",Set{String}()),course_actors) &&
        error("teaching course source already used; restore the course or choose a new episode")
    for actor in course_actors
        configured_negotiation_repair_setup!(states[actor],true)
        push!(get!(() -> Set{String}(),states[actor],"teaching_course_episodes"),String(source))
    end
    D("enabled"=>true,"actors"=>course_actors,"concept"=>String(concept),"source"=>String(source),
        "start_us"=>Int(start_us),"finish_us"=>Int(finish_us),"pair_index"=>1,
        "stage"=>"announce","status"=>"active","records"=>Any[],"last_us"=>-1,"last_result"=>nothing)
end

function configured_teaching_course_step!(course,states,maps,w,yaw,now;
        attending=actor->true,illumination=AmbientVision.illumination(w.seconds),
        visual_obstacles=w.obstacles,lighting=nothing,relations=nothing)
    response(status;plan=nothing,learned=false)=(;status,plan,learned)
    get(course,"enabled",false) || return response("disabled")
    now isa Integer && !(now isa Bool) && now>=0 || error("invalid teaching course time")
    now<course["last_us"] && return response("stale")
    now==course["last_us"] && return deepcopy(course["last_result"])
    course["status"]=="active" || return response(course["status"])
    now<course["start_us"] && return response("outside_training")
    function finish(status;plan=nothing,learned=false,terminal=false,details=nothing)
        result=response(status;plan,learned)
        course["last_us"]=now;course["last_result"]=deepcopy(result)
        terminal && (course["status"]=status)
        item_push!(course["records"],D("event"=>status,"us"=>now,
            "pair_index"=>course["pair_index"],"stage"=>course["stage"],
            "plan"=>deepcopy(plan),"details"=>deepcopy(details)),SOCIAL_TEACHING_COURSE_RULES.records)
        result
    end
    now>=course["finish_us"] && return finish("outside_training";terminal=true)
    pair_index=course["pair_index"];actors=course["actors"]
    teacher_id=actors[pair_index];learner_id=actors[pair_index+1]
    all(actor->haskey(states,actor) && haskey(maps,actor) && haskey(w.bodies,actor) &&
        haskey(w.positions,actor) && haskey(yaw,actor) &&
        configured_negotiation_repair_enabled(states[actor]) &&
        body_alive(w.bodies[actor]) && attending(actor),(teacher_id,learner_id)) || return finish("blocked")
    teacher=states[teacher_id];learner=states[learner_id]
    pair_source=course["source"]*":pair:"*string(pair_index)
    if course["stage"]=="announce"
        # Do not replace an unrelated ongoing question with a classroom exercise.
        any(actor->begin
            pending=states[actor]["negotiation_repair"]["pending"]
            pending!==nothing && pending["status"]=="pending"
        end,(teacher_id,learner_id)) && return finish("blocked")
        teacher_ref=configured_social_training_ref(teacher,course["concept"])
        teacher_ref!==nothing && configured_symbol_mb_known_expression(teacher,teacher_ref)!==nothing ||
            return finish("needs_grounding";terminal=true)
        # A verbal-only introduction is an explicit lesson stage, not a hidden
        # gesture observer being suppressed in an otherwise ordinary transaction.
        introduction=configured_negotiation_message!(teacher,learner,w,course["concept"],pair_source*":prompt",now;
            attending=attending(learner_id))
        if introduction.understood
            course["stage"]="use"
            return finish("already_known";details=introduction)
        elseif introduction.status in ("unknown","unresolved")
            pending=learner["negotiation_repair"]["pending"]
            pending!==nothing && pending["reaction"].reference==introduction.packet.id ||
                return finish("no_question";terminal=true,details=introduction)
            course["stage"]="repair"
            return finish("lesson_unknown";details=introduction)
        end
        return finish(introduction.status;terminal=true,details=introduction)
    elseif course["stage"]=="repair"
        pending=learner["negotiation_repair"]["pending"]
        pending!==nothing && pending["reaction"].reference==pair_source*":prompt" ||
            return finish("question_changed";terminal=true)
        repair=configured_negotiation_repair_step!(learner,states,maps,w,yaw,now;
            attending,illumination,visual_obstacles,lighting,relations)
        repair.learned && (course["stage"]="use")
        terminal=!repair.learned && pending["status"]!="pending"
        return finish(repair.status;plan=repair.plan,learned=repair.learned,terminal)
    elseif course["stage"]=="use"
        # A NEW utterance tests the learner's own expression and the teacher's
        # own interpretation. It never changes the original unknown receipt.
        practice=configured_negotiation_message!(learner,teacher,w,course["concept"],pair_source*":use",now;
            attending=attending(teacher_id))
        practice.understood || return finish("use_"*practice.status;terminal=true,details=practice)
        if pair_index==length(actors)-1
            return finish("completed";terminal=true,details=practice)
        end
        swapped=finish("role_swapped";details=D("practice"=>practice,
            "new_teacher"=>learner_id,"new_learner"=>actors[pair_index+2]))
        course["pair_index"]+=1;course["stage"]="announce"
        return swapped
    end
    error("unknown teaching course stage")
end
