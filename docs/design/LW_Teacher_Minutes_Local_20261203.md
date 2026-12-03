# 教官APIによる観察者用の議事録

2026-12-03。開始時HEAD `d35e1f8`。会議後の公開記録から、教官APIに普通の日本語で
議事録を書かせる。本人の片言日記とは別の観察者用出力であり、4拍・本人の既知語という
制約は課さない。議事録を個体へ読ませたり、MB・H・語彙・合意の根拠へ戻したりしない。

## 入力と保存

入力は会議名、日（局所会議は未設定）、参加者、議題の公開特徴、提案語、公開確認者、
合意通知を受けて採用した人。新しい辞書へ許可した項目だけを取り出す。
本人の `decision_ref`、確率、H、内部の失敗理由、私的MB、在庫は送らない。
公開確認がない理由を「理解できなかった」「拒否した」等に推測して書かせない。

議題ごとの合意状態は記録から計算し、APIには決めさせない。
提案なし／確認記録が未完了／採用記録が未完了を区別する。通常会議の提案失敗時は
`topics=[]`でも`presentations`から議題を残す。前回9日目のような一括保留が消えない。
矛盾する確認・採用記録や、未検証の命名結果に採用が残る入力は受け付けない。

出力は日本語要約と議題別注記。議題ID・提案語・状態・確認者・採用者は入力と照合する。
Markdownは元記録から作る事実表とAPIの要約文を分ける。自由文の意味の正確さまで
機械的に保証するものではなく、本人の実際の発言を再現した会話録でもない。

`output_dir/teacher-minutes/<hash>/`に公開入力、API要求・応答、検査結果、`minutes.md`を保存。
同じ会議内容・モデル・指示なら保存済み応答を再検査して再利用し、APIを呼び直さない。
議題なしの会議はAPIを呼ばず`no_topics`を返す。
提案語や採用者が変われば別の要求になる。壊れたキャッシュは未作成扱いにして理由を残す。
通信や出力検査が失敗しても、元の会議の結果は変更しない。

## 設定と適用範囲

- `configured_paths/symbol_teacher_minutes.jl` の `enabled=false` が既定。
- 通常LWからは呼ばず、局所runnerまたは保存済み会議の後処理で明示ONにする。
- `symbol_minutes_records.jl` は局所・通常会議の記録形式を同じ公開入力へ射影する。
  通常会議の形式に対応したことと、通常LWの実行時に接続したことは別。
- 教官・固定教室・公開結果の選び方は設定経路。議事録生成は行動選択へ介入しない。
- `CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES` は既存教官の最大8議題・3要求・出力1600tokenを共用。
  3要求は初回＋最大2回の形式修正。既存の一時的rate limit待機は別の通信層に残る。
- モデルも既存 `gpt-4.1-2025-04-14`。規約は `public-meeting-observer-minutes-v1`。
- 将来、本人が議事録を読む設計にする場合は、本人の語彙での解釈・観測・学習を別途接続する。
  観察者用の日本語をそのまま知識注入する近道にはしない。

## 実行方法

```powershell
# 保存済み局所会議から議事録だけ作る。命名・採用処理は再実行しない。
julia --project=. --startup-file=no --threads=1 experiments/simple_language/teacher_minutes_local.jl --api SAVED_LOCAL_MEETING OUTPUT
# 次回の局所会議を行い、終了後に議事録も作る。
julia --project=. --startup-file=no --threads=1 experiments/simple_language/teacher_new_combination_local.jl --api-with-minutes OUTPUT
# 外部APIを呼ばない検査。
julia --project=. --startup-file=no --threads=1 experiments/simple_language/teacher_minutes_local.jl --checks OUTPUT
julia --project=. --startup-file=no --threads=1 experiments/simple_language/symbol_teacher_minutes_checks.jl OUTPUT
```

従来の `teacher_new_combination_local.jl --api` は命名だけの動作を維持する。
新しい有料要求は明示した議事録入口だけで発生する。

## 局所実験の結果

前回の[既知語の新しい組み合わせ](LW_New_Combination_Local_20261203.md)の保存結果を使った。
参加者3体・4議題で、命名APIも個体の確認・合意処理も再実行していない。
[実際に生成された議事録](../../experiments/simple_language/evidence/teacher-minutes-local-20261203/minutes.md)
には「くだもの」「つり とちゅう」「かこう とちゅう」「かこう おわり」と、各3体の確認・採用が残った。

初回のAPI文には「釣果や結果を含めないことに全員が同意」等、観察者向けの説明を
参加者が合意した内容へ広げた記述があった。事実欄の検査だけでは、この自由文の問題は検出できない。
指示を修正し、説明は観察者の補助情報であって実際の発言・合意の内容ではないと明示した。
再生成では「釣りをしている途中の経験への語の確認・採用記録があります」となり、
未記録の同意や内面を加えていないことを今回の出力で確認した。
一般に自由文が常に正しいという保証にはしない。初回記録も証拠の`initial`へ残した。

最終出力は1応答・形式修正0回、入力1,387・出力643・合計2,030token。
初回を含む本作業の外部API要求は2回、合計3,942token（入力2,652、出力1,290）。
命名APIの前回使用量は含めない。

検査は議事録API境界162項目、記録射影・本人への無干渉18項目、既存組み合わせ102項目の
計282項目PASS。Julia 1.13.1、1スレッド。
公開情報だけの送信、事実の書換え拒否、確認不足・提案失敗の保持、異常応答、再試行、
キャッシュ再利用を確認。本人への無干渉検査は、全個体の状態・MB・RNGを含む保存表現の一致。
保留ケースのAPI検査は偽応答で行い、実APIの今回の教材は全議題合意済みだった。

全出力は`C:/Users/ken_m/Documents/Codex/teacher-minutes-local-20261203`。
公開要求、応答、検査結果、ソース指紋は[証拠フォルダー](../../experiments/simple_language/evidence/teacher-minutes-local-20261203/)に保存。

同日追記: [通常LWの任意接続](LW_Diary_Combinations_Minutes_Runtime_20261203.md)を追加。
上記は局所版時点の検証結果であり、30日試験の結果ではない。
