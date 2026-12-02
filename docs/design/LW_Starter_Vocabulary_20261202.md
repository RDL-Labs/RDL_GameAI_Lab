# 生活で使う六語を初期知識として持たせる

2026-12-02。言語獲得の前提を緩め、人4体と教官が同じ基本語彙から生活・取引を始められるようにする。
前の10日試験では未知語に対応する実物が分からず、会議の要請まで進めなかった。
今回は初期知識を作者が与える設定であり、名称合意や教官からの学習が成立した結果ではない。

## 与える知識

| 対象 | ひらがな | 英語風プロファイル |
|---|---|---|
| 果実 | くだもの | frut |
| 生ドングリ | どんぐり | akorun |
| 加工ドングリ | こな | mel |
| 生魚 | なまうお | fish |
| 焼き魚 | やきうお | rosh |
| 塩焼き魚 | しおやき | salifish |

ひらがなは既存規則の1〜4拍。表記は便宜的な固定名で、英語風も既存の語形規則内のモデル名。
初回の`symbol_word_profile`でどちらの表記を与えるか決める。
本人ごとの外見MB・語との関係・六種類の食品参照を作り、同じ可変辞書は共有しない。
食品参照は通常の実食から得る経路に加え、この設定でのみ与える初期の物体認識の近道である。

味、加工レシピ、食事観測、在庫、食料の位置は追加しない。
名前を知ることだけで、取引欲求の想起元となる実食・食事観測を作らない。
買う・売る・返答等の役割は既存の暫定ジェスチャー／文型を使う。
肉・腐敗物・岩塩単体、場所、行為、複合経験の名前は今回の初期六語に含めない。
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

実装は`src/lw/configured_paths/symbol_starter_vocabulary.jl`。
日次`alphabet_language.symbol_mb.starter_vocabulary`に適用履歴を出力する。
将来は初期教育で物と語を対応づける過程へ置換する。

## 局所検証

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
今回の変更確認は局所検査で、次の10日生活試験はまだ開始していない。

```powershell
julia --startup-file=no --project=. experiments/simple_language/requested_symbol_lw_run.jl experiments/teaching/symbol-starter-10d-20261202.json FRESH_OUTPUT 10
```
