# 暫定固定・四軒村の局所比較専用。通常LWからは読み込まない。
# 通過動作の前後速度を学ぶ記録がないため、歩行比で必要な水平速度を仮置きする。
# 歩行/走行を入口と出口で揃え、迂回中の歩行への減速も同じ尺度で検査する。
# 0.10 は歩行→停止→歩行を歩行距離0.2相当とする仮説（実カロリーではない）。
# 比較の選択や学習結果を固定しない。transition=nothing で従来の見積もり。
# 記録先 outputs/log-b5/continuity.json。将来は本人の移行前後の身体観測から推定。
function configured_passage_motion(body_action;weight=.10)
    walk=1.
    run=body_action.run_distance/body_action.walk_distance
    (;walk,run,weight,approach=(step=walk,jump=run,climb=0.))
end

# 暫定固定・選択済みの直進区間だけを検査。通常LWは未接続。
# 既存観測の正面余地を使用。目的変更・進捗不足・危険等の再考は妨げない。
# 同じ観測で区間が収まる時だけ比較を省く。これは行動の上書きではない。
# 局所の有効/無効は enrolled。記録先は上記。将来は実行中の経路と
# gradient_roll の進捗・不確実性の判定から継続の可否と対象区間を受け取る。
function configured_passage_review(front,reach,segment;enrolled,reconsider)
    (!enrolled || reconsider) && return :reconsider
    (ismissing(front) || isnothing(front) || !isfinite(front) ||
        !(0 <= front <= reach) || !(0 < segment < reach)) && return :observe
    front > segment ? :continue : :inspect
end

# 暫定固定・帰路の記録再生専用。直進の継続中と確認できた時点だけを入力し、
# 他の割り込みは仮定しない。通常LWには接続しない。毎回評価 (:always)、
# 同じ計算をしつつ選択だけ先送り (:deferred)、必要時に評価 (:needed) を比較。
# 同じ一歩での差を分離する対照であり、再抽選の周期や学習則を変更しない。
# outputs/log-b5/replay.json に発動を記録。将来は実行中の経路や外界変化で再考する。
function configured_passage_replay(mode,front,reach,step)
    status=configured_passage_review(front,reach,step;enrolled=true,reconsider=false)
    mode in (:always,:deferred,:needed) || throw(ArgumentError("unknown replay mode"))
    status===:observe && return :observe
    (status===:inspect || mode===:always) && return :decide
    mode===:deferred ? :forecast : :continue
end

# 暫定固定・B7の静止場面に限る。通常LWは未接続、既定は無効。
# 後方の再観測と歩幅の実測がないため、同じ向きで直前に歩いた2歩を
# まだ空いている区間と仮定し、そのうち1歩戻る案を検査。距離は描画単位。
# 後退の採否や次の通過方法は指定しない。将来は本人の移動履歴と後方確認へ。
# 観測欠落時のやり直しは残りの直進費用1回分と仮定し、実損失での学習へ置換。
# 記録先 outputs/log-b7/recheck.json。設定を切っても欠落の見積もりは共通。
function configured_passage_recheck(rules;enabled=false)
    (;enabled,backstep=rules.walk,walked=2*rules.walk,retry_scale=1.)
end

# 暫定固定・四軒村のすれ違い局所試験だけ。通常LWには未接続、既定は無効。
# 左右の実行経験を切り分けるため、対面時の手段を同じ費用の左右に限定。
# 帰路11秒のB/Cの間隔で、各自が中点の左右に通常歩幅の半分だけ寄る。
# 毎試行で位置を戻し、4人が3回ごとに全相手と1回ずつ会う。選ぶ側は指定しない。
# 将来は実際の相対位置・通行余地・歩幅から減速や待機も含めて候補を構成する。
# 対照を含む記録は outputs/peer-passage/result.json。回数は人ごとの対面数。
function configured_peer_passage(body_action;enabled=false)
    enabled || return nothing
    (;sides=("left","right"),offset=body_action.walk_distance/2,sec=11,
      pairs=(((1,2),(3,4)),((1,3),(2,4)),((1,4),(2,3))),
      seed=20261009,villages=128,encounters=240)
end
