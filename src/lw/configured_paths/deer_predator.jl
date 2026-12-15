# 暫定固定。通常LWでは無効。捕食対象の違いを比較する局所実験でのみ、
# eligible のID（幼獣のみ／全頭）を視覚・接触に使う。将来は外見や捕獲見込みに置換。
# 鹿には標的を知らせず、位置と相対寸法（silhouette_scale 既定1）を感覚判定にだけ渡す。
# 実験ごとの JSON の trace に記録。追跡・衝突・捕獲率は既存の放牧用モデル。
# The predator's eligibility mask is separate from the herd's live roster.
# P.advance! checks the entire contact segment, not just the chosen target.
function configured_deer_predator(herd,eligible,point,heading,seed;silhouette_scale=1.)
    prey=falses(length(herd.alive))
    for id in eligible
        prey[id]=herd.alive[id]
    end
    cfg=(predator_count=1,predator_position=point)
    predator=LWGrazing.configured_wildlife_predator(herd.world,herd.animals,cfg,seed)
    predator.body.heading=predator.gaze=heading
    (;world=herd.world,animals=herd.animals,alive=prey,life=nothing,predator,silhouette_scale)
end

function configured_deer_encounter!(herd,encounter;on_choice=nothing,flight_mode=:legacy)
    t=herd.tick
    predator=encounter.predator.body
    origin=(predator.x,predator.z)
    encounter.alive .&= herd.alive
    LWGrazing.configured_wildlife_predator_plan!(encounter,t)
    target=predator.target
    mode=predator.state
    observations=LWGrazing.DeerHerd.step!(herd;stimulus=origin,on_choice,flight_mode,
                                         silhouette_scale=encounter.silhouette_scale)
    encounter.alive .&= herd.alive
    captures=predator.captures
    LWGrazing.configured_wildlife_predator_advance!(encounter,t)
    victim=0
    if predator.captures>captures
        victim=last(encounter.predator.events).id
        herd.alive[victim]=herd.calling[victim]=herd.moved[victim]=false
    end
    (;observations,target,mode,origin,victim)
end
