# 組み合わせ・教官議事録を接続した30日試験

2026-12-03、初期状態から30日を開始。**この記録は開始時点であり、30日完了結果ではない。**

- 実装コミット: `4f3deae5783e51fef38260bc813c831865cc98f4`（mainへプッシュ済み）。
- 実行開始: 2026-12-03 23:28 JST。Julia PID 13016。
- 実験: `C:/Users/ken_m/Documents/Codex/diary-composed-minutes-lw-30d-20261203`。
- 単発タスク: `RDL-Julia-6abb44ac35f44d19953479e4a3058b7f`。
- 初回状態は `started.json`、毎日の再開状態と時間は `checkpoints/`。
- 完了判定は `worker.exit.json` のexit_code=0、`completed.json`、検証済み30日を併せて確認する。

人4体・動物なし。前回の地形、資源、身体、研修、取引、語彙条件を継承した。
APIは3日周期の教官会議と観察者向け議事録に使用する。
[全条件と暫定固定の説明](LW_Diary_Combinations_Minutes_Runtime_20261203.md)。

入力の再帰比較で、前回日本語教官10日版との差は日数10→30と
`symbol_diary_combinations=true`、`symbol_diary_teacher_minutes=true` の3点のみ。
基準入力・新入力・original_inputのハッシュ、凍結ソース361ファイルのハッシュ、
4体の実行名簿を確認した。前回実験の凍結ソース357ファイルも変更されていない。

[保存した条件・入力・ソース指紋](../../experiments/simple_language/evidence/diary-composed-minutes-lw-30d-20261203/)。
基準入力SHA256: `3d550bcef4c6e43626e7b4b6dcdf15ed69eecbe5ed5b75981b72a3392ebd7567`。
今回入力SHA256: `9eafb4008633cb0ed072d5e6893decbb28e08632ca28026545650751158e0a73`。

完了後は `analysis/diaries.md` で本人の全日記、`analysis/meetings.md` で提案・採用、
`analysis/minutes.md` でAPI議事録をまとめて読む。会議前・会議後の語彙、保留理由、
API使用量と待機時間、全体の実時間を確認する。日記や議事録を本人の生活成果と同一視しない。

前回10日のworker時間約846秒からの暫定見積もりは30～50分。
語彙・行動・API待機で変わるため、今回実測と分ける。
