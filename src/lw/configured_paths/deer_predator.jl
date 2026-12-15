# 暫定固定。鹿の局所試験だけで使用し通常LWでは無効。configured_deer_predator
# の young に指定した幼獣だけを既存の視覚・捕食FSMに提示する。配置と対象区分は
# 実験入力。将来は獲物の外見・捕獲見込みの評価に置換する。鹿には危険物の
# 位置を既存の感覚判定にだけ渡し、誰が狙われたかを知らせない。
# The predator's eligibility mask is separate from the herd's live roster.
# P.advance! checks the entire contact segment, not just the chosen target.
function configured_deer_predator(herd,young,point,heading,seed)
    prey=falses(length(herd.alive))
    for child in young
        prey[child]=herd.alive[child]
    end
    cfg=(predator_count=1,predator_position=point)
    predator=LWGrazing.configured_wildlife_predator(herd.world,herd.animals,cfg,seed)
    predator.body.heading=predator.gaze=heading
    (;world=herd.world,animals=herd.animals,alive=prey,life=nothing,predator)
end

function configured_deer_encounter!(herd,encounter;on_choice=nothing)
    t=herd.tick
    predator=encounter.predator.body
    origin=(predator.x,predator.z)
    encounter.alive .&= herd.alive
    LWGrazing.configured_wildlife_predator_plan!(encounter,t)
    target=predator.target
    mode=predator.state
    observations=LWGrazing.DeerHerd.step!(herd;stimulus=origin,on_choice)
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
