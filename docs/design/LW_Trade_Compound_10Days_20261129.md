# 売却・援助・呼びかけHを接続した通常LW 10日試験

2026-11-29 20:23:46 JSTに開始。起動時の実装HEADは `b0a8e448e2d59068f30b336dace5f410b0c044c3`。
本書は開始条件の記録であり、10日完走・行動改善の報告ではない。

## 対象と条件

[売却・援助品選択](LW_Sale_Aid_Compound_Selection_20261129.md)、
[呼びかけの成立・対価見込み差H](LW_Trade_Call_Outcome_H_20261129.md)、
[廃棄時の損失認識](LW_Disposal_Loss_Connection_20261129.md)は通常LWに接続済み。
既存入力の有効フラグも揃っているため、新たな固定行動や選択係数は追加せず、現在の実装で実行する。

基準は `C:/Users/ken_m/Documents/Codex/fresh-food-30-20261129/input.json`。
初期状態から開始し、入力の変更は `config.days: 30 → 10` のみ。
JSONを再読込して正規化比較し、その他の値が同一であることを検査した。

|項目|条件|
|---|---|
|個体|人間A/B/C/Dの4体。動物なし|
|乱数|行動seed 20261007、地形seed 20261027|
|感度|A/Bの4感度は0.5、C/Dは1.0|
|身体|現行3栄養素・活動容量。食材40 E/個。旧reserve入力70は初期化用で、旧reserveを行動指標として復活させない|
|初期食品|各個体の倉庫に果実2・塩焼き魚1。手持ち0|
|世界の食品|果実9地点・85個、生ドングリ9地点・126個、川の魚15地点・60個|
|資源再生|地点の初期容量を上限に日15～30%、60日周期。倉庫への自動補充なし|
|所有・観測|個人倉庫、他者在庫は非公開 `open_stores=false`|
|生活|採取・探索・釣り・加工・食事・睡眠・個人宅・取引・援助|
|実行|このPC、Windows Julia 1.13.1、1スレッド、既存の一回限りScheduler起動|
|期間・保存|初期から10日。既存ランナーの日末チェックポイントを保存。実時間上限24時間|

主な有効設定：`camp_trade_calls`、`camp_trade_surplus`、`camp_trade_opportunity`、
`social_relationships`、`incidental_items`、`item_exchange`、`food_exchange`、
`trade_use_outlook`、`trade_stock_outlook`、`trade_relationship_investment`、`meal_goal`、
`camp_trade_processing`、`camp_future_products`、`observed_processing_wait`、
`food_aroma`、`store_odor`、`food_batch_expiry`、`personal_house_idle`。
`config.mb_simulation=on` なので、廃棄時にも本人の観測・記憶から損失を学ぶ経路を使う。

暫定設定として、釣り研修・塩焼き魚の試食・名前の教示、拠点内への一斉意味通知、
会合への接続、焚火周辺の休息、自宅での認知停止、睡眠中の外界遮断等は基準入力どおり残す。
旧ドングリクエスト等のOFF設定は有効化しない。取引・援助の件数は強制しない。
呼びかけ機会評価ONなので旧一日一回枠は使わず、本人の見込み・H・費用で開始を評価する。

## 保存先と再現

- 入力：[trade-call-outcome-10days-20261129.json](../../experiments/social_relationships/inputs/trade-call-outcome-10days-20261129.json)
- 入力SHA256：`85deb1878df9dad15db8050a257bb95373fdb7c4e7b98d61758f91ab88442215`
- 出力：`C:/Users/ken_m/Documents/Codex/trade-call-outcome-10days-20261129`
- 起動記録：`C:/Users/ken_m/Documents/Codex/trade-call-outcome-10days-job-20261129.*`
- Scheduler：`RDL-Julia-0c87326d0fa64eb9b7c456f9dba9ff12`

既存ランナーがsrcとintegrationを出力の `source/` へ複製し、個体一覧を4体にして読み込む。
元実験のソース・入力・チェックポイントは変更しない。実行中の凍結コピーも編集しない。

```powershell
$runArguments=@('--project=.','--startup-file=no',
  'experiments/body_macronutrients/lw_run.jl',
  'experiments/social_relationships/inputs/trade-call-outcome-10days-20261129.json',
  'C:/Users/ken_m/Documents/Codex/trade-call-outcome-10days-20261129','10')
./scripts/run_julia_scheduled.ps1 `
  -JuliaPath 'C:/Users/ken_m/Documents/Codex/tools/julia-1.13.1/bin/julia.exe' `
  -WorkingDirectory (Get-Location).Path `
  -DepotPath 'C:/Users/ken_m/Documents/Codex/tools/julia-depot' `
  -JuliaArguments $runArguments `
  -RunPrefix 'C:/Users/ken_m/Documents/Codex/trade-call-outcome-10days-job-20261129' `
  -Threads 1 -MaxHours 24
```

再実行時は出力・RunPrefixを未使用パスへ変更する。
完走判定はwrapperのexit_code、`completed.json` のdays=10、実際の日次件数、栄養収支検査を合わせて行う。
確認後はこの一回限りのSchedulerタスクを削除する。

## 終了後に確認するもの

- 買い・売りの呼びかけ、返答、交渉、実受渡。無償移転と対価のある交換を区別する。
- 開始時の期待、実対価、成立H・対価H。成立のみでHが消えず、未知の結果を利益0にしないこと。
- 自発援助の候補品・選択品・実転送、取り出し途中の中断。
- 腐敗・廃棄と本人の保管学習。未観測の出自を作らず、同じ損失を二重計上しないこと。
- 身体状態・行動不能、食料収支、日別の処理時間・保存時間、全体の割当・GC。

呼びかけrecordsは直近128件、援助recordsは32件のため、最後のログ長を全期間件数としない。
累積event_counts・H台帳・日末状態も使い、遡れる範囲と不明な範囲を区別する。
前回30日で該当廃棄が起きたのは19日目以降なので、10日内の学習0を接続不良の証拠にしない。
前回は最初の10日末保存まで約9分3秒。新しい選択で活動量が変わるので今回の所要時間は未確定。
