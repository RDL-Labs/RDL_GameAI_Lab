# 基本語と組合せを初期知識として持たせる

2026-12-02。言語獲得の前提を緩め、人4体と教官が同じ基本語彙から生活・取引を始められるようにする。
前の10日試験では未知語に対応する実物が分からず、会議の要請まで進めなかった。
今回は初期知識を作者が与える設定であり、名称合意や教官からの学習が成立した結果ではない。

## 与える知識

| 対象 | ひらがな | 英語風プロファイル |
|---|---|---|
| 果実 | くだもの | frut |
| 生ドングリ | どんぐり | akorun |
| 加工ドングリ | かこう どんぐり | prep akorun |
| 生魚 | さかな | fish |
| 焼き魚 | やき さかな | rosh fish |
| 塩焼き魚 | しお やき さかな | sal rosh fish |

基本語は名詞の「くだもの・どんぐり・さかな」と修飾の「かこう・やき・しお」の6語。
修飾は加工された状態・焼かれた状態・塩が付いた状態を指す初期概念で、実行命令ではない。
単語ごとのひらがなは既存規則の1〜4拍。組合せ全体は最大4語で、4拍には制限しない。
表記は便宜的な固定名で、英語風も既存の語形規則内のモデル名。
初回の`symbol_word_profile`でどちらの表記を与えるか決める。
本人ごとの外見MB・修飾MB・語との関係・六種類の食品参照を作り、同じ可変辞書は共有しない。
食品参照は通常の実食から得る経路に加え、この設定でのみ与える初期の物体認識の近道である。

加工品のMBには、例えば`[焼きMB, 魚MB] → 焼き魚MB`という本人の構成関係を持たせる。
発語では各要素の現在の呼び名を組み合わせ、解釈では聞き手の語との関係と構成関係から
対象候補を作る。文字列全体を完成品の単独の別名へ置換する処理ではない。
要素の別名は再利用できる。一部の語が未知、又は組合せの関係を知らない場合は未確定で、
「焼きが不明だから生魚」と補完しない。語順・最大4語・初期構成関係は暫定設定である。

味、加工レシピ、食事観測、在庫、食料の位置は追加しない。
名前を知ることだけで、取引欲求の想起元となる実食・食事観測を作らない。
買う・売る・返答等の役割は既存の暫定ジェスチャー／文型を使う。
肉・腐敗物・岩塩単体の物品参照、場所、作業手順、他の複合経験は初期知識に含めない。
それらの追加命名・学習は従来の本人MB経路に残る。

## 設定と保存

```json
{
  "alphabet_trade_language": true,
  "symbol_mb_language": true,
  "symbol_starter_vocabulary": true,
  "symbol_word_profile": "hiragana"
}
```

`scene`内へ設定する。新規状態での既定はOFF。省略/nullは既存設定を保持する。
通常LWの人口初期設定から、人と教官へ同じ表を一度だけ適用する。
適用済みを本人の`symbol_mb_language.starter_vocabulary`に記録し、
日次setup、保存復元、OFF→ON、プロファイル切替で再加算しない。
既存状態へ初めてONにする場合も追加は一度で、以前の別名・H・未決試行を消さない。
OFFは未適用の初期付与を止める設定であり、既に持つ記憶は消さない。

初期支持量は2。観測・使用・成功の回数とは分けて`configured_starter_name`として記録する。
外見MBの観測samplesは0、味記録は空のまま。既存の語がある場合、その関係へ初期支持を加える。
初期付与後の発語・解釈には通常の関係評価を使い、毎回固定表を引く経路は設けない。
Hによる減点、別名の学習、未使用語の睡眠整理は継続する。
忘れた語を設定処理で復活させず、プロファイル切替も既知語を自動翻訳しない。
今回の形式は`food-composition-v2`。旧`food-six-v1`の保存状態は以前の名前とHを保持し、
自動で改名・再教育しない。新しい初期状態からv2を使う。

複合表現の候補評価は構成語の関係評価と構成関係の支持を合わせ、複合表現自身のHを減点する。
一度の解釈で完成品候補を選び、後続の実物との比較でその見込みとの差を更新する。
同じ不一致を要素のHへ重ねて配らない。実際に発した・解釈した構成語だけを使用扱いにし、
候補作成や記録の読取りは使用にしない。構成語の忘却で合意が解釈不能になった場合、
その古い合意を閉じる。後日同じ語を再学習しても古い合意は復活しない。

物全体を見ただけでは未知の修飾語をどの部分へ結びつけるか決められないので、
その観測から各語を完成品全体の別名として学習させない。初期設定外の新しい構成関係を
実演から自動獲得する段階、一般的な文法学習は今後の課題である。

初期設定は`src/lw/configured_paths/symbol_starter_vocabulary.jl`、
本人の構成関係・複合解釈は`src/lw/learning/symbol_expressions.jl`。
日次`alphabet_language.symbol_mb.starter_vocabulary`に適用履歴を出力する。
将来は初期教育で物と語を対応づける過程へ置換する。

## v2の局所検証

Windows Julia 1.13.1、1 thread。複合表現の生成・本人の構成関係からの解釈、
修飾語の別名を他の組合せへ再利用すること、未知の修飾／構成の保留、Hの局所更新、
実使用と睡眠整理、保存復元と次の乱数選択を確認した。
通常の要求・返答、教官の完成品提示、明示的な局所会議で「やき さかな」の
実物確認→指し返し→告知→合意まで通した。構成語の忘却後に旧合意が復活しないことも確認。
これらは機会・観測・実行レシートを用意した局所検査で、通常生活での会議回数の結果ではない。

| 検査 | PASS |
|---|---:|
| 共通の構成関係・意味・使用・保存 | 66 |
| v2初期語彙・通常要求返答・教官・会議 | 298 |
| 従来の本人MB意味・観測 | 163 |
| 従来の使用・睡眠整理・合意失効 | 192 |
| 語形切替・所有者別解釈 | 559 |
| 会議要請・通常受信・保存 | 310 |
| レイヤー依存契約 | 1,369 |

計2,957項目PASS。検査時に生成した旧fixtureの結果は
`C:/Users/ken_m/Documents/Codex/symbol-composition-checks-20261202/symbol_mb_regression_result.json`へ
退避し、リポジトリの過去の結果ファイルは保持した。今回の比較は性能測定ではない。

```powershell
julia --startup-file=no --project=. experiments/simple_language/symbol_expression_checks.jl
julia --startup-file=no --project=. experiments/simple_language/symbol_starter_vocabulary_checks.jl
```

## v1の局所検証記録

Windows Julia 1.13.1、1 thread。通常の発語・受信APIを使い、六語による要求・返答、
知らない語の保留、教官との共通初期語、個体間の状態分離、保存復元、H・RNG・別名の保持、
忘却後の再注入防止を確認した。相手の内部kind等を読めない値に置き換えても、本人MBから
呼びかけを解釈できることを検査した。全員への取引成立・会議開催は強制しない。

| 検査 | PASS |
|---|---:|
| 六語の初期知識・要求返答・保存等 | 210 |
| 既存の語形切替・所有者別解釈 | 559 |
| 既存の会議要請・通常受信・保存等 | 310 |
| レイヤー依存契約 | 1,365 |

```powershell
julia --startup-file=no --project=. experiments/simple_language/symbol_starter_vocabulary_checks.jl
julia --startup-file=no --project=. experiments/simple_language/symbol_word_profile_checks.jl
julia --startup-file=no --project=. experiments/simple_language/symbol_requested_connection_checks.jl
```

次の生活試験用に`experiments/teaching/symbol-starter-10d-20261202.json`を用意した。
前の要請型10日入力からの意味上の変更は`symbol_starter_vocabulary=true`の追加だけ。
人4体・動物なし・要請会議ON・毎日会議OFF・初日研修・身体・資源条件は同じ。
実装時の変更確認は上記の局所検査。10日生活試験の起動記録は後記する。

```powershell
julia --startup-file=no --project=. experiments/simple_language/requested_symbol_lw_run.jl experiments/teaching/symbol-starter-10d-20261202.json FRESH_OUTPUT 10
```

## 複合表現版の10日試験・起動記録

2026-12-02 23:38:50 JST、実装コミット `b2049ba9d8fce507f3b7a811fa7ceeb68c4ccafe` の
clean mainからWindows Julia 1.13.1、1 threadで開始。既存の一回限りの
`scripts/run_julia_scheduled.ps1`を使用、実時間上限24時間。
この記録時点ではタスクRunning・JuliaのCPU消費を確認し、stderrは空。完走結果ではない。

| 条件 | 今回 |
|---|---|
| 期間・個体 | 初日研修を含む10日、A〜Dの4体、初期状態から |
| 基本語・構成関係 | `food-composition-v2`を固定初期知識として付与 |
| 語形・整理 | ひらがな、実使用・経験更新・睡眠時の未使用語整理ON |
| 会議 | 要請型ON、毎日の教官／個体間会議OFF |
| 生活 | 通常LW、取引・援助・加工・身体評価ON、個人倉庫非公開 |
| 資源 | 前回と同じ再生型、追加の日次個人供給なし |
| 既存の暫定設定 | 初日の教官実演・試食・練習、釣り研修、共同注意・会議の役割を保持 |
| 野生動物・API | OFF |
| 保存 | ソースと入力を凍結、毎日チェックポイント |

地形・初期備蓄・感度等は[前回の要請型10日試験](LW_Requested_Name_Meeting_Run_20261202.md)と同じ。
入力の意味上の差は `scene.symbol_starter_vocabulary=true` のみ。
共通表を受信時に引いて意味を確定する方式ではなく、初期付与後は本人のMBから解釈する。
会議開催・取引成立を強制する試験ではない。

出力先: `C:/Users/ken_m/Documents/Codex/symbol-composition-lw-10d-20261202`。
ワーカー接頭辞: `C:/Users/ken_m/Documents/Codex/symbol-composition-lw-10d-20261202-worker`。
タスク名: `RDL-Julia-e57ed5cde337441daf7873f7a561c1fc`。
スケジュール環境ではgitのHEAD取得ができなかったため、実装コミット・入力SHA256・
主要2ソースの凍結後SHA256を別途 `launch_provenance.json` に保存した。
4体IDが凍結先の `lw_actor_ids.jl` に接続されていることも確認した。

完了判定ではworkerのexit code 0、10日分のチェックポイント、`completed.json`、
`requested_symbol_verified.json`、`experiment_provenance.json`のverifiedと要求日数を合わせる。
内側の`completed.json`は言語等の外側検査より先に書かれるため、それ単独で成功としない。
複合表現の実使用／理解、未知語・修復、取引・援助、身体、実時間は完走後に集計する。
