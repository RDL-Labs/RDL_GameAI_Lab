# 表情からの聞き返し・教示を通常LWへ接続する10日試験

2026-12-06。作業開始HEAD `0d09718`。
[前回の局所接続](LW_Facial_Communication_Local_20261206.md)を、通常のday更新から進める。
局所fixtureの成功と、生活中の発火・習得・再使用を分けて調べる。

## 接続と暫定設定

`scene.facial_communication_repair=false` が既定。今回の入力では明示ON。
既存の語彙研修と交渉観察学習が必要。通信不能から困惑様の顔を出す初期対応、
確認時の問い声・身振り、既知の相手IDを用いる近似は前回の設定を引き継ぐ。
顔に相手の私的な意味・正解語・MBを添えて渡さない。

通常生活の伝達失敗に対し、一つの会話episodeとして表情観測→確認→教示を進める。
距離、視線、顔の向き、照明、遮蔽、ρを通して見える特徴を使う。
ρを上げるだけで遠距離や遮蔽を無効化しない。見えない特徴は未観測のまま。

暫定の参加制御として、双方が対応可能な間だけscan/restの枠を予約する。
睡眠、身体の限界、作業、授業を優先し、強制覚醒や作業の中断を行わない。
教える/保留、確認/注視/保留の確率選択は維持する。
保留後に同じ会話を毎tick新しい質問として再生成しない。
既存の提示期限を自動で延長せず、教わっただけで過去の失敗提示を成立へ書き換えない。

この参加制御は合成勾配から自律獲得されたものではなく、
`configured_paths/facial_communication_runtime.jl` に隔離した暫定設定。
将来は会話の継続価値・他の目的との比較による参加へ置き換える。
初期授業は既存の公開問い声による教示を保ち、授業の一時scopeから戻る際に
通常の表情設定を復元する。両者の件数を混ぜない。

## 10日の条件

- 初期状態から人間A/B/C/Dの4体、seed `20261007`。A/Bの残差感度0.5、C/Dは1。
- 1日17,280世界秒、最初の5日は既存の研修。その後も通常の探索・食事・加工・取引・睡眠を行う。
- 動物なし、APIなし。語彙やMBの持越しなし。既存の本人語彙日記は継続。
- 比較元は `forecast-margin-lw-10d-20261206`。同じ入力に表情repairのONだけを追加する。
- Julia 1.13.1、1スレッド、毎日チェックポイント。入力・ソース・ランナーのSHA256を保存。
- 実験用の独立コピーをWindowsの単発Scheduled Taskで動かす。完了JSON、10日分、worker終了コードを併せて確認。

入口は [facial_communication_runtime_run.jl](../../experiments/simple_language/facial_communication_runtime_run.jl)。
観察集計は [facial_communication_analyze.cjs](../../experiments/simple_language/facial_communication_analyze.cjs)。

```powershell
julia --project=. experiments/simple_language/facial_communication_runtime_run.jl --prepare BASE_RUN OUTPUT 10
# 実行は scripts/run_julia_scheduled.ps1 から、OUTPUT/facial_runner.jl --run-prepared OUTPUT
node experiments/simple_language/facial_communication_analyze.cjs OUTPUT OUTPUT/analysis/facial-communication.json BASE_RUN
```

## 判定範囲

教示、観察からの習得、その後の本人の新規発話、相手の理解、実際の受け渡しを別に数える。
後続発話が同じ語を使っただけで、教わった結果と推定しない。
学習元episode・本人の参照・発話時刻・新規source・受信結果を対応づける。
授業由来、通常の交渉由来、それ以外の不明なsourceを分離する。
保持上限のある記録で見えないものは「なかった」と断定しない。
未知語を受けた場合は、元の公開ジェスチャーから先に観察学習している可能性もある。
後の教示記録は実演を観測して学習した証拠だが、それだけで初回獲得や唯一の原因としない。

学習頻度・取引回数をassertして増やすことはしない。
処理時間は保存込み/日内計測を分け、同seedでも行動差を含む単発比較として扱う。
今回の結果は、長期定着や別seedでも同じ頻度で発火する保証ではない。

## 結果

接続検査はruntime 412、既存表情1779、既存教示273、教え合い通常接続98、
計2,562項目PASS、失敗/エラー0。分析スクリプトの自己検査もPASS。
[接続検査](../../experiments/simple_language/evidence/facial-communication-runtime-20261206/checks.json)、
[教え合い回帰](../../experiments/simple_language/evidence/facial-communication-runtime-20261206/teaching-course-regression.json)。

短時計の作者設定fixtureでは通常executorのscan→ρ更新→実演からの学習、
保存再開時の状態/RNG一致を確認した。別の近接protocol検査では新しい受諾発話と
実交換まで成立。これらを通常10日の自発的発生数には含めない。
10日試験は検査済みソースを固定して実行し、完了後に結果を追記する。

### 既存テストの追随

教え合いの既存回帰検査には、中心見込み1秒・経過3秒で中断する旧期待が残っていた。
開始HEADでも同じで、時間見込みの余白4秒を含む現在の上限5秒では未超過となる。
本体の見込み・Hは変更せず、テストで与える未解決作業量を固定見込みの上限と
親の強度から作り、許容幅の外で親が再考するケースを検査するよう修正した。
