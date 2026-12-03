# 日記執筆による語彙保持の30日試験

2026-12-04、修正 `7db858d9b0a6205af098bf8b03deec8b2310e251` で初期状態から30日を開始。
この記録は起動条件であり、30日完了・保持の成功を示す結果ではない。

- 開始: 2026-12-04 08:50 JST。
- 実験: `C:/Users/ken_m/Documents/Codex/diary-written-retention-lw-30d-20261204`。
- 比較元: `C:/Users/ken_m/Documents/Codex/diary-composed-minutes-lw-30d-20261203`。
- 単発タスク: `RDL-Julia-246f3263cef645ae85f9f2fa3b7e3bf6`。
- Julia 1.13.1、1スレッド。毎日チェックポイント。24時間の異常時停止上限。
- 入力JSONの値は比較元と完全一致。キー順の再出力でバイトハッシュは異なる。
- 凍結した361ファイルの指紋、4体名簿、通常日末の `diary_write!` 接続を開始前に検証。

## 条件と暫定固定

人4体、動物なし。同じ行動seed=20261007、世界seed=20261027、感度A/B=0.5、C/D=1.0。
既存の河畔地形、個人宅、再生する食料と60日周期の供給波、身体・消化・採取・釣り・加工、
非公開倉庫、取引・援助を継承。個人初期備蓄3個、毎日の食品支給なし。

初日教官研修、日末の執筆、未命名の本人MBへの暫定命名、初期の行為・段階概念と語は
従来の設定経路を使用する。3日ごとの仮想教室は各自最大2議題。
教官API提案と観察者用議事録は `gpt-4.1-2025-04-14` を使用。
これらは自発的な学習機会の獲得ではなく暫定固定であり、世界内時間・身体消費は未モデル化。
API操作個体なし。本人の経験不足をAPIで補うことや、議事録を本人MBへ戻すことはしない。
全設定は [前回の接続条件](LW_Diary_Combinations_Minutes_Runtime_20261203.md) と保存input/conditionsを参照。

今回変わるのは、実際に日記で選んだ語↔MBと複合語の構成語を `written` 使用として
共通の睡眠保持へ渡す点。支持量の固定加算、H・報酬・経験試行の追加、再保存時の重複使用はない。
[修正仕様と638項目の局所検査](LW_Diary_Lexical_Use_20261204.md)。

## 確認すること

日記原文の `annotations` と実際の `terms` を、各日の本人語彙memoryへ対応付ける。
同じ文字列でも異なるMB参照を区別し、一語と複合語の構成語を分けて追う。

- 実際に書いた日の `vocabulary_use_applied` と使用数。
- 当日の対応リンクのsupport/active/used_since_sleep。
- 次に実際の睡眠整理回数が増えた日の、同じリンクの保持・失効。
- 未使用の別名・別意味の減衰と、四つの初期部品語の推移。
- 複合語の表現可能性、日記での使用、教官の合意・保留の変化。
- 生存・取引・日記件数、実行時間・割当・GC・API待機。

日次snapshotには睡眠後の実使用・会議による学習も含まれる。
保持が見えても、個別の支持量増加を日記執筆だけの効果とはしない。
睡眠整理のない区間と、次の睡眠を未観測の最終日を成功件数に含めない。
APIの応答・行動・語彙は変わり得るため、前回との差を速度だけの比較や完全一致試験として扱わない。

## 実行状態と出力

`started.json` は開始済み。`worker.exit.json` の終了コード、`completed.json`、
`verified.json` の30日と日記件数を合わせて完了確認する。
通常集計は `analysis/diaries.md`、`analysis/meetings.md`、`analysis/minutes.md`。
完了確認後に単発タスクを解除し、凍結ソース・入力・保存状態は保持する。

語彙保持は別の読み取り専用解析を使う。実行中ソースは変更せず、終了後の `run/result.json`
から `analysis/lexical_retention.json` と `analysis/lexical_retention.md` を作る。

```powershell
julia --project=. --startup-file=no experiments/simple_language/diary_lexical_retention_analyze.jl C:/Users/ken_m/Documents/Codex/diary-written-retention-lw-30d-20261204
```

この解析はAPI・命名・シミュレーションの再実行を行わない。個別のword/refと履歴をJSONに残す。
`diary_lexical_retention_checks.jl` の境界fixture15項目PASS。
翌日に睡眠がない場合、最終日未確認、注記重複、元の意味参照、旧版の使用フィールドなしを検査した。

比較元30日を同じ解析に通したところ、執筆日のword/refから次の睡眠後の日末へ対応できた
延べ1,505件のうち48件が無効、1,455件で支持量が低下した。53件は後続睡眠を未観測。
これは旧版の結果であり、今回の修正版の結果ではない。
[比較元の保持集計](../../experiments/simple_language/evidence/diary-written-retention-lw-30d-20261204/baseline_lexical_retention.md)。

前回worker全体は2,503.31秒（約42分）。今回は語彙・行動・API待機で変わるため参考値。
開始前の条件・指紋は [証拠フォルダー](../../experiments/simple_language/evidence/diary-written-retention-lw-30d-20261204/)。

## 2日目までの接続確認

同日の起動確認で `day-002.jls` を別プロセスから読み、保存ファイルのハッシュが
読み取り前後で変わらないことを検査した。実験本体は継続中。

全4体が2日とも執筆使用を記録。語・構成語の使用印は延べ127件を照合し、不一致0件。
初日から次の睡眠整理後の2日目末まで追えた91件（A25/B24/C21/D21）はすべて有効で、
支持量の低下0件。2日目に書いた36件は、この2日分の確認では次の睡眠を未観測。
各個体で複合表現6種が使われた。30日完走・長期保持の確認とは分ける。

[2日目までの保持集計](../../experiments/simple_language/evidence/diary-written-retention-lw-30d-20261204/early_lexical_retention.md)。
初日のsimulation 223.47秒、保存3.38秒。初期読込・初回コンパイル等はこの日別値の範囲外にもある。
初回の別プロセス解析を実行中に併走したため、厳密な速度比較試験ではない。
