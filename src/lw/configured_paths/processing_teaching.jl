# 暫定固定: scene.configured_processing_teaching=false (既定)。初日だけ。
# 教官への注視、2課題の順序、教材の支給、完成品を作る課題は作者の研修設定。
# 加工関係/所要時間は観測MBから、実習するかは専用BasicLoopから得る。
# 将来は相手に教えを求める動機・言葉での課題提示・通常の教材受渡へ置換。
const PROCESSING_TEACHING_RULES=(attention_seconds=10,goal_benefit=1.)
function configured_processing_teacher_for_camp(spec,facilities;day_us)
    station_facility=findfirst(f->all(k->k in f.processing_kinds,(3,5)),facilities)
    station_facility===nothing && error("processing teaching requires an acorn/fish workshop")
    facility=facilities[station_facility]
    # 暫定固定の教官立ち位置: 拠点と作業所の中間。学習者の位置は変えない。
    position=((Float64(spec.home[1])+facility.x)/2,(Float64(spec.home[2])+facility.z)/2)
    configured_processing_teacher_station(spec,facilities,position;day_us)
end
function configured_processing_teaching_supply!(foods,w,cargo,ledger,now)
    sum(configured_processing_sample!(foods,w,cargo,ledger,a,k,now;lesson="first_day_practice:$k") for a in IDS for k in (3,5))
end
function configured_processing_teaching_begin!(map,now)
    get!(() -> D("started_us"=>now,"completed_us"=>nothing,"stage"=>"observe",
        "lessons"=>String[],"lesson_index"=>1,"choices"=>Any[],"records"=>Any[],
        "visible_ticks"=>0,"missing_ticks"=>0,"tasting_supplied"=>false),map,"processing_teaching")
end
configured_processing_teaching_active(map)=haskey(map,"processing_teaching") &&
    map["processing_teaching"]["completed_us"]===nothing &&
    get(map["processing_teaching"],"interrupted_us",nothing)===nothing
function configured_processing_teaching_observe!(map,packet,now;finished=false)
    configured_processing_teaching_active(map) || return
    lesson=map["processing_teaching"];lesson["stage"]=="observe" || return
    lesson[packet===nothing ? "missing_ticks" : "visible_ticks"]+=1
    key=processing_observe!(map,packet,now)
    key!==nothing && !(key in lesson["lessons"]) && push!(lesson["lessons"],key)
    if finished
        lesson["stage"]="practice"
        push!(lesson["records"],D("event"=>"demonstration_finished","us"=>now,
            "observed_relations"=>length(lesson["lessons"])))
    end
end
function configured_processing_teaching_interrupt!(map,loop,now,reason;close=false)
    configured_processing_teaching_active(map) || return
    lesson=map["processing_teaching"]
    if get(processing_observation_state!(map),"trial",nothing)!==nothing
        observed_processing_finish!(map,loop,reason,nothing,now)
        push!(lesson["records"],D("event"=>"practice_interrupted","reason"=>reason,"us"=>now))
        lesson["lesson_index"]+=1
    end
    if close
        lesson["interrupted_us"]=now;lesson["reason"]=reason
    end
end
function configured_processing_teaching_plan!(map,loop,foods,actor,packet,position,yaw,teacher_position,now)
    configured_processing_teaching_active(map) || return nothing
    lesson=map["processing_teaching"]
    scaffold=D("configured_rule"=>"processing_teaching","configured_observation"=>true)
    if lesson["stage"]=="observe"
        # Instruction to look at the fixed nearby teacher is a training shortcut;
        # actual visibility remains subject to the ordinary sensory adapter.
        angle=wrap_angle(atand(teacher_position[1]-position[1],teacher_position[2]-position[2])-yaw)
        return merge(scaffold,D("method"=>"processing_teaching:observe","action"=>"scan",
            "scan_angle"=>clamp(angle,-90.,90.)))
    end
    state=processing_observation_state!(map);trial=get(state,"trial",nothing)
    trial!==nothing && return merge(deepcopy(trial["plan"]),scaffold)
    index=lesson["lesson_index"]
    if index>length(lesson["lessons"])
        lesson["stage"]="complete";lesson["completed_us"]=now
        return merge(scaffold,D("method"=>"processing_teaching:finished","action"=>"rest"))
    end
    key=lesson["lessons"][index];relation=state["relations"][key]
    owned=[(kind=Int(k),appearance=RDLBody.FOOD_APPEARANCE[k]) for k in foods.inventory[actor]]
    place=packet===nothing ? nothing : packet["place"]
    candidates=observed_processing_candidates(map,owned,place,relation["output"];
        benefit=PROCESSING_TEACHING_RULES.goal_benefit)
    source="teaching:$now:$actor:$index"
    probabilities=method_distribution(loop,candidates)
    plan=choose_method!(loop,candidates,source)
    push!(lesson["choices"],D("us"=>now,"relation"=>key,"action"=>plan["action"],
        "candidates"=>deepcopy(candidates),"probabilities"=>probabilities))
    if plan["action"]=="process_food"
        observed_processing_begin!(map,loop,plan,source,now)
    else
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        lesson["lesson_index"]+=1
        push!(lesson["records"],D("event"=>"practice_deferred","relation"=>key,"us"=>now))
    end
    merge(plan,scaffold)
end
function configured_processing_teaching_result!(map,loop,plan,status,own_output,energy,now)
    configured_processing_teaching_active(map) || return
    trial=get(processing_observation_state!(map),"trial",nothing)
    trial===nothing && return
    if get(plan,"configured_rule",nothing)!="processing_teaching" || plan["action"]!="process_food"
        configured_processing_teaching_interrupt!(map,loop,now,"other_action")
        return
    end
    action_trial_step!(trial,1.,max(0.,energy);now)
    status=="processing" && return
    observed_processing_finish!(map,loop,status,own_output,now)
    lesson=map["processing_teaching"];lesson["lesson_index"]+=1
    push!(lesson["records"],D("event"=>"practice_result","status"=>status,
        "output"=>own_output,"us"=>now,"food_kind"=>plan["food_kind"]))
end
