# 呼びかけの成立見込みと対価見込みを分けるH

2026-11-29。開始HEAD `5f9166a`。
通常LWの呼びかけ・受渡通知へ接続し、局所検査を実施した。長期運転は未実施。

[売却・援助の前回変更](LW_Sale_Aid_Compound_Selection_20261129.md)では、
売り募集に対価を含む条件付き利益を加えた。一方、呼びかけの結果は `exchanged` なら成功としてHを消す近似だった。
今回は「交換が起きる見込み」と「成立した場合に得る利益の見込み」を別々に照合する。
無償移転や不利な条件で成立しても、予想した利益との差を見失わないことが目的である。

## 二つの見込み差

開始時の条件付き利益をB、成立見込みをp、対応する交換が成立したかをS、
本人の実際の受渡を開始時の尺度で評価した利益をAとする。
いずれも主観的な評価単位であり、吸収された栄養や世界の客観的価値ではない。

|台帳|試行の見積もり|対応する観測|更新する場合|
|---|---|---|---|
|成立 `occurrence_balance`|p × B|成立ならB、不成立なら0|対応する呼びかけの終了を確認できた場合|
|対価 `terms_balance`|B|実利A。損失なら負値を保持|成立し、本人の受渡前後と凍結評価モデルが揃う場合|

実装の開始時期待値は従来どおり `p * max(0, B)`。買い・売りの開始候補は正の利益を前提とする。
更新には共通の [forecast_difference!](../../src/lw/decision/forecast_difference.jl) を使い、
各台帳が累積見積もりと累積観測を保持する。

```
occurrence_H = max(0, occurrence_expected_total - occurrence_observed_total)
terms_H      = max(0, terms_expected_total - terms_observed_total)
H            = occurrence_H + terms_H
```

台帳内では有利な差が過去の同種の未解消差を減らし得る。台帳間では相殺しない。
予想より成立しやすかった幸運で、対価が足りなかった不利益を消さないためである。
反対に、不成立時は対価台帳へBを加算せず、起きなかった取引の条件まで失敗として二重計上しない。
同じ台帳にどの程度の差が残るかを共通式で決め、成立を理由とするH全消去は行わない。

選択時は従来の `priority = p * max(0, B) - H - effort` を使う。
成立確率の件数更新と `initial_probability=0.5`、呼びかけ費用 `effort=0.25` は維持する。
新しい台帳間の重み、許容誤差、報酬係数は追加しない。共通差分APIの既定tolerance=0を使う。
呼びかけHは当該buy/sell・品目の経験であり、食欲・食事・身体等の親目的Hを直接消さない。

## 開始時に固定する評価材料

[trade_call_outcome.jl](../../src/lw/decision/trade_call_outcome.jl)の
`trade_call_evaluation_model` が呼びかけ開始時に数値モデルをdeepcopyする。
返答・交渉中に好み、空腹、備蓄見込みが変わっても、結果照合だけ後の尺度へ差し替えない。
開始時の本人在庫と持ち物評価に必要なmetric・交換経験の部分だけを保持し、本人のmap全体やworldを保存しない。
モデルは本人のpendingに置き、相手に送る募集情報から除く。

|候補の入口|固定する材料|本人の受渡結果の評価|
|---|---|---|
|通常の買い・売り|食品weights、valuation、売りの任意use_model|既存 `item_social_actual` で食品・持ち物の前後差を共通合成評価。将来返報を実現済み利益にしない|
|meal_goalの買い|入力種類別の最良既知meal_values・対応output、手持ち食品counts、stock_model|受渡前後の倉庫countsに固定した手持ちcountsを足し、最良食事価値の差と将来備蓄の差を評価。持ち物差も加える|
|どちらの持ち物も|開始時metric・交換経験・食品評価weights|本人が受け取って観測した外見を固定した評価方法へ入力。相手の秘密の種類IDや好みは使わない|

[trade_request.jl](../../src/lw/decision/trade_request.jl)は通常buyに `mode="compound"`、
meal_goal buyに `mode="meal_stock"` の `evaluation_model` を添える。
meal_goalは各種類の最良食事価値を一度求め、同じ数値で既存候補を比較する。
この添付のために候補勾配や同点時の選択順を変えない。
売りも [sale_outlook.jl](../../src/lw/decision/sale_outlook.jl) の条件評価に使った材料を添える。

実利は呼びかけ前後の長い時間差ではなく、対応する本人通知の `own_before`／`own_after` から求める。
待機中の摂食・採取・腐敗・別取引を、その交換の対価として数えない。
meal_goalの手持ちも固定するのは、通知が個人倉庫の受渡を記述するためである。
相手側の私有在庫や相手が評価した効用を、本人の実利に流用しない。

## 結果の帰属・観測不足・保存互換

[camp_trade_calls.jl](../../src/lw/configured_paths/camp_trade_calls.jl)と通常実行側の配線では、
呼びかけ、会合、提案系列、本人の結果通知を対応させる。
別の相手・別の提案・古い通知を現在の試行の成果にせず、同じ結果は一度だけ適用することを検査対象とする。
中断は不成立と混ぜず、別の呼びかけへの応答後に起きた交換を元の呼びかけへ戻さない。
提示時に `call_event` と提案系列の `root_id` を対応付け、逆提案でも同じ系列を追う。
逆提案に伴う旧案の `declined(reason=countered)` は最終拒否として数えない。
加工完成品の受渡にも本人通知を使う。消えた提案だけを根拠に期限切れとせず、
通知がなければ観測未完の中断にする。会合相手の離脱時も対応する試行を終え、pendingを残さない。

成立通知だけがあり、実利を計算できる本人の受渡情報がなければ、対価評価は保留する。
観測不足を利益0、損失、予想どおりの成功には置き換えない。
記録では `terms_evaluated=false` と `actual=nothing` を区別して残す。
対価あり・無償をstatusの名前だけで分類するのではなく、本人の食品・持ち物の増減と実利を扱う。

旧保存のHしかない場合は、最初の更新で旧Hを成立台帳の初期未解消分へ一度だけ移す。
対価台帳は0から始め、以降は既存台帳を使って旧Hを重複移入しない。
旧pendingに凍結モデルがなければ後知恵で作らず、その試行の対価評価を保留する。
旧会合に呼びかけとの対応情報自体がなければ、結果の帰属を推測せず中断記録を残す。
モデルと台帳を持つ新保存ではそのまま再開する。

`opportunity_result` には条件付き期待値、成立確率込み期待値、実利、評価可否、
成立H・対価H・合計H、食品差分、対応するevent／offerを記録する。
数値差と観測不足、非成立と不利な成立を後から追える形にする。

## 検証状況

Windows版Julia 1.13.1、`--startup-file=no --project=.` で逐次実行した。
元の30日実験・凍結ソース・既存チェックポイントは変更していない。

|検査|確認する境界|結果|
|---|---|---|
|[trade_call_forecast_checks.jl](../../experiments/social_relationships/trade_call_forecast_checks.jl)|期待条件と実対価、無償・損失、二台帳、凍結、観測不足、保存互換、他キー・RNG非変更|129 PASS|
|[trade_call_valuation_checks.jl](../../experiments/social_relationships/trade_call_valuation_checks.jl)|加工用途・塩の二重評価防止、物品の外見と凍結経験、手持ち＋将来備蓄、評価材料の別名共有防止|37 PASS|
|[trade_call_outcome_integration_checks.jl](../../experiments/social_relationships/trade_call_outcome_integration_checks.jl)|本人通知の向き、逆提案系列、完成品の受渡、無関係・重複通知、期限切れ・中断、資源保存|224 PASS（専用112＋共通112）|
|[trade_opportunity_checks.jl](../../experiments/social_relationships/trade_opportunity_checks.jl)|不成立・中断・重複終了、既存機会選択、保存復元|144 PASS|
|[sale_outlook_checks.jl](../../experiments/social_relationships/sale_outlook_checks.jl)|売却の条件付き利益、機会評価ON/OFF|320 PASS|
|[meal_goal_connection_checks.jl](../../experiments/social_relationships/meal_goal_connection_checks.jl)|候補値・選択順と数値モデルの対応|11 PASS|
|[future_product_integration_checks.jl](../../experiments/social_relationships/future_product_integration_checks.jl)|加工中の返答、原料交渉、合意・加工完了後の受渡|591 PASS|
|[camp_surplus_local_checks.jl](../../experiments/social_relationships/camp_surplus_local_checks.jl)|売り募集の通常交渉、日次制限ON、買い・売り・保留|518 PASS|

共通fixtureをincludeする検査があるため、件数は重複を除いた総数ではない。
既存の手書き売り募集fixtureに欠けていたevent IDを、通常生成器と同じ契約へ合わせた。
新規3検査を任意の `social` CI群に登録した。必須の基礎CIは増やしていない。

### 局所で確認したH

焼き魚1個を渡し果実2個を得ると予想した同じ開始状態（条件付き利益B=1.664320、成立見込みp=0.5）から、
実際の受渡だけを変えた。ここでの予想は呼びかけ時の仮説であり、相手と合意済みの約束ではない。

|実際に受け取る果実|本人の実利A|成立H|対価H|
|---|---:|---:|---:|
|2個|1.664320|0|0|
|1個|0.975480|0|0.688840|
|0個（無償で魚を渡す）|-0.202100|0|1.866420|
|3個|2.153060|0|0|

過去の対価Hが残っている状態では、後の取引が予想どおりでもそのHを消さず、
予想を上回った利益が同じ台帳の不足を減らすことを確認した。
未成立は成立台帳だけへ作用し、対価を観測できない成立では対価台帳を更新しない。
台帳は連続量であり、丸め誤差程度の残差を「失敗した／成功した」の分岐には使わない。

保存結果：[数値比較](../../experiments/social_relationships/evidence/trade-call-forecast-local-20261129.json)、
[実際の受渡と本人通知](../../experiments/social_relationships/evidence/trade-call-outcome-integration-20261129.json)。
後者は合意条件を与えた実行系の検査であり、自発的に同じ条件で取引を選ぶ頻度の測定ではない。

今回の目的は結果帰属とHの照合を正すことであり、長期の取引件数・利益・生活改善は未測定。
局所検査の通過を、全状況での取引頻度や成約率の保証とはしない。処理時間の比較も未実施。

## 維持する近似

`camp_trade_opportunity` は既定false。OFFでは本台帳による機会評価を行わず、
条件付き利益を比較する既存経路と日次制限を維持する。
初期成立確率・発話費用、一斉意味通知、集合場所、原料に対する買い手の想起・評価条件、
売却の初期1対1希望条件、buy/sell・品目単位の経験集約は引き続き暫定。
実時間の交渉費用、相手別・条件別への学習一般化、実際に食べた後の満足・栄養吸収までを
呼びかけの成果として計測する変更ではない。
宛先選択の `address_H` は返答の見込みを扱う別の局所経験であり、今回の対価台帳とは分けている。
