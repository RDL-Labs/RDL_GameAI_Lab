# 暫定固定: scene.configured_tasting_one_day=false (既定)。初日の実食研修。
# 既存世界の可食5形態を順に試し、通常のretrieve/eat/can_ingestと味学習を使う。
# 順序と不足分の試供品は作者の設定であり、自律的な選好・学習済み知識ではない。
# 実行可能な試食を優先する。消化待ちの間は研修を未完のまま見学等へ譲る。
# 将来は教える相手・試食への関心・教材の受渡へ置換。旧3日研修とは排他。
# 暫定固定: begin!のany_quality=falseが既定。加工実演研修との併用時だけtrueにし、
# 自分で作ったQ1等の実食も同じ食品形態の試食として数える。品質別味記憶は統合しない。
const ONE_DAY_TASTING_RULES=(kinds=(1,3,4,7,8),quality=2,sample_quantity=1)
function configured_one_day_tasting_begin!(map,now;any_quality=false)
    any_quality isa Bool || error("one-day tasting quality mode")
    get!(() -> D("started_us"=>now,"completed_us"=>nothing,
        "kinds"=>collect(ONE_DAY_TASTING_RULES.kinds),"any_quality"=>any_quality,"records"=>Any[]),map,"one_day_tasting")
end
configured_one_day_tasting_any_quality(map)=get(get(map,"one_day_tasting",D()),"any_quality",false)
function configured_one_day_tasting_tasted(map,kind)
    configured_one_day_tasting_any_quality(map) || return configured_tasted(map,kind)
    experiences=get(map,"food_taste_experiences",D())
    any(q->get(get(experiences,food_taste_key(kind,q),D()),"samples",0)>0,1:4)
end
function configured_one_day_tasting_available(map,foods,actor,kind)
    if !configured_one_day_tasting_any_quality(map)
        quality=ONE_DAY_TASTING_RULES.quality
        return (;held=food_held_quality(foods,actor,kind,quality),quality,
            stored=food_stored_quality_count(foods,actor,foods.personal[actor],kind,quality)>0)
    end
    # 暫定教材選択: 手持ちの現物順を優先し、次に在庫にある品質を番号順に扱う。
    # 味の好みや品質評価による選択ではなく、将来は本人の試食候補比較へ置換する。
    material_index=findfirst(==(kind),foods.inventory[actor])
    material_index!==nothing && return (;held=true,quality=food_quality(foods,actor,material_index),stored=false)
    stored_quality=findfirst(q->food_stored_quality_count(foods,actor,foods.personal[actor],kind,q)>0,1:4)
    (;held=false,quality=stored_quality===nothing ? ONE_DAY_TASTING_RULES.quality : stored_quality,
        stored=stored_quality!==nothing)
end
configured_one_day_tasting_active(map)=haskey(map,"one_day_tasting") && map["one_day_tasting"]["completed_us"]===nothing &&
    get(map["one_day_tasting"],"interrupted_us",nothing)===nothing
# Only the daytime lesson is an unfinished house obligation. At night it must
# not repeatedly wake the house or prevent the ordinary sleep gate from starting.
configured_one_day_tasting_house_busy(map,now,day_us,night_us;sleeping=false)=
    configured_one_day_tasting_active(map) && !sleeping && mod(now,day_us)<night_us
function configured_one_day_tasting_finish!(map,now)
    configured_one_day_tasting_active(map) || return
    all(k->configured_one_day_tasting_tasted(map,k),ONE_DAY_TASTING_RULES.kinds) || return
    map["one_day_tasting"]["completed_us"]=now
end
function configured_one_day_tasting_close!(map,now)
    configured_one_day_tasting_active(map) || return
    configured_one_day_tasting_finish!(map,now)
    configured_one_day_tasting_active(map) || return
    # 暫定研修の一日期限。未完了を成功とせず、期限切れ試供品の取得を繰り返さない。
    lesson=map["one_day_tasting"]
    lesson["interrupted_us"]=now;lesson["reason"]="day_ended_before_all_tasted"
    lesson["missing_kinds"]=[k for k in ONE_DAY_TASTING_RULES.kinds if !configured_one_day_tasting_tasted(map,k)]
end
function configured_one_day_tasting_supply!(maps,foods,stores,ledger,now;shared_stores=false)
    foods!==nothing && !shared_stores || error("one-day tasting requires personal typed stores")
    total=0
    for actor in sort!(collect(keys(maps)))
        haskey(maps[actor],"one_day_tasting") || continue
        haskey(stores,actor) || error("unknown tasting owner")
        for kind in ONE_DAY_TASTING_RULES.kinds
            any(r->get(r,"source",nothing)=="one_day_tasting_sample" && r["actor"]==actor && r["kind"]==kind,ledger) && continue
            material=configured_one_day_tasting_available(maps[actor],foods,actor,kind)
            available=configured_one_day_tasting_tasted(maps[actor],kind) || material.held || material.stored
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
    index=findfirst(k->!configured_one_day_tasting_tasted(map,k),ONE_DAY_TASTING_RULES.kinds)
    kind=ONE_DAY_TASTING_RULES.kinds[index]
    material=configured_one_day_tasting_available(map,foods,actor,kind)
    material.held && !can_eat && return nothing
    action=material.held ? "eat" : "retrieve"
    D("action"=>action,"food_kind"=>kind,"food_quality"=>material.quality,
        "method"=>"one_day_tasting:$kind","configured_rule"=>"one_day_tasting","configured_observation"=>true)
end
function configured_one_day_tasting_result!(map,plan,status,kind,now;liking=nothing)
    configured_one_day_tasting_active(map) || return
    teaching_meal=configured_one_day_tasting_any_quality(map) && get(plan,"configured_rule",nothing)=="processing_teaching_taste"
    (get(plan,"configured_rule",nothing)=="one_day_tasting" || teaching_meal) && get(plan,"action",nothing)=="eat" && status=="ate" || return
    kind==get(plan,"food_kind",nothing) && kind in ONE_DAY_TASTING_RULES.kinds && configured_one_day_tasting_tasted(map,kind) || return
    index=findfirst(==(kind),ONE_DAY_TASTING_RULES.kinds)
    # The opt-in processing course tastes its demonstrated products first.
    # Other courses keep their authored order; knowledge still requires eating.
    (teaching_meal || all(k->configured_one_day_tasting_tasted(map,k),ONE_DAY_TASTING_RULES.kinds[1:index-1])) || return
    records=map["one_day_tasting"]["records"]
    any(r->r["kind"]==kind,records) || push!(records,D("kind"=>kind,"us"=>now,"liking"=>liking))
    configured_one_day_tasting_finish!(map,now)
end
