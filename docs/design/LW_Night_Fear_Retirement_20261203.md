# 旧夜間恐怖の通常LW接続撤去

2026-12-03。ユーザー指示により、旧 `night_fear` を通常LWから撤去した。
夜までの残り時間・帰還見積もり・近距離脅威を旧Hへまとめ、そのHから帰還要求を
抽選する経路と、表情・拾得時の緊急度・帰還ナビゲーションHへの注入を削除した。
専用の状態生成・更新・観測追加と `src/lw/decision/night_fear.jl` も削除した。
代替の強制帰還や新しい恐怖モデルの通常LW接続は追加していない。

## 入力互換と過去実験

| 入口 | 現行の扱い |
|---|---|
| JSON `config.night_fear` の省略／`"off"` | 旧夜間恐怖を使わず実行 |
| JSON `config.night_fear` の `"on"` その他 | 撤去済みであることを示す `ArgumentError` |
| `lw_day(...; night_fear_enabled=false)` | 旧呼出しとの互換用に受理 |
| `lw_day(...; night_fear_enabled=true)` | シミュレーション開始前に明示拒否 |
| `rock_gate/run.jl --night-fear off` | 互換用に受理 |
| `rock_gate/run.jl --night-fear on` | 出力作成・ソース複製前に明示拒否 |

過去のレポート、JSON証拠、保存済み入力、凍結ソースは変更していない。
旧ON実験を再現する場合は、その実験の凍結ソースを使う。旧ONを要求する
`run_retrieval_sweep.ps1` も現行runtimeでは拒否される。過去結果を読む監査スクリプトは保持した。
旧チェックポイントの自動移行は行わず、既存のソースハッシュ検査を維持する。

## 撤去契約検査

CIの旧恐怖式検査を `experiments/rock_gate/retired_night_fear_checks.jl` へ置き換えた。
旧関数が読み込まれないこと、ON拒否、省略/OFFでの状態・乱数列の一致、
OFFの保存再開一致、直接APIのfalse互換を短い統合fixtureで確認する。
帰還や交換の発生回数を成功条件にはしない。日次計画と表情の既存検査は別に実行する。

同日ローカル検証（Julia 1.13.1、1スレッド）：

- 撤去契約39項目PASS。省略/OFFの状態・乱数列、保存再開、false互換を含む。
- `mb_daily_plan_checks.jl` 59項目PASS。既存の日次計画・世界収支・保存再開を含む。
- `expression_checks.jl` 86項目PASS。既存の表情・援助・保存再開を含む。
- 層依存1407項目PASS、CIカタログ106件／常時9件の参照検査PASS（新方式の局所検査を含む）。
- CLIのON指定は終了コード1で拒否し、出力ディレクトリを作成しなかった。

通常LWの長期行動改善や新しい恐怖モデルの効果を検証した結果ではない。
