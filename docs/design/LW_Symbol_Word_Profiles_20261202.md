# ひらがな・英語風の呼び名を差し替える

2026-12-02。開始HEAD `1af80c7`。通常LWの新規命名を設定で切り替える。
MBへの対応付け、観測、H、名称合意、取引、睡眠整理は両版で同じ処理を使う。
英語版は初版として英語風の音の組合せで造語する。英語の辞書や翻訳ではない。

## 設定

既存の実験入力の `scene` に次を指定する。

```json
"symbol_word_profile": "english"
```

ひらがな版は `"hiragana"`。初期既定はhiragana。
`alphabet_trade_language` / `symbol_mb_language` 等の既存機能フラグは別で、
プロファイル指定だけで言語・取引・研修を有効にしない。
未指定・nullなら保存済み設定を保持し、新規・設定キーのない旧状態ならhiraganaにする。
誤った値は拒否し、綴り違いを黙って別設定へ置換しない。

通常LWでは同じ設定を全個体と教官へ適用する。局所APIでは個体別にも指定できる。
個体ごとの語彙やRNGは共有しない。

```julia
configured_alphabet_setup!(state, true; symbol_mb=true, word_profile="english")
configured_alphabet_teacher_setup!(teacher, seed; symbol_mb=true, word_profile="english")
```

これらを再度呼んでも既存語・MB参照・H・未決試行・RNGは初期化しない。
設定変更は次の新規命名から作用する。既に知る対象は従来の呼び名を使うため、
途中切替で語彙が全て英字に変わるわけではない。既知語の一括改名・自動翻訳はしない。

保存されたprofileと各個体の記憶は同じグラフとして復元される。
通常のチェックポイント再開は従来どおり入力とコードの一致を要求する。
上記APIの切替検査は、入力JSONを書き換えてチェックポイントの識別検査を回避できる
という意味ではない。新しい条件の通常実験は新規入力・出力で起動する。

## 語形のルール

| プロファイル | 単位・生成範囲 | 実装 |
|---|---|---|
| hiragana | 1〜4拍、拗音1拍、ん・っ各1拍 | symbol_word_forms.jl |
| english | 1〜4モデル音節、各音節に書字母音1個 | symbol_word_forms_english.jl |

Englishの音節は「語頭＋母音＋語尾」。語頭32種類（空・単子音・br/ch等）、
母音a/e/i/o/u、語尾19種類（空・単子音・ng/sh等）を使う。
各部分と音節数を一様抽選し、完成語の全列挙はしない。
1音節の綴りは最大5文字、語全体は最大20文字。`brin`、`plom`、`fesh`は
この規則で扱える例であり、どのMBを意味するかは定めていない。

これは暫定の表現モデルであり、英語の強勢・黙字・二重母音・音変化は扱わない。
全てが自然な英単語や、英語話者に一意に読める綴りになる保証もない。
日本語の4拍と英語風の4音節で発音時間・情報量が同じとも仮定しない。

受信時は小さい動的計画法で音節列へ分解する。子音の区切りが曖昧なら、
後ろも分解できる範囲で長い先頭音節を優先する。各音節は書字母音1個なので
境界が曖昧でもこのモデル内の音節数は同じ。空白除去・大文字小文字変換はしない。
単語間は従来どおり空白で区切り、自由文の文法や分かち書きは追加しない。

本人の使用中の名前との衝突は既存と同じ最大16候補まで試す。
それでも重なる場合は多義を許す。全員共通の名前台帳は設けない。
英字一文字A〜Zも既存記憶として有効。聞き手の生成profileにかかわらず
両語形と旧名を受信できるが、意味が未知なら未知のままである。
他人のMBや食品表を使って意味を補わない。

発話時間・声量・可聴距離・役割ジェスチャーは今回変更しない。
音韻と語長の学習・聞き間違い・発音時間は将来の課題とする。

## 接続と検査

`configured_alphabet_population_setup!` を通常dayの初期化・復元後に接続し、
所有者と教官へ設定する。MB版と旧appearance版の教官は共通の生成入口を使う。
profileは記憶、命名履歴、言語snapshot、通常ランナーの条件表示・集計に残す。
教官のMB接続をOFFにした際に古いON状態が残る点も修正し、選んだアダプタを使う。

局所検査は `experiments/simple_language/symbol_word_profile_checks.jl`。
混在する語形の発話・学習・呼びかけと返答、英字版教官からかな版学習者への
観測・名称合意、既存語とH・参照共有・RNGの保存、旧設定欠落と不正設定を検査する。
既定hiraganaの生成と直後のRNG出力が従来の抽選手順と一致することも照合する。

Windows Julia 1.13.1、1 thread、独立プロセスを順に実行し、語彙関連2,880項目PASS。

| 検査ファイル（experiments/simple_language/） | PASS |
|---|---:|
| symbol_word_profile_checks.jl | 559 |
| hiragana_word_checks.jl | 492 |
| symbol_mb_checks.jl | 163 |
| symbol_mb_language_checks.jl | 381 |
| alphabet_language_checks.jl | 642 |
| symbol_consensus_checks.jl | 167 |
| symbol_meeting_checks.jl | 284 |
| symbol_forgetting_checks.jl | 192 |

追加で `test/layer_dependencies.jl` 1,349項目PASS、通常言語ランナーの構文解析PASS。
今回の確認で再生成された過去の結果JSONは履歴へ上書きせず保持した。
ローカルログは `C:/Users/ken_m/Documents/Codex/symbol-word-profiles-checks-20261202/`。

```sh
julia --startup-file=no --project=. experiments/simple_language/symbol_word_profile_checks.jl
julia --startup-file=no --project=. experiments/simple_language/hiragana_word_checks.jl
```

通常LWと同じ人口初期化関数、知覚・会議・取引アダプタを局所で実行した結果であり、
複数日の新規LW試験は今回未実施。語彙サイズや長期の取引回数への効果は未評価。
