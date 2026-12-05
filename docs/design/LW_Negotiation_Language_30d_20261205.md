# 交渉語彙接続版の30日生活試験

2026-12-05 13:48 JST開始。開始時点では実行中で、30日完了・語彙保持の結果は未確認。
ユーザー依頼：交換・受諾・拒否・待機の研修語を通常交渉につないだ版で、
初期状態から30日を回し、実際に使われ、残るか確認する。

## 条件

- native sourceは`a05367d06780028aeca5cb515eb41425330cd31e`で凍結。
  Julia 1.13.1 / Windows / 1スレッド。通常日長17,280秒。
- 完了済み`slower-lexical-forgetting-lw-30d-20261205`の入力と意味上同一。
  行動seed 20261007、地形seed 20261027。過去のMBは持ち越さない。
- 人間A/B/C/Dの4体。感度A/B=0.5、C/D=1。動物・危険OFF。
- 資源再生・季節変動ON。初期配置総量は果実85、ドングリ126、魚60。
  各人の初期備蓄は果実2＋塩焼魚1、手持ち0。生活の自動補充なし。
- 倉庫非公開、取引・援助・加工・釣り・個人宅を維持。
- 5日間の社会語彙研修、初日の加工実演・試食を維持。拠点名「ひだまり」。
  教官の日程・教材・動作分類・共同注視は既存の暫定設定。
  実視認・実聴取からのみ学習し、全員の習得を保証しない。
- 日記・暫定命名・複合語・使用による保持ON。教官API会議は3日ごと、
  各人2議題、議事録あり。モデル`gpt-4.1-2025-04-14`。API操作個体はいない。
- 未使用関係の保持率0.95、下限0.1。今回さらに忘却を弱めてはいない。

今回変えたのは[交換・受諾・拒否・待機の接続](LW_Negotiation_Learned_Language_20261205.md)。
選択済み行動→通信概念・公開数量条件・相手のルーティングは暫定設定で、
語形と解釈は本人の学習済み関係による。未知語を役割の正解で補わず、言語不達と拒否を分ける。
待機語の使用で待機期限・H・加工進捗を変えない。加工品の事前合意にも同じ境界を適用する。

## 保存・比較

実験先：`C:/Users/ken_m/Documents/Codex/negotiation-language-lw-30d-20261205`。
前回の入力・凍結ソース・保存状態を保持し、今回も別フォルダーへ複製した。
前回との差はnative 8ファイルで、`preflight.json`に全列挙する。
全30日の日末チェックポイントと日別性能記録を保存する。

起動は`run_julia_scheduled.ps1`の一回限りタスク。終了コード、`completed.json`の30日、
日末保存、本人記録検査を確認してから完了とする。前回実績はwrapper約47.5分で、今回は未測定。
開始前検査でJuliaのworld-ageエラーを修正したが、実験のnative source・入力は変更していない。

## 見るもの

1. 交換・受諾・拒否・待機について、通常交渉での実発話・聴取・解釈を概念別/本人別に集計。
   教示・日記・表示を実発話へ加算しない。
2. 5日末の習得を基準に10・20・30日目を確認。本人の概念/参照が読み出せることと、
   同じ文字列が他の意味で存在することを分け、未習得を忘却と数えない。
3. 発話・理解・提示・拒否・受諾・実移転を分け、待機の実使用と見積もりも確認。
4. bounded recordsを重複除去し、累積カウンタと照合。欠落がある場合は概念別件数を下限と表示。
5. 身体、取引と援助、日別実時間・保存・割当・GCを前回と比較。単発・行動差・教官API差があり、
   差をそのまま語彙接続の速度効果とは断定しない。

[開始条件](../../experiments/simple_language/evidence/negotiation-language-lw-30d-20261205/conditions.json)、
[事前検査](../../experiments/simple_language/evidence/negotiation-language-lw-30d-20261205/preflight.json)。

## 観察用集計

`experiments/simple_language/analyze_negotiation_language_run.jl RUN_ROOT`が保存JSONだけを集計する。
途中は`extract_negotiation_language_checkpoint.jl RUN_ROOT DAY`で確定した日末保存から既存の
言語・取引snapshotを抽出し、集計の`--result SNAPSHOT_JSON --output REPORT_JSON`へ渡す。
本人の再観測・学習・乱数・API呼出しは行わない。抽出時は凍結source・入力・保存SHAを確認する。

集計の重複除去・欠測・誤解・未習得/忘却の29項目PASS。前回の5日末保存から抽出した
4体の語彙/linkは、完成済み30日resultの5日末と一致し、checkpointのSHAも不変だった。
検査証拠は[集計検証](../../experiments/simple_language/evidence/negotiation-language-analysis-20261205/checks.json)。
専用交渉記録が存在しない旧版の0件を、交渉なしの証明に使わない。
