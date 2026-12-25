# 暫定の目的切替。食料探索中は直接見えている採取対象を局所的な
# 到着候補とする。将来は探索継続と接近の見込みを経験から比較する。
# 採取の成否・釣り場・未観測の残量をここで推定しない。
configured_food_observation(v)=get(v,"acquisition","pickup")=="pickup" &&
    haskey(v,"ref") && v["ref"]!==nothing && haskey(v,"distance") &&
    haskey(v,"forward") && haskey(v,"right")

function configured_visible_food_approach(map,visible,choice,committed_ref)
    isempty(visible) && return false
    committed_ref===nothing || return false
    choice!==nothing && choice["technique"]=="fishing" && return false
    arrival=map["goal_arrival"]["food"]
    arrival["cooldown"]==0 || return false
    if haskey(map,"daily_plan")
        plan=map["daily_plan"]["active"]
        plan!==nothing && plan["choice"]=="home" && return false
    end
    any(configured_food_observation,visible)
end
