# 加工研修接続版の通常LW10日試験

2026-11-30。実行前条件の記録。基準は `3551d21`、通常LWの行動コードは同じ。
今回の追加は研修実行器の任意日数指定と、終了後の全日食品収支検査。

## 条件

- 初期状態からA〜Dの4体で10日。Windows、Julia 1.13.1、1 thread、動物・APIなし。
- 入力は `experiments/teaching/first-day-processing-20261129.json`。
  元入力SHA256は `C965107DAEB80F45FB03A6EB43813C75008453F8A71C41264DBDD5AEE6A71004`。
  実行時に `config.days=10` とし、実際の入力とソースを出力先へ凍結する。
- 選択seed 20261007、入力地図は前回と同じ。感度はA/B=0.5、C/D=1。
- 食料場33か所。食品の世界再生あり、季節設定は周期60日・再生率0.15〜0.3。
  個人倉庫への毎日補充なし、初期個人備蓄は各3個（果実2・岩塩1）。
- 三栄養素身体、活動容量、食事計画、加工、期限、味経験、香り、倉庫の異臭を有効。
- 個人倉庫非公開、取引・援助・人間関係・呼びかけ・加工後の見込み・将来備蓄を有効。
  直近の売却/援助品の合成勾配と呼びかけH更新は現行実装を使用。
- 個人宅、睡眠中の外界遮断、行動不能時の認知停止など、前回入力の設定を維持。
- 毎日checkpointを保存。途中の凍結ソース・入力は変更しない。

## 研修の固定設定と範囲

初日のみ教官への注視、ドングリ加工と魚焼きの課題順、材料支給、実演品の試食、
「自分で試して結果を確認する」親目的を設定経路として与える。
親価値4・確認事前見込み1、保留の確認間隔64秒・評価変化幅0.5は前回のまま。
通常の安全・身体・睡眠制約を通し、製品の期待と親の確認期待は分ける。
初日の5品目試食、既存の釣り研修と塩焼き試食の設定も維持する。

2日目以降は通常生活へ移る。保留した研修課題は未達として残り、翌日自動再開と
通常加工の実績による研修親への帰属は未接続。
[物まね案](../reflections/2026-11-30_imitation_action_attraction.md)は引き続き保留。

## 実行と確認

```powershell
julia --startup-file=no --project=. experiments/teaching/processing_teaching_run.jl experiments/teaching/first-day-processing-20261129.json FRESH_OUTPUT 10
```

ローカル出力先：`C:/Users/ken_m/Documents/Codex/teaching-parent-hold-lw-10d-20261130`。
`scripts/run_julia_scheduled.ps1` から一回限りのバックグラウンド実行を起動する。
終了はworkerのexit、実験のcompleted.json、teaching_verified.jsonと要求日数を併せて確認する。
研修検査はday-001保存状態に対し、全期間の身体収支と日ごとの食品収支は全10日へ行う。
実際の行動件数を必須成功条件にせず、研修後の加工・採取・釣り・取引・身体/睡眠と実時間を集計する。

状態：**2026-11-30 01:23 JST、`b99169a`から起動。実行中・結果未集計**。
凍結入力の4体/10日/研修ONと、manifest生成・Julia稼働を確認した。
タスク名：`RDL-Julia-0f6128ab16464ff49cbaf2e9b5ec1d37`。
workerログ接頭辞：`C:/Users/ken_m/Documents/Codex/teaching-parent-hold-lw-10d-20261130-worker`。
完了後に結果を追記し、タスク登録を解除する。
