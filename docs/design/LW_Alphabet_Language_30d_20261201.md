# 学習したA–Zを通常LWへ接続する30日試験

2026-12-01。**局所・初日接続検査済み。30日実行を起動済みで、完了報告ではない。**
開始時のリポジトリHEADは `83c8c59`。実行コミット・時刻はworker起動記録と
出力先の `source_commit.txt` に保存する。

## 基準と条件

直近の[表情分離版30日](LW_Expression_Fatigue_30d_20261201.md)を基準に、初期状態から開始。
入力 `experiments/teaching/alphabet-language-20261201.json` は
`aid-deliberation-20261130.json` に `scene.alphabet_trade_language=true` だけ追加する。
日数は実行器へ30を指定し、実際に使用する入力を出力先へ凍結する。

- A/B/C/Dの4体、選択seed20261007、世界seed20261027。感度A/B=0.5、C/D=1。
- 通常LWの地図・位置・33食料場。世界食料は再生、季節周期60日・率0.15〜0.3。
- 個人毎日補充なし、初期倉庫は各体とも果実2・岩塩1、初期手持ちなし。
- 個人倉庫非公開。取引・援助・人間関係・呼びかけ・加工後/将来備蓄の見込みを維持。
- 3栄養素身体、活動容量、味、期限、香り、食事計画、加工・釣りを維持。
- 初日教官実演/試食/自分で試す研修、自宅の認知停止、睡眠中の外界遮断など既存設定を維持。
- 動物・APIなし。Windows Julia1.13.1、1スレッド、日次checkpoint。

前回30日の実時間はworker51分33秒、native_main51分06秒だった。
今回は言語認識によって行動が変わり得るため、その時間で終わる保証や単純な速度比較にはしない。

## 言語接続と暫定固定の範囲

局所実験の小物2種類・一対一交換fixtureは通常世界へコピーしない。
通常LWの食品経験・呼びかけ・返答・取引経路に、本人の学習した記号を接続する。

初日の既存教官の加工前/加工後の観測packetから文字と観測特徴の対応を学ぶ。
対象は教官が実際に見せる生ドングリ・加工ドングリ・生魚・焼き魚の4外見を想定。
可視packetと音の条件を満たした個体だけが、別フレームの2回の観測から対応を学ぶ。
初期共通辞書は与えない。果実等、教官が今回見せない外見を表す語が未経験のままになる可能性は残す。
教示機会・教官が使う記号・要求/返答の役割ジェスチャーは暫定固定として設定経路へ隔離する。
受信者に相手の意図、在庫、正しいkindを語義として配らない。
本人の状態 `incidental_items[actor]["alphabet_language"]` に証拠・処理済み観測・counter・記録を保持し、
発話は本人の語彙から生成、解釈も本人の語彙から行う。未知を共通辞書へ戻して補わない。

初日検査では全4体が各4外見・8観測を記録した（下記）。
取引成立件数を増やすための固定受諾や、局所の好み4/0.5は追加しない。

通常の直接取引・援助は残る。今回文字化するのはcampの要求/売却と返答であり、
すべての交渉項目や人物認識を言語へ置換したわけではない。役割は文型フィールドで表す
暫定ジェスチャー相当で、身体動作から役割を学習するものではない。
既存の拠点内一斉聴取・既知の話者・先着の返答選択も維持する。
語彙の新しい観測入力は現時点では初日の実演だけ。会話からの追加学習・質問/修復を
通常LWへ接続したとは扱わない。局所版の小物特徴の型と通常版の食品外見は別の表現である。

## 接続検査

再実行: `julia --startup-file=no --project=. experiments/simple_language/alphabet_language_checks.jl`

`experiments/simple_language/alphabet_language_checks.jl` の初版は478項目PASS。
個体別の未知/支持数/矛盾/重複排除、実教官の視野/遮蔽/聴覚、語彙と教官RNGの
保存再開一致を検査。元の意味付きイベントのkind/offered/加工入力を毒化しても
文字からの解釈は不変。OFF時の従来APIも確認した。
16 seedの通常camp fixtureで呼びかけ13、会合13、提示11、交換成立5。
これは局所の入力条件における接続検査で、30日の成功率予測ではない。

通常LWの1日smokeは以下へソース/入力/状態を凍結した。
`C:/Users/ken_m/Documents/Codex/alphabet-language-lw-smoke1d-20261201`
Julia終了コード0、身体22・研修217・食品収支1・言語27、計267項目PASS。

| 個体 | 学習した語 | 呼びかけ | 聞き手側で解釈 | 返答の発話 | 返答を解釈 |
| --- | --- | ---: | ---: | ---: | ---: |
| A | F/A/C/O | 2 | 18 | 1 | 0 |
| B | F/A/C/O | 4 | 10 | 9 | 2 |
| C | F/A/C/O | 11 | 3 | 1 | 17 |
| D | F/A/C/O | 4 | 9 | 9 | 0 |

このseedではF=生ドングリ、A=加工ドングリ、C=生魚、O=焼き魚。
文字対応は教官本人の命名RNGから生まれ、学習者へ辞書をコピーしていない。
売却への返答1回は上表の返答列とは別（Cが発話、Dが解釈）。
同じ呼びかけを複数人が聞けるため、発話数と解釈数は一致しない。
果実等の表現不能も記録され、内部品目名で補完していない。

実時間はrunner203.429秒、累積割当43.426 GB、GC11.186秒。
内側native_main表示は172.002秒。コンパイル・保存を含み、測定範囲が異なる。
この1回を既存30日や局所のミリ秒計測と直接比較しない。

初日検査後に、長期用の呼びかけ/取引root対応counterと、加工完成時に受信者の
解釈を実物kindで上書きしない修正を追加。追加局所検査は619項目PASS。
同じreceiptの再適用・両者からの再通知でも終端counterが増えず、旧意味付き会合は
言語経由の件数に入らないことを検査した。1日smokeの凍結ソースは変更していない。
将来製品合意の本人記録も、供給者と受取側それぞれの解釈で保存するよう整理。
実codecから合意した場合の別々のoutput/paymentとOFF時の従来同値を追加し、
**最終の専用検査は641項目PASS**。初日smokeはこの記録整理前、最終差分は局所で検証した。

## 実行・観測

```text
julia --startup-file=no --project=. experiments/teaching/alphabet_language_run.jl experiments/teaching/alphabet-language-20261201.json FRESH_OUTPUT 30
```

Windowsのバックグラウンド実行には `scripts/run_julia_scheduled.ps1` を使う。
実行器は既存 `processing_teaching_run.jl` を再利用し、ソース/入力/4体IDを出力先へ凍結。
初日研修・身体収支・日別食品収支を検査し、日次の言語snapshotから軽い集計を作る。
言語のsnapshotが接続されていなければ検査を失敗させ、言語なしの完走を成功扱いしない。

- `completed.json`：要求日数、実時間・割当・GC。
- `teaching_verified.json`：既存の研修と収支検査。
- `alphabet_language_verified.json`：各日/各体の観測した文字、暫定対応した語、証拠、累積counterと前日差、直近記録。
- `checkpoints/day-001.jls`〜`day-030.jls`：凍結コードと対応する再開状態。
- worker `.exit.json`：終了コード。要求日数、上記検証結果と併せて確認する。

観測した文字があることと、意味が解決したこと、発話へ使ったこと、相手が読めたこと、
取引成立は分ける。言語counterと世界の交換counterを並べただけで因果を断定しない。
通常の行動変化・身体・資源収支と処理時間も確認する。

接続codecの記録は `call_spoken`、`call_understood`/`call_unknown`、
`reply_spoken`、`reply_understood`/`reply_unknown`、`sale_reply_spoken`/`sale_reply_understood`、
`expression_unavailable`。日別の差分で、候補がない、文字を出せない、
聞き手が読めない、交渉で見送った、実際に交換した、という段階を分けて確認する。

`meeting_bind` は呼びかけと物理交渉rootを初めて結んだ件数、`meeting_counter` は
同じrootの別提示。`trade_outcome_exchanged/declined/expired/unavailable` は
対応する会合の終端を実行個体側で1回だけ数える。直近記録はcall_event/offer_id/root_idを
含み、記録128件から落ちても累積件数は残る。会合前の見送りや加工合意の不成立は
取引終端と別なので、このcounterだけですべての断念理由を表さない。

## 30日実行先

出力先：`C:/Users/ken_m/Documents/Codex/alphabet-language-lw-30d-20261201`

worker接頭辞：`C:/Users/ken_m/Documents/Codex/alphabet-language-lw-30d-20261201-worker`

実行コードは `c0f382e`（mainへpush済み）。2026-12-01 **23:00:13 JST** にworker開始。
タスク名は `RDL-Julia-72a60efa0c654eff9d56bf624e19fb3f`。
入力の30日・4体・alphabet_trade_language=true、凍結ソース、開始ログを確認し、
凍結先へsource_commitを記録した。起動確認時にstderrなし、終了記録なし。
日次checkpointあり。停止する場合はこのworkerとJulia子プロセスを指定し、
他の実験をまとめて停止しない。現段階では30日の結果は未取得。
