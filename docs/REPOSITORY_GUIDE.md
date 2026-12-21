# Julia中心のリポジトリ案内

2026-10-21：Julia実装の構造整理を実施。現役実装はsrcを正本とし、旧パスは互換入口。実施範囲と検証結果は[JULIA_REFACTOR_PLAN.md](JULIA_REFACTOR_PLAN.md)を参照。

## 開発先

- 生活・学習系：`src/lw`のworld/perception/decision/learning/simulation。CLIと出力は`integrations/lightweight_julia`。新規の実装を旧実験フォルダへ追加しない。
- 簡易生態系：基本の兎は`src/ecology/herbivore`、捕食・視覚・過放牧の各変種も`src/ecology`。`experiments/numeric_ecology`に条件・比較・保存結果と互換入口を残す。数値化の歴史的スナップショットは変更対象外。
- LW放牧接続：`src/ecology/lw_grazing`で既存の兎を人と同じ世界時計へ接続。条件・検査・軌跡出力は`experiments/lw_wildlife`。[接続範囲](design/LW_Wildlife_Grazing.md)。
- 共通の身体・幾何は`src/body`と`src/geometry`。ルートProject/Manifestが現役の共通環境。
- 数値化：同ディレクトリの`numeric-cpu*`。生態系の状態機械とは別系統。

## 考察と文書

[文書の入口](README.md)から、[現行方針](policy/CURRENT.md)、[主要機能の接続状況](FEATURE_STATUS.md)、[分野別索引](INDEX.md)へ進む。以下の既存記録は、それぞれの対象時点と実験経路で読む。

[考察と研究メモ](reflections/README.md)に、対話から生まれた仮説と今後の検討課題を保存する。設計は`docs/design`、実験条件は`docs/experiment-contracts`、結果は`docs/experiment-evidence`と`experiments`で扱う。既存の考察は元の場所を保ち、索引から参照する。

## Python・外部連携の扱い

Python runtimeとtestsは比較基準・回帰検証として保持。Luanti、Godot、p5.jsの既存連携にはPython側の経路もある。Juliaを主入口にしたことは、これら全てをJuliaへ置き換えたことを意味しない。

`start_workbench.bat`は従来の観測用UI、`start_julia.bat`はシミュレーションの入口。旧UIから新しい生態系が自動操作できるわけではない。

## 出力と再現

LWは`outputs/`等の指定先へspec・manifest・result・summaryを保存。長期比較は保存specと実装リビジョンをセットで残す。生態系の既存ランナーは各実験内の結果を再生成するので、実行後のGit差分を確認する。

数値スナップショット等の大型出力は全てGitへ含まれているわけではない。個別READMEの欠落データ説明に従う。

<a id="checkpoint-retention"></a>
### 実験後のチェックポイント整理

実行中は中断復旧や局所再生に必要な間隔で保存する。試験終了後に `checkpoints/day-*.jls` を整理するときは、試験ごとに次を残す。

| 試験 | 残す日 |
|---|---|
| 最近の試験 | 初日、シミュレーション内の日番号が30の倍数の日、最終日 |
| 古い試験 | 初日、最終日 |

古さは試験単位で判断する。整理候補の集計には、最終保存から実時間で30日以上を目安にする。実行中や継続予定の試験は対象外とする。

- 0日目の初期状態があれば初日とともに残す。途中参加・再開で初日がない場合は最初の保存を残す。最終保存が空や破損のときは直前の正常な保存を保護する。
- 別の実験の開始元や検証に使う保存は日番号にかかわらず残す。実行条件、入力、シード、凍結ソース、Julia環境の記録、日別ログ、集計結果は維持する。
- 整理前に対象一覧と容量を出し、整理後に残したファイルと削除記録を照合する。中間日から直接再開できなくなるため、同じシードだけでの完全再現を前提にしない。

## CI

`julia-ecology-smoke.yml`はpush/PRで短いJuliaチェックを実行。既存のJulia LW・長期比較workflow_dispatchと、Python/Godot回帰ワークフローは維持。今回それらを統合・無効化していない。

## 更新履歴

[整理前のREADME](history/README-before-julia-primary-20261016.md)に過去の記録を保存。歴史的な完成宣言や本線指定は、当時の実装範囲で読む。

## 整理時の確認

2026-10-16、Julia 1.13.1 / Windowsで確認：ルートCLIとWindows起動のhelp成功、ルートCLIからLWの1日実行完了（seed 20261005）、生態系の視野比較29項目・旧条件一致・再現一致、CIと同じ草食／捕食チェック37項目成功。計66項目。GitHub Actions上の実行結果は別途確認が必要。
