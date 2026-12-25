# Julia CIの区分と実行方法

2026-12-25　任意の `food` で[食料視認時の接近](../../experiments/fishing/visible_food_approach_checks.jl)を検査する。探索からの切替、既知の再認、日次計画・到着対象との対応、釣り・帰還・接近失敗直後の例外を扱う。

2026-12-25　ρによる採取地点の地域分けを任意の `food` に追加。[food_area_checks.jl](../../experiments/fishing/food_area_checks.jl) で、手段の合計確率、観測方向の更新、手元の別候補の再考、保存再開、乱数消費を確認する。

2026-12-24　荷下ろし時の食品記憶を任意の `food` に追加。個人・共有倉庫、定期観測の間隔、保存復元、補充前の腐敗、分割廃棄と一部譲渡後の数量を [deposit_loss_checks.jl](../../experiments/fishing/deposit_loss_checks.jl) で検査する。

2026-12-23　季節島の貝の局所検査4本を任意の `food` に追加した。海岸配置、手拾いの競合、再生、加工・栄養、腐敗、旧8品目の復元、食後に残る殻と保存再開を調べる。長期保存データは不要で、自然な採取回数は合否に含めない。

2026-12-07共有釣り竿: `experiments/fishing/rod_checks.jl` と
`rod_runtime_checks.jl` を任意 `food` へ追加。所有排他・資源収支・再適用防止・
保存復元・道具不足と釣場Hの分離、および短縮時計の通常LW接続を検査する。
長期生活での利用回数をcoreへ追加しない。

2026-12-07取引研修の通常接続: `experiments/teaching/trade_success_runtime_checks.jl`を任意`social`へ追加。
通常dayのOFF一致、有限教材の一度供給、受諾/実移転と本人学習、窓終了、保存再開/RNGを検査する。
短縮時計での接続検査と、通常時計の30日観察を分け、coreは増やさない。

2026-12-07取引成功経験研修: `experiments/teaching/trade_success_checks.jl`を任意`social`へ追加。
有限在庫、公開量、本人の実受渡しに基づく学習、OFF、重複防止、保存再開/RNG、
未知語/資源なし/遠距離/非参加を検査する。成功回数は必須条件にせずcoreを増やさない。

2026-12-07腐敗見本研修: `food_condition_appearance_checks.jl`、
`food_spoilage_training_checks.jl`、`food_spoilage_runtime_checks.jl`を任意`food`へ追加。
外観教示と本人の保存損失の分離、全食品の実物見本、視認/本人/時刻、重複防止、
OFF同値と短縮時計での通常LW保存再開を検査する。coreは増やさない。
通常の1日実験は別ランナーで実行し、長期の行動効果とは区別する。

2026-12-06取得食材見込み: `owned_food_outlook_checks.jl` と `owned_food_review_checks.jl`を
任意`food`へ追加。共有消費枠、未知情報、予測の副作用なし、満腹時の見込み保持と
非強制摂食、旧腐敗加点の置換、保存復元、候補不能時の再構築抑制を検査する。
D25/C36の保存状態からの行動観察はローカル実験とし、coreの行動回数条件は増やさない。

2026-12-05 時間見込みの余白: `time_forecast_checks.jl` と
`time_forecast_integration_checks.jl`を任意`food`へ追加。中心/余白/累積残差、
現試行の凍結、成功/未達の学習、再検討時の保持、旧保存からの復元を検査する。
既存の秒満了を期待する検査も新契約へ更新。Dの実９日目比較はローカル保存依存でCI外。
coreは増やさない。

2026-12-05受講親: `learning_parent_checks.jl`を任意`social`へ追加。
固定見積の保持・中断時間の除外・本人使用の確認・本人Hのみ解放・保存復元を検査。
同じ5日目の再実行はローカル保存依存のためCI外。coreは変更しない。

2026-12-05後続: 教え合う初期研修の通常LW接続を任意 `social` 枠へ追加。
短縮時計で通常executor、最終planの参加判定、期限での質問終了、OFF/保存再開/RNGを検査。
教示成功数を必須条件にせず、通常10日は別実験にする。coreは増やさない。

2026-12-05: 初期研修の教示・役割交代の契約検査を手動 `social` へ追加。
未受講者の観測学習、本人語彙での再発話、役割交代、保留、OFF、保存復元を検査する。
確率選択の成功回数は合否条件にせず別の局所観察として記録する。必須coreは増やさない。

2026-12-05: 分からない反応・相手による教示の契約検査を手動 `social` へ追加。
未理解/表現不能と受諾実行の分離、感覚条件、本人語彙、二重教示防止、保存復元を検査する。
必須coreは増やさず、実checkpoint依存のE40日目再現はCI外に置く。

2026-12-03: 予測可能性の通常接続検査と日次診断集計検査を手動 `navigation` に追加。
未指定/OFF互換、予測の凍結、観測と真値の分離、保存再開を検査する。必須coreは増やさない。
カタログ108本、core9本。10日生活試験はCI外で実施する。

## 現行運用（2026-11-12）

仕様変更の多い行動結果を、毎回の必須検査から分離する。テストを削除したり、失敗を成功扱いに
する変更ではない。常時は「壊さない契約」、機能検査は変更した領域に応じて選ぶ。

| 実行枠 | 起動 | 内容 |
|---|---|---|
| Julia core contracts | main push / PR / 手動 | core.jsonで選んだ9本。依存・起動・観測分離・MB副作用・共通世界・食品取引・物品所有・繁殖・近傍作業領域 |
| Julia LW daily checkpoint | main push / PR / 手動 | 日次保存と再開一致、別プロセス復元 |
| Julia optional regression checks | 手動のみ | 既存8スイートを1区分またはallで選択。行動仕様・詳細機能・旧モデル |

`suites.json`は全77本のカタログ、`core.json`はその部分集合。引数はカタログを再利用し二重管理しない。
常時は従来76本＋保存系から9本＋保存系へ縮小。保存系に混在していたhome_distance_checksは
observationスイートへ移動。各ファイルに複数項目があるため、これはassert件数ではない。
既存ファイルを選ぶ単位なので、一部の具体的な数値条件は残る。将来coreに行動頻度の条件が増えたら
ファイル分割か機能別への移動を検討し、常時枠を無条件に拡大しない。

```sh
julia --startup-file=no --project=. test/ci/run.jl --validate
julia --startup-file=no --project=. test/ci/run.jl core
julia --startup-file=no --project=. test/ci/run.jl social
```

GitHubではActions → Julia optional regression checks → Run workflow → suiteを選ぶ。
認知・H・ρ・社会応答を変えた場合は対応する機能別検査と実験を実施する。旧herbivore/predator-cpuを
変更した場合はboundaries/animalsも実施する。既存スイートは混在があるため、名前だけで旧系と断定しない。
「必ず帰還」「拒否が必ず発生」「一定回数交換」などの確率的行動結果は、通常は実験で評価する。
無効化フラグや二重取引禁止など明示的な契約は、機能別でも合否検査として維持する。

常時ジョブ名は`core`と`checkpoint`。リポジトリのbranch protection/rulesetで旧matrixのジョブを
必須指定している場合は管理設定の更新が必要（この変更では管理設定を変更していない）。
ファイル別ログと終了コードは従来通りoutputs/ci配下とActions artifactに保存する。

整理時の検証: カタログ77本/常時9本の参照・重複・存在確認PASS。
Windows Julia 1.13.1でcore 9/9本PASS、各子プロセス実時間合計約75.5秒
（起動・コンパイル込み、保存再開workflowは別）。今回シミュレーション本体は変更していない。

## 過去の整理記録（以下の通常CI区分・件数は当時のもの）

2026-11-06。通常回帰検査は `test/ci/suites.json` を唯一の一覧とし、
GitHub Actionsとローカルで `julia --startup-file=no --project=. test/ci/run.jl <suite>` を実行する。
`--list` は一覧・パス存在・重複を検査する。

| suite | 対象 |
|---|---|
| boundaries | 層境界・共通世界・起動入口 |
| food | 加工品質、釣り、期限、味、食料交換、共通試行 |
| social | 関係学習、援助見積もり、表情、資源観測、自力優先 |
| portable | 物品の所有・受渡し・交渉・交換の経験 |
| navigation | 親計画、帰還、探索、局所成果 |
| observation | 視覚、継続移動、固定行動隔離、睡眠遮断 |
| animals | 既存動物・捕食者、開口境界 |
| wildlife | LW草食接続、繁殖・初期親子・帰巣回避、動体観測 |

初回整理では旧workflowの検査を全て移し、繁殖・援助資源・共通試行などを追加した。
その後、下記の旧仕様検査4本を通常CIから外し、捕食者接続検査を1本追加した。現在の通常CIは8区分・67本（動物単独の空腹・縄張り検査を含む）。
各スクリプトは独立Juliaプロセスで実行。失敗しても同suiteの後続を実行し、最後に非ゼロで終了する。
ファイル別ログと終了コード・秒数は `outputs/ci/<suite>` に保存し、Actions artifactへアップロードする。
matrixのfail-fast=falseは継続。各jobの上限は20分。CI結果のsuccess/skippedを混同しない。

日次保存・別プロセス再開は `julia-lw-checkpoint.yml` に独立して維持する。
Python/Godot互換検査は手動専用で維持する（下記）。30〜180日実験、性能比較、ローカルcheckpoint依存の
`potential_checks.jl`や監査runnerは通常CIへ混ぜない。代わりに帰巣の自己完結した短い検査を
`reproduction_checks.jl`へ追加する。長期の生存・速度改善はCI成功だけでは証明できない。

検査更新時は、食品配列の期待値・代入を現行8種類へ揃える。
旧長の入力を許容するAPI検査は別であり、入力を一括置換しない。
味の事前予測と身体状態依存の摂食結果は別に検査し、経験を記録した後の想起も検査する。
不利な交換を無理に成立させない。関係の選択効果や決済記録を試すfixtureでは、
現行仕様で利用可能な食品と在庫を用意する。未加工品の加工価値を試す場合は設備条件も渡す。

## 自動CIと旧版・実験用workflowの区別

| 区分 | workflow | 起動条件 |
|---|---|---|
| 現行Julia回帰 | `julia-ecology-smoke.yml` | mainへのpush、PR、手動 |
| 現行Julia保存・再開 | `julia-lw-checkpoint.yml` | mainへのpush、PR、手動 |
| 旧Python／Godot互換 | `python-tests.yml` | 手動のみ |
| その他の移行期・長期・比較実験 | その他の既存workflow | 手動のみ |

2026-11-06から、開発対象でない旧Python検査を毎push・PRでは起動しない。
Actionsの **Legacy Python and Godot compatibility (manual)** → **Run workflow** で実行できる。
Python実装や旧Godot連携を変更・再利用するときに、対象ブランチで互換性を確認する。
テスト本体・実行コマンド・workflowファイル名は保持し、過去の実験への参照を残す。
ここでのGodot検査はPython経由の旧縦断検査であり、Julia版の動作保証ではない。

その他の既存workflowは整理前から手動専用。名前にJuliaが含まれていても、
移行期のPython比較や旧実験入口を呼ぶものがある。現行の必須CIとは扱わず、
再利用時に入口・依存環境・試験条件を確認する。今回それらの動作を再保証したものではない。
新しい通常回帰検査はまず `suites.json` へ追加し、過去の単発実験workflowを増殖させない。

手動化は検査成功を意味しない。既に起動済みの旧CIはこの変更では中止されない。
ブランチ保護で旧 `python-tests` / `godot-verticals` を必須にしている場合は、
リポジトリ管理設定側でも必須対象を見直す（workflow変更だけでは保護設定は変更されない）。

## 整理時に見つかった問題の履歴（2026-11-06）

以下は整理時点の不合格記録。後述の旧仕様4本以外は除外せず、現行条件へ修正する。最新の対応は末尾を参照。

- `food_exchange/policy_checks.jl`: 初回選択で `continue_activity` が出る想定と、現在の候補選択を再確認する。加工済み食品で提案・成立・拒否の検査は通るが、`skip_found` は不合格。
- `portable_items/counter_checks.jl`: 64シードで逆提案と拒否の両方が出る想定が不合格。食料在庫を増やすだけでは直らず、その試験的変更は戻した。
- `portable_items/social_checks.jl`: 自律交渉から交換が成立する想定が不合格。成立を強制したり、成立回数の検査を削ったりしない。
- `social_relationships/integration_checks.jl`: 現行の援助条件と短時間fixtureの整合を確認する。在庫・時間・拒否の期待値をまとめて緩める変更は採用しない。
- `portable_items/incidental_integration_checks.jl`: 研修OFF時も引数評価で `camp_landmark` を読む実装不具合を修正。呼出し側を `configured_camp_experience` でガードし、OFF時に存在しない研修状態を読まない。修正後、任意採取15・無効化9・保存再開2の計26項目がローカルで成功。

### 全ジョブ完了後の追加調査

`bc8e6ac` のActions run `42210590724` は69本中59本成功、10本不合格。
保存・再開の独立workflowは成功。上記の1本修正はこの実行の後であり、クラウド再検証前。
移動グループは13/18本成功で、次の5本も残る。

- `rock_gate/post_return_idle_checks.jl`: 待機への移行が0回。観測数＋待機数を全tick数とする期待値も、睡眠遮断分を含んでいない。行動条件と集計を分けて調査する。
- `rock_gate/local_success_checks.jl`: 活動計画が存在する前提で `active` を参照して例外。備蓄60の条件で出発・局所帰還が起きていない。観測1200回の期待も実測1001回と不一致。
- `rock_gate/parent_plan_switch_checks.jl`: 同様に備蓄60の条件で採取・枯渇・親計画切替が発生していない。枯渇処理自体の不具合とはまだ断定できない。
- `rock_gate/food_site_observation_checks.jl`: 学習結果の `models["known_food"]` 参照が `KeyError`。現在のモデルキー・記録契約を確認する。
- `julia_migration/lw_integrated/body_purpose_checks.jl`: `returning!` が未定義で停止。旧APIの検査を現在の設定経路APIと照合する。後続には生ドングリ非可食・夜間活動を前提とする検査もあるため、名前だけの置換で対応完了にしない。

旧仕様検査として下記へ移した4本を除き、残件は通常CIで引き続き検出する。検査条件が古いのか実装の不具合かを個別に確認し、
本体の認知・交換ルール変更はCI整理から分ける。全体がgreenになるまで成功扱いにしない。

## 通常CIから外した旧仕様検査（2026-11-06）

ユーザーの旧検査整理方針に基づき、以下は `suites.json` から外す。
コードは元の場所へ保存し、必要時は `julia --startup-file=no --project=. <path>` で手動実行できる。
過去の実験再現では当時のコミットと環境も合わせる。現行HEADで通ることは保証しない。

| path | 外す理由 | 現行検査として作り直す場合の条件 |
|---|---|---|
| `experiments/julia_migration/lw_integrated/body_purpose_checks.jl` | 未定義の旧API `returning!`、生ドングリ非可食、夜間活動の旧前提 | 現在の設定経路API・食品・睡眠仕様に基づいて身体目的切替を検査する |
| `experiments/rock_gate/post_return_idle_checks.jl` | 旧食料入力から毎日外出・帰還・待機を期待し、睡眠遮断分を観測集計へ含めていない | 待機の適格性と自律的な帰還頻度を分離し、睡眠・待機・観測の区間を別集計する |
| `experiments/rock_gate/local_success_checks.jl` | 備蓄60でも活動計画と局所帰還が必ず存在する前提、睡眠を含む全tickで観測する期待 | 実際に開始した親計画に対して局所成果が親成功にならないことを検査する |
| `experiments/rock_gate/parent_plan_switch_checks.jl` | 備蓄60のシーンでも短時間で採取・枯渇することを必須にする旧実験条件 | 採取が成立した条件から、残量観測と目的切替・帰路保持を確認する |

ファイル単位で外すため、同居する単体検査も自動実行対象から外れる。代替で全てを
網羅したとは扱わない。特に親計画の統合挙動・待機適格性の検査範囲には不足が残る。
`food_site_observation_checks.jl`、`depleted_home_route_checks.jl`、
`search_resistance_checks.jl`、共通日次計画・保存再開・睡眠検査は引き続き実行する。
この除外時点では、交換・援助の成立条件や `known_food` の記録契約の原因は未確定だったため、
「古い検査」として一括除外しない。今回の整理だけでCI全件成功になるとは扱わない。

## 残った5本の修正内容（2026-11-06）

本体の選択係数・確率・援助条件は変更せず、検査が渡す観測・食品・期間と期待する契約を修正した。
修正対象の5スクリプトはWindows Julia 1.13.1で全て終了コード0。
援助統合453項目、食品交換74項目、採取関連51項目を含む。
物品検査は共通所有権・保存則検査も再実行し、補償不能の拒否65項目を追加した。
これらはローカル結果であり、GitHub側の65本全体の成功とは別に扱う。

- 採取記録：現在は `known_food:<technique>` 別の見積もり学習。制御された採取段階を
  `pickup` として与え、その成功記録と `fishing` に成功が混入しないことを検査する。
- 食品・物品交渉：接続版と同じ公開倉庫観測を明示する。観測なしの互換処理は相手が
  持つか不明な各食品の数量を仮定するため、現在の交換成立条件の検査には使わない。
  加工設備のない物品fixtureでは調理済みドングリを使う。
- 中立な継続選択：大きな利益の提示がある条件で、128シード以内に必ず継続するとは
  限らない。双方1個の公開在庫で継続と提示を検査し、継続時のH・報酬中立性は維持する。
  診断比較では非公開条件0/128回に対し、この条件では20/128回継続。
- 逆提案：公開された余剰在庫の条件では62/64回が逆提案、2/64回が拒否。
  補償が成立しない公開在庫では64/64回拒否する負例も追加した。
- 援助統合：余剰を持つ相手と192秒の試験にし、現在の64秒間隔で複数の機会を確保。
  通常選択で援助1回・拒否2回を確認する。H=0からの初回成功は、正の報酬とH非増加を
  検査する。正のHからの軽減は `aid_forecast_checks.jl` の専用検査が担う。
- 記録上限：1200秒に192回以上の自発的要請を要求する旧前提を廃止。
  200件の制御された応答packetを実際の `ingest` → 予測決着 → 履歴整理へ通し、
  128件保持・72件整理・200件決着を検査する。これは要請頻度の実験ではない。
- 未決着保存：5秒後では決着済みになるため、要請直後の1秒で保存して3秒まで再開。
  保存時のpending存在、再開後の決着、連続実行との全結果一致を維持する。

再発防止：検査が暗黙の在庫仮定や旧入力の挙動に依存していないか確認する。
確率選択の成立回数は、観測・実行可能性・主観評価を確かめた条件で検査する。
拒否や行動継続も別条件で検査し、CIを通す目的で交換・援助を本体側から強制しない。

## 2026-11-07 昼夜視覚と短時間時計の境界

main bac2e99の回帰CIでfood/social/portableの8本がArgumentError("vision clock")。
短時間の統合fixtureはphase_boundaries_us[3]==day_usで夜の長さ0を表すが、
共通AmbientVisionが0<night_start<day_secondsしか認めず、選択処理より前で停止していた。
night_start=day_secondsは終日明、0は終日暗として許容する。日長は正・有限、
時刻/境界は有限、境界は[0,day_seconds]内という検査は維持する。
fixtureの意味を変更したり、失敗テストを無効化する対応ではない。
ambient_vision_checksに日周境界・ゼロ長昼夜・NaN/Inf/範囲外の検査を追加。
またwildlifeのpursuit_checksを、それを内包するfood_site_checksへ置換し、
追跡成功分離・餌場反発も通常CIへ接続する。
実行中の90日試験は凍結ソースを使うため、この修正は途中適用されない。
