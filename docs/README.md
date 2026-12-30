# 文書の入口

現行方針、機能の接続状況、過去の実験を分けて読むための入口。2026-12-06、`7f0c8dc`の状態から整理。

| 知りたいこと | 最初に読むもの |
|---|---|
| どんな村で、どんな暮らしを見守るゲームか | [ゲームの世界観案「季節の島に暮らす、小さな村」](design/RDL_GameAI_Village_World_20261230.md) / [配置案「四軒と二つの帰り道」](design/RDL_GameAI_Village_World_20261230.md#four-houses) |
| この世界をどう設計し、どこまで確かめたか | [基礎設計と到達点（2026-12-29）](design/RDL_GameAI_Lab_Foundations_20261229.md) / [今後の課題](design/RDL_GameAI_Lab_Foundations_20261229.md#next) |
| どの考え方で実装・レビューするか | [現行の共通方針](policy/CURRENT.md) |
| 何がどこにつながり、何を有効にすると動くか | [主要機能の接続状況](FEATURE_STATUS.md) |
| 関係する設計・調査・実験記録を探す | [分野別の文書索引](INDEX.md) |
| なぜこの方針になったか | [経緯を含む共通方針原文](design/RDL_Common_Relational_Policy.md) / [整理時の対応表](policy/SOURCE_MAP.md) |
| 実装箇所と起動経路 | [リポジトリ案内](REPOSITORY_GUIDE.md) / [Julia責任境界](JULIA_LAYERS.md) / [LW起動・設定](../integrations/lightweight_julia/README.md) |
| 暫定固定処理と数値設定 | [設定経路の規則・記録](design/RDL_Configured_Paths.md) / [数値設定一覧](design/LW_Parameter_Catalog.md) |
| 実験条件・証拠 | [契約](experiment-contracts/) / [証拠](experiment-evidence/) / [個別実験](../experiments/) / [CI区分](../test/ci/README.md) |
| 未実装の考察・原義 | [考察](reflections/README.md) / [意味の参照](semantic-reference/RDL_Core_T0_T1_reference.md) / [旧記録](history/) |

## 読み分け

- 現行方針は設計規則。機能表はコードと記録を突き合わせた時点付きの接続状況で、全コードの移行済み宣言ではない。
- 既定OFFでも通常LWへ接続されている機能がある。実験runnerの指定や保存済みspecが通常入口の既定値を上書きする場合がある。
- 日付付き文書や`Local`を含む文書には後続の通常接続が追記されている場合がある。ファイル名だけで実装状態を決めない。
- [従来のDOCUMENT_STATUS](design/DOCUMENT_STATUS.md)は時系列の記録を含む。過去の「未接続」「完成」をそのまま現在の全体状態として読まない。
- 個体の観測/理解、世界の実際の資源移転、観察者向けのログを区別する。局所検査PASSと長期的な成果も別。

## 更新する場所

方針の変更はCURRENTの該当規則と根拠文書へ、接続や既定値の変更はFEATURE_STATUSの関係する行へ反映する。
新しい設計文書はINDEXの主題に追加する。文書ごとの状態メタデータや新しい数値台帳は重ねて作らず、詳細の正本へリンクする。
今回、既存文書・実験の移動や本文の再構成は行っていない。全文書の実装状態の監査、リンク全件修復、大量移動は別作業。
