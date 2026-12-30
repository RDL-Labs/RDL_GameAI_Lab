# 簡易言語の局所接続試験（2026-11-15）

2026-12-30追加　[人違いと表情の認識](APPEARANCE.md#peer-face)。
人物の追跡と表情の見分けを分け、弱い表情を覚えた後の注視の変化を調べた。

2026-12-30追加　[細部だけ違う住人の見間違い](APPEARANCE.md#peer-lookalike)。
交差時の取り違えと、以前同じ場所で同じ作業をしていた人を思い浮かべる場合を分けて検査した。

2026-12-30追加　[相手を確認する必要と見分けられる見込みから自分でρを選ぶ](APPEARANCE.md#peer-attention)。
交差時の再認識、見逃し、追加費用を同じ視界で比較した。通常LWには未接続。

2026-12-30追加　[見た目の似た二人の交差、追跡、再認識と処理負荷](APPEARANCE.md#peer-tracking)。
通常LWの視界から匿名の観測を取り出す局所試験。通常の行動・取引には未接続。

2026-12-01追加: [覚えた記号を要求・対価返答へ使う実験](../../docs/design/LW_Alphabet_Trade_Local_20261201.md)。
`julia --startup-file=no --project=. experiments/simple_language/alphabet_trade_checks.jl`。
B/Cが独立に学習して発話、既存worldで実物交換。通常LW未接続、4,400項目PASS。

2026-12-01追加: [A–Zとpoint/show/?の確認実験](../../docs/design/LW_Alphabet_Gesture_Local_20261201.md)。
`julia --startup-file=no --project=. experiments/simple_language/alphabet_gesture_checks.jl`。
私的な記号生成と観測共起を試す別の局所入口。通常LW未接続、804項目PASS。
以下は元の初期試験の記録。

設計案v0.1の段階Aに向けた、小さな実行可能プロトタイプ。
通常LWから読み込まない experiments/simple_language 内のみ。段階A完成ではない。
初期語彙・同位置の配置・渡す/断る選択は検査用固定。自律判断・学習の成果ではない。

## 実行

```powershell
julia --startup-file=no --project=. experiments/simple_language/checks.jl
```

Julia 1.13.1、21項目PASS。結果はresult.json。
Bの在庫は果実、どんぐりの順。Aの「どんぐり、ちょうだい」をB側語彙で解釈し、
どんぐり（品質4、期限30日）を既存food_give!で移す。総在庫・cargoも同じ索引に対応。
既存food_audit!、food_age_audit!が通過。旧request通知は生成していない。
同じ発話の再送と保存復元後の再処理では再譲渡しない。IDと内容が衝突したらエラー。
未知語、曖昧語、長すぎる入力、聞こえない発話、応答期限切れ、固定拒否を区別。
「どうぞ」だけでは在庫も取得成果も増えない。

## 限界・未接続

- 応答はテストからacceptを指定。既存の社会MBによる応答選択は未接続。
- 発話は局所fixtureで渡す。通常inbox、実時間キュー、睡眠・倒れた状態の遮断は未接続。
- 語彙はinitial_seed相当。名前の教示、出典学習、H更新、プレイヤー像は未実装。
- ローカルなreceiptは試験規模のみ。有限保持・期限清掃は未実装。
- 保存検査は局所オブジェクトのSerialization。LW日末checkpointへの接続検査ではない。
- 現物移動は実在APIを利用するが、通常communicate!の返信・通知契約への統合は未実施。
- 入力64文字・返答5秒は案から取った局所定数。通常の数値設定は変更していない。

通常生活や長期試験は起動していない。次に接続するなら、受信者の解釈から既存の
応答選択へ渡し、言語上の拒否と物理的な取得をそれぞれ本人側へ記録する段階となる。

## 実ログの拒否MBによる局所比較（2026-11-15）

元実験 human-single-sort-fresh60-20261111 の30日末から31日目を凍結ソースで再現。
C→A、source=respond:520928000000:npc_c:npc_a:op:520927000000:npc_a。
判断直前の観測・records・pressure・関係MB・保持費用・利用可能性・seedを抽出。
名前付き要求を本人語彙で解釈した後、既存応答関数の入力へ変換した。
元判断とdecision/trace全体一致。40日末の実保存ログともsource・確率・draw・refuseが一致。
援助確率0.7205850982287871、draw0.06902779325669736で拒否（draw<1-p）。
need=0、retention=0、関係の重み+0.2521548122385419。敵意による拒否とは解釈しない。

過去の要求は名前なし。「どんぐり」は局所の初期語彙と表現。
過去の食料ありの可否を保持したが、指定食材の現物照合は今回未接続。
通常の配送・拒否の経験更新・生活ループ接続を完了したという意味ではない。
未知語は解釈入口でunknown_nameとし、既存応答関数へは送らない。

実行: refusal_replay.jl ROOT OUTPUT 31。その後refusal_history_check.jl ROOT OUTPUT。
抽出データは C:/Users/ken_m/Documents/Codex/language-refusal-day31-20261115 にローカル保存。
元チェックポイントのidentity検査を維持。凍結ファイルは編集せずメモリ内で診断用関数を差し替えた。
抽出データを含む公開操作は自動承認レビューに拒否されたため、今回の変更は未プッシュ。

## 各自の命名から要請する名称会議（2026-12-02）

`symbol_repair_meeting_checks.jl` は局所専用の修復・要請会議アダプターを明示includeする。
各自の命名、未知語/比較可能な齟齬、共通選択による保留/確認/教官要請、
公開実演と指し返し、聞いた本人だけの集団名称合意を試す。
通常LWや既存の毎日会議には接続しない。新規306項目PASS。
暫定設定・16シードの判断・保存再開・残る範囲は
[要請型名称会議](../../docs/design/LW_Requested_Name_Meeting_Local_20261202.md) を参照。

同日後続の通常接続は `requested_symbol_lw_run.jl`、入力は
`../teaching/symbol-requested-10d-20261202.json`。
`symbol_requested_meeting=true`、旧固定日次会議はOFF。各自の語を実手持ちで示す暫定機会から
本人の確認需要と教官要請へつなぐ。新規の接続検査310項目PASS。
[4体10日の条件と記録](../../docs/design/LW_Requested_Name_Meeting_Run_20261202.md) を参照。
