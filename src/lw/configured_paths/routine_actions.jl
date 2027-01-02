# Scenario policies retained for compatibility; these are not learned MB decisions.
# 暫定固定: 非MB実行用の旧疲労停止。MB版はfatigue_forecastで置換。
# 新規既定経路には使わず、身体限界とは区別する。
configured_legacy_fatigue_continue(body)=body.strain<CONFIGURED_LIMITS.navigation_rest_strain && body_alive(body)
configured_plan(action,rule;kwargs...)=D("action"=>action,"configured_rule"=>rule,(string(k)=>v for (k,v) in kwargs)...)

# 暫定固定: 四軒村の終日試験だけ fixed_night_wait=true（-AllowNightActivity で解除）。
# 夜間の手掛かり不足による徘徊と活動限界の再抽選を保留する。参照は時計の phase のみ。
# 睡眠・行動不能・安全対応は既存経路を優先。前行動の照合後に待機し、新規の移動試行を作らない。
# day.json の conditions、views.rule と通常イベントに記録。将来は暗所の見通しと安全性のMB判断へ置換。
configured_village_night_wait(phase;enabled=false)=enabled && phase=="night"
configured_village_wait_plan()=configured_plan("rest","night_wait";method="night_wait",
    selection_mode="configured",configured_observation=true)

function configured_routine_priority(hungry,edible,can_eat,at_home,stock,phase,local_us,quiet_us,pending,overrides;enabled=true,at_store=at_home)
    enabled || return nothing
    hungry && edible && can_eat && return configured_plan("eat","immediate_meal")
    at_store && hungry && stock>0 && return configured_plan("retrieve","hungry_store_retrieve")
    # 暫定固定: configured_routine_actions=true (既定)。観測済み拠点内だけで
    # clock.quiet_night_us以後の休息を優先する。外の帰還を時刻だけで止めない。
    # configured_rule=quiet_nightに記録。将来は安全経験・身体要求のMB選択へ置換。
    at_home && phase=="night" && local_us>=quiet_us && !overrides.bypass_scheduled_rest && return configured_plan("rest","quiet_night")
    pending && !overrides.bypass_social_wait && return configured_plan("rest","pending_social_reply")
    nothing
end
function configured_navigation_priority(returning,at_home,inventory,phase,overrides;enabled=true,allow_rest=true)
    enabled || return nothing
    # A deferred daytime break must not be reinstated by empty-handed home service.
    returning && at_home && (inventory>0 || allow_rest) && return configured_plan(inventory>0 ? "deposit" : "rest","home_service")
    # Morning phase alone does not stop ongoing navigation. Fatigue/rest remains
    # an ordinary bodily choice; initial training is handled separately.
    nothing
end
const FOOD_PICKUP_REACH=1.25 # LW, existing observed reach for harvesting
# 暫定固定: configured_routine_actions (既定true)。食料目的で選択済みの対象が
# 観測上手の届く範囲なら、最後の取得動作の再選択を省く。通常の帰還中は無効。
# 四軒村 -AcornDetour / -FoodDetour では帰還の子候補にも同じ間合いを提示し、直帰と比較する。
# targetの距離・参照と落とし物の参照のみ使用。在庫と遮蔽は世界が実行時に検査。
# configured_rule=near_food_work。四軒村 -AcornReach (既定無効) は実までの
# 観測距離と発動をacorn.actorsのpickup_logへ記録。将来は手伸ばしの見込みへ。
function configured_food_contact(target,origins=nothing)
    target["distance"]<=FOOD_PICKUP_REACH || return nothing
    action=origins!==nothing && haskey(origins,target["ref"]+1) ? "recover" : "pickup"
    configured_plan(action,"near_food_work";food_ref=target["ref"])
end
function configured_near_food(returning,target,origins;enabled=true)
    enabled && !returning && target!==nothing || return nothing
    configured_food_contact(target,origins)
end
function configured_legacy_navigation(returning,home,moves,origins)
    returning && home===nothing && return configured_plan("scan","legacy_unseen_home")
    visible=moves["visible"];target=returning ? home : isempty(visible) ? nothing : first(visible)
    p=configured_near_food(returning,target,origins);p!==nothing && return p
    scored=[r for r in moves["energy"]["rows"] if r["cost"]!==nothing]
    isempty(scored) && return configured_plan("scan","legacy_no_step")
    sort!(scored,by=r->begin
        ang=deg2rad(Float64(ANGLES[parse(Int,r["ref"])+1]))
        target===nothing ? r["cost"] : hypot(target["forward"]-cos(ang),target["right"]-sin(ang))
    end)
    configured_plan("walk","legacy_local_steering";direction=parse(Int,first(scored)["ref"]))
end
configured_legacy_generosity(actor)=actor!="npc_b"
configured_work_candidate(plan,question)=merge(plan,D("method"=>"work","priority"=>5.,"question"=>question))
function configured_camp_learning_rest(enabled,tour_completed,place_complete,at_home)
    enabled && tour_completed && !place_complete && at_home || return nothing
    merge(configured_plan("rest","camp_learning_rest"),D("method"=>"configured_camp_place_rest","configured_observation"=>true,"configured_place_rest"=>true))
end
