# RDL Game AI Lab

Juliaを主な実行・開発環境とする、RDLの生活・学習・生態系実験リポジトリ。
既存の生活ループ（LW）と、数値CPUによる簡易生態系は別の実験経路です。

**目標は、人同士の関係が経験から生まれ、複雑に絡み合って変わる過程を観察して楽しめる世界です。**
生活の成立はその土台です。食料・味・技能・所有物などの豊かさを、相手を必要としたり、
助けたり、交換したりする理由へつなげます。生存率や効率だけでなく、個体ごとの主観と経験が
後の関係・選択にどう作用するかを重視します。
詳しくは[プロジェクト全体の目的](docs/policy/CURRENT.md#r1)を参照してください。

[ゲームの世界観案「季節の島に暮らす、小さな村」](docs/design/RDL_GameAI_Village_World_20261230.md)では、海辺の村の一日と、手仕事や贈り物に残る住人同士の関係を描いています。

[基礎設計・現在の進捗・今後の課題（2026年12月29日）](docs/design/RDL_GameAI_Lab_Foundations_20261229.md)では、同じ世界を生きる個体が、それぞれの経験から何を予測し、互いの選択にどう関わるかをまとめています。

開発時は[現行の共通方針](docs/policy/CURRENT.md)を参照。認識・選択を個別の正解判定で継ぎ足さず、経験・予測・H・ρによる共通の仕組みを優先します。
[文書の入口](docs/README.md)から、[主要機能の接続状況](docs/FEATURE_STATUS.md)と[分野別索引](docs/INDEX.md)へ進めます。方針・実装の有効化条件・過去の証拠を分けて記録しています。

## 起動

Julia **1.13.1**を用意し、リポジトリルートで依存関係を準備します。

```sh
julia --startup-file=no --project=. -e 'using Pkg; Pkg.instantiate()'
```

共通入口：

```sh
julia --startup-file=no run.jl --help
julia --startup-file=no run.jl lw outputs/lw-native --days 3 --seed 20261005
julia --startup-file=no run.jl ecology directional-vision-cpu
julia --startup-file=no run.jl ecology overgrazing-cpu
```

Windowsでは同じ引数を`start_julia.bat`へ渡せます。JuliaがPATHにない場合は環境変数`JULIA_EXE`へ実行ファイルを指定します。

## 二つの実験経路

| 経路 | 用途 | 詳細 |
|---|---|---|
| Julia LW | 生活・身体・資源・局所モデル・社会・Sleep | [起動と設定](integrations/lightweight_julia/README.md) / [移行範囲と判定](docs/design/RDL_Julia_LW_Backend_Decision.md) |
| 数値CPU・生態系 | 数値ID管理、兎と捕食者、視覚、過採食 | [実験一覧・結果](experiments/numeric_ecology/README.md) |

LWの主要機能移植は宣言した差分の範囲で完了。Python全機能・全外部連携との同値を意味しません。新規LWの既定設定は小規模構成で、過去の全機能30日条件とは別です。保存済みspecを使う場合は、その設定が優先されます。

```sh
julia --startup-file=no run.jl lw outputs/lw-replay --spec path/to/spec.json
```

数値CPUの独立生態系実験と、後続のLW放牧・繁殖・捕食接続は別経路です。角度や生理値には試験用設定が含まれます。[生態系を含む現行の接続範囲](docs/FEATURE_STATUS.md)と実験ごとの入力を確認してください。

## 構成

| 場所 | 役割 |
|---|---|
| `run.jl` / `start_julia.bat` | Juliaの共通起動入口 |
| `Project.toml` / `Manifest.toml` | 現役Julia共通環境 |
| `src` | 身体・幾何・LW各層・兎の共通実装 |
| `test` | Julia階層化の回帰・境界テスト |
| `integrations/lightweight_julia` | 既存Julia LWの安定入口 |
| `experiments/julia_migration` | 互換入口、旧固定環境、移行・回帰・性能の証拠 |
| `experiments/numeric_ecology` | 数値化と生態系の独立実験・保存結果 |
| [`docs`](docs/README.md) / `notes` | 現行方針・接続状況・分野別索引、設計・契約・検証記録 |
| [`docs/reflections`](docs/reflections/README.md) | 考察・研究メモ・実装前の仮説 |
| `runtime` / `tests` / `integrations/lightweight` | Pythonの比較基準・旧経路・回帰検証 |
| `gui-p5` / `start_workbench.bat` | Pythonで配信する既存観測用UI |
| `godot` / `integrations/luanti` | 外部エンジン連携。Julia生態系との接続は別作業 |

Juliaの構造整理を実施しました。現役実装は`src`を正本とし、旧パスには互換入口を残しています。[計画と検証結果](docs/JULIA_REFACTOR_PLAN.md)、[責任境界と更新順序](docs/JULIA_LAYERS.md)、[リポジトリ案内](docs/REPOSITORY_GUIDE.md)を参照してください。

## 検証と記録

- [味・満腹・遅延消化のLW接続実験](experiments/digestion_taste/README.md)：味と栄養を分離。狩猟・味による探索選択は未接続。

- [Julia LWの検証・切替判定](docs/design/RDL_Julia_LW_Backend_Decision.md)
- [数値CPU・生態系の検証](experiments/numeric_ecology/README.md)
- [過去のREADME・更新履歴](docs/history/README-before-julia-primary-20261016.md)
- GitHub Actions：Julia回帰検査と日次保存・再開検査を自動実行。長期LW比較と旧Python／Godot互換検査は手動実行。[CIの区分と運用](test/ci/README.md)。

過去記録の「本線Python」「移行中」などは当時の状況です。起動入口はこのREADME、現在の接続範囲は[主要機能の接続状況](docs/FEATURE_STATUS.md)から確認してください。
