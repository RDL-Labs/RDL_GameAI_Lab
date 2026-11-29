# 暫定固定: scene.configured_tasting_one_day=false (既定)。初日の実食研修。
# 既存世界の可食5形態を順に試し、通常のretrieve/eat/can_ingestと味学習を使う。
# 順序と不足分の試供品は作者の設定であり、自律的な選好・学習済み知識ではない。
# 完了まで通常の用事より研修を優先するが、安全・身体の停止条件は維持する。
# 将来は教える相手・試食への関心・教材の受渡へ置換。旧3日研修とは排他。
const ONE_DAY_TASTING_RULES=(kinds=(1,3,4,7,8),quality=2,sample_quantity=1)
function configured_one_day_tasting_begin!(map,now)
    get!(() -> D("started_us"=>now,"completed_us"=>nothing,
        "kinds"=>collect(ONE_DAY_TASTING_RULES.kinds),"records"=>Any[]),map,"one_day_tasting")
end
configured_one_day_tasting_active(map)=haskey(map,"one_day_tasting") && map["one_day_tasting"]["completed_us"]===nothing &&
    get(map["one_day_tasting"],"interrupted_us",nothing)===nothing
# Only the daytime lesson is an unfinished house obligation. At night it must
# not repeatedly wake the house or prevent the ordinary sleep gate from starting.
configured_one_day_tasting_house_busy(map,now,day_us,night_us;sleeping=false)=
    configured_one_day_tasting_active(map) && !sleeping && mod(now,day_us)<night_us
function configured_one_day_tasting_finish!(map,now)
    configured_one_day_tasting_active(map) || return
    all(k->configured_tasted(map,k),ONE_DAY_TASTING_RULES.kinds) || return
    map["one_day_tasting"]["completed_us"]=now
end
function configured_one_day_tasting_close!(map,now)
    configured_one_day_tasting_active(map) || return
    configured_one_day_tasting_finish!(map,now)
    configured_one_day_tasting_active(map) || return
    # 暫定研修の一日期限。未完了を成功とせず、期限切れ試供品の取得を繰り返さない。
    lesson=map["one_day_tasting"]
    lesson["interrupted_us"]=now;lesson["reason"]="day_ended_before_all_tasted"
    lesson["missing_kinds"]=[k for k in ONE_DAY_TASTING_RULES.kinds if !configured_tasted(map,k)]
end
function configured_one_day_tasting_supply!(maps,foods,stores,ledger,now;shared_stores=false)
    foods!==nothing && !shared_stores || error("one-day tasting requires personal typed stores")
    total=0
    for actor in sort!(collect(keys(maps)))
        haskey(maps[actor],"one_day_tasting") || continue
        haskey(stores,actor) || error("unknown tasting owner")
        for kind in ONE_DAY_TASTING_RULES.kinds
            any(r->get(r,"source",nothing)=="one_day_tasting_sample" && r["actor"]==actor && r["kind"]==kind,ledger) && continue
            available=configured_tasted(maps[actor],kind) || food_held_quality(foods,actor,kind,ONE_DAY_TASTING_RULES.quality) ||
                food_stored_quality_count(foods,actor,foods.personal[actor],kind,ONE_DAY_TASTING_RULES.quality)>0
            quantity=available ? 0 : ONE_DAY_TASTING_RULES.sample_quantity
            deadline=food_deadline(foods,kind)
            if quantity>0
                # Supplied cooked food has no observed preparation timestamp.
                food_quality_store_add!(foods,actor,kind,ONE_DAY_TASTING_RULES.quality,quantity;deadline)
                foods.personal[actor][kind]+=quantity;stores[actor]+=quantity;foods.added[kind]+=quantity
            end
            push!(ledger,D("source"=>"one_day_tasting_sample","day"=>0,"us"=>now,
                "actor"=>actor,"kind"=>kind,"added"=>quantity,"quality"=>ONE_DAY_TASTING_RULES.quality,"deadline"=>deadline))
            total+=quantity
        end
        configured_one_day_tasting_finish!(maps[actor],now)
    end
    total
end
function configured_one_day_tasting_plan(map,foods,actor,can_eat,at_home,now)
    configured_one_day_tasting_active(map) || return nothing
    configured_one_day_tasting_finish!(map,now)
    configured_one_day_tasting_active(map) || return nothing
    at_home || return nothing # Never retrieve remotely or override safety displacement.
    index=findfirst(k->!configured_tasted(map,k),ONE_DAY_TASTING_RULES.kinds)
    kind=ONE_DAY_TASTING_RULES.kinds[index]
    held=food_held_quality(foods,actor,kind,ONE_DAY_TASTING_RULES.quality)
    action=held ? (can_eat ? "eat" : "rest") : "retrieve"
    D("action"=>action,"food_kind"=>kind,"food_quality"=>ONE_DAY_TASTING_RULES.quality,
        "method"=>"one_day_tasting:$kind","configured_rule"=>"one_day_tasting","configured_observation"=>true)
end
function configured_one_day_tasting_result!(map,plan,status,kind,now;liking=nothing)
    configured_one_day_tasting_active(map) || return
    get(plan,"configured_rule",nothing)=="one_day_tasting" && get(plan,"action",nothing)=="eat" && status=="ate" || return
    kind==get(plan,"food_kind",nothing) && kind in ONE_DAY_TASTING_RULES.kinds && configured_tasted(map,kind) || return
    index=findfirst(==(kind),ONE_DAY_TASTING_RULES.kinds)
    all(k->configured_tasted(map,k),ONE_DAY_TASTING_RULES.kinds[1:index-1]) || return
    records=map["one_day_tasting"]["records"]
    any(r->r["kind"]==kind,records) || push!(records,D("kind"=>kind,"us"=>now,"liking"=>liking))
    configured_one_day_tasting_finish!(map,now)
end
