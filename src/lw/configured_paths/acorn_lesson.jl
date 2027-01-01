# 暫定固定。四軒村RGB-D局所試験の configured_acorn_lesson（既定false）。
# 自律的な教材選びと伝達を分離するため、教官の指さし、集合視点、実演順を
# 指定する。参照するのは教材の位置と両者の立ち位置。採取の成否は世界で確認。
# 観察結果は lesson に記録。実習・別の木では学習者の視線、移動、採取を
# 指定しない。将来は相手の理解に基づく実演と、実際の引率に置き換える。
function configured_acorn_lesson(;enabled=false)
    enabled || return nothing
    tree=(0.,5.)
    (;tree, pupil_far=(0.,0.), pupil_near=tree.+(0.,-1.25),
      teacher=tree.+(.68,-.67), sequence=(:point,:show,:reach,:display))
end

# 暫定固定・検査専用。-AcornApproach の対照だけ（既定無効）。
# 354秒のDは帰還中で接近を試さないため、その時に見えた実を採る目的を仮定。
# 参照は本人の観測と時刻のみ。見失い・取得試行・他の行動への割込で終了。
# 進路・歩数・成否を指定しない。acorn.actors の decisions に記録。
# 将来、帰還中の立ち寄りを本人が比較できれば、その選択で検証する。
const ACORN_GOAL_CASE=(actor="npc_d",sec=354)
function configured_acorn_goal!(eye,actor,sec,visible,available;enabled=false)
    enabled && actor==ACORN_GOAL_CASE.actor || return false
    old=pop!(eye,"goal_probe",nothing)
    available || return false
    sec==(old===nothing ? ACORN_GOAL_CASE.sec : old.sec+1) || return false
    i=findfirst(v->v["appearance"]=="brown_capped_ovoid" &&
        (old===nothing || v["ref"]==old.ref),visible)
    i===nothing && return false
    eye["goal_probe"]=(;sec,ref=visible[i]["ref"])
    true
end
