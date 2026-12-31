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

# 暫定固定・左右の慣習が異なる4人組を混ぜる局所試験のみ。既定無効。
# 交流の頻度だけを比較するため、出身を使って対面相手を組む。左右の判断は
# configured_peer_passage と同じ。出身・多数派・相手の癖は本人へ渡さない。
# 7回で全員と会うか、7回中1回だけ外の人と会う。120巡で後者も各30回。
# 未統一の組のみ同じ初期状態から10倍の巡数まで延長して経過を調べる。
# 記録は outputs/peer-passage/mixing.json。将来は実際の道での遭遇へ置換。
function configured_peer_mixing(body_action;enabled=false)
    enabled || return nothing
    training=configured_peer_passage(body_action;enabled=true)
    (;training,cycles=120,extension=10,contacts=(:all,:occasional),seed=training.seed+training.villages)
end

# 暫定固定・四軒村の外出試験だけ。通常LWは未接続、既定で無効。
# 歩く先の近接人物を避ける既存操作がないため、本人が見た接触帯の角度と
# 予定歩行角から、一歩の横ずれ（前試験の半歩）以内にいる一人に限って
# 左右を比較する。進路変更はその一歩のみ。行き先・帰還時刻は指定しない。
# 記録は outputs/peer-passage/outing.json。将来は停止・減速と同じ場で比較。
function configured_outing_passage(body_action;enabled=false)
    enabled || return nothing
    probe=configured_peer_passage(body_action;enabled=true)
    # 半歩ならちょうど30度。asind の丸めで30度の境界を内側に含めない。
    (;sides=probe.sides,turn=round(asind(probe.offset/body_action.walk_distance)))
end

function configured_outing_peer(setting,plan,sight,heading)
    (setting===nothing || sight===nothing || plan["action"]!="walk") && return nothing
    any(k->haskey(plan,k),("learning_target","camp_trade_target","house_target","social_peer")) && return nothing
    get(plan,"safety",false) && return nothing
    peer=nothing
    for visible in sight["peers"]
        visible["contact"] || continue
        abs(rem(visible["angle"]-heading,360,RoundNearest))<setting.turn || continue
        peer===nothing || return nothing
        peer=visible["ref"]
    end
    peer
end

# 暫定固定・四軒村だけ。通常LWは未接続、既定無効。既存の操舵が人の
# 接近を評価しないため、移動時に自分の社会視野と移動記録から得た
# 接近損失を合成する。body_obstacle は視認した身体表面にも障害物の
# 距離反発を適用し、予測との大きい方を使う。false は接近予測のみの比較用。
# 操舵角はρの刻み。歩行・走行は同じ動作内で進む量を比べ、登攀は
# 実行できる着地方向だけを比べる。行き先・発動距離・左右は指定しない。
# 時間尺度と損失は今後本人の経験から推定。記録は
# outputs/peer-passage/ の movement.json と movement_follow.json。
function configured_peer_gradient(body_action,radius;enabled=false,body_obstacle=true)
    enabled || return nothing
    step=body_action.walk_distance
    (;step,body_obstacle,diameter=2radius,angles=(11.25,22.5,33.75,45.),paces=(1.,.5,0.),
      loss=2step,lookahead=2.,bearing_half_bin=7.5)
end

# 暫定固定・四軒村の接触試験だけ。通常LW・既定は無効。身体接触が
# 移動費用へ届く経路がないため、enabled で世界の非貫通を接続し、
# pain で直前の1秒の身体感覚を次の一歩の費用に接続する。押し合う
# 速さを通常歩速（LW/秒）で規格化。向きや停止を指定しない。
# 持続は今後の身体モデルで置換。記録は outputs/peer-passage/pain.json。
function configured_body_contact(body_action;enabled=false,pain=false)
    enabled || return nothing
    (;pain,reference_speed=body_action.walk_distance)
end

# 暫定固定・四軒村だけ。通常LW未接続、既定OFF。本人の関係MBを快適な
# 間隔へ換算する経験がまだないため、未知の人には通常歩幅1歩分（LW）
# だけ視覚反発の範囲を広げる。見慣れただけでは半分までしか縮めない。
# 移動方向、接触半径、痛みは指定しない。将来は対面経験から幅を推定する。
# 比較記録は outputs/peer-passage/space.json。
function configured_personal_space(body_action;enabled=false)
    enabled || return nothing
    (;unfamiliar_margin=body_action.walk_distance,familiarity_credit=.5)
end

# 暫定固定・四軒村の局所比較だけ、既定無効。自由行動では同時刻・同位置で
# 走者を交代できないため、指定した一歩だけ歩行案を走行案に置き換える。
# 回避の選択、実行可否、身体の消費は変更しない。自然な走行例を得たら撤去。
# 記録先 outputs/peer-passage/relative_motion.json。動体の速度推定上限は人の走幅。
function configured_running_pass(body_action,runner,t;enabled=false,relative=false,speed_only=false)
    enabled || return nothing
    (;runner,t,relative,speed_only,max_step=body_action.run_distance)
end
function configured_running_step!(plan,actor,t,setting)
    setting===nothing && return false
    actor==setting.runner && t==setting.t && plan["action"]=="walk" || return false
    plan["action"]="run"
    delete!(plan,"approach_span")
    true
end

# 暫定固定・四軒村の相手別比較だけ。既定無効。自由行動ではBとの接触と
# 果実譲渡の機会を独立にそろえられないため、過去の一歩と譲渡操作を
# 各4回まで再現する。受領の成否は世界、接触の認識は本人の観測による。
# 次の移動案・援助先は指定しない。自然な履歴に置換するまでの設定。
# 記録先 outputs/peer-passage/passage_trust.json。
function configured_passage_history(;enabled=false)
    enabled || return nothing
    (;seed=20261007,t=25,rounds=4)
end

# 暫定固定・四軒村の比較のみ、既定無効。接触の寄与を切り分けるため
# neutral は未経験の余白を保ち、clear_only は視認した離隔だけを採用。
# learned は本人の接触・離隔を両方使う。実行中の遭遇、左右、行き先は
# 指定しない。比較用の制限は通常運転へ持ち込まない。
# 記録先 outputs/peer-passage/trust-outings/。
function configured_passage_outing(mode;enabled=false)
    enabled || return nothing
    mode in (:neutral,:clear_only,:learned) || throw(ArgumentError("passage comparison"))
    (;mode,use_memory=mode!=:neutral,include_touch=mode!=:clear_only)
end

# 暫定固定・既定無効。未経験からの試行では接触の帰属機会が少ないため、
# 過去に接触した一歩まで以前の親しさ高の視覚幅を再現。次の一歩から
# 両条件で過去の親しさを外し、接触の学習だけを比較。接触は指定しない。
# 自然な再遭遇が十分なときは不要。記録先 outputs/peer-passage/trust_replay.json。
function configured_passage_replay(scene,mode;enabled=false)
    enabled || return nothing
    (;through=scene.t,prior=:all_close,setting=configured_passage_outing(mode;enabled=true))
end
