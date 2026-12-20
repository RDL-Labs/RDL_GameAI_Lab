# 暫定固定: scene.configured_processing_teaching=false (既定)。初日だけ。
# 教官への注視、2課題の順序、教材の支給、試して結果を確かめる親目的は作者の研修設定。
# 加工関係/所要時間は観測MB、便益は試食経験と現在要求、選択は専用BasicLoop。
# 将来は相手に教えを求める動機・言葉での課題提示・通常の教材受渡へ置換。
# 親価値4は主観評価単位、確認見込み1は教材と場所が揃った実習の暫定事前値。
# 64秒は保留の確認間隔（再抽選の周期ではない）。0.5は評価変化の確認幅。
# 将来は教示・相手との関係・本人の見積もりから形成する。成功や確率の上書きではない。
const PROCESSING_TEACHING_RULES=(attention_seconds=10,parent_strength=4.,confirmation_prior=1.,
    hold_review_seconds=64.,hold_value_change=.5)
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
    processing_learning_goal_begin!(map;strength=PROCESSING_TEACHING_RULES.parent_strength,
        confirmation_prior=PROCESSING_TEACHING_RULES.confirmation_prior)
    get!(() -> D("started_us"=>now,"completed_us"=>nothing,"stage"=>"observe",
        "lessons"=>String[],"lesson_index"=>1,"choices"=>Any[],"records"=>Any[],
        "visible_ticks"=>0,"missing_ticks"=>0,"taste_samples"=>D(),"tasting_supplied"=>false,
        "aroma_observed_ticks"=>0,"aroma_recall_ticks"=>0,"aroma_records"=>Any[],
        "hold"=>nothing,"handoff"=>nothing),map,"processing_teaching")
end
configured_processing_teaching_active(map)=haskey(map,"processing_teaching") &&
    map["processing_teaching"]["completed_us"]===nothing &&
    get(map["processing_teaching"],"interrupted_us",nothing)===nothing
configured_processing_teaching_engaged(map)=configured_processing_teaching_active(map) &&
    map["processing_teaching"]["stage"]!="hold"
configured_processing_teaching_house_busy(map,now,day_us,night_us;sleeping=false)=
    !sleeping && now<day_us && mod(now,day_us)<night_us && configured_processing_teaching_engaged(map)
function configured_processing_teaching_displace_meal!(map,now)
    # A configured course action replaced a normal meal plan after a hold.
    # Close that distinct forecast as interrupted before any teaching meal can
    # be reported to common food_desire_result!. No reward or H release.
    meal_goal_finish!(map,"teaching_resumed",0.,now)
    desire=get(map,"food_desire",nothing)
    if desire!==nothing && desire["intent"]!==nothing
        food_desire_record!(desire,D("us"=>now,"kind"=>"interrupted","reason"=>"teaching_resumed",
            "intent"=>desire["intent"]))
        desire["intent"]=nothing
    end
end
function configured_processing_teaching_hold!(lesson,key,now,reason;context=nothing,valuation=nothing,resume_stage="practice",resume_after_interrupt=false)
    lesson["stage"]="hold"
    lesson["hold"]=D("relation"=>key,"reason"=>reason,"valuation"=>valuation,"resume_stage"=>resume_stage,
        "commitment"=>execution_commitment(key,now,PROCESSING_TEACHING_RULES.hold_review_seconds;context),
        "checks"=>0,"resume_after_interrupt"=>resume_after_interrupt)
    push!(lesson["records"],D("event"=>"practice_held","relation"=>key,"reason"=>reason,"us"=>now))
end
function configured_processing_teaching_aroma_record!(map,actor,rows,now)
    configured_processing_teaching_active(map) || return
    refs=[row.actor for row in rows if row.actor!=actor]
    isempty(refs) && return
    lesson=map["processing_teaching"];sensory=get(map,"food_aroma",nothing)
    sensory===nothing && return
    lesson["aroma_observed_ticks"]+=1
    !isempty(sensory["active"]) && (lesson["aroma_recall_ticks"]+=1)
    records=lesson["aroma_records"]
    if isempty(records) || now-records[end]["us"]>=FOOD_AROMA_RULE.tail_us ||
        (isempty(records[end]["active"]) && !isempty(sensory["active"]))
        push!(records,D("us"=>now,"source_refs"=>refs,"active"=>deepcopy(sensory["active"])))
        length(records)>FOOD_AROMA_RULE.history_limit && popfirst!(records)
    end
end
function configured_processing_teaching_observe!(map,packet,now;finished=false)
    configured_processing_teaching_active(map) || return
    lesson=map["processing_teaching"];lesson["stage"]=="observe" || return
    lesson[packet===nothing ? "missing_ticks" : "visible_ticks"]+=1
    key=processing_observe!(map,packet,now)
    key!==nothing && !(key in lesson["lessons"]) && push!(lesson["lessons"],key)
    if finished
        foreach(key->processing_learning_goal_enroll!(map,key),lesson["lessons"])
        lesson["stage"]="taste"
        push!(lesson["records"],D("event"=>"demonstration_finished","us"=>now,
            "observed_relations"=>length(lesson["lessons"])))
    end
end
function configured_processing_teaching_taste_supply!(map,foods,w,cargo,ledger,station,actor,now)
    configured_processing_teaching_active(map) || return 0
    lesson=map["processing_teaching"];lesson["stage"]=="taste" || return 0
    index=lesson["lesson_index"];index<=length(lesson["lessons"]) || return 0
    key=lesson["lessons"][index]
    haskey(lesson["taste_samples"],key) && return 0
    relation=map["processing_mb"]["relations"][key]
    teacher_foods=station["foods"];teacher_actor=station["internal_actor"]
    product_index=findfirst(k->RDLBody.FOOD_APPEARANCE[k]==relation["output"],teacher_foods.inventory[teacher_actor])
    product_index===nothing && return 0 # No demonstrated product is available.
    kind=Int(teacher_foods.inventory[teacher_actor][product_index]);quality=food_quality(teacher_foods,teacher_actor,product_index)
    # 暫定固定の試供品。実演品と同じ形態/品質を別途1個支給する。
    # 教官の1個を分割・複製した扱いにはせず、外部からのaddedへ記帳する。
    # 分量モデルは未実装。加工日時は不明（出来立て時刻を捏造しない）。
    source="processing_teaching_taste:$actor:$key"
    any(row->get(row,"source",nothing)==source,ledger) && error("teaching taste ledger/state mismatch")
    deadline=food_deadline(foods,kind)
    food_push!(foods,actor,kind,quality;deadline)
    push!(cargo[actor],nothing);w.inventory[actor]+=1;foods.added[kind]+=1
    sample=D("source"=>source,"kind"=>kind,"quality"=>quality,"appearance"=>relation["output"],
        "supplied_us"=>now,"tasted_us"=>nothing,"deadline"=>deadline)
    lesson["taste_samples"][key]=sample
    push!(ledger,merge(deepcopy(sample),D("actor"=>actor,"added"=>1,"us"=>now,
        "configured_rule"=>"processing_teaching_taste","relation"=>key)))
    1
end
function configured_processing_teaching_interrupt!(map,loop,now,reason;close=false)
    configured_processing_teaching_active(map) || return
    lesson=map["processing_teaching"]
    trial=get(processing_observation_state!(map),"trial",nothing)
    if trial!==nothing
        # Own executed work is carried only if the physical job still matches
        # on resume. A new selection is not a new full-duration observation.
        lesson["handoff"]=D("relation"=>trial["key"],"food_kind"=>trial["plan"]["food_kind"],
            "source"=>trial["source"],"elapsed"=>trial["elapsed"],"energy"=>trial["energy"],
            "duration_observed"=>get(trial["plan"],"duration_observed",true))
        observed_processing_finish!(map,loop,reason,nothing,now)
        push!(lesson["records"],D("event"=>"practice_interrupted","reason"=>reason,"us"=>now))
    end
    if close && reason=="day_ended"
        lesson["interrupted_us"]=now;lesson["reason"]=reason
        lesson["stage"]="hold" # Teaching window ended, not a completed learning goal.
        push!(lesson["records"],D("event"=>"teaching_window_ended","us"=>now,"reason"=>reason))
    elseif lesson["stage"]!="hold"
        index=lesson["lesson_index"];key=index<=length(lesson["lessons"]) ? lesson["lessons"][index] : nothing
        configured_processing_teaching_hold!(lesson,key,now,reason;
            context=trial===nothing ? nothing : get(trial["plan"],"teaching_context",nothing),
            valuation=trial===nothing ? nothing : get(trial["plan"],"teaching_valuation",nothing),
            resume_stage=trial===nothing ? lesson["stage"] : "practice",resume_after_interrupt=true)
    end
end
function configured_processing_teaching_plan!(map,loop,foods,actor,packet,position,yaw,teacher_position,now;gut=nothing,energy=100.,can_eat=true,rest_value=0.)
    configured_processing_teaching_active(map) || return nothing
    lesson=map["processing_teaching"]
    scaffold=D("configured_rule"=>"processing_teaching","configured_observation"=>true)
    hold=lesson["hold"]
    if lesson["stage"]=="hold"
        now<hold["commitment"]["review_us"] && return nothing
        hold["checks"]+=1
        if hold["resume_stage"]=="observe"
            lesson["stage"]="observe";lesson["hold"]=nothing
        end
    end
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
        if !isempty(lesson["lessons"]) && all(key->processing_learning_goal_confirmed(map,key),lesson["lessons"])
            lesson["stage"]="complete";lesson["completed_us"]=now;lesson["hold"]=nothing
            return merge(scaffold,D("method"=>"processing_teaching:finished","action"=>"rest"))
        end
        if lesson["stage"]!="hold"
            configured_processing_teaching_hold!(lesson,nothing,now,"no_observed_relation";resume_stage="taste")
        else
            hold["commitment"]["review_us"]=now+ceil(Int,PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
        end
        return nothing
    end
    key=lesson["lessons"][index];relation=state["relations"][key]
    if lesson["stage"]=="taste" || (lesson["stage"]=="hold" && hold["resume_stage"]=="taste")
        lesson["stage"]="taste";lesson["hold"]=nothing
        sample=get(lesson["taste_samples"],key,nothing)
        if sample===nothing
            return merge(scaffold,D("method"=>"processing_teaching:await_sample","action"=>"rest"))
        end
        held=food_held_quality(foods,actor,sample["kind"],sample["quality"])
        # Keep this lesson and sample pending while other actions can run.
        held && !can_eat && return nothing
        return merge(scaffold,D("method"=>"processing_teaching:taste:$key",
            "configured_rule"=>"processing_teaching_taste","action"=>held ? "eat" : "rest",
            "food_kind"=>sample["kind"],"food_quality"=>sample["quality"],"teaching_relation"=>key))
    end
    value=food_experienced_product_value(map,relation["output"],gut,energy)
    value===nothing && error("processing practice requires the learner's actual taste experience")
    owned=[(kind=Int(k),appearance=RDLBody.FOOD_APPEARANCE[k]) for k in foods.inventory[actor]]
    place=packet===nothing ? nothing : packet["place"]
    context=(material=any(m->m.appearance==relation["input"],owned),place=place,
        demonstrations=relation["demonstrations"],successes=relation["self_successes"],failures=relation["self_failures"],
        taste_samples=value.samples,relation_H=relation["outcome_balance"]["H"],
        parent_H=map["processing_learning_goal"]["targets"][key]["confirmation_balance"]["H"],
        confirmed=processing_learning_goal_confirmed(map,key))
    valuation=value.benefit-Float64(rest_value)
    if lesson["stage"]=="hold"
        # This function is reached again only after the caller's external
        # safety/sleep interruption has yielded. Consume that fact once.
        reason=hold["resume_after_interrupt"] ? "interruption_cleared" :
            execution_review_reason(hold["commitment"],now;key,context)
        if hold["commitment"]["context"]===nothing && !hold["resume_after_interrupt"]
            hold["commitment"]["context"]=deepcopy(context);hold["valuation"]=valuation
            reason=nothing
        end
        value_changed=hold["valuation"]!==nothing && abs(valuation-hold["valuation"])>=PROCESSING_TEACHING_RULES.hold_value_change
        # Passing time alone does not turn a deferral into repeated lottery
        # tickets. Recheck cheaply, retain its comparison baseline and RNG.
        if reason in (nothing,"forecast_residual_changed") && !value_changed
            execution_reconsidered!(hold["commitment"],now)
            hold["commitment"]["review_us"]=now+ceil(Int,PROCESSING_TEACHING_RULES.hold_review_seconds*1e6)
            return nothing
        end
        push!(lesson["records"],D("event"=>"practice_reconsidered","relation"=>key,"us"=>now,
            "reason"=>value_changed ? "valuation_changed" : reason))
        lesson["stage"]="practice";lesson["hold"]=nothing
    end
    candidates=observed_processing_candidates(map,owned,place,relation["output"];
        benefit=value.benefit,rest_value)
    for candidate in candidates
        candidate["action"]=="process_food" && (candidate["benefit_evidence"]=value)
    end
    source="teaching:$now:$actor:$index"
    probabilities=method_distribution(loop,candidates)
    plan=choose_method!(loop,candidates,source)
    push!(lesson["choices"],D("us"=>now,"relation"=>key,"action"=>plan["action"],
        "candidates"=>deepcopy(candidates),"probabilities"=>probabilities,"rest_value"=>Float64(rest_value)))
    if plan["action"]=="process_food"
        plan["teaching_context"]=context;plan["teaching_valuation"]=valuation
        handoff=lesson["handoff"];progress=get(foods.progress,actor,(0,0))
        carried=handoff!==nothing && handoff["relation"]==key && handoff["food_kind"]==plan["food_kind"] &&
            progress[1]==plan["food_kind"] && progress[2]==handoff["elapsed"]
        plan["duration_observed"]=carried ? handoff["duration_observed"] : progress[1]!=plan["food_kind"] || progress[2]==0
        trial=observed_processing_begin!(map,loop,plan,source,now)
        if carried
            trial["elapsed"]=handoff["elapsed"];trial["energy"]=handoff["energy"]
            trial["handoff_source"]=handoff["source"]
        end
        lesson["handoff"]=nothing
    else
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        configured_processing_teaching_hold!(lesson,key,now,"deferred";context,valuation)
    end
    merge(plan,scaffold)
end
function configured_processing_teaching_taste_result!(map,plan,status,kind,now;liking=nothing)
    configured_processing_teaching_active(map) || return
    get(plan,"configured_rule",nothing)=="processing_teaching_taste" && plan["action"]=="eat" && status=="ate" || return
    lesson=map["processing_teaching"];key=plan["teaching_relation"]
    sample=lesson["taste_samples"][key]
    sample["tasted_us"]===nothing || return
    kind==sample["kind"] && sample["quality"]==plan["food_quality"] || error("teaching meal binding")
    taste_key=food_taste_key(kind,sample["quality"])
    memory=get(get(map,"food_taste_experiences",D()),taste_key,nothing)
    memory!==nothing && get(memory,"samples",0)>0 && memory["appearance"]==sample["appearance"] || error("teaching taste must follow real meal learning")
    sample["tasted_us"]=now;sample["liking"]=liking;sample["taste_key"]=taste_key
    push!(lesson["records"],D("event"=>"product_tasted","relation"=>key,"us"=>now,"kind"=>kind,
        "quality"=>sample["quality"],"liking"=>liking,"taste_key"=>taste_key))
    lesson["stage"]="practice";lesson["hold"]=nothing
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
    key=trial["key"]
    observed_processing_finish!(map,loop,status,own_output,now)
    lesson=map["processing_teaching"]
    if processing_learning_goal_confirmed(map,key)
        lesson["lesson_index"]+=1;lesson["stage"]="taste";lesson["hold"]=nothing
    else
        configured_processing_teaching_hold!(lesson,key,now,"result_unconfirmed";
            context=get(trial["plan"],"teaching_context",nothing),valuation=get(trial["plan"],"teaching_valuation",nothing))
    end
    push!(lesson["records"],D("event"=>"practice_result","status"=>status,
        "output"=>own_output,"us"=>now,"food_kind"=>plan["food_kind"]))
end
