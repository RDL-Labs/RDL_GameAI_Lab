# 暫定固定。季節島の場所記憶試験専用。通常の鹿では無効。
# 四季の区別を暦から与える近道。将来は日長・草の変化など本人の観測へ。
# guide=nothing が既定。明示時だけ前半は夏・後半は冬の教材座標と
# 現在地から歩行方向への弱い勾配を作る。年ごとの係数終了後は参照しない。
# 経験の代用とせず、将来は経験個体への追従に置換する。結果は migration.json。
const DEER_MIGRATION_GUIDE=(strength=.36,years=(1.,.5))
function configured_deer_season(day)
    1+div(mod(day-1,ISLAND_YEAR.days),ISLAND_YEAR.days÷4)
end
function configured_deer_guide(guide,elapsed_days,season)
    cfg=DEER_MIGRATION_GUIDE
    year=1+div(elapsed_days,ISLAND_YEAR.days)
    (guide===nothing || year>length(cfg.years)) && return nothing
    (;target=season<=2 ? guide.summer : guide.winter,scale=cfg.years[year])
end
function configured_deer_pull(lesson,origin)
    lesson===nothing && return (0.,0.)
    DEER_MIGRATION_GUIDE.strength.*lesson.scale.*place_bearing(lesson.target.-origin)
end
