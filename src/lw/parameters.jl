# Owner-side cognition settings. Separate from physical ability in body/parameters.
if !isdefined(@__MODULE__, :SEARCH_ACTION_BASE)
    # 目標未視認時の従来の方向歩行・見回しと共通。目印の見やすさで上乗せしない。
    const SEARCH_ACTION_BASE=(walk=1.5,scan=2.)
end
if !isdefined(@__MODULE__, :HARVEST_INTAKE_RULES)
    # 採取後の本人の見込み。帰路の手掛かりがない場合は既存の加工見込みと同じ秒数。
    # 実食量の残差は1日1標本、時間見込みと同じ暫定学習率。履歴は判断回数で制限する。
    const HARVEST_INTAKE_RULES=(unknown_return_seconds=128.,history_limit=64,learning_rate=.2)
end
if !isdefined(@__MODULE__, :FOOD_SIGHTING_RULES)
    # 視認のみの場所に対する暫定の確信度。再視認を採取成功として積み増さない。
    const FOOD_SIGHTING_RULES=(confidence=.5,)
end
if !isdefined(@__MODULE__, :FOOD_AREA_RULES)
    # 採取先の暫定認識。近い方の推定距離×係数以内を同じ一帯とする。
    # 粗/細の比は地形の連結幅に合わせる。手元（既存の採取圏、LW単位）は個別に扱う。
    # 代替先は次点の半分まで。地点数だけで一帯の価値を際限なく増やさない。
    const FOOD_AREA_RULES=(coarse_fraction=.5,fine_fraction=.2,reach_lw=1.25,backup_weight=.5)
end
if !isdefined(@__MODULE__, :TIME_FORECAST_RULES)
    # 暫定認知近似。秒数は計測単位であり、中心値を厳密な締切にしない。
    # 初期余白は4秒または中心の半分。経験後は比率の散らばりを学ぶ。
    # review_residual_stepは正規化された遅延差の再検討粒度で、行動期限ではない。
    const TIME_FORECAST_RULES=(minimum_seconds=1.,minimum_margin_seconds=4.,
        initial_spread_ratio=.5,learning_rate=.2,review_residual_step=.25)
end
if !isdefined(@__MODULE__, :SUGAR_FORECAST_RULES)
    # 暫定認知近似。糖の不足をreference Eで正規化し候補費用にする。
    # 脂肪動員を予測しない保守的な食事期限であり、生存限界ではない。
    const SUGAR_FORECAST_RULES=(cost_gain=2.,)
end
# Guards support the existing component-level include entrypoints.
if !isdefined(@__MODULE__, :TASK_WAIT_RULES)
    # Seconds: mirrors the existing social observe packet visibility window.
    # This does not extend message lifetime or grant access to an unseen reply.
    const TASK_WAIT_RULES=(message_seconds=3.,)
end
if !isdefined(@__MODULE__, :FATIGUE_FORECAST_RULES)
    # Initial cognitive calibration, not a physical stop threshold. Seconds and
    # dimensionless strain: onset starts a smooth cost; completion discounts by delay.
    const FATIGUE_FORECAST_RULES=(onset=.8,scale=.2,delay_seconds=64.,unknown_seconds=128.,
        continue_prior=2.,risk_gain=8.,record_limit=64)
end
if !isdefined(@__MODULE__, :HUNGER_FORECAST_RULES)
    # Cognition calibration: reserve points, seconds, dimensionless response.
    # Smooth onset at 80; a 20-point deficit gives unit pressure. Not physiology.
    # delay_scale normalizes delay and discounts delayed relief (seconds).
    # Reconsideration uses TIME_FORECAST_RULES.review_residual_step in H units.
    const HUNGER_FORECAST_RULES=(onset=80.,scale=20.,power=2.,delay_scale=64.)
end
if !isdefined(@__MODULE__, :AID_RESOURCE_RULES)
    # Owner-side initial hypotheses, not the peer's private need or intent.
    const AID_RESOURCE_RULES=(store_access_weight=.75, unknown_availability=.5,
        faded_weight=.5, distress_retention=2., reply_window_us=5_000_000)
end
if !isdefined(@__MODULE__, :ACQUISITION_TRIAL_RULES)
    # Bounded diagnostic terminal trials/actor, not a behavioral stopping limit.
    const ACQUISITION_TRIAL_RULES=(history_limit=64,)
end
if !isdefined(@__MODULE__, :TASK_ATTENTION)
    const TASK_ATTENTION=(review_us=64_000_000,reserve_change=2,motion_range=8.,motion_speed=.05)
    # Range: world distance; speed: distance/tick; reserve_change: reserve points.
    # Shared provisional calibration, not individual learning or endocrine dynamics.
    const FOOD_SECURITY_RULES=(anxiety_gain=4,anxiety_band=.25,anxiety_power=2,
        reserve_floor=70.,request_reserve_floor=70,raw_residual_band=.1,request_interval_us=64_000_000,
        forecast_interval_us=64_000_000,self_reliance_weight=4)
end
if !isdefined(@__MODULE__, :SEARCH_PLACE_RULES)
    # Provisional observation-strength priors, not world stock or a blacklist.
    # Fine scan is one evidence unit; passing/coarse/incomplete views count less.
    const SEARCH_PLACE_RULES=(prior=.5,partial=.25,coarse=.25,normal=.5,pass=.02,confirmed_empty=1.)
end
if !isdefined(@__MODULE__, :SEARCH_FRONTIER_RULES)
    # 暫定の本人用探索地図。2 LW四方は数歩をまとめる。目印の先へ一区画分を見込む。
    # 未調査で最大3倍の相対重み。区画上限は個人ごとの保存量を制限する。
    const SEARCH_FRONTIER_RULES=(cell_lw=2.,unknown_gain=2.,max_cells=1280)
end
