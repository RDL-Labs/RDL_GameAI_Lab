# 主要機能の接続状況

確認日: **2026-12-06**。文書整理時の基準: **`7f0c8dc`**。同日の表情接続 **`e94a1c8`** と10日＋継続30日結果を該当行へ追記。2026-12-07に共有釣り竿の接続範囲を追記。対象は主にJulia LWと、その周辺の実験・表示経路。
これは主要機能の接続先と確認範囲の案内であり、全関数・全設定・全実験を検査した一覧ではない。

[現在の方針](policy/CURRENT.md) · [分野別文書索引](INDEX.md) · [リポジトリ案内](REPOSITORY_GUIDE.md)

## 読み方

- **規範**は[現行の共通方針](policy/CURRENT.md)。[原文](design/RDL_Common_Relational_Policy.md)には経緯も残す。共通の関係・要求・見込み・費用・候補自身のHによる比較を目指すことと、全経路が移行済みであることは別。
- **通常LW接続**は `run_integrated → lw_day` から到達する実装があること。既定ON、全入力での発火、長期効果の確認を意味しない。領域間の優先や候補生成の仮置きも残る。
- 表の**既定**は特記しない限り、現行 `scene` / `config` から値を省略した場合。新規CLIの既定、保存済み入力、実験ランナーによる設定を区別する。設定間の依存条件もある。
- **記録**はリンク先が報告する版・条件・検査範囲。今回その実験を再実行したり、リポジトリ外の保存状態を再監査したりしていない。文書名の「局所」「Local」だけで現行の未接続を判断しない。

入口は [native.jl](../integrations/lightweight_julia/native.jl)、設定変換は [integrated.jl](../src/lw/simulation/integrated.jl)、主な依存条件・呼出しは [day.jl](../src/lw/simulation/day.jl) にある。
新規CLIは小規模構成で、`mb_simulation` 等はOFF。`continuous_descent` は新規CLIでONだが、保存入力にキーがなければOFFとして読む。保存 `--spec` にCLI既定を上書きしない。

数値・係数の配置と意味は[数値設定一覧](design/LW_Parameter_Catalog.md)から実装の定義へ、固定判断・初期知識・実験介入の区分は[設定経路](design/RDL_Configured_Paths.md)へ進む。
一般の機能フラグ、世界・身体の規則、`configured_paths/` の暫定固定を同一視しない。

## 認知・選択・移動

| 機能 | 現行の接続・設定 | 確認記録と残る範囲 |
|---|---|---|
| 目印の目的別評価 | 2026-12-25、通常LWで[一般目印](../src/lw/perception/observed_cues.jl)の基礎値を通常の歩行・見回しと共通化。旧経路の未学習の形と光も同様。帰還・選択した採取先の[成功経路](../src/lw/learning/mb_goal_cues.jl)を評価し、採取先の[目撃方位](../src/lw/decision/food_sighting.jl)は未評価の目印への歩行にも反映。 | [目印検査](../experiments/julia_migration/lw_integrated/observed_cue_checks.jl)・[方位検査](../experiments/fishing/food_sighting_checks.jl)・[季節島442日目](../experiments/island_lw/README.md#goal-cue-weight-442)。見え方の異なる同方向の候補は別々に残る。 |
| 目印の点灯 | 2026-12-25、`mb_navigation_mode="goal_cues"`（MB・成功経路・一般目印が有効）で、直接目標がないときに[目的との関係から想起](../src/lw/learning/mb_cue_activation.jl)して歩行・見回し候補を生成。既知の食料源、未知探索、帰還で根拠を分ける。 | [点灯検査](../experiments/julia_migration/lw_integrated/mb_cue_activation_checks.jl)・[季節島442日目](../experiments/island_lw/README.md#goal-cue-activation-442)。既定の `explicit_join` は従来の候補生成を維持。 |
| 目印の子Hと親H | 2026-12-26、`goal_cues` では[現在の親試行のH](../src/lw/learning/mb_parent.jl)で想起幅を変える。食料の不発は移動方法へ加算しない。[距離の予測と帰還時の目印の評価](../src/lw/decision/navigation_forecast.jl)は独立に保持。 | [見込み差・旧記録の検査](../experiments/local_relational_observer/navigation_forecast_checks.jl)・[適用範囲](design/LW_Goal_Activation.md#目印の見込みと親試行の見込み)。ループの累積Hは保持。 |
| 目印の先の食料探索 | 2026-12-26、通常LWで目的が `food`、手段が `explore`、具体的な目標なしのときに[本人の推定区画ごとの食料H](../src/lw/learning/mb_search_frontier.jl)を探索先の評価に使用。`mb_simulation`、`ground_continuity`、`mb_food_search_resistance`（既定true）が必要。 | [区画別検査](../experiments/rock_gate/search_frontier_checks.jl)。同じ見た目の別区画や経由地へ不発を転記しない。既知の残量は採取先ごとに更新。 |
| 未知区画への移動継続 | [選んだ未知区画を子MBに保持](../src/lw/learning/mb_search_patch.jl)。上記の探索に加え、通常の手段選択、連続勾配移動と `scene.search_patch_goal=true` が必要。通常LWは既定OFF。Godot四軒村の標準起動で有効。 | [四軒村の600秒](../godot/four-houses/README.md#frontier-goal)は `-FoodDetour -FrontierGoal` で比較。[局所検査](../experiments/rock_gate/search_patch_checks.jl)で見込み超過、再選択、到達、中断、食料への引継ぎを確認。 |
| Godot四軒村の探索・採取・帰宅 | [標準起動](../godot/four-houses/run.ps1)で4人に樹形・周辺配置の記憶、障害物と隙間の観測、追視・操舵、全食料の寄り道、自宅研修・個人倉庫を接続。背景木は[標準の樹冠下限0.75 LW](../godot/four-houses/README.md#standard-crowns)を使用。[島の物理障害物の描画補完](../godot/four-houses/README.md#island-solids)も有効。鹿と取引は対象外。 | [観測条件と600秒の記録](../godot/four-houses/README.md#village)。[接続検査](../experiments/island_lw/village_rgbd/village_checks.jl)。 |
| 四軒村の昼夜と照明 | [3DENの住人視覚](../experiments/island_lw/village_rgbd/village_light.jl)にLWの太陽・環境光・焚き火・松明を接続。島の日付から月の満ち欠けを計算。暗所では色の識別と形の検出を分ける。`-FullDay` のみ[夜間の暫定固定待機](../godot/four-houses/README.md#night-wait)を既定ON。`-AllowNightActivity` で解除。 | [広場と村はずれの月相別24条件](../godot/four-houses/README.md#moon)。[新月と満月の夜間帰還](../godot/four-houses/README.md#night-return)は村外の4人で各600秒。[初日の連続運転](../godot/four-houses/README.md#village-day)は村内の朝から新月の夜を含む日末まで。[複数日の連続運転](../godot/four-houses/README.md#village-multiple-days)では研修後の記憶と世界を保ち、日別・昼夜別に集計。 |
| 自己位置と拠点の目印の想起 | [本人が広場で見た配置と移動の見込み](../experiments/island_lw/village_rgbd/home_recall.jl)を、帰還時の[目印候補の点灯](../src/lw/learning/mb_cue_activation.jl)に接続。四軒村の夜間帰還実験と[初日からの連続運転](../experiments/island_lw/village_rgbd/day_recall.jl)で使用。`-NightRecall position` で近さを利用。`continuity` は移動との整合も比較し、`position_h` はさらに[位置仮説ごとのH](../experiments/island_lw/village_rgbd/home_hypotheses.jl)で再考。`binding_h` は[仮説ごとの拘束RをHの許容量にする](../godot/four-houses/README.md#night-binding-h)。 | [景色の照合だけとの比較](../godot/four-houses/README.md#night-recall)と[新月のBの位置H](../godot/four-houses/README.md#night-location-h)。実際の到着・本人の焚き火の観測・想起のための推定を区別。四軒村の `run.ps1 -FullDay` で `binding_h` を使用。`-CheckLandmarksFrom` を併用した時だけ[見える見込みの目印の不在](../godot/four-houses/README.md#day-visibility)を現仮説のHに反映。通常LWと従来の600秒起動では無効。 |
| 採取先の地域分け | 通常LWの[調達判断](../src/lw/decision/acquisition.jl)でρが粗・細のとき、視認と本人の位置記憶から[距離に応じた地域](../src/lw/decision/food_area.jl)を作り、採取内の選択確率を配分。新たに手元に見えた別の食料は再考材料になる。 | [地域・再考・保存の検査](../experiments/fishing/food_area_checks.jl)。地域分け自体は手段間の確率配分を維持する。ρがoffなら地点単位で比較。視認時に比較する範囲は次の設定で変わる。 |
| 食料探索から接近への切替 | 2026-12-25、通常LWで `mb_simulation` と `goal_arrival` が有効かつドングリ課題外なら、[視認接近の設定](../src/lw/configured_paths/visible_food_approach.jl)が既定で有効。`configured_visible_food_approach=false` で解除。採取対象の視認中は見えている地点から選び、接近時は探索用の目印への歩行継続を止める。 | [接近・日次計画の検査](../experiments/fishing/visible_food_approach_checks.jl)と[島442日目](../experiments/island_lw/README.md#visible-food-442)。選択中の釣りや帰還、近距離の作業条件、採取成功の判定は別に扱う。 |
| Hと候補選択 | [BasicLoop](../src/lw/decision/basic_loop.jl) と[共通確率変換](../src/common/relational_selection.jl)。候補自身のHを減点し、親Hによる温度上昇を使わない。H更新の互換modeと選択作用は別。 | [11/30の選択作用変更](design/LW_Selection_H_Penalty_20261130.md)。人・捕食者・兎の対象経路を修正。[合成勾配監査](design/LW_Composite_Gradient_Audit_20261129.md)の候補前の足切り・領域間優先などは全撤去していない。 |
| 共通試行・時間見込み | [action_trial](../src/lw/learning/action_trial.jl)、[time_forecast](../src/lw/learning/time_forecast.jl) を実行継続・調達・親/日次計画へ接続。予測の幅外の差を扱い、予測時刻の満了だけで強制終了しない。 | [9日目局所比較](design/LW_Time_Forecast_Margin_20261205.md)と[12/6の初期状態から10日](design/LW_Time_Forecast_Margin_10Day_20261206.md)。新規10日では採取・荷下ろしを保ち、日内時間19.8%減。ただし1回比較・行動差込みで、帰還目的の歩行/見回しは増加。加工待機・身体対処・動物設定経路等の専用時間式は残る。 |
| 探索・帰還・経路MB | [navigation_forecast](../src/lw/decision/navigation_forecast.jl)、[mb_routes](../src/lw/learning/mb_routes.jl)、[mb_daily_plan](../src/lw/learning/mb_daily_plan.jl)。通常入口に経路があり、MB地図等は `config.mb_simulation`、`general_landmarks` 等の有効化を要する。 | [共通予測の移動10日](design/LW_Common_Forecast_Navigation10_20261123.md)。経路の選択・実行・結果接続を確認した範囲。未知地形の一般的な帰還保証や、全目的の自律生成ではない。 |
| 移動候補の共通費用と親MBの期限 | [通常の移動判断](../src/lw/simulation/day.jl)で `mb_simulation` 有効時、帰路・経路再確認・到着等を含む最終候補に[親の費用](../src/lw/learning/mb_parent.jl)を一度適用。日次納品の有無にかかわらず前日の期限を当日の予算から除く。 | [季節島393日目](../experiments/island_lw/README.md#life-cost-393)で帰路の見回しの連続選択が減少。採取は0件。経路再確認・放棄・到着時の費用は[局所検査](../experiments/julia_migration/lw_integrated/mb_navigation_cost_checks.jl)でも確認。 |
| 目的別の経路想起 | 2026-12-21、通常の覚醒時 [mb_simulate!](../src/lw/learning/mb_map.jl) に[目的へつながる場面・分岐の想起](../src/lw/learning/mb_goal_activation.jl)を接続。食料・帰還に関する本人の記憶を使い、Hに応じて幅を拡張する。睡眠時の経路整理は従来通り。 | [季節島393日目の局所比較](../experiments/island_lw/README.md#life-goal-393)と[複数経路での検査](../experiments/lw_wildlife/mb_goal_activation_checks.jl)。長期の採取・帰還への影響は未検証。 |
| 観測・ρ・局所照明 | [perception](../src/lw/perception)、[local_lighting](../src/lw/perception/local_lighting.jl) を通常LWの対象別観測へ接続。`scene.local_lighting` は既定true。ρや地面観測等の追加機能には別設定がある。 | [12/3の照明接続](design/LW_Local_Lighting_20261203.md)。対象点への照明と本人の視野・遮蔽を分ける。動物への同一照明モデルの全面接続や、個体による光学の学習を意味しない。 |
| 予測可能性・恐怖 | [predictability_model](../src/lw/learning/predictability_model.jl)、[判断アダプター](../src/lw/decision/predictability.jl) が食料調達の出発・継続・帰還へ接続。`scene.predictability_forecast=false` が既定。 | [通常接続と10日試験](design/LW_Predictability_Integration_20261203.md)。本人の粗い往復時間・活動負担を学ぶ初版。照明下の各区間を別々に認識する接続は未実施。 |

## 身体・生活・睡眠

| 機能 | 現行の接続・設定 | 確認記録と残る範囲 |
|---|---|---|
| 身体・栄養・消化 | [human](../src/body/human.jl)、[macronutrients](../src/body/macronutrients.jl) と [physiology](../src/lw/simulation/physiology.jl)。`config.digestion` は省略時OFF。有効な消化と三栄養素身体からHumanBodyを構築する。 | [reserveを別枠に持たない身体](design/LW_Human_Body_Without_Reserve_20261120.md)、[消化台帳](design/LW_Digestion_Ledger_Stop74_20261124.md)。旧Body経路も残るため、全実験が同じ身体モデルとは限らない。 |
| 食品・採取・加工・釣り | [通常LW](../src/lw/simulation/day.jl)の[調達MB](../src/lw/decision/acquisition.jl)は、`mb_simulation` 有効でドングリ課題・釣り実習の対象外なら、釣り場のない地図でも探索・採取の選択と実行結果を接続。帰還中も[観測と見積もり](../experiments/island_lw/README.md#acquisition-phases-442)を残し、食料目的で移動判断へ進むときに実行手段を選ぶ。釣りには種類別食料と釣り場が必要。`scene.food_processing` は既定trueだが、食品や施設を自動生成する意味ではない。 | [釣り場なしの回帰検査](../experiments/fishing/acquisition_runtime_checks.jl)、[出来立て味](design/LW_Fresh_Food_Local_20261129.md)、[食品目的の階層](design/LW_Food_Goal_First_20261124.md)。[資源](../src/lw/world/food_resources.jl)の保存・移送・期限・栄養と主観評価を分離。初期レシピや実演研修は設定経路。 |
| 配達後の食事手段 | [日次計画](../src/lw/learning/mb_daily_plan.jl)の完了後、空腹予測が有効な場合に接続。食事の見込みとの差で空腹Hが前回判断直後から0.25以上増えたときに再考する。 | [継続・旧保存の検査](../experiments/rock_gate/hunger_forecast_checks.jl)。食事と要求解消で試行を終える。配達前の計画は従来通り。 |
| 視認した食料の場所 | [食料の目撃記憶](../src/lw/decision/food_sighting.jl)を通常の調達MBに接続。未採取でも本人の場面または移動履歴に結び付いた場所を次の判断で比較する。目撃だけでは在庫・採取成功・食味を確定しない。 | [局所検査](../experiments/fishing/food_sighting_checks.jl)と[東海岸Dの9日目](../experiments/island_lw/life_berries_D.md)。旧保存の既知フラグだけからは場所を復元しない。 |
| 共有釣り竿 | [世界側の道具条件](../src/lw/world/fishing_tool.jl)と[初期知識・取得返却](../src/lw/configured_paths/fishing_tool.jl)を通常dayへ接続。`scene.fishing_rod_item_id` 省略時OFF。指定時は本人が実物を手持ちしている間だけ釣り可能。 | [共有竿の設計・30日結果](design/LW_Shared_Fishing_Rod_20261207.md)。4体・一本・固定返却で30日完了。取得19/返却19、40試行7匹。研修で竿自体の交換も成立。置場・用途・返却は暫定設定で、貸借交渉は未実装。「見えていない」を利用不能にする判定の影響は未切分け。 |
| 食べる量と採取の切り上げ | 種類別食品と通常調達MBが有効なら `scene.harvest_intake_forecast` は既定で有効。採取成功後に[本人の見込み](../src/lw/decision/harvest_intake.jl)で、追加の1個と今の荷物での帰還を比較する。日次計画ON時は同計画内で評価する。 | [局所検査](../experiments/fishing/harvest_intake_checks.jl)と[季節島Aの2日目](../experiments/island_lw/README.md#harvest-intake)。設定された帰還時刻・荷物6個での帰還は残る。未確定の譲渡・売却を消費に算入しない。 |
| 荷下ろしと腐敗の学習 | [通常LW](../src/lw/simulation/day.jl)で種類別食品と `mb_simulation` が有効なとき、空荷を除く荷下ろしの前後に[本人の手持ちと預け先](../src/lw/learning/food_condition.jl)を確認する。直近の荷下ろしの時刻・預け先区分・品目別数量を本人のMBに保持。 | [局所検査](../experiments/fishing/deposit_loss_checks.jl)。定期観測の時刻は維持。翌日以降に食品減少と腐敗物増加を観測して初めて保管損失を推定する。 |
| 取得済み食材の利用・損失見込み | [owned_food_outlook](../src/lw/decision/owned_food_outlook.jl)、[owned_food_review](../src/lw/decision/owned_food_review.jl)。`scene.food_owned_outlook=true`が既定、`food_desire`が動く場合に使用。食欲と独立して見込みを保持し、通常食事では共有消費枠を使った損失差へ置換。未経験品は採取時と同じ暫定1食分で計算する。 | [D25/C36と接続範囲](design/LW_Facial_Communication_Runtime_20261206.md#owned-food-outlook)と[東海岸Aの帰還後](../experiments/island_lw/README.md#meal-recheck)。[食事判断](../src/lw/decision/food_desire.jl)では屋外の見送り後に帰還で食事候補が増えると待機中でも再評価できる。先行加工・自宅起床・提供を自動で選ぶexecutorは未追加。魚を焼くだけで保存延長とはしない。 |
| 睡眠・記憶整理・身体修復 | [general_sleep](../src/lw/learning/general_sleep.jl)、[mb_sleep](../src/lw/learning/mb_sleep.jl)、[activity_capacity_lw](../src/lw/configured_paths/activity_capacity_lw.jl)。`general_sleep` / `mb_sleep` は省略時OFF、`scene.sleep_external_gate` は既定true、`activity_capacity` は既定false。 | [睡眠修復の接続記録](design/LW_Sleep_Repair_Integration_20261127.md)。外界入力の停止、内部整理、身体の修復は別機能。活動消耗版の現地睡眠等には暫定候補・固定時間があり、危険/呼びかけによる途中覚醒や修復材料の消費は未接続範囲がある。 |
| 個人宅・帰宅後の生活 | [personal_houses](../src/lw/world/personal_houses.jl)、[personal_house_idle](../src/lw/configured_paths/personal_house_idle.jl)。`scene.personal_house_idle=false` が既定。旧 `post_return_idle` とは条件・役割が異なる。 | [個人宅](design/LW_Personal_Houses_20261126.md)、[12/5の生活10日](design/LW_Learning_Parent_10Day_20261205.md)。家の所有・初期位置や滞在制御には設定が残る。個人宅での生活が全て経験から獲得されたという意味ではない。 |
| 個人宅の入口への接近 | [四軒村の局所設定](../src/lw/configured_paths/house_entry.jl)。`scene.house_entry_focus=false` が既定。壁付き村で近距離の視線を増やし、観測した奥行きと身体の一歩から進路を選ぶ。 | [同じAの帰宅と全員条件](../experiments/island_lw/village_obstacles/README.md#entry)。家の中心は初期知識。玄関の座標は渡さない。通常の季節島では無効。 |
| 玄関までの経路の見積もり | [四軒村の玄関設定](../src/lw/configured_paths/house_route.jl)。既定OFF。本人の画像・深度と入口記憶から通れそうな区間をつなぐ。入口の照合と経路の進捗は別々のHで扱う。 | Godot版の[個別比較](../godot/four-houses/README.md#entry-route)と[4人全員の600秒比較](../godot/four-houses/README.md#entry-route-all)。全員の局所試験は `-HouseStores -EntryRoute`。手前一歩での整列は暫定固定。 |
| 採取対象への経路の見積もり | [採取の接近設定](../src/lw/configured_paths/food_route.jl)と[採取位置・経路の合成勾配](../src/lw/decision/food_approach.jl)。本人が視認して接近を選んだ対象へ、手の届きやすさと移動費用から位置・経路を一緒に選ぶ。 | [四軒村の4人・600秒比較](../godot/four-houses/README.md#food-field)。既定OFF。Godot版 `-ForageRoutes` のON側で停止距離の固定と経路の優先を撤去。採取の成否、広場帰還、個人倉庫への入庫を別々に検査。 |
| 教官による自宅研修 | [自宅見学と単独練習](../src/lw/configured_paths/house_lesson.jl)。上記の入口観測を有効にした局所村で `scene.house_lesson_actors` に指定した住人のみ。既定は空。 | [Aの600秒比較](../experiments/island_lw/village_obstacles/README.md#house-lesson)。事前研修で見て通った玄関を自宅への接近時に照合。教官の集合位置から玄関までが塞がる場合は歩幅単位で近づける。保管場所や睡眠の説明は記録のみ。 |
| 自宅内の個人食料庫 | [保管場所と荷運び](../src/lw/configured_paths/personal_house_idle.jl)。壁付き局所村の個人保管で `house_entry_focus=true` と `scene.house_storage_actors` を併用。既定は空。 | [Aの木苺2個](../experiments/island_lw/village_obstacles/README.md#house-store)。[Godotの全員試験](../godot/four-houses/README.md#house-stores)は `-HouseStores` 指定時に4人とも研修・入口の注視・自宅保管を有効化。広場経由は暫定固定。玄関の通過と入庫を別に検査。 |
| 四軒村の配置編集 | [オフライン配置図](../gui-p5/village/README.md#layout)で9点を移動。3Dの障害物と配置をまとめてLWへ渡す。局所試行の `--house-store --layout-dir DIR` で指定。省略時は従来配置。 | [広めの村の600秒](../experiments/island_lw/village_obstacles/README.md#layout)。4人のうちAだけ自宅研修と室内保管あり。玄関は中央向き。通常の季節島や既存の録画は従来どおり。 |
| 四軒村の主観画像 | [色と深度からの認識](../experiments/island_lw/village_rgbd/README.md)を4人の観測に接続。食料には観測者ごとの仮番号を振る。[GPU描画](../experiments/island_lw/village_rgbd/README.md#gpu)は静的な地形と建物に使用可能。[1日試行と再生](../experiments/island_lw/village_rgbd/README.md#gpu-day)後、[背景の木の枝葉を上げて局所検査](../experiments/island_lw/village_rgbd/README.md#raised-crown)。 | 局所試験でのみ切替。GPUの使用は明示指定。夜間も昼間と同じ材質色。色・高さ・大きさの照合は暫定。物理的な通行と採取の成否は世界側で判定。 |
| ドングリ採取の実演と別の木への接近 | [局所試験](../experiments/island_lw/village_rgbd/README.md#acorn-lesson)と[四軒村GPUの1日](../experiments/island_lw/village_rgbd/README.md#acorn-day)で有効化。[教官の設定](../src/lw/configured_paths/acorn_lesson.jl)は既定無効。教材の木・集合位置と実演を指定。通常LWと従来の `--day` は変更なし。 | `--acorn-day` では4人が個別に見学・実習する。似た幹から探索方向と足元の注視を評価し、画像で確認した実を生活中の食料候補にする。教材の在庫と生活中の採取・入庫を別集計。 |
| 海辺の四軒 | [季節島の新規参加](../experiments/island_lw/life_berries.jl)で `--village=four_houses`。既定は `auto`。家、入口、松明の配置が変わり、西に屋根と像が見える。通り道や集合は指定しない。 | [4人の局所比較](../experiments/island_lw/README.md#village-encounters)では人同士の視野判定を両配置で有効化。配置指定だけでは社会観測の設定は変わらない。 |
| 拠点での短期疲労と休息場所 | 2026-12-26。`scene.personal_house_idle` と `scene.fire_rest` がともに有効なとき（既定OFF）、[短期疲労と余力・身体要求](../src/lw/decision/short_rest.jl)で休むかを判断し、休む場合だけ[焚き火と自宅](../src/lw/configured_paths/fire_rest.jl)を比較する。 | [局所検査](../experiments/social_relationships/fire_rest_lw_checks.jl)と[島452日目](../experiments/island_lw/README.md#a18-short-rest)。128秒ごとの場所の再抽選は廃止。安全な火と自宅の初期知識、距離費用、活動終了時の自宅待機は暫定設定。活動消耗による睡眠判断と屋外の休息は別。 |
| 廃止済みの通常介入 | [day.jl](../src/lw/simulation/day.jl) の `retired_action_paths` は `home_rest_reward` / `movement_inertia` を **effective=false** と記録。旧ON入力を受理しても実行しない。`night_fear=on` は入口で拒否する。 | [固定休息報酬・旧慣性の撤去](design/LW_Retired_Rest_Inertia_20261126.md)、[旧夜間恐怖の撤去](design/LW_Night_Fear_Retirement_20261203.md)。残る旧関数・古い説明を現役機能に数えない。身体の休息、場所経験、連続方向選択まで廃止したわけではない。 |

## 取引・援助・コミュニケーション

| 機能 | 現行の接続・設定 | 確認記録と残る範囲 |
|---|---|---|
| 混合取引・在庫/加工品の見込み | [item_social](../src/lw/decision/item_social.jl)、[trade_stock_outlook](../src/lw/decision/trade_stock_outlook.jl)、[negotiation](../src/lw/configured_paths/negotiation.jl)。`incidental_items=false` が既定、`item_exchange` の省略値はその有効状態に従う。食品専用コントローラーは通常dayで動かさない。 | [混合取引への一本化](design/LW_Mixed_Trade_Only_20261126.md)、[売却/援助の合成選択](design/LW_Sale_Aid_Compound_Selection_20261129.md)、[12/5の通常10日](design/LW_Learning_Parent_10Day_20261205.md)。成立数には片側譲渡も含まれ、双方向交換数とは別。入口の全制御が統一済みとはしない。 |
| 関係・援助要求・視覚援助 | [social_relations](../src/lw/learning/social_relations.jl)、[visual_aid](../src/lw/decision/visual_aid.jl)、[aid_deliberation](../src/lw/decision/aid_deliberation.jl) が接続。`social_relationships` / `aid_deliberation` は既定false。 | [疲労表情の分離](design/LW_Expression_Fatigue_Separation_20261130.md)、[援助の動機](design/LW_Aid_Response_Motivation_20261130.md)。要求・応答・実移転・Hを分ける。疲れて見える原因と適切な援助の一般推定は未完成。介助摂食は別の[暫定固定経路](design/LW_Human_Incapacitation_Aid_20261124.md)。 |
| 呼びかけ・人物確認・加工問答 | [trade_communication](../src/lw/decision/trade_communication.jl)、[camp_trade_calls](../src/lw/configured_paths/camp_trade_calls.jl)、[work_symbol_reports](../src/lw/configured_paths/work_symbol_reports.jl)。通常dayに接続し、`scene.camp_trade_calls=false` が既定。 | [加工進捗の本人語彙接続](design/LW_Work_Progress_Learned_Language_20261204.md)。未知・不聴取・返答・実物を分け、返答だけで加工完了や受渡し成功にしない。呼ぶ機会・自己状態の意味射影などには仮設定が残る。 |
| 本人MBによる語・構成・交渉解釈 | [symbol_relations](../src/lw/learning/symbol_relations.jl)、[symbol_expressions](../src/lw/learning/symbol_expressions.jl)、[negotiation_language](../src/lw/configured_paths/negotiation_language.jl)。`alphabet_trade_language` / `symbol_mb_language` は既定false。 | [12/5の交渉語接続](design/LW_Negotiation_Learned_Language_20261205.md)、[観察学習](design/LW_Negotiation_Observation_Learning_20261205.md)。後者の `negotiation_observation_learning` も既定false。聞いた語と公開動作から学ぶが、動作の意味分類・初期語彙/構成は仮設定を含む。 |

## 教育・日記・語彙保持

| 機能 | 現行の接続・設定 | 確認記録と残る範囲 |
|---|---|---|
| 実物取引の成功経験研修 | [trade_success_runtime](../src/lw/configured_paths/trade_success_runtime.jl) を通常dayへ接続。`configured_trade_success_training=false` が既定。初期語彙研修後の有限窓で通常planner・executor・learnerを使う。[局所adapter](../src/lw/configured_paths/trade_success_training.jl)は引き続き局所用。 | [局所結果](design/LW_Trade_Success_Training_Local_20261207.md)、[通常接続・30日条件](design/LW_Trade_Success_Training_Runtime_20261207.md)。教材を一度配り、集合・品目公開は設定経路。成功は実取引のみ。余剰魚の将来交換見込みを釣り評価へ戻す接続は未実施。 |
| 全食品の腐敗見本 | [food_spoilage_training](../src/lw/configured_paths/food_spoilage_training.jl)を通常dayの初日観測へ接続。`configured_food_spoilage_teaching=false` が既定、加工研修設備が必要。 | [初版の教材・検証](design/LW_Food_Spoilage_Teaching_20261207.md)は7種類。新規研修では生貝と焼き貝を含む9種類の正常品と腐敗品を視認し、教官の拒否合図を外観評価へ記録する。本人の保存失敗・保存期間・味・採取Hは変更しない。種類別の腐敗臭・形状は未実装。 |
| 社会語彙研修・教え合い・「習う」親 | [social_vocabulary_runtime](../src/lw/configured_paths/social_vocabulary_runtime.jl)、[social_teaching_runtime](../src/lw/configured_paths/social_teaching_runtime.jl) が通常dayの研修へ接続。`social_vocabulary_training` / `social_teaching_course` は既定false。通常交渉のその場の聞き返し・教示進行は未接続で、repair hookは研修scopeだけ一時ONにする（今回のscope外はOFF）。 | [通常課程接続](design/LW_Teaching_Course_Runtime_20261205.md)、[親MB版10日](design/LW_Learning_Parent_10Day_20261205.md)、[12/6の伝達失敗追跡](design/LW_Communication_Repair_Audit_20261206.md)。研修で未知11→本人再使用9、通常の発話不能274記録→対応する教示0。登録・順番・集合位置等は設定経路。通常の公開動作からの観察学習と、その場の質問・教示を区別する。 |
| 距離・ρによる表情観測と確認 | [communication_expression](../src/lw/configured_paths/communication_expression.jl)、[facial_communication_runtime](../src/lw/configured_paths/facial_communication_runtime.jl)を通常dayへ接続。`facial_communication_repair=false`が既定。語彙研修と交渉観察学習が必要。 | [局所試験](design/LW_Facial_Communication_Local_20261206.md)、[通常接続と通算40日試験](design/LW_Facial_Communication_Runtime_20261206.md)。通常生活でDがAから拒否語を学習・保持した1件を確認。追加30日では表情学習0、Dの拒否機会もなく自発再使用は未確認。38日目Bは別経路の首振りを伴う観察から拒否語を学び、次の発話を理解。近接scan/restの参加枠は暫定固定。感情原因や正解語を相手へ渡さない。 |
| 本人語彙の日記・暫定命名 | [symbol_diary](../src/lw/learning/symbol_diary.jl)、[symbol_diary_runtime](../src/lw/configured_paths/symbol_diary_runtime.jl) を日末へ接続。`symbol_diary` / `symbol_diary_naming` は既定false。 | [日末接続](design/LW_Symbol_Diary_Runtime_20261203.md)、[執筆による語使用](design/LW_Diary_Lexical_Use_20261204.md)。本文は本人の語と構成を使う。経験代表の選択・命名は設定経路で、自由な文章構成の自動獲得ではない。表示/再保存/旧日記改訂は新規経験に数えない。 |
| 呼称会議・教官API・議事録 | [symbol_diary_meeting](../src/lw/configured_paths/symbol_diary_meeting.jl)、[symbol_teacher_api](../src/lw/configured_paths/symbol_teacher_api.jl)。通常LWへの任意接続あり。`symbol_diary_teacher_api` / `symbol_diary_combinations` / `symbol_diary_teacher_minutes` は既定false。 | [複合語・議事録の通常接続](design/LW_Diary_Combinations_Minutes_Runtime_20261203.md)、[12/4の日記30日](design/LW_Diary_Written_Retention_30d_20261204.md)。APIは公開議題の呼称提案・観察者用出力。本人の意味理解や集団合意を代行せず、議事録を本人MBへ戻さない。 |
| 語の実使用・睡眠保持・忘却 | [symbol_relations](../src/lw/learning/symbol_relations.jl) と日末/睡眠接続。本人MB言語の有効時、`symbol_unused_name_decay=true` が既定。発話・解釈・執筆の実使用を共通保持へ渡す。 | [12/5の忘却調整](design/LW_Slower_Lexical_Forgetting_20261205.md)。共通保持係数を変更済み。使用だけで支持を加算せず、失われた語を自動復活させない。長期試験はその凍結版・入力で読む。 |

## 生態系・GPU・表示・外部連携

| 機能 | 現行の接続・設定 | 確認記録と残る範囲 |
|---|---|---|
| 季節島の人間設定の選択 | [木苺の実験](../experiments/island_lw/life_berries.jl)で初参加時に `--human-profile=ordinary` を指定すると、[従来の4人版の移動・認知・身体・日次計画](../experiments/island_lw/life_human_profile.jl)を使う。教官引率と拠点見学報酬は無効。島の時計と共有資源を維持し、交渉取引・語彙研修は追加しない。省略時は従来の島設定 `island`。 | [設定の検査と比較手順](../experiments/island_lw/README.md#ordinary-humans) |
| 季節島に人が生活参加 | 2026-12-20、[LW.island_life_day!](../src/lw/simulation/island_life.jl) から参加初日の通常LWを起動。人の判断後に同じ秒の鹿の要求と落果を配分し、通常の所持品・身体・経験へ接続する。通常の独立LWは既定で変更なし。 | [段階5の初日](../experiments/island_lw/README.md#life-391)は東部の4人、固定の見学・教官実演・試食を使用。[再配置](../experiments/island_lw/README.md#life-seating)で4人とも実習完了。通常の食料要求と譲渡を確認。[満腹時の試食保留](../experiments/island_lw/README.md#life-tasting-tour)で4人とも見学を開始したが、塔に阻まれ第1地点が未完了。[教官引率](../experiments/island_lw/README.md#life-guide)を明示的に有効化し、見学路も南東に変えた初日は全員の実習後に出発、4人とも6地点を確認して帰着し、場所MBが完成。[翌日への継続](../experiments/island_lw/README.md#life-continue)は同じ居住区で実施。[392〜401日目](../experiments/island_lw/README.md#life-392-401)は探索17回すべてで帰着、採取操作ゼロで全員が行動不能。前日の期限による候補評価の偏りと、探索中に手の届く落果が採取対象から外れる場面を再現。[地形索引を再利用](../experiments/island_lw/README.md#life-ground)した通常LWも同じ10日間の6保存が一致し、保存込み実時間が57.1%短縮。[目印の円形範囲による事前選別](../experiments/island_lw/README.md#life-landmark-circle)を形状と焚火に適用し、[食料の視認](../experiments/island_lw/README.md#life-food-circle)でも先に円で絞る。393日目の局所検査で各960視点の観測が一致。生活中の範囲移動、交渉、関係MBを使う援助、語彙学習はこの接続では未検証。 |
| 季節島の鹿の全動・近似 | [鹿単独の実験](../experiments/deer_herd/population_modes.jl)で `--full` は6気候区の個体運転、`--approx` は[群れ単位の移動](../src/ecology/lw_grazing/deer_group_movement.jl)、`--independent` は従来の独立近似。全動の日末状態から近似へ分岐可能。既存の人間LWの鹿の有無や共有資源の処理は変更なし。 | [3方式の10日比較と保存再開](../experiments/deer_herd/README.md#group-approx)。群れの一斉移動と一部残留を表現。近似から個体は復元できず、局所の草の消費も扱わない。 |
| 夏の東部4人試験の鹿 | 人の参加時は既定で鹿も活動する。[夏のランナー](../experiments/island_lw/life_summer.jl)に `--no-deer` を指定すると、参加日から鹿の活動と人への投影を停止。気候・植物・人の処理は継続。 | [比較手順](../experiments/island_lw/README.md#life-summer-no-deer)と[局所検査](../experiments/island_lw/life_checks.jl)。再開時は `island.deer_enabled` を引き継ぐ。旧保存は鹿あり。 |
| 季節島の生活拠点の選択 | [参加初日](../src/lw/simulation/island_life.jl) の `anchor` で地区を指定。[夏の実験](../experiments/island_lw/README.md#camp-selection)で東部（既定）・東海岸・座標を選択可能。海は移動を遮り、川は従来どおり通れる。 | [区画・海岸の検査](../experiments/island_lw/checks.jl)と496日目の下見。開始後の移転と海釣りは未接続。 |
| 季節島の海岸での貝採り | 2026-12-23、[独立居住区](../src/lw/world/island_settlement.jl)と[人と鹿の統合版](../src/lw/simulation/island_life.jl)で、海に接する適地があれば新規生成時に採取点と拠点の貝加工を有効化。人は陸上から通常の食料観測と手拾いで生貝を得て、拠点で焼いて食べられる。釣り竿は不要。 | [配置・再生条件](../src/lw/world/island_district.jl)と[食品の検査](../experiments/island_lw/shellfish_food_checks.jl)。統合版では同じ場所への同時採取を残量内で配分し、鹿の落果収支と分ける。採取後は生・焼きとも翌日に腐敗。既存地区の再開時に採取点は追加しない。 |
| 食後の貝殻 | [通常LW](../src/lw/simulation/day.jl)で焼き貝を食べた人の足元に、1食分につき無所有の[貝殻](../src/lw/world/portable_items.jl)を1個残す。 | [食事と保存再開](../experiments/island_lw/shell_remains_runtime_checks.jl)を検査。物品の自律拾得や取引は各設定に従う。殻の加工・風化は未接続。 |
| 林縁の木苺 | [季節島の通常LW](../src/lw/simulation/island_life.jl)で `BerryMetabolism` を有効にすると、[鹿の採食](../src/ecology/lw_grazing/deer_berry_forage.jl)と[人の手摘み](../src/lw/world/island_berries.jl)が同じ残量を使う。 | [結実期の10日試験](../experiments/island_lw/README.md#berry-life)では通常の観測と行動選択を使用。採取後は果実扱いで期限2日。人の時刻指定は[局所検査](../experiments/island_lw/README.md#berries)のみ。旧保存は明示的に接続するまで従来どおり。 |
| 季節島の人間の近傍観測 | [地区内の静的な形状](../src/lw/perception/district_windows.jl)を個体の位置に応じて絞る。地面・左右・歩行と走行の予測・食料の遮蔽・目印に使用。地図、資源、移動の実行判定は維持。 | 地区では既定で有効。`scene.district_windows=false` で比較可能。[初日の局所比較](../experiments/island_lw/README.md#life-district-windows)・[境界と遠方光](../experiments/island_lw/life_district_window_checks.jl)・[夏の鹿なし10日比較](../experiments/island_lw/README.md#life-window-ten-days)。 |
| 季節島での遠出と再訪 | 2026-12-20、`island_gathering(...; mobile=true)` と `island_day!` の `request_walks` で[人ごとの地形範囲と歩行](../src/lw/world/island_travel.jl)を有効にできる。拠点基準の座標と島の落果台帳を維持。既定は固定範囲。 | [段階4の局所試験](../experiments/island_lw/README.md#journey)でCが西へ2往復。再採取の不成立と不在中の鹿の採食を確認。経路は試験入力。自律移動、遠方の相互視認、道・設置物の持ち越しは未検証。 |
| 季節島のドングリ共有 | 2026-12-20、[島の1日](../src/lw/simulation/island_day.jl)に `gathering` と `request_pickups` を渡すと、同じ地面の落果を鹿の採食と人の手拾いに[配分](../src/lw/world/island_acorns.jl)。既定は無効。 | [段階3](../experiments/island_lw/README.md#shared-acorns)で364日目の鹿の採食に人2人の要求を重ねて確認。人の要求は試験入力。自律探索・採取判断、果実と魚の共有は未接続。 |
| 季節島の人と鹿の視覚 | 2026-12-20、[LW.island_encounters](../src/lw/perception/island_encounters.jl)で同じ秒の開始位置と注視方向を使い、遮蔽、昼夜、焚火・松明を両方向に適用。 | [段階2の局所試験](../experiments/island_lw/README.md#encounters)で東部に静止した人4人を配置。364日目に2人と鹿3頭で相互視認、391日目に進入なし。通常の生活ループ、注意・種の認識、鹿の反応、資源移転は未接続。 |
| 季節島の時計と日境界 | 2026-12-20、[共通時計](../src/lw/simulation/clock.jl)は通常の人間LWと[季節島の1日](../src/lw/simulation/island_day.jl)で使用。島の通算日と参加後の日数を分け、日初に気象・植生・落果、各秒に鹿の行動、日末に草・季節記憶・繁殖・落果残量を更新する。 | [段階1](../experiments/island_lw/README.md#clock-391)で同じ391日末を再現。人の採取・歩行は別途、段階3・4で試験。生活初日は段階5の専用入口で同期。取引を含む多日運転は未接続。 |
| 季節島の人間用観測範囲 | 2026-12-20、[LW.island_observation_window](../src/lw/world/island_window.jl) が継続中の島の日末状態から東部の地形・障害物・植生・落果・鹿を読み出す。日中は `district_deer` で生きた鹿の位置を取り直せる。 | [段階0の局所試験](../experiments/island_lw/README.md#window-390)で、観測の有無による391日末の保存内容と乱数の一致を確認。 |
| 季節島の人間居住区 | 2026-12-18、[LW.island_settlement](../src/lw/world/island_settlement.jl) で選択。鹿と同じ島から内陸128四方を一度切り出し、地表・木・岩・家・松明・食料を通常の人間LWへ渡す。再生ありでは日境界に地域の生産暦を使う。既存地図の既定値は維持。 | [4人の初日と検査](../experiments/island_lw/README.md)。範囲外への移動、鹿との同時実行・資源競合は未接続。粘土は世界側の局所操作まで。 |
| 季節島の気候と草の成長 | 2026-12-19、[island_vegetation](../src/ecology/lw_grazing/island_vegetation.jl) を作成する独立実験。降水・融雪・土壌水分・日照と草の3段階を毎日更新し、雪に隠れる量も区別する。 | [4096四方の360日分布](../experiments/deer_herd/README.md#island-greenup)。鹿なし。従来の季節島の草量計算は維持。鹿との接続は下記の専用試験のみ。通常LWには未接続。 |
| 季節島の移動する雨雲 | 2026-12-19、[島の雨雲](../src/ecology/lw_grazing/island_rainclouds.jl)は `island_vegetation(moving_clouds=true)` で有効。楕円の範囲、山越え、重なりで降水と日照が変わる。既定は従来の東西補間。 | [360日の3条件比較](../experiments/deer_herd/README.md#island-clouds)。鹿なし。風向変化、日内の移動、通常LWでの採食は未接続。 |
| 季節島の風向・天候の揺らぎ | [季節別の雲](../src/ecology/lw_grazing/island_seasonal_weather.jl)は `island_vegetation(seasonal_weather=true)` で有効。季節の規則に年・数日・雲ごとの変動を加える。2026-12-28から薄い雲は降水を伴わない。島の鹿の気象連動試験でも同じ生成規則を使う。 | [従来の若草分布比較](../experiments/deer_herd/README.md#weather-years)と[薄い雲を加えた局所試験](design/LW_Craft_Network_Plan_20261213.md#thin-clouds)。鹿の長期生存への影響は未検証。 |
| 鹿の若草の味と消化後の学習 | 2026-12-19、[green_metabolism](../src/ecology/lw_grazing/deer_greenup.jl) を渡した鹿の局所試験。食べた草の成長段階ごとに味と消化後の獲得量を覚え、足元での採食と歩行時に見える隣の区画の評価に使う。 | [4頭の移動比較](../experiments/deer_herd/README.md#greenup)。草の段階を変える時刻・範囲は実験側で指定。気象・ドングリとの同時処理は下記。通常LWには未接続。 |
| 季節島の気象と鹿の採食 | 2026-12-19、繁殖実験開始時に [island_metabolism](../src/ecology/lw_grazing/deer_island_forage.jl) を渡したときのみ。天候による草の成長、積雪下の在庫、実際に食べた3段階の草と秋のドングリ、味の学習と胃を接続。 | [3河川に24頭を放す実験](../experiments/deer_herd/README.md#climate-herd)。既定の鹿と人間LWには未適用。 |
| 鹿のササ・若枝・樹皮 | 2026-12-19、季節島で [browse_metabolism](../src/ecology/lw_grazing/deer_browse.jl) を明示すると追加。雪と残量で採れる量が変わり、個体ごとの味と栄養の経験が移動と一口の配分に作用する。 | [北部8頭の3日比較](../experiments/deer_herd/README.md#winter-browse)。追加分は有限。再生と樹木の損傷は未接続。 |
| 鹿の消化効率と発酵速度 | 2026-12-19、`browse_metabolism` で開始する実験では[植物側の4物性](../src/lw/world/plant_traits.jl)から[鹿の胃での効果](../src/ecology/lw_grazing/deer_plant_digestion.jl)を算出。旧係数は `plant_traits=nothing`。 | [北部8頭・同じ3日間](../experiments/deer_herd/README.md#plant-digestion)。[季節島の360日](../experiments/deer_herd/README.md#plant-year)は `island_forage.jl --plant` で実行。[落果時期・気温・土壌水分による劣化](../experiments/deer_herd/README.md#acorn-decay)は `--plant-decay` で有効。従来の `island_metabolism`、人・兎、クラフト技能は変更なし。 |
| 鹿の餌場ごとのHと探索 | 2026-12-19、[季節記憶](../src/ecology/lw_grazing/deer_migration.jl)を持つ個体に `step!(...; place_checks)` で個体別の検査状態を渡した場合のみ。餌場の未解消差で想起の引力を弱め、外向きの勾配を指数的に広げる。 | [北部3頭の362日目](../experiments/deer_herd/README.md#feeding-search-362)と[390日末までの継続](../experiments/deer_herd/README.md#feeding-search-thaw)。`island_forage.jl` は餌場Hを含む保存を再開すると対象IDと記憶参照を引き継ぐ。[川沿い3地域](../experiments/deer_herd/README.md#regional-feeding)の `--plant-decay-search` と[全6気候区](../experiments/deer_herd/README.md#zone-feeding)の `--zones` で初期個体と以後の出生個体全てに適用。通常の新規実行は既定オフ。保存時の適用範囲を復元する。 |
| 鹿型草食動物の群れ | [DeerHerd](../src/ecology/lw_grazing/deer_herd.jl) を `LWGrazing.DeerHerd.build` で明示生成。LWの草地・地形・視覚と採食配分を利用。体力75未満でも増す採食圧、胃の充満度、反芻・発酵・通過、近くの仲間の姿勢を行動選択へ接続。`bonds=true` で `young` に幼獣を指定すると、母が[見失った子の方を見直す](../experiments/deer_herd/maternal.jl)。[母の連絡声と子の接近](../experiments/deer_herd/contact_day8.jl)は `enable_contact_calls!` で追加した時だけ有効。 | [6頭の栄養収支・同期・警戒声・母子の局所比較](../experiments/deer_herd/README.md)。[幼獣だけを狙う捕食者1頭](../experiments/deer_herd/predator_day8.jl)と[成獣も狙う大型個体](../experiments/deer_herd/large_predator_day8.jl)は8日目の局所設定のみ。[警戒からの逃走同期](../experiments/deer_herd/flight_day8.jl)は局所で `flight_mode=:sync` を指定。既定は `:legacy`。鹿の採食は毎秒最大0.00625。通常の `wildlife.enabled` では生成しない。人・兎との統合運転と骨の資源化は未接続。繁殖は下記の季節島実験のみ。 |
| 鹿の群れ全体への歩行同期 | 2026-12-16、[DeerHerd.build](../src/ecology/lw_grazing/deer_herd.jl) で `synchrony=true, collective_walk=true` の時、本人に見える仲間の移動方向とその持続を歩行選択・方向に反映する。 | [島の60頭で3日間の比較](../experiments/deer_herd/README.md#collective-walk)。局所比較用。既定は従来の同期。母子の接近、連絡声、危険時の逃走判断は別に維持。 |
| 鹿の標準地形と障害物索引 | 2026-12-15、[鹿の一群](../experiments/deer_herd/habitat.jl)の `family` は4096四方の島。静的障害物の区画索引を視線・足元の候補・移動・地形生成に利用。外海は進入不可。川は低速で渡れる。 | [中央10日と西岸1日](../experiments/deer_herd/README.md#island)。旧境界比較は128〜1024四方、8日目の再現は128四方の矩形を維持。人間・兎の通常LW入力は変更なし。 |
| 鹿の地域別配置 | 2026-12-19、[河川の両岸から放す試験](../experiments/deer_herd/README.md#river-banks)で3地域に24頭を配置。既定の `:banks` は経験なし。[越冬試験](../experiments/deer_herd/README.md#winter-memory)は各初期群の雌1頭だけに冬の採食経験を設定。`--winter-memory` は想起を継続し、[`--winter-arrival`](../experiments/deer_herd/README.md#winter-arrival) は到着した個体だけ今冬の方向付けを終える。 | 河川・人間の生活圏・越冬地への進入を位置記録から集計。人間は未配置。地域境界や群のラベルは行動に使わない。 |
| 北海道型の島と簡易季節 | 2026-12-16、[鹿用の季節島](../src/ecology/lw_grazing/deer_island.jl) を `DeerHerd.seasonal_herd` で生成し、返された全体に `step!` を適用する。標高と川が移動消費に、気温・乾燥・雪が草の容量と再生に作用。 | [採食なしの360日と鹿60頭の春1日](../experiments/deer_herd/README.md#seasons)。従来の島、通常LWの人・兎には自動適用しない。個体に季節情報や移動先を教えない。 |
| 鹿の季節別の場所MB | 2026-12-16、[季節島の選択式実験](../src/ecology/lw_grazing/deer_migration.jl)。`migration_run` で包み、暦の四季ごとに実際に食べた場所を覚えて翌年の歩行方向に使う。`guide` 指定時のみ初年度と翌年に誘導。 | [母子2頭の誘導撤去・単独比較](../experiments/deer_herd/README.md#migration)。3年目から誘導なしで往復。出発時期の学習や群れ全体での維持は未検証。 |
| 鹿の発情時の残り香と雄の探索 | 2026-12-16、[鹿の局所モデル](../src/ecology/lw_grazing/deer_rut.jl)。`step!` に `rut` 指定時だけ、地面の痕跡が通常歩行の選択と方向に作用する。方角を使う時は雄の嗅いだ濃さの時間変化も使う。`temporal=false` で従来の空間勾配のみ。 | [雌3頭・雄1頭の比較](../experiments/deer_herd/README.md#rut)と[時間比較・別シード・新旧の反転](../experiments/deer_herd/README.md#rut-time)。発情時期と雄の欲求は試験入力。繁殖は次の実験でのみ有効。 |
| 鹿の妊娠・出生・成熟 | 2026-12-17、[breeding_run](../src/ecology/lw_grazing/deer_breeding.jl) で季節島の移動試験を包む場合のみ。発情ピーク日の接触と体力から妊娠を判定し、母のエネルギーを子に移す。 | [4頭と33頭の起動手順](../experiments/deer_herd/README.md#breeding)。暦・成熟・親子ときょうだいの除外はゲーム用。乳・老衰・人との統合は未接続。従来の試験は頭数固定のまま。 |
| 雄鹿の成長と母への追従 | 2026-12-17、繁殖試験で `growth=true` を指定すると、雄は出生から1歳まで消費が増え、1〜2歳で母への追加の引力が弱まる。群れの同期係数・危険時の反応・血縁の記録は維持。 | [旧設定と同じ3年間の比較](../experiments/deer_herd/README.md#growth)。既定では無効。元の雌3頭からの距離は別集計で、移動先を決める材料には使わない。 |
| 鹿の長期試験の保存・再開 | 2026-12-17、[10年試験](../experiments/deer_herd/README.md#growth-longrun)で半年（180日）ごとの状態を個別に保持。指定日末または最新の保存から別の出力先へ再開できる。 | `growth_longrun.jl` で有効。通常の `run_breeding` は保存なしが既定。[再開検査](../experiments/deer_herd/growth_longrun_checks.jl)に `--half-year` を付けて日付指定も検査。 |
| 雄鹿の繁殖欲求の季節切替 | 2026-12-17、[長期試験の季節版](../experiments/deer_herd/README.md#seasonal-drive)で `--seasonal-drive` または `--seasonal-macro` を指定すると、繁殖の手がかりが歩行に働く期間を毎年211〜240日目に絞る。 | 暫定固定。既定は通年。期間外も観測・記憶・地点Hの更新を続ける。通常LWには未接続。 |
| 鹿の三栄養素身体 | 2026-12-17、[季節島の身体版](../experiments/deer_herd/README.md#seasonal-macro)の `--seasonal-macro` で有効。反芻後の草の栄養を3%増やし、人と同じ代謝処理を採食圧・受胎条件・妊娠投資・出生・餓死に接続。 | [局所と保存再開の検査](../experiments/deer_herd/metabolism_checks.jl)。旧試験の既定値は維持。人と鹿の同時運転・授乳・鹿肉の生成は含まない。 |
| 鹿の冬前の採食とドングリ | 2026-12-17、[秋の試験](../experiments/deer_herd/README.md#autumn-forage)の `--autumn-forage` で三栄養素版に追加。食欲の脂肪基準を季節変化させ、立木の周囲の有限な実を近隣観測・採食・反芻・場所記憶へ接続。 | [混合食と再開の検査](../experiments/deer_herd/autumn_checks.jl)。島の立木を結実木と仮定。人間との競合や樹種別の豊凶は未接続。 |
| 鹿の水際の反発と上陸時の再評価 | 2026-12-18、[鹿の局所モデル](../src/ecology/lw_grazing/deer_shore.jl)の通常歩行に接続。季節島と従来の川で既定ON。水に入る前の反発と水上から岸への吸引を身体評価で調整し、実際の上陸後に行動を再選択する。 | [幼獣24の2,320日目](../experiments/deer_herd/README.md#shore)と[境界・再開の検査](../experiments/deer_herd/shore_checks.jl)。逃走方向・移動費用・他種は従来どおり。 |
| 成熟雄の初夏からの蓄え | 2026-12-17、同じ[季節島の比較](../experiments/deer_herd/README.md#early-stag-forage)で `--early-stag-forage` を指定したときだけ、成熟雄の採食に使う脂肪基準の上昇を45日早める。 | [季節・性別・成熟と再開の検査](../experiments/deer_herd/autumn_checks.jl)。実際の脂肪量は摂取と消費に従う。 |
| 雄鹿の遭遇場所と再訪 | 2026-12-16、[個体別の場所記憶](../src/ecology/lw_grazing/deer_encounters.jl)。`step!(...;encounters)` を明示した鹿だけ。雄が雌を近くで識別したときの自分の推定位置を記憶し、次の探索で匂いと合わせる。再訪でその場所への一時的な引力が弱まる。 | [雌3頭・雄1頭の翌日比較](../experiments/deer_herd/README.md#rut-visit)。性別の識別と雌の再登場は試験設定。通常LWでは未接続。季節島の繁殖試験でも場所の記憶は探索に使い、受胎の根拠は当日の接触とする。 |
| 雄鹿の再訪時の見込み差H | 2026-12-16、[地点ごとの確認](../src/ecology/lw_grazing/deer_encounters.jl)。`configured_deer_encounters(rut; search_H=true)` で想起中のみ。確認できた空振りでその場所の見込みを下げ、周囲の探索範囲を広げる。同じ場所での雌の再識別でHを解放。 | [同じ29組の比較](../experiments/deer_herd/README.md#rut-visit-h)。雌の再登場は固定。既定OFF、通常LW未接続。 |
| 雄鹿と群れの季節島での長期運転 | 2026-12-16、[季節島の3年試験](../experiments/deer_herd/rut_years.jl)と[5群・雄3頭の試験](../experiments/deer_herd/README.md#rut-patrol)と上記の繁殖試験で、季節別の採食場所記憶・雌の残り香・遭遇場所の記憶・再訪時のH・外向き勾配の減衰を併用。 | [年別の記録](../experiments/deer_herd/README.md#rut-years)。雌の発情時期と雄の欲求は暫定固定。移動誘導・強制分離なし。従来の2試験は繁殖・世代交代なし。 |
| 数値CPUの独立生態系 | [numeric_ecology](../experiments/numeric_ecology/README.md) の実験入口。草食・捕食・動体/方向視覚・過採食の比較版を保存。 | ここでの「未統合」「繁殖未実装」は当該独立実験の範囲。後続のLW放牧接続まで未実装と読まない。数値化した旧MB実験と簡易生態系も別。 |
| 通常LWの兎・繁殖・捕食FSM | [LWGrazing](../src/ecology/lw_grazing/LWGrazing.jl) をdayが構築・更新・保存。`wildlife.enabled=false`、`reproduction=false`、`predator_count=0` が既定。人の動体観測にも接続。 | [LW放牧・繁殖・捕食接続](design/LW_Wildlife_Grazing.md)。通常LWの捕食者FSMと次行の動物単独認知を区別。人による狩猟・捕食者の危険学習・生態系全体の質量/エネルギー保存は、この接続で完成したものではない。 |
| 動物単独の共通認知・長期条件 | [predator_cognition](../src/ecology/lw_grazing/predator_cognition.jl)、[crossing_longrun](../experiments/lw_wildlife/crossing_longrun.jl)。共通選択/試行/学習の一部を再利用し、種別の設定経路を併用。 | [捕食者共通認知の記録](../experiments/lw_wildlife/predator_cognition_report.md)、[合成勾配監査](design/LW_Composite_Gradient_Audit_20261129.md)。同じ地形でも人間生活を動かす通常LW試験とは別。兎の状態選択、捕食中のFSM、猛禽の固定処理等まで共通MBへ全面移行していない。 |
| GPU/バッチ近傍判定 | [neighbor_batch](../src/ecology/herbivore/neighbor_batch.jl)、[neighbor_opencl](../src/ecology/herbivore/neighbor_opencl.jl)。動物長期ランナーの `neighbor_backend` は既定 `cpu`、GPU/監査/自動切替は任意。 | [同じ保存状態の1日比較](../experiments/lw_wildlife/evidence/gpu-integrated-replay.json)。静的障害物に対する兎の近傍可視判定が対象。河川・草・H・選択はCPUで、境界はCPUへ戻す。全認知のGPU化でも、一般的な高速化の保証でもない。 |
| 海辺の四軒村の3D観察・散策 | 2026-12-31、[ブラウザ版](../gui-p5/village/README.md) に[村の配置実験](../experiments/island_lw/village_encounters.json)の各240秒の2試行と[食料探索600秒](../gui-p5/village/README.md#outing)を収録。後者は採取9個、帰還6回、荷下ろし5個を行動選択と区別。旅人は同じ入力の地形と採取地点を散策。[住人視点の局所実験](../gui-p5/village/eyes.html)では歩行中10場面の色・深度と散策の当たり判定を比較。[Bの帰路3秒目](../experiments/island_lw/flower_passage/README.md)で通行抵抗と花を踏む損失を分け、減速や迂回が候補に浮かぶ確率と選ぶ確率を比較。[5秒目の丸太](../experiments/island_lw/log_passage/README.md)では身長に対する高さと消費から乗り越えと迂回を比較。[7秒目の見直し](../experiments/island_lw/log_passage/README.md#b7-recheck)では、後退を選んだときだけ別視点で通過方法を再評価。 | 読み取り専用。初期風景の動作・表情と旅人は表示用。地図の食料数は初期値、記録の向きは移動からの推定。LWのライブ実行や住人への指示は未接続。 |
| 四軒村のGodot視覚と3D再生 | [Godot 4.7.2の局所比較](../godot/four-houses/README.md)。既存の近隣食料ありの600秒で、4人の左右の主観画像にGodotのカメラを使用。既存OpenCLと同じ姿勢での画素照合、各方式2回の行動・処理時間の計測、同時刻での再生切替を実施。 | 明示起動した局所試験だけ。静止物の描画を切替。動体・食料合成、通行と採取の成否、判断はJulia側。通常LWと旧Workbenchは変更なし。 |
| 四軒村の小さなドングリの発見 | [実寸相当の局所比較](../godot/four-houses/README.md#acorn-rho)。実演から覚えた幹に注目し、足元を見るときだけ追加撮影。`-AcornRho` は全面の解像度、[`-AcornFovea`](../godot/four-houses/README.md#acorn-fovea) は高ρの範囲を比較する。 | 通常視野はGodot、足元はOpenCL。村内4人600秒では全面高ρで発見1回、中央高ρで0回。両方とも採取0個。通常LW・既存試験の縮尺は維持。 |
| 四軒村のドングリの周辺確認 | [`-AcornLookAround`](../godot/four-houses/README.md#acorn-look-around) で中央高ρの観測から、木の見込みとH、粗く見た地面と距離から追加の注視位置を選ぶ。 | 局所のみ。4人600秒でDが隣の木の実を認識。ドングリの採取は0。別の木の6配置では中央のみ4配置、周辺確認あり6配置で採取。 |
| 四軒村で手の届くドングリの取得 | [`-AcornReach`](../godot/four-houses/README.md#acorn-reach) で、採取対象に選んだ実までの観測距離を既存の暫定固定 `near_food_work` に渡す。 | 局所のみ、既定無効。4人600秒では範囲内の実を選ぶ場面がなく、取得の発動0回。手前の実の対照は別途実施。 |
| 四軒村でドングリの取得範囲まで接近 | [`-AcornApproach`](../godot/four-houses/README.md#acorn-approach) で、手の届く位置までの歩行を見積もり、移動後に実を高ρで再確認する。 | 局所のみ、既定無効。Dの354秒目は帰還を継続。採取目的を仮定した対照では従来0個、新方式は2歩で1個取得し入庫。 |
| 四軒村で帰還中の寄り道を比較 | [`-AcornDetour`](../godot/four-houses/README.md#acorn-detour) で帰還を親MBに保ち、直帰と視認したドングリへの接近・取得を比較する。 | 局所のみ、既定無効。Dは354秒目から2歩で1個を拾い、直帰より2秒後に木苺と合わせて入庫。 |
| 四軒村で帰還中に他の食料も比較 | [`-FoodDetour`](../godot/four-houses/README.md#food-detour) で木苺・果実・貝にも同じ帰還中の選択を接続。 | 局所のみ、既定無効。600秒でBは別の木苺へ移動し、A・Cは同じ場所で貝を追加取得。果実は別の画像検査で確認。 |
| 四軒村の寄り道をブラウザで比較 | [単独HTMLの生成・操作](../gui-p5/village/README.md#detour-replay)。ドングリ限定と全食料の実測600秒を同時刻で切り替え、同じ住人を並べて追跡できる。 | 保存記録の観察用。主観は記録した視線から再描画。シミュレーションには入力しない。 |
| 四軒村の主観表示 | [主観と俯瞰の切替](../gui-p5/village/README.md#pov)。ドングリ研修後のGPU試行で撮影方向、足元、接近中の追視を記録し、再生・ライブ観察で4人の視点を選べる。 | 観察用3Dの再描画。視線のない旧形式は向き推定。操作は判断へ戻さない。 |
| 四軒村の遠方探索を3Dで比較 | [目印MBの有無で1日を同期再生](../gui-p5/village/README.md#far-3d)。村・全域・個体追跡・主観を切り替え、採取・帰還・入庫・出発を頭出しする。 | 保存済みの2条件と対応する配置から単独HTMLを生成。地形・植生・主観は観察用の近似。資源の絵は初期分布。 |
| 取引時の視線と拠点の記憶 | 通常LWの `camp_trade_calls`（既定無効）で待機・進路なしの固定回転を解除。観測した相手への注意と移動を反映した拠点内の見込みを取引に限定して保持。 | [四軒村の5配置](../experiments/island_lw/village_rgbd/README.md#trade-focus)では相手の追加撮影も使用。[俯瞰と双方の目線で再生](../gui-p5/village/README.md)。四軒村の1日試行は取引未接続。 |
| 周辺の景色・炎・自分の移動から判断する村の内外 | [四軒村の取引5配置](../experiments/island_lw/village_rgbd/README.md#trade-place)で木・岩・家などの位置関係を一つのMBにまとめて照合。玄関出発でも背中合わせのA・Bは村内と判断。中心までの距離は不明で取引4件。 | 局所のみ。既存の固定研修の散策記録を使用。村外の誤認は2→0件、全32視点が不明。実景の岩の寄与は未確認。通常LWの生活判断や人間関係の内外には未接続。 |
| 四軒村の遠方探索 | [192 LW四方の局所試験](../experiments/island_lw/village_rgbd/README.md#far-field)で4人が玄関から出発。48 LW未満が空のとき、A・Dが遠方の食料を採取し村へ戻った。 | 通常地図は変更なし。内外の判断は本人のRGB-Dと自己移動による並行記録だけ。探索や帰還の選択には渡さない。 |
| 四軒村の障害物と隙間 | [Bの一歩と2本の木](../experiments/island_lw/village_rgbd/README.md#stride)で、RGB-Dの追加観測を反発勾配に接続。ρに応じて隙間を分解し、本人の幅と比較。 | `stride_probe.jl` の局所実験で有効。通常LW、従来の遠方探索の既定動作は維持。 |
| 四軒村の木の個体差 | [単独木](../experiments/island_lw/village_rgbd/README.md#tree-signature)、[3本の同時観測](../experiments/island_lw/village_rgbd/README.md#tree-landmark-mb)、[周囲の木・岩・家との位置関係](../experiments/island_lw/village_rgbd/README.md#tree-scene-mb)。[遠方探索の1日比較](../experiments/island_lw/village_rgbd/README.md#far-tree-day)で、本人が道中に覚えた樹形と配置を食料・帰還の目印候補に接続。 | 四軒村のGPU実験で `far_tree_day.jl --landmarks` を指定した場合のみ。通常LWの既定動作は維持。配置が同じで木だけ入れ替わると誤認が残る。 |
| 四軒村の食料への追視と移動 | [首と足の向き](../experiments/island_lw/village_rgbd/README.md#pursuit)。接近中に本人が見た対象を追い、視線と障害物の反発を合成。 | GPUの `--acorn-day` 限定。通常LW、帰還、別目的の行動、採取可否は従来どおり。 |
| 四軒村の実行中の観察 | [ドングリ研修後のGPU試行](../gui-p5/village/README.md#live)で確定した4人の移動、発見、採取、入庫、在宅・睡眠を毎秒追記し、同じPCのブラウザで追跡できる。 | `--acorn-day` と `LW_VILLAGE_LIVE=1` の併用時のみ。既定は無効。画面からLWへ操作は返さない。 |
| 四軒村の採取と在宅の再生 | [1日の記録から見どころを生成](../gui-p5/village/README.md#harvest)。RGB-Dの接近開始記録があれば「！」と本人が見た食料の絵を表示。採取・荷下ろしの動作は実績に合わせて補間。屋内は配置に従って描画を省き、状態記録から窓明かりを切り替える。 | 観察画面のみ。LWの視覚、判断、所持品は変えない。 |
| 四軒村の3D障害物とLW | [同じ4人の600秒比較](../experiments/island_lw/village_obstacles/README.md)。建物・家具・幹・岩の円柱を通行、目線の遮蔽、食料の視認と採取に接続。玄関の方向はLWに合わせる。 | 局所のみ。通常の島では既定無効。外出・帰還は既存LW、帰宅の近距離直進は通行可能な場合に限定。3D画像の画素入力、屋内生活、鹿との共有は未接続。 |
| すれ違いの左右の癖 | 2026-12-30、[帰路11秒目のBとCの間隔で反復](../experiments/island_lw/peer_passage/README.md)。各自5対5で始め、実行経験とHを別々に更新。4人組128組で比較後、[左右の違う4人組を混ぜて交流頻度を比較](../experiments/island_lw/peer_passage/README.md#mixing)。[四軒から探索・帰還](../experiments/island_lw/peer_passage/README.md#outing)では人間LWの実験用コピーで歩行方向に反映。 | 通常LWは未接続。接触を検出しても人同士の強制停止は行わない。譲り合い、相手別の予測は未検査。 |
| 見えている人への接近の見込み | [四軒村の6シードで比較](../experiments/island_lw/peer_passage/README.md#movement)。本人の社会視野と直前の自移動から、目的別の操舵後に接近損失・身体表面の反発と前進量を比較。帰宅や対人接近でも作用。走行・登攀は専用検査で確認。 | 局所のみ。通常LWは未接続。相手の予定や正確な位置は判断に渡さない。強制停止はなく、接触は残る。 |
| 接触時の身体と痛み | [四軒村のAとB、25〜30秒目](../experiments/island_lw/peer_passage/README.md#pain)。世界が身体のめり込みを防ぎ、本人が接触方向と強さから次の一歩を評価。再接触は残り、互いに押し込む速さは低下した。 | 局所のみ、通常LWは未接続。痛みを次の1秒に反映する暫定設定。負傷、長期の痛み、帰還への影響は未検証。 |
| パーソナルスペース | [四軒村のAとBで6条件を比較](../experiments/island_lw/peer_passage/README.md#space)。見えている相手ごとに、自分の関係MBから視覚反発の幅を変える。A→BとB→Aは別々。[6シードで接触と帰還を比較](../experiments/island_lw/peer_passage/README.md#space-outings)。 | 局所のみ、既定無効。実験用に与えた援助経験と実行中の経験を合わせて参照。相手の参照は社会視野から取得。対面の経験による距離の学習は未接続。 |
| 接近速度への反発と回避後のH | [片方が走る四軒村の比較](../experiments/island_lw/peer_passage/README.md#relative-motion)。観測からの相対速度で進路を評価し、実行後の触覚・次の視認でその動作の余裕の見込みと照合する。 | 局所のみ、既定無効。走行の提案だけ一歩指定。通常LW、動物、人物・場所ごとの危険記憶は未接続。 |
| 人ごとの移動時の警戒と援助の見込み | [接触と果実の受領を組み合わせた4条件](../experiments/island_lw/peer_passage/README.md#passage-trust)。同じ相手の関係MBで、接触と離れた経験を視覚反発の幅へ、受領を援助先の選択へ反映。 | 局所のみ、既定無効。四軒村の過去の一歩と譲渡の機会を再現。以前の親しさによる距離比較は別条件。通常LWの操舵・生活には未接続。 |
| 実際の接触からの警戒と再接触 | [四軒村の6シードと2場面の追試](../experiments/island_lw/peer_passage/README.md#trust-outings)。身体で感じた接触と目で確認した離隔を本人の関係MBに記録し、次の移動で参照。 | 局所のみ、既定無効。未経験からの6シードで接触の相手を特定できた例は0件。追試でAとBが互いへの警戒を強めた。再接触の減少は未確認。 |
| 観察UI・局所ライブ | [Julia LW観察室](../gui-p5/lw-observer/README.md) は保存状態の再実行リプレイと局所ライブ取引。[旧p5 Viewer](../gui-p5/README.md) はPython bridgeの読み取り表示。 | Julia観察室の局所ライブは2体・初回固定提示等の限定条件。通常生活全体のライブ操作画面とは別。記録にない判断は補完せず、補間軌道も実行軌道と区別。記録上の実ブラウザ表示未検証の制約も残る。 |
| Godot・Luanti | [Godot](../godot/rdl-game-ai-workbench/README.md)、[Luanti](../integrations/luanti/README.md) の既存連携を維持。Juliaの主要機能移行とは別の経路。 | Python bridge等の観測・行動連携があることと、現行Julia LW/生態系全体の接続・同値を分ける。今回エンジンを起動せず、現行環境での動作確認は未実施。 |
| API操作個体 | [api_trade_agent](../src/lw/configured_paths/api_trade_agent.jl)、[専用ランナー](../experiments/simple_language/api_agent_run.jl) の実験用凍結コピーへ接続。通常LWにAPI操作個体は接続しない。上の教官APIとは別機能。 | [API個体の試験記録](../experiments/simple_language/API_AGENT.md)。本人への投影と既存候補集合を入力し、世界を止めてAPIを呼ぶ。候補生成等に既存MB判断が残り、独立した汎用認知・正確な自己記憶の成立を示さない。 |

## 実際の実験条件を読む基準

代表例は次のとおり。これらをリポジトリ全体の既定値や、現在実行中の設定として扱わない。

| 記録 | 凍結版・実際の条件 | 確認範囲 |
|---|---|---|
| [釣果率2倍・新規30日](design/LW_Facial_Communication_Runtime_20261206.md#fishing-catch200-result) | `37f2b70`、人4体・研修5日、河川基礎確率を元の2倍。取得食材の利用・損失見込み、取引と表情repairあり。動物/APIなし。 | 30日・exit 0、4体生存/行動可能、120日記。釣り83試行/14匹、魚腐敗7、取引成立3。魚の大量余剰は未確認。元の同期間より釣り試行が減っており、釣果率だけの比較ではない。 |
| [「習う」親MB版10日](design/LW_Learning_Parent_10Day_20261205.md) | `0956c2b`、人4体、初期研修5日、身体・採取・加工・釣り・非公開倉庫・取引・援助・個人宅・日記ON。動物/危険/API/名称会議/議事録OFF。 | 10日完了・終了コード0の記録。本人再使用、教え手交代、通常交渉での使用を確認。親Hは全て0で、見積超過・身体割込みの長期効果は未検証。 |
| [時間見込み変更の9日目](design/LW_Time_Forecast_Margin_20261205.md) | 開始HEAD `6c78dd7`。上記実験の8日末保存を使う旧新比較で、初日から新仕様で育てた試験ではない。 | 両版9日目完了、変更版は12/6 JST完了の記録。局所同一入力と1日全体の挙動を分けている。これを現行HEADの新規10日/30日完走へ拡張しない。 |
| [余白のある時間見込み・新規10日](design/LW_Time_Forecast_Margin_10Day_20261206.md) | `e13807b`（実装は`7f0c8dc`と同じ）。初期状態、人4体、上記親MB版10日と入力同値、研修5日、動物/危険/APIなし。 | 10日・exit 0、4体生存/行動可能、40日記、271項目PASS。実採取75→78、荷下ろし41→53、日内743→596秒。全80個体日の行動集計を照合。単発・行動差込みで、帰還・長い釣りや既知の候補構築問題は残る。 |
| [日記執筆保持30日](design/LW_Diary_Written_Retention_30d_20261204.md) | `7db858d9`、人4体・動物なし。日記、暫定命名、教官API会議/議事録を有効化した当時の条件。 | 30日完了の記録。ただし12/5以降の教え合い・時間見込み等の変更前。同日の[「現行30日」開始記録](design/LW_Current_Language_30d_20261204.md)は外部停止・日末未保存で、別の完走証拠ではない。 |

## 更新時の確認

接続の追加・撤去時には、入口、実際の呼出し、既定値、依存設定、保存/結果への記録を確認して該当行を更新する。
新しい実験結果は版・入力・完了状態・測定区間を確認し、局所成功を長期保証へ広げない。
古い監査の結論が後続変更で置き換わった場合は、その変更記録と現行ソースを優先し、過去の記録自体は保持する。

### 樹木外見の観測

季節島に人が新規参加すると、広葉樹の一部に夏の果実、別の木に秋のドングリが見える。年内の結実期と距離・ρ・照明に応じ、枝の実の見え方を場面MBの `tree_crop` に記録する。赤い果実は通常の採取で取得できる。[夏の東部4人・10日間](../experiments/island_lw/README.md#life-summer)で、採り切った後に実った分の再採取まで確認した。ドングリは落下後の地面在庫を鹿と共有する。旧参加データには新しい採取地点を追加しない。[東部の実の観測・収支検査](design/LW_Island_Tree_Foliage_20261221.md#tree-crops)

針葉樹は通年葉を保ち、春の淡い新芽、深緑の葉と冬の青緑を視認できる。遠方では同じ緑にまとまる。木が複数見えても幹の色が同じで他に目印がない場合、視覚には残っても場面が成立せず記憶に残らないことがある。[東部の2本の同時観測](design/LW_Island_Tree_Foliage_20261221.md#conifer)

季節島の人間参加版と独立地区では、樹木情報と `landmark_routes` があれば毎朝、木の葉の色と量、枝先を更新する。統合版は島の通算日と木の区画の気候、独立地区は開始日と東部基準を使用。視線に当たれば距離・ρ・照明に応じた `foliage` を返す。`mb_simulation` では最近の見え方を場面の `tree_foliage` に保持する。季節名、採取予測、教官の授業は追加しない。[局所検査と東部の観測](design/LW_Island_Tree_Foliage_20261221.md)

`tree_landscape_scene(seed)` の tree_resources を含む入力で landmark_routes が有効なら、採取目的なしでも既存の視線に当たった木の外見を観測する。mb_simulation 有効時は成立した場面ノードの tree_views に色・距離帯・相対方向ごとに保持。照合キーと経路選択は従来通り。世界ID、分類名、在庫、硬さは渡さない。枝ぶりは静的な外見で、採取残量を示さない。通常の資源情報なしの地図には追加されない。検査は experiments/world_features/tree_checks.jl。

既存の地図JSONでは scene.tree_visual_seed を指定すると、既存の world_id・kind・food_index から樹木情報を復元する。MBの tree_visible_ticks は木が視線に入った観測tick数（複数本でも1）。`julia --project=. experiments/world_features/prepare_tree_run.jl 新規出力先` で共有竿版4人10日の入力とソースを準備する。準備成功は本実験の完了を意味しない。

### 鹿に似た島の獣の資源（設計用）

[素材・操作・用途の関係](design/LW_Craft_Network_Plan_20261213.md#deer-resources)を [LW.craft_uses / craft_sources](../src/lw/world/deer_resources.jl) で双方向に照会できる。火の関係も参照する。[局所検査](../experiments/craft/deer_resource_checks.jl)は条件付きの到達可能性まで。個体MB・教官の実演、落ち角や死体の生成、解体・加工・在庫・摂食、鹿の全動・群れ近似には未接続。

### 食品の概念ネットワーク（段階A・B、局所）

2026-12-26。実演中に使う副材料を提示した場合、[craft_observe!](../src/lw/learning/craft_observation.jl) が本人の加工MBに観測の出典と外見を記録する。[craft_requirements](../src/lw/decision/craft_requirements.jl) で欲しい完成品から１工程をたどり、未習得・観測不足・手元の材料不足・設備不足を区別する。[試食と実演の比較](design/LW_Craft_Network_Plan_20261213.md#food-concept-a)はドングリ加工、焼き魚、塩焼き。教材・注視・目標は局所試験で指定。通常の研修・食事・取引からの呼び出しはない。

同日、[貝を加えた４工程の局所検査](design/LW_Craft_Network_Plan_20261213.md#food-operation)で、実演中の動作から焼き魚・塩焼き・焼き貝が同じ操作を共有するようにした。未経験の食材への適用は仮説。観測できる動作列と検討する食材は試験側で指定する。

[段階Bの局所検査](design/LW_Craft_Network_Plan_20261213.md#food-transfer-b)では魚の実演から生貝に同じ動作を試し、[本人の試行](../src/lw/learning/craft_transfer.jl)で変化と所要時間を照合する。結果を確認できた場合のみ、焼き貝から必要な材料を逆算できる。

[焼き貝の実食試験](design/LW_Craft_Network_Plan_20261213.md#food-transfer-meal)では、[実際に食べたとき](../src/lw/simulation/craft_tasting.jl)に本人の加工記録、食べられた証拠、品質別の味記憶をつなぐ。出来立ての上乗せは別に保存する。試す機会は実験で指定。通常LWの自律的な加工・食事選択や語彙学習には未接続。

[味を覚えた後の選択](design/LW_Craft_Network_Plan_20261213.md#food-self-choice)では、Bの[加工経験と味から材料を逆算](../src/lw/decision/craft_meal.jl)し、視認して手の届く生貝の採取、加工、実食を各段階で見送りと比較した。初回試食後の同じ状態から256機会中113回が実食まで進み、味の評価だけ中立にすると37回。通常生活での移動や他の食料との比較は未接続。

[果実と生貝の比較](design/LW_Craft_Network_Plan_20261213.md#fruit-or-roast)では、本人が食べた外見に直接つながる採取と、１工程必要な採取を同じ候補にした。[等距離での局所試験](../experiments/craft/fruit_choice_checks.jl)の追加4,096機会で、最初に果実58.5%、生貝28.3%、見送り13.2%。生貝を持ってから果実を採った場合も貝は手元に残る。通常の探索や長期的な食事計画には未接続。

### 太陽と空の観測（局所）

[太陽の位置と見え方](design/LW_Craft_Network_Plan_20261213.md#sun)　2026-12-28。共通の世界時計から東の低い空、高い空、西の低い空、地平線下の順で位置を求める。晴れて空を見られるときだけ、本人には低い太陽か高い太陽が見える。通常の見回し、時刻の推定、MBへの記録には未接続。既存の昼夜照明・日射量・乾燥速度は変更なし。

### 焚き火の燃料、光、熱、木灰（局所）

[雨と焚き火の熱収支](design/LW_Craft_Network_Plan_20261213.md#fire-rain)　2026-12-28。局所火床に雨の強さと屋根を渡すと、直上からの雨で蓄熱が減る。同じ枝を60秒燃やしてから毎時16 mmの雨にさらすと61秒後に消え、薪が180秒分残った。屋根の下では雨なしと同じ時間まで燃えた。通常LWの拠点光源、季節島の日次気象、自律的な火の管理には未接続。

[雨を遮り、乾いた枝を使えるまま保つ](design/LW_Craft_Network_Plan_20261213.md#rain-shelter)　2026-12-28。採取した枝は現在の置き場の雨にさらされる。個人宅の屋根の下では直接の雨を遮り、乾いたままなら火床に移して着火できる。本人は雨の前後に見えた覆いと枝から、変化しなかった場合も含めて置き場ごとの結果を覚える。通常生活での自律的な運搬や保管、身体の雨濡れには未接続。

[空模様と枝が乾くまでの見積もり](design/LW_Craft_Network_Plan_20261213.md#sky-drying)　2026-12-28。条件を揃えた試験では晴れなら残り１日、曇りなら２日、空が見えなければ両方の経験から1.5日と予測。[季節雲を自然に発生させた試験](design/LW_Craft_Network_Plan_20261213.md#thin-clouds)でも２年目に曇りの経験を記録。通常生活の観察・採取判断には未接続。

[教官なしで枝の自然乾燥を覚える](design/LW_Craft_Network_Plan_20261213.md#passive-branch)　毎日同じ位置から木についた枝を観察する局所試験。見た目の変化と初めて確認した日数を本人のMBに残し、別の枝で想起できた。実演・自分の作業・手順は記録しない。天気を観測しない場合は全経験を合わせる。

[雨の後の区画の湿りと採取枝](design/LW_Craft_Network_Plan_20261213.md#branch-rain)　季節島で日ごとの雨・日照・気温を区画ごとに１値へ集約。採取したときに枝の水分を確定し、以後は火床の水分収支で扱う。落ち枝は土壌水分も参照する。局所検査でのみ有効。

[枝で覚えた乾燥を粘土に試す](design/LW_Craft_Network_Plan_20261213.md#clay-drying-transfer)　Bが手元の動き、湿り、火の見える場所を結びつけて未知の塊に試す。乾いたと観測してから素材別に記録する。教官から粘土の工程は渡さない。通常LWと陶器製作の自律計画には未接続。

[枝と粘土の水分量、乾燥と着火の再試行](design/LW_Craft_Network_Plan_20261213.md#branch-drying) は局所のみ。共通の残量計算に、熱、広げた状態での時間、日照、風を入力できる。実演を見たBは同じ湿った枝を乾かして再着火を試せる。火床の観測は既定で粗く、注視時に水分の見え方を区別する。季節島の天候や通常研修には未接続。

[教官の工程参照と火起こしの伝承](design/LW_Craft_Network_Plan_20261213.md#concept-teacher) は局所のみ。既定OFF。初回の教官だけが火種を得る工程を参照できる。作業を見た個体は手元の動きと枝束の変化を本人のMBに残し、別の火床で再現できた。通常研修・自律的な点火判断には未接続。

[火起こし道具](design/LW_Craft_Network_Plan_20261213.md#fire-starter) は局所試験の拠点に完成品１組を初期配置。`fire_starter_item_id` で既存の携行品を指定し、所持者が冷えた焚き火や松明に着火できる。通常LWでは未配置。個体への知識付与・自動点火は行わない。

[松明と焚き火の世界側のρ](design/LW_Craft_Network_Plan_20261213.md#fire-rho) は乾いた松明や遠方の火を低コストで進め、加熱や乾燥などの必要に応じて区間を細かくする。光と熱が変わらない区間は `fire_window` でまとめて参照可能。個体の観測ρとは独立。通常LWの拠点の松明は従来の静的光源のまま。

[LW.Hearth](../src/lw/world/hearth.jl) で枝の投入、乾燥、燃焼、熾火、消火、近くの火床への分火、灰の回収を扱う。[局所試験](design/LW_Craft_Network_Plan_20261213.md#hearth)で夜間の視認、魚と貝の加工、樹脂の軟化、土器の焼成に同じ火の状態を渡した。初期の火種と操作は試験で指定。通常の中央焚き火・加工設備、日内時計、個体による火起こしや維持判断には未接続。

### 川岸の粘土採取（局所）
`LW.clay_sites(scene)` を新規世界で一度呼び、返った地点群を Materials.World と一緒に保存する。再生成すると初期在庫に戻る。到着済みの地点で `LW.dig_clay!(world,site)` が在庫を1減らし、籠に積める粘土塊のIDを返す。地点間の移動完了は局所試験で与える。通常生活の自律探索・採取や視覚には未接続。`julia --project=. experiments/craft/clay_site_checks.jl` で共有竿版地図を検査。引数に実験入力JSONも指定可能。

### 樹脂と樹液（世界側の局所試験）
LW.tree_exudates は潜在枠の照会。collect_exudate! で直接採れるのは針葉樹の自然樹脂のみ（共有竿地図33本70単位）。広葉樹には空の焼成済み土器を carry_vessel! で運び install_sap_vessel! で設置し、後日 retrieve_sap_vessel! で外して同じ器で持ち帰る。木と器は各1件まで。未貯留時は設置を維持。回収時に経過分を確定し、設置中の枠照会は流出分未反映。TreeResources と Materials.World は一対で保存する。移動完了と現地での操作は局所試験で与える。通常生活での自律採取・所有権・飲用は未接続。experiments/craft/sap_checks.jl と experiments/world_features/tree_checks.jl で検査。

### 樹脂塊の加熱・冷却
LW.collect_exudate! の樹脂採取成功時は硬化した ResinLump を返す。source は木・採取枠・世代を含む元の候補。LW.expose_resin!(lump, seconds; heat=0) で同じ塊を更新し、熱への曝露時間は呼び出し側が与える。実際の焚火・接着作業・個体の判断への接続は未実施。experiments/world_features/tree_checks.jl で保存再開と反復を検査。

### 木と石の樹脂接着（局所）
LW.bond! は軟化した樹脂1塊を二つの表面の結合に割り当てる。LW.joint_strength は硬化後のみ有効。LW.test_joint! は限界超過で破断を記録。破断後の回収や再利用、物体の移動拘束、通常生活のクラフト判断は未接続。experiments/craft/adhesion_checks.jl で接着面の状態、再加熱、保存再開を検査。

### 結束・接着の並列拘束（局所）
LW.bind_cord! で完成済みの紐を使い、接着と同じ joint_strength と test_joint! で検査する。BoundJoint は同じ一対に対する樹脂と紐を呼び出し側が渡す前提。表面は結合時点の値。物体IDによる組み合わせ検証、紐の製作・回収、通常LWの判断と移動拘束は未接続。experiments/craft/binding_checks.jl で湿りと粗さ、分担、破断、再加熱、保存再開を検査する。

### 植物繊維から結束（局所）
LW.make_cord! は籠用の長草1束または蔓1本を消費、根は採取と製作を一括で処理して1枠を消費。成功時に既存の Cord を返す。experiments/craft/fiber_checks.jl で共有竿版の根218本を評価し、最強の根と長草・蔓を同じ表面で比較。長草と蔓は在庫が数量管理のため種類別の代表値。通常の個体による材料選択・製作や作業時間には未接続。

### 風による枝のしなりと落枝（局所）
LW.BranchWeather に樹木状態を渡し、branch_wind! で指定した枝に風イベントを適用。無風で復帰し、折れた場合は枝の採取枠を消費して pick_fallen_branch! で一度だけ拾える。落枝と曲がりを含めて保存する。通常LWの天候・描画・自律採取は未接続。experiments/world_features/branch_wind_checks.jl で共有竿地図374枝を検査。
