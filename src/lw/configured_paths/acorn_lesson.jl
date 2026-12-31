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
