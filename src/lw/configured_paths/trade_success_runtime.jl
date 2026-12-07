# 暫定固定: scene.configured_trade_success_training=false（既定）。語彙研修翌日の
# 昼に有限の交換実習を開く。IDS順の隣接ペア、既知の拠点内集合位置、教材12個、
# 自分の教材kind最大4個の公開は作者設定。通常のplanner/通信/実移転/学習を使い、
# 成立・受諾・報酬・語彙を注入しない。世界時計、身体、消化、腐敗は通常dayで進む。
# 安全・睡眠・身体要求・作業・既存の他の約束を優先する。設定期間で打切るが
# 未決取引は通常の期限/実行で解決する。成功まで再抽選する課程ではない。
# 自分の実交換結果を確認したら習う親を達成終了し、この実習へ再参加しない。
# 記録/再開: processing_teacher.trade_success_runtime、daily.trade_success_training。
# 将来は本人が練習目的・教材・公開・相手・場所を選ぶ経路へ置換する。
const TRADE_SUCCESS_RUNTIME_RULES=(duration_seconds=1024.,stock_units=12,displayed_cap=4,
    # 既存item_socialの新規検討間隔と同じ。授業が毎tick同じ候補を再評価しない。
    attempt_interval_us=64_000_000,records=128)

configured_trade_runtime_enabled(station)=station!==nothing &&
    get(get(station,"trade_success_runtime",D()),"enabled",false)

function configured_trade_runtime_setup!(station,states,spec,day_us,home;shared_stores=false)
    enabled=get(spec,:configured_trade_success_training,false)
    enabled isa Bool || error("trade success training flag must be Bool")
    if !enabled
        station!==nothing && haskey(station,"trade_success_runtime") &&
            (station["trade_success_runtime"]["enabled"]=false)
        return nothing
    end
    station!==nothing && states!==nothing && get(spec,:typed_food,false) &&
        get(spec,:incidental_items,false) && get(spec,:item_exchange,true) &&
        get(spec,:social_vocabulary_training,false) && !shared_stores ||
        error("trade success training requires teacher, private typed food, item exchange and taught language")
    lesson_day=get(spec,:configured_trade_success_training_day,
        get(spec,:social_vocabulary_training_days,SOCIAL_VOCABULARY_TRAINING_RULES.days)+1)
    duration=get(spec,:configured_trade_success_training_duration_seconds,TRADE_SUCCESS_RUNTIME_RULES.duration_seconds)
    units=get(spec,:configured_trade_success_training_stock,TRADE_SUCCESS_RUNTIME_RULES.stock_units)
    lesson_day isa Integer && !(lesson_day isa Bool) && lesson_day>0 || error("trade training day")
    duration isa Real && !(duration isa Bool) && isfinite(duration) && 0<duration<typemax(Int)/1e6 ||
        error("trade training duration must be finite and positive")
    units isa Integer && !(units isa Bool) && units>=0 || error("trade training stock")
    actors=Tuple(IDS[1:2fld(length(IDS),2)])
    length(actors)>=2 || error("trade success training requires a pair")
    settings=(actors=actors,day=Int(lesson_day),day_us=Int(day_us),
        duration_us=round(Int,duration*1e6),stock_units=Int(units),home=Tuple(Float64.(home)))
    control=get!(() -> D("enabled"=>true,"settings"=>settings,"parents"=>D(),
        "participants"=>Set{String}(),"supplied"=>D(),"sources"=>D(a=>Set{String}() for a in actors),
        "offer_ids"=>Set{String}(),"seen_results"=>Set{String}(),"withdrawn"=>Set{String}(),
        "next_attempt_us"=>D(a=>0 for a in actors),"records"=>Any[],"counts"=>D(),
        "last_prepare"=>-1,"status"=>"scheduled"),station,"trade_success_runtime")
    control["settings"]==settings || error("trade success runtime settings changed across restore")
    control["enabled"]=true
    nothing
end

function configured_trade_runtime_record!(control,event,now;kwargs...)
    control["counts"][event]=get(control["counts"],event,0)+1
    item_push!(control["records"],D("event"=>event,"us"=>now,(String(k)=>v for (k,v) in kwargs)...),
        TRADE_SUCCESS_RUNTIME_RULES.records)
end

function configured_trade_runtime_results!(control,states,now)
    for actor in control["settings"].actors
        for outcome in get(get(states[actor],"social",D()),"records",Any[])
            source=outcome["source"]
            source in control["sources"][actor] || continue
            receipt_key=actor*":"*source*":"*outcome["status"]
            receipt_key in control["seen_results"] && continue
            push!(control["seen_results"],receipt_key)
            configured_trade_runtime_record!(control,"owner_result",now;actor,outcome=deepcopy(outcome))
            parent_map=get(control["parents"],actor,nothing)
            if outcome["status"]=="exchanged" && parent_map!==nothing
                active=learning_parent_active(parent_map)
                if active!==nothing
                    learning_parent_confirm!(parent_map,active["key"],now,
                        D("source"=>source,"self_use"=>true,"understood"=>true,
                            "evidence"=>"actual_exchange_receipt","receipt_us"=>outcome["us"]))
                    learning_parent_close!(parent_map,now,"personally_completed_exchange")
                    push!(control["withdrawn"],actor);delete!(control["participants"],actor)
                    configured_trade_runtime_record!(control,"completed",now;actor,source)
                end
            end
        end
    end
end

function configured_trade_runtime_prepare!(station,states,w,foods,stores,now;
        eligible=actor->true,orientation_end_us,night_start_us,items=nothing)
    empty_result()=(participants=Set{String}(),added=0,supplies=Any[])
    configured_trade_runtime_enabled(station) || return empty_result()
    control=station["trade_success_runtime"];settings=control["settings"]
    control["last_prepare"]==now && return (participants=copy(control["participants"]),added=0,supplies=Any[])
    control["last_prepare"]<=now || error("trade training clock rewind")
    control["last_prepare"]=now;empty!(control["participants"])
    start_us=(settings.day-1)*settings.day_us+orientation_end_us
    finish_us=min(start_us+settings.duration_us,(settings.day-1)*settings.day_us+night_start_us)
    control["start_us"]=start_us;control["finish_us"]=finish_us
    now<start_us && return empty_result()
    # Late delivery remains its own receipt, never a classroom success injection.
    now<=finish_us+ITEM_OFFER_TTL_US && configured_trade_runtime_results!(control,states,now)
    if now>=finish_us
        if control["status"]!="finished"
            foreach(map->learning_parent_close!(map,now,"configured_training_window_ended"),values(control["parents"]))
            control["status"]="finished"
            configured_trade_runtime_record!(control,"window_ended",now)
        end
        return empty_result()
    end
    control["status"]="active";supplies=Any[];added=0
    for (index,actor) in enumerate(settings.actors)
        actor in control["withdrawn"] && continue
        own_pending=get(get(states[actor],"social",D()),"pending",nothing)
        external=own_pending!==nothing && !(own_pending["source"] in control["sources"][actor])
        external|=items!==nothing && any(offer->(offer["target"]==actor || offer["proposer"]==actor) &&
            now<offer["expires_us"] && !(offer["id"] in control["offer_ids"]),values(items["offers"]))
        parent_map=get(control["parents"],actor,nothing)
        if !eligible(actor) || external || !body_alive(w.bodies[actor]) ||
                body_demand(w.bodies[actor])>SOCIAL_LEARNING_PARENT_RULES.max_demand
            parent_map===nothing || learning_parent_pause!(parent_map,now,"body_sleep_work_or_obligation")
            continue
        end
        if parent_map===nothing
            parent_map=D();control["parents"][actor]=parent_map
            learning_parent_begin!(parent_map,"trade-practice:$(settings.day):$actor",now;
                forecast_seconds=settings.duration_us/1e6,strength=SOCIAL_LEARNING_PARENT_RULES.strength)
        end
        push!(control["participants"],actor)
        # 一度だけの教官教材供給。本人が拠点に来てから個人倉庫へ入れる。
        # added台帳と呼出側のreplenishedを両方更新し、補充を収支外にしない。
        if !haskey(control["supplied"],actor) && item_at_home(w,settings.home,actor)
            kind=Int(isodd(index) ? RDLBody.COOKED_FISH : RDLBody.FRUIT_FOOD)
            units=settings.stock_units
            food_quality_store_add!(foods,actor,kind,2,units)
            foods.personal[actor][kind]+=units;foods.added[kind]+=units;stores[actor]+=units
            entry=D("actor"=>actor,"kind"=>kind,"quantity"=>units,"added"=>units,"day"=>settings.day-1,"us"=>now,
                "deadline"=>food_deadline(foods,kind),"configured_rule"=>"trade_success_training")
            control["supplied"][actor]=entry;push!(supplies,deepcopy(entry));added+=units
            configured_trade_runtime_record!(control,"supplied",now;actor,kind,quantity=units)
        end
    end
    (participants=copy(control["participants"]),added=added,supplies=supplies)
end

function configured_trade_runtime_plan!(station,states,items,foods,w,stores,home,yaw,actor,now,rows;
        map=nothing,gut=nothing,kitchen=nothing,relation=nothing,visual_obstacles=w.obstacles,illumination=1.,lighting=nothing)
    configured_trade_runtime_enabled(station) || return nothing
    control=station["trade_success_runtime"]
    # 通常observeはprepare後に本人宛て通知を解決する。同tickの新規選択前に
    # その結果を受け取り、済んだ親を再実行しない。学習はobserve側だけで行う。
    configured_trade_runtime_results!(control,states,now)
    control["last_prepare"]==now && actor in control["participants"] || return nothing
    parent_map=control["parents"][actor];active=learning_parent_active(parent_map)
    active===nothing && return nothing
    review=learning_parent_review!(parent_map,now)
    if review.needs_review && review.score<=0
        learning_parent_close!(parent_map,now,"forecast_reconsidered")
        push!(control["withdrawn"],actor);delete!(control["participants"],actor)
        return nothing
    end
    index=findfirst(==(actor),control["settings"].actors)
    peer=control["settings"].actors[isodd(index) ? index+1 : index-1]
    angle=360.0*(index-1)/length(control["settings"].actors)
    radius=SOCIAL_LEARNING_PARENT_RULES.arrival_radius
    target=control["settings"].home.+(radius*sind(angle),radius*cosd(angle))
    dx,dz=target.-w.positions[actor];distance=hypot(dx,dz)
    tags=D("configured_rule"=>"trade_success_training","configured_observation"=>true,
        "configured_trade_success_training"=>true,"social_vocabulary_training"=>true,
        "trade_learning_parent"=>true,"parent_goal"=>"learn","parent_key"=>active["key"])
    plan=D("action"=>"rest","method"=>"trade_practice:attend","learning_stage"=>"listen")
    if distance>SOCIAL_LEARNING_PARENT_RULES.arrival_tolerance
        sn,cs=sincosd(yaw);forward=dx*sn+dz*cs;right=dx*cs-dz*sn
        viable=filter(row->row["cost"]!==nothing && row["clear"],rows)
        if isempty(viable)
            merge!(plan,D("action"=>"scan","method"=>"trade_practice:look_for_access",
                "scan_angle"=>SYMBOL_MEETING_RULES.view_turn_degrees,"learning_stage"=>"look"))
        else
            row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),
                right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
            merge!(plan,D("action"=>"walk","method"=>"trade_practice:approach","direction"=>parse(Int,row["ref"]),
                "learning_stage"=>"approach","learning_target"=>D("forward"=>forward,"right"=>right,"distance"=>distance)))
        end
    elseif peer in control["participants"]
        observed=item_visible(items,w,home,actor,yaw,now;open_stores=false,foods,visual_obstacles,illumination,lighting)
        filter!(==(peer),observed["trade_partners"])
        filter!(offer->offer["id"] in control["offer_ids"] && offer["proposer"]==peer,observed["incoming"])
        # 作者設定の公開提示。指定教材kind/capだけで、相手の全倉庫ではない。
        supplied=get(control["supplied"],peer,nothing)
        if supplied!==nothing && peer in observed["trade_partners"]
            kind=supplied["kind"]
            observed["announced_food_offers"]=D(peer=>Dict(kind=>min(TRADE_SUCCESS_RUNTIME_RULES.displayed_cap,foods.personal[peer][kind])))
        end
        incoming=!isempty(observed["incoming"])
        if incoming || now>=control["next_attempt_us"][actor]
            !incoming && (control["next_attempt_us"][actor]=now+TRADE_SUCCESS_RUNTIME_RULES.attempt_interval_us)
            selected=item_social_plan!(states[actor],observed,w.bodies[actor],gut,foods.personal[actor],now;map,kitchen,relation)
            if selected!==nothing
                push!(control["sources"][actor],selected["source"])
                selected["learning_stage"]="exchange";plan=selected
                configured_trade_runtime_record!(control,"selected",now;actor,action=plan["action"],source=plan["source"],
                    partner=plan["partner"],expected=plan["expected"],terms=get(plan,"terms",nothing))
            else
                configured_trade_runtime_record!(control,"not_selected",now;actor)
            end
        end
    end
    merge!(plan,tags)
end

function configured_trade_runtime_receipt!(station,actor,plan,receipt,now)
    configured_trade_runtime_enabled(station) && get(plan,"configured_trade_success_training",false) || return nothing
    control=station["trade_success_runtime"]
    receipt["status"]=="offered" && push!(control["offer_ids"],receipt["offer_id"])
    configured_trade_runtime_record!(control,"executed",now;actor,receipt=deepcopy(receipt))
end

function configured_trade_runtime_step!(station,states,actor,plan,now;energy=0.)
    configured_trade_runtime_enabled(station) && get(plan,"trade_learning_parent",false) || return nothing
    control=station["trade_success_runtime"]
    learning_parent_step!(control["parents"][actor],plan["parent_key"],now;
        elapsed=1.,energy,stage=get(plan,"learning_stage","listen"))
    configured_trade_runtime_results!(control,states,now)
end

function configured_trade_runtime_snapshot(station)
    configured_trade_runtime_enabled(station) || return nothing
    snapshot=deepcopy(station["trade_success_runtime"])
    snapshot["count_scope"]="cumulative_since_setup"
    snapshot["total_counts"]=pop!(snapshot,"counts")
    snapshot["records_scope"]="latest_bounded_records"
    snapshot
end
