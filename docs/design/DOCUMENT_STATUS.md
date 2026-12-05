> 2026-12-06 文書入口整理：以下は各時点の状態と更新の記録。過去の「未接続」「完成」を現在の全体状態と同一視しない。
> 現在の入口は[主要機能の接続状況](../FEATURE_STATUS.md)、文書を探すときは[分野別索引](../INDEX.md)を参照。既存の記録本文は保持する。

- [Julia荷重付き乗り越え](../../experiments/julia_migration/lw_integrated/climbing_report.md)：有限接続・43検査PASS。3日生活で7実乗り越え、荷重5/6・着地点・高障害の局所検査。既存2seed回帰一致。荷下ろしは未接続。

- [Julia危険対応の走行](../../experiments/julia_migration/lw_integrated/running_report.md)：有限接続・42検査PASS。3日有効/無効比較で24実走行、対応消耗不一致0。一般探索の走行・登攀・荷下ろしは未接続。

- [Julia局所地面抵抗](../../experiments/julia_migration/lw_integrated/ground_report.md)：有限接続・48検査PASS。観測5方向→荷重付き予想消耗→候補順位→実消耗。3条件各3日、抵抗付き条件の比較可能な消耗不一致0。備蓄改善は未成立。通常起動から専用検査を分離。

- [Julia単独LW実行](../../experiments/julia_migration/lw_integrated/native_report.md)：有限実装・クラウド42検査PASS。World生成から結果保存までPython不要。2seed各3日＋保存spec再現。CのSleep未完了も結果として保持。全LW移植ではない。

# Design Document Status

- [種類別食料と拠点での加工](LW_Typed_Food_Processing.md)：従来の通常食ID1を果実（加工不要・味1.0）として明示。肉、生ドングリ原料、加工済みドングリ（味0.45）を数値IDで保持し、所持・備蓄・譲渡・落下回収を接続。現行シナリオは本人専用の拠点倉庫を既定とし、手渡しによる移転は維持。原料は120作業tickで加工。保存性は属性のみ、腐敗未実装。加工の判断は初期知識の設定経路。

- [LWでの野生動物の放牧](LW_Wildlife_Grazing.md)：既存の兎の採食・睡眠・警戒・逃走を人と同じ地形・時計へ接続。草の群落資源と日末再開を含む。人側の狩猟・動物認識MB、繁殖は未実装。既定OFF。

- [場面の抽象度4条件比較](LW_Scene_Abstraction_Trial.md)：30度・60度・距離2帯・色集合でMB場面記憶を比較する実験。世界の幾何や直接観測は維持。初回は同一条件3日。

- [睡眠時の類似関係圧縮](LW_Relation_Compression.md)：探索関係の近似統合を追加。112項目PASS。既存90日データの一回整理は740→739件で、容量解消効果はまだ小さい。場面表・経路の圧縮、長期生活での評価は未実施。

- [探索目標と拠点からの関係形成](LW_Outbound_Relations.md)：初回の目標選択から予測関係を持ち、移動観測で更新する有限実装。逆向き経路・帰還保証を生成しない。3日試験で接続を確認する。

- [目的関連の観測目印](LW_Goal_Related_Cues.md)：成功経路から通常の目印候補へ関係の強さを投影する比較実装。明示的な合流子目的と30日比較。行動効果は未判定。

- [共通実装方針：関係拘束の強さを頼りに世界を渡る](RDL_Common_Relational_Policy.md)：2026-10-28の開発・レビュー基準。個別の正解判定へ戻らず、部分一致・予測・経験更新を共通化する。全コードの移行済み宣言ではない。

- [LW非同期個体・分散世界](LW_Async_Distributed_World_Plan.md)：将来案・未実装。長考中も世界と身体が進む方式、個体ワーカーの複数PC配置、MMORPG型の共有世界を検討。現行同期方式と実験条件は変更しない。

- [設定経路・埋め込みMB・学習経路](RDL_Configured_Paths.md)：共通の用語。設定経路は撤去予定のテスト用固定処理で、埋め込みMBとは別。身体維持の直書き切り替えも設定経路に分類。

- [LW-Julia統合対応表・共通起動口](RDL_Julia_LW_Integration_Status.md)：B1gの機能を一つのCLIへ接続。日数・seed・資源条件・採取学習を明示し、manifestと短いsummaryを出力。未接続領域を棚卸しし、有限な危険割込み・解除を接続済み。Julia単独のWorld生成・時計・実行・保存入口も追加。Python本線の置換ではない。

- [Julia 補充世界での再学習 B1g](../../experiments/julia_migration/lw_renewal/report.md)：FINITE WORLD ACCEPTANCE。36検査PASS。毎朝の資源補充を別条件で追加し、疎配置3個体のSleep置換と新モデルによる33選択差を確認。追加食料を収支計上。1 seed・与えた候補形式に限定、一般再構成は未実装。

- [Julia 独立材料による限定再学習 B1f](../../experiments/julia_migration/lw_relearn/report.md)：FINITE IMPLEMENTED / WORLD MATERIAL INSUFFICIENT。30検査PASS。局所試験で採取のみの候補へSleep置換と再検査成立。4日生活では新材料A3/B4/C0件で置換なし。元の成功記録は再利用せず、canonical再構成・一般候補発明は未実装。

- [Julia 後続採取比較 B1e](../../experiments/julia_migration/lw_review/report.md)：FINITE IMPLEMENTED。操作前予測→受理済み結果＋次観測→差の記録→局所モデル利用停止。65検査PASS。疎配置3個体で持続性反例・失効後の生活継続を確認。再学習・canonical再構成は未接続。

- [Julia 学習モデル移動寄与 B1d](../../experiments/julia_migration/lw_field/report.md)：FINITE IMPLEMENTED。Sleepで形成した局所採取モデル→現在観測への最大0.5寄与→既存移動選択。24検査PASS、2配置×有効無効×3日。疎配置で同状態比較105選択差、備蓄63→82。1 seed限定、後続反例によるモデル失効・canonical T1は未接続。

- [Julia 採取Sleep接続 B1c](../../experiments/julia_migration/lw_harvest/report.md)：FINITE IMPLEMENTED。実採取と次観測→夜間3形成＋2検査→局所モデル→翌日解釈。37検査PASS。疎配置で3個体が形成、Bが3日目に20観測で適用。行動権限・canonical T1・一般相互作用Sleepは未接続。

- [Julia 目印・経路接続 B1b](../../experiments/julia_migration/lw_landmarks/report.md)：FINITE IMPLEMENTED。現在観測の色・角域と実持帰りに基づく有限経路を基本ループへ接続。39検査PASS、2配置×有効無効×連続3日。疎配置で経路形成・選択成立。複数目印の角度拘束合成、一般採取Sleepは未接続。

- [Julia 基本ループ B1a](../../experiments/julia_migration/lw_loop/report.md)：FINITE IMPLEMENTED。目的H・方法H・結果評価・再選択を共通化。2条件×連続3日、66検査PASS。全候補未解消時の再検討、翌日の備蓄食事を確認。目印／経路学習と一般Sleepの移植は未完了。

- [Julia LW生活周期 B0](../../experiments/julia_migration/lw_day/report.md)：連続1日×2条件、3個体の資源収支・Sleep確認、10検査PASS。LW全面再現は未完了。暫定帰還が見回しに留まるため、次は既存LWの目標／目印M_B・帰還探索を接続。

- [Julia軽量記録経路](../../experiments/julia_migration/compact_run/report.md)：FINITE ADOPTION CANDIDATE。毎step全状態snapshotを省略し、遷移・夜間・終端を保存。代表2条件の短区間全体時間21〜30%減、13検査PASS。昼間全状態の再生は不可、本線LWへの適用は未実施。

- [Juliaの関係応答・費用による評価方針](RDL_Julia_Behavioral_Fidelity_Policy.md)：新しい再設計に適用。完全同値は診断、コピー独立性は明示snapshotに限定可能。T0改訂ではない。[増分援助の初回結果](../../experiments/julia_migration/incremental_aid/report.md)は採用候補。忘却やH規則変更は未実施。

- [Julia巡航更新の費用](../../experiments/julia_migration/typed_models/cruise_report.md)：DIAGNOSTIC COMPLETE。3/16/64件について新規0/1件の時間・割当・入力走査数を分離計測。コピー方式や行動の変更なし。共有化・部分更新は未実装。

- [Julia局所モデルの型整理](../../experiments/julia_migration/typed_models/report.md)：FINITE REFACTOR / PARITY PASS。目的・相手別Hを型付き状態へ変更。証拠辞書とdeepcopyは維持、過去状態不変性をJuliaで検査。局所測定のみでLW全体高速化は未検証。

- [Julia A2 移動・社会接触・Sleep](../../experiments/julia_migration/moving_social/report.md)：FINITE PARITY COMPLETE。6条件×3fixture日、4,860行一致。距離・遮蔽・実行時接触を検査。A1/A0回帰PASS。Sleep採用による今回の行動差0、通常LW全面移植は未完了。

- [Julia A1 局所M_B・Sleep・社会期待](../../experiments/julia_migration/social_loop/report.md)：FINITE PARITY COMPLETE。5条件×3fixture日でPythonと一致。受理済み休息・相手別H・期待による翌日選択を独立実行。移動接続・一般Sleep採用・canonical T1・LW全面移植は未完了。

- [RDL用語と実装と可視化の対応](RDL_Implementation_Visualization_Mapping.md)：DESIGN ONLY。Bを境界として保ち、Core／GameAI局所近似／World・身体値を分離。植物・地形への拡張、B・ρ・更新周期の区別を記録。共通スキーマ・UI・一般的なM_B移植は未実装。局所的なJulia実装の範囲はA1/A2のEvidenceを参照。

- [獣道型選択](../experiment-contracts/LW_selection_trail.md)：FINITE IMPLEMENTED。親/context/method/action結合への使用定着と期限なし親成功。任意M_B階層の一般化・計算省略は未実装。

- [親Hによる拘束強化](../experiment-contracts/LW_bundle_credit.md)：FINITE IMPLEMENTED。親の成功確認で選択時Hを有限creditへ。自然30日で成功強化0、子独自H・失敗減衰・汎用親子選択は未実装。

- [経験束のSleep整理](../experiment-contracts/LW_bundle_sleep.md)：FINITE IMPLEMENTED。完了Sleepで未使用束を休眠化、照合時に復帰。active32/総数256。使用結果H・canonical採用は未実装。

- [経験束の形成](../experiment-contracts/LW_experience_bundle.md)：FINITE IMPLEMENTED。空腹Hを契機に最大32束/個体を保存・再活性化。canonical採用、Sleep検査、全M_Bネットワーク形成は未実装。

- [身体方法場](../experiment-contracts/LW_body_method_field.md)：FINITE IMPLEMENTED。探索/帰還の再選択時に身体寄与。大目的切替・全身体層の独立H化は未実装。

- [空腹M_B/H](../experiment-evidence/LW_hunger.md)：FINITE IMPLEMENTED。80％からの段階的寄与と5秒充足比較。食事/要求候補に限定、全探索候補への合成は未実装。

- [個人所持・備蓄認識](../experiment-contracts/LW_personal_food.md)：FINITE IMPLEMENTED。粗い区分で探索休止/再開、30日検証。正確な荷重入力は維持、個人倉庫と学習充足量は未実装。

- [接続済み生活経路30日](../experiment-evidence/LW_integrated_social_30d.md)：FINITE RUN COMPLETE。自然/共有拠点の2run。身体・危険・Sleep・社会場を併走、全個体の補給成功や全過去fixture統合の意味ではない。

- [拒否関係場の生活適用](../experiment-evidence/LW_refusal_life.md)：FINITE INTEGRATED、明示opt-in。3seed×2条件×3日、既存身体scheduler/Sleepを維持。効率改善・一般的報復学習は未主張。

- [拒否経験のHと関係場](../experiment-evidence/LW_refusal_relation_field.md)：FINITE EXPERIMENT。明示拒否の出典/Hを再要求・逆向き協力scoreへ投影。転用規則は手設計、通常生活/Sleep採用は未接続。

- [援助要求E/H](../experiment-evidence/LW_aid_pressure.md)：FINITE INTEGRATED。同日中の不成立を援助目的・相手別方法へ蓄積し、θで候補を再評価。Sleep関係更新と独立。

- [社会生活・Sleep統合](../experiment-evidence/LW_social_life.md)：FINITE INTEGRATED。既存探索/身体scheduler/夜間Sleepへ要求・譲渡・食事・共有備蓄を接続。3条件×3日。固定調停、遠隔救助/交換/第三者解釈は未統合。

- [エネルギー場の探索・Sleep接続](../experiment-evidence/LW_energy_connection.md)：同じ荷重/抵抗で候補costの有無を3日比較。自然地形の採取0、低障害の持帰り31→36。単一seedの有限結果。

- [簡易エネルギー消費場](../experiment-evidence/LW_energy_field.md)：抵抗・荷重・身体余力で有限候補のcost/実行可否を評価。2個体の資源移転と実消耗を検証。専用fixture、通常探索への自動接続は未実装。

- [2.5D SILN World・物理構造帯計画](RDL_GameAI_25D_SILN_World_Plan.md)：DESIGN ONLY。World側モデルと個体M_Bを分離し、既存幾何・身体・積載を独立レイヤーへ整理。PW-0〜4は未実装。

- [重量・障害・荷物を置く](../experiment-evidence/LW_cargo_obstacle.md)：5個/6個の通過境界、実dropと再取得、帰還/逃走目的の候補差。有限専用実験、通常探索の重量台帳は未接続。

- [身体・生活・Sleep統合](../experiment-evidence/LW_body_sleep.md)：3個体×3日×4run。障害越え、荷下ろし、夜間参照を接続。自然地形でSleep由来の候補選択差59件、採取改善は未達。

- [探索と身体の接続](../experiment-evidence/LW_body_exploration.md)：既存探索Runtimeで低障害越え・休息・実採取・結果受付。4条件比較。専用opt-in、長期生活/Sleep統合は未検証。

- [見える食料と身体障害](../experiment-evidence/LW_visible_food_obstacle.md)：軽量World5条件。低障害越え、休息後の採取、高さ超過・遮蔽・蓄え枯渇を分離。固定初期能力の専用実験。

- [四層身体の最小構築](../experiment-evidence/LW_layered_body.md)：瞬発/持続/蓄え/肉体限界、歩行・走行・低障害越え・休息・食事の22操作fixture。探索AI接続は未実装。

- [Sleep自動採用・30日の日次評価](../experiment-evidence/LW_sleep_daily_30d.md)：3個体、同seed、採取84→121・持帰り60→111。180個体日の前日差を記録。日次Hフィードバックは未接続。

- [Sleep関係の自動採用実験](../experiment-evidence/LW_sleep_auto_adoption.md)：未検査の局所M_Bを翌日の候補順位へ接続。3日比較で88回の直接選択差、採取48→45・持帰り15→27。canonical T1採用とは別経路。

- [Sleep夜間接続](../experiment-evidence/LW_sleep_learning.md)：FINITE IMPLEMENTED。夜間採取M_B採用と異種経験の関係診断。汎用関係採用は未接続。

2026-10-03: [時間補充30日](../experiment-evidence/LW_patrol_30d_regrowth.md) — lightweight実行完了。3日ごと最大12へWorld補充、NPCへの周期通知なし。2 seed×2条件、関連63テストPASS。周期学習・安定往復は未確認。

2026-10-03: [危険物体2体](../experiment-contracts/LW_dynamic_hazard_pair.md) — lightweight IMPLEMENTED。縄張り＋固定巡回、粗い視覚最大2件、全可視脅威から方向を評価。2 seed×2条件の5日比較完了、関連96テストPASS。負傷/攻撃/動的物理遮蔽は未実装。

2026-10-03: [継続方法選択](../experiment-contracts/LW_continuous_selection.md) — 現行lightweight経路IMPLEMENTED。回数だけの打切りを撤去し、局所Hで候補を再選択。13専用テストと5日×4条件完了。効率改善・確実な脱出は未達。旧独立実験/旧Python既定は互換維持。

2026-09-29: [Campaign時間診断](../experiment-evidence/LUANTI_L15A_campaign_timing_evidence.md) — opt-in計測を実装。1日smoke PASS、6個体長期走行は23日目にpending上限。34関連テストPASS。前回の16日停止原因の確定や改善達成ではない。

2026-09-29: [6個体campaign](../experiment-evidence/LUANTI_L15A_six_agent_world_evidence.md) — 6個体／6便目標をopt-in実装。49関連テストPASS。実走行36単位・2便、16日目に中断。3個体既定経路を保持。

2026-09-29: [現在採取状態の実走行](../experiment-evidence/LUANTI_L15A_current_harvest_world_evidence.md) — 16日目に観測枠逸失で中断、完走未達。11,844観測・36採取・2便。全応答／保存Runtimeの再生一致。

2026-09-28: [現在の採取状態](../experiment-contracts/LUANTI_L15A_current_harvest_state.md) — opt-in状態記録。観測範囲内の不在・不明・到達範囲を区別し、過去の成功を保持。旧複合M_Bの失効解除はしない。

2026-09-28: [M_B接続30日比較](../experiment-evidence/LUANTI_L15A_model_field_30d_evidence.md) — 両条件30日・24単位・2便。B/Cで採用後失効、場の適用0件。strict timing acceptance未達。中断1件と同条件再実行を保存。


2026-09-28: [30日帰還実験](../experiment-evidence/LUANTI_L15A_return_campaign_evidence.md) — 30日完了、Bの12単位1便。3便未達。1.5倍速でexpired 86 / stale 5のためclean timing acceptanceは不合格。
確認日: 2026-09-25。基準: GameAI `a7a53e7`、Core `3270982`、C1 authority同期。
これは棚卸し記録であり、実装成熟度の正本は[canonical roadmap](../../notes/experiment-roadmap.md)。
現在の意味参照は2026-09-27にCore `86a0d4f3`（BASE v2.3.1 / SPEC v2.5）へ同期。
[同期記録](../semantic-reference/RDL_Core_T0_T1_reference.md#synchronization-audit-3270982---86a0d4f3)を参照。上の棚卸し基準・過去のC1記録は保持する。

| 文書 | 整理前の分類 | 今回の扱い / 責務 |
|---|---|---|
| [M_B movement field](../experiment-contracts/LUANTI_L15A_model_movement_field_contract.md) | FINITE OPT-IN IMPLEMENTED | 既存harvest M_Bの出典付き接近寄与。steering前に合成。Sleep/失敗relationの新規採用は未接続 |
| [Runtime接続棚卸し](RDL_GameAI_Runtime_Integration_Audit_20260928.md) | 2026-09-28静的監査 | 実行経路、Sleep各系統、状態所有、現行30日版の未接続資産。統合提案は未実装 |
| [探索・帰還・夜間休止](RDL_GameAI_Exploration_Return_Sleep_Plan.md) | 有限初版を別契約で実装 | 塔の観測外観・最大4見回し・連続3日・本人記録整理。[契約](../experiment-contracts/LUANTI_L15A_landmark_day_cycle_contract.md) / [Evidence](../experiment-evidence/LUANTI_L15A_landmark_day_cycle_evidence.md)。canonical Sleep/T1・複数目印経路は未接続 |
| [移動の次工程](RDL_GameAI_Movement_Next_Steps.md) | offline診断・3条件shadow・有限休憩接続済み | [9run shadow](../experiment-evidence/LUANTI_L15A_repetition_shadow_evidence.md)の後、下記の実休憩比較へ進んだ。次は休憩前後の選択差・機会損失を分析 |
| [有限休憩](../experiment-contracts/LUANTI_L15A_movement_rest_contract.md) | FINITE REAL WORLD ACCEPTANCE COMPLETE | [実Luanti5run](../experiment-evidence/LUANTI_L15A_movement_rest_evidence.md)で疲労/反復からwait・観測・回復・再開へ接続。旧shadowの実停止未接続境界を更新。主比較で採取改善は未確認 |
| [Goal reassessment](../experiment-contracts/LUANTI_L15A_goal_reassessment_contract.md) | FINITE WORLD ACCEPTANCE COMPLETE | [8 runs](../experiment-evidence/LUANTI_L15A_goal_reassessment_evidence.md), six additional selections with actual body actions; no memory-attributable choice difference or harvest improvement |
| [Rest/contact comparison](../experiment-contracts/LUANTI_L15A_rest_obstacle_contract.md) | FINITE WORLD COMPARISON COMPLETE | [4 actual runs](../experiment-evidence/LUANTI_L15A_rest_obstacle_evidence.md): applicable contact record / changed-context veto; zero terrain applications or action differences |
| [休憩中の再活性化](../experiment-contracts/LUANTI_L15A_rest_reactivation_contract.md) | FINITE WORLD MODE ACCEPTANCE COMPLETE | [実機3run](../experiment-evidence/LUANTI_L15A_rest_reactivation_evidence.md)で身体と情報処理phaseを分離。実Worldの地形寄与・行動差0件。合成試験のみ寄与正例 |
| [モード研究接続](RDL_GameAI_Cognitive_Mode_Research_Map.md) | RESEARCH HYPOTHESIS / DESIGN ONLY | DMN・制御ネットワーク等の一次研究を参照。コードphaseとの神経科学的同一性は未検証 |
| [全体設計地図](RDL_GameAI_全体設計地図.md) | partially stale / duplicate details | 4軸と正本リンク。詳細は各責務文書へ委譲 |
| [Profile](RDL_GameAI_NPC_レイヤリング_Profile.md) | partially stale | 名称・目的・時間スケールをNeural Dynamicsへ同期 |
| [Layer計画](RDL_GameAI_NPC_レイヤー別設計計画.md) | partially stale / duplicate details | 所有・更新・保持・比較。上流v0.3とローカル成熟度修正を統合 |
| [感情・履歴](RDL_GameAI_感情・履歴・関係拘束モデル.md) | partially stale | 派生感度・表現・履歴種別の分離 |
| [自己との関係拘束モデル](RDL_GameAI_自己との関係拘束モデル.md) | design-only / DRAFT v0.3 | 現在評価からの境界防衛と、任意の予測・学習を分離。身体から他対象へ防衛範囲が広がる仮説を整理し、固定関係による最小機構はL11契約へ。広い所有・共同体・生物特性の構想は保留 |
| [Luanti resource patch learning](RDL_GameAI_Luanti_Resource_Patch_Learning_Plan.md) | prerequisites in L14A; learning/comparison DESIGN ONLY | 実の見本教示・継続資源基準を先行実装。特徴関係の独立検査・M_B反復更新・未訪問場所への適用と採用対照は未接続 |
| [Luanti L15A subjective movement terrain](RDL_GameAI_Luanti_Subjective_Movement_Terrain_Plan.md) | Phase 1 pure calculator implemented; opt-in exploration connection separate | 有限5方向のFood誘引・障害物反作用・地表コスト。欠測はnull、同点は全件保持。現行探索・canonicalへ非介入。[契約](../experiment-contracts/LUANTI_L15A_subjective_movement_terrain_contract.md)・[Evidence](../experiment-evidence/LUANTI_L15A_subjective_movement_terrain_evidence.md) |
| [Luanti subjective movement terrain extension v0.2](RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.2.md) | DESIGN ONLY / existing Phase 1 unchanged | physicalと身体条件、未知への価値、社会relation、学習済み予測、広域価値を出典別に分離する拡張案。予約要因は未実装であり0補完しない。L15B〜Eは後続候補。現行3成分の有限な身体接続は下記別契約 |
| [Luanti L15A exploration connection](../experiment-contracts/LUANTI_L15A_exploration_connection_contract.md) | bounded opt-in implementation | 現在のFood接近だけ地形計算から既存L14Bのcommand/controllerへ接続。目印探索・採取学習は継続。実Luanti 3run、旋回振動と効率低下も保存。[Evidence](../experiment-evidence/LUANTI_L15A_exploration_connection_evidence.md) |
| [Luanti L15A steering v2](../experiment-contracts/LUANTI_L15A_steering_contract.md) | finite steering opt-in implemented | 小差保持・実旋回後の一歩・旋回打切り。草地/自然林の旧新4runでその場の逆旋回を抑制。採取効率・連続運動は未達。途中の2試作も保存。[Evidence](../experiment-evidence/LUANTI_L15A_steering_evidence.md) |
| [Luanti movement extension v0.3](RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.3.md) / [lateral bias](../experiment-contracts/LUANTI_L15A_lateral_bias_contract.md) | bias-only finite implementation | 固定左右傾向を近同点へだけ別寄与。主比較6runは差なし、追加2runで実選択1件と終点が分岐。短期方向維持との合成は保留。[Evidence](../experiment-evidence/LUANTI_L15A_lateral_bias_evidence.md) |
| [L15A ξ_tie単独](../experiment-contracts/LUANTI_L15A_tie_break_contract.md) | finite implementation / World acceptance complete | 観測済み近同点だけへ有界摂動、最大3判断・750ms保持、再送で再抽選しない。実Luanti5run。主比較で選択・振動の改善はなし。方向維持/左右傾向との合成は未実装。[Evidence](../experiment-evidence/LUANTI_L15A_tie_break_evidence.md) |
| [Luanti movement extension v0.7・対話追記](RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.7.md) | ξ_tie finite implementation; remaining additions DESIGN ONLY | 11.5〜11.13の停止・追加観測・寄り道・目的の後回し／非参照、反復反応と減衰差、渦からの切替は未実装。予測差0・別の局所評価・記憶を分離。L14B profile・周期・M_B権限は変更なし |
| [Luanti L14B multi-resource](../experiment-contracts/LUANTI_L14B_multi_resource_contract.md) | finite multi-agent harvest predictability implemented / acceptance complete | 各自の採取3形成＋2検査→T1/M_B、共有8地点各12単位、固定感度差による有限探索要求。一般的な退屈・反例後の再学習・樹種分布学習ではない。[Evidence](../experiment-evidence/LUANTI_L14B_multi_resource_evidence.md)・[探索seed比較](../experiment-evidence/LUANTI_L14B_seed_evidence.md) |
| [Luanti L14A continuous resource](../experiment-contracts/LUANTI_L14A_continuous_resource_contract.md) | finite resource/teaching baseline implemented | 一地点2単位、実物見本教示、30期間の身体・在庫・所持品保持、枯渇後再探索。現在観測からの接近であり木の特徴学習ではない。[Evidence](../experiment-evidence/LUANTI_L14A_continuous_resource_evidence.md) |
| [Luanti L13W multiple Food](../experiment-contracts/LUANTI_L13W_multi_food_exploration_contract.md) | finite resource-count experiment implemented | L13Vと同じ地形・探索・学習で固定5地点のFoodを使用。局所取得の上限5、対象別pickup、同時発見とExperience支持数を分離。[Evidence](../experiment-evidence/LUANTI_L13W_multi_food_exploration_evidence.md) |
| [Luanti L13V neighborhood exploration](../experiment-contracts/LUANTI_L13V_neighborhood_exploration_contract.md) | finite survey / inspected no-discovery relation implemented | 二方向の往復完了と未発見を別日検査し、T1/M_Bから同条件の再探索省略へ接続。取得不足・帰還欠測は負の材料にしない。同一履歴のcutover対照。一般的な場所不在・自律帰還ではない。[Evidence](../experiment-evidence/LUANTI_L13V_neighborhood_exploration_evidence.md) |
| [Luanti L13U landmark exploration](../experiment-contracts/LUANTI_L13U_landmark_exploration_contract.md) | bounded observed-subgoal exploration implemented | 現在取得した面特徴を選択・保持・再観測。粗い外観対応、有限見回し、見失い/曖昧さ/通行不能を保存。Food関係はSleep/T1/M_Bで別途検査。[Evidence](../experiment-evidence/LUANTI_L13U_landmark_exploration_evidence.md) |
| [Luanti L13T natural exploration](../experiment-contracts/LUANTI_L13T_natural_exploration_contract.md) | bounded natural-terrain exploration implemented | 草地／木立の同条件系列。有限step・遮蔽・実測上下差を追加し、日末Sleep→独立検査→T1/M_Bを維持。一般navigation・地形の意味学習ではない。[Evidence](../experiment-evidence/LUANTI_L13T_natural_exploration_evidence.md) |
| [Luanti L13S learned exploration](../experiment-contracts/LUANTI_L13S_learned_exploration_contract.md) | bounded episodic learning implemented | 初回発見→日末Sleep→別日Probe→T1/M_B→次回探索。別日3回発見/最大30日。1支持＋1検査の限定で、一般的な道の意味・身体Sleepは未接続。[Evidence](../experiment-evidence/LUANTI_L13S_learned_exploration_evidence.md) |
| [Luanti L13R repeated exploration](../experiment-contracts/LUANTI_L13R_repeated_exploration_contract.md) | finite repeated baseline operational | 4系列・62実Luanti run、3,918取得。道ありは初日発見、道なしは保持／リセットとも30日未発見。本人記録の保持までで固定選択器は履歴を使わず、M_B行動差・経路照合は未接続。[Evidence](../experiment-evidence/LUANTI_L13R_repeated_exploration_evidence.md) |
| [Luanti L13 exploration plan](RDL_GameAI_Luanti_Exploration_Plan.md) | L13A finite acceptance complete; L13B/C design-only | [L13A契約](../experiment-contracts/LUANTI_L13A_finite_exploration_contract.md)・[Evidence](../experiment-evidence/LUANTI_L13A_finite_exploration_evidence.md)。単独個体・昼間・色帯と山3か所・時間上限。9実Luanti run、441取得記録。地表色の固定追従で取得／未達が変わる。経路記憶・M_B学習・夜間・行き倒れは未接続 |
| [Luanti L12 learned resource-use relation](../experiment-contracts/LUANTI_L12_learned_resource_use_relation_contract.md) | finite learned relation operational | 本人の独立Experience3形成＋3検査→T1/M_B採用→用途付き予測→固定警告consumer。[Evidence](../experiment-evidence/LUANTI_L12_learned_resource_use_relation_evidence.md)。取得／非取得、inactive・反例・不足を区別。広い親密さ・所有の学習は未接続 |
| [Luanti L11 boundary defense](../experiment-contracts/LUANTI_L11_boundary_defense_contract.md) | finite fixed-relation reaction operational | 主比較24run・56 pickup、同席／範囲外対照2run。局所負荷・関係による閾値差・一回警告表示を実Luantiで確認。[Evidence](../experiment-evidence/LUANTI_L11_boundary_defense_evidence.md)。専用計測adapter、関係学習・Core E/H/θは未接続 |
| [Luanti L10C shared Food learning](../experiment-contracts/LUANTI_L10C_shared_food_learning_contract.md) | finite shared-resource learning operational | 実Luanti5run・60共有Episode・360frameで取得競合と本人のM_B学習を接続。相手の保留による結果変化、片方採用canaryの反例を確認。[Evidence](../experiment-evidence/LUANTI_L10C_shared_food_learning_evidence.md)。他者理解・社会関係・自律再学習は保留 |
| [Luanti L10B multi-agent learning](../experiment-contracts/LUANTI_L10B_multi_agent_learning_contract.md) | finite A/B M_B-informed action operational | 同じ継続Worldで個体別学習・切替・身体権限を分離。3run・72 Episode、逆対応と片方だけの採用対照。[Evidence](../experiment-evidence/LUANTI_L10B_multi_agent_learning_evidence.md)。共有資源・社会学習は保留 |
| [Luanti L10 sensory learning action](../experiment-contracts/LUANTI_L10_sensory_learning_action_contract.md) | finite M_B-informed action operational | 実感覚frame→経験→独立検査→T1→M_B予測→実Food試行／保留。3run・36Episodeの対照。[Evidence](../experiment-evidence/LUANTI_L10_sensory_learning_action_evidence.md)。単一個体、明示review・切替、OBS-9常設統合は保留 |
| [SOC-5 Failure Response Candidate Expansion contract](../experiment-contracts/SOC_5_failure_response_candidate_expansion_contract.md) | finite post-failure candidate expansion operational | 実solo carry failureからretry / reposition / known_tool / seek_agent / wait / abandonをshadow展開。専用8試験PASS。[Evidence](../experiment-evidence/SOC_5_failure_response_candidate_expansion_evidence.md)。選択・HELP/CALL・social relation・tool executionは未接続 |
| [SOC-4 Contextual Carry Prediction contract](../experiment-contracts/SOC_4_contextual_carry_prediction_contract.md) | finite two-condition prediction operational | 形成4・検査4・予測確認4の実Godot Episode。身体区分×足場からcarry成立/不成立を作用前予測。18試験PASS。[Evidence](../experiment-evidence/SOC_4_contextual_carry_prediction_evidence.md)。原因同定・予測による行動変更・NERV/T1は未接続 |
| [SOC-3 Selection-Guided Rescue contract](../experiment-contracts/SOC_3_selection_guided_rescue_contract.md) | finite selection-guided action operational | 同じ過去3件から厳格側solo失敗→deferred、許容側joint→delivery、C参加不能対照を実Godotで確認。21試験PASS。[Evidence](../experiment-evidence/SOC_3_selection_guided_rescue_evidence.md)。目標未達を保持、NERV/T1未接続 |
| [SOC-2 Rescue Selection Tolerance contract](../experiment-contracts/SOC_2_rescue_selection_tolerance_contract.md) | finite offline selection operational | 実Godot共同成功2件・失敗1件を固定許容0/1・1/3で再生しREJECT/RETAINの差。20試験PASS。[Evidence](../experiment-evidence/SOC_2_rescue_selection_tolerance_evidence.md)。純粋評価を維持、行動接続はSOC-3。NERV/T1未接続 |
| [SOC-1 Repeated Heavy Rescue contract](../experiment-contracts/SOC_1_repeated_heavy_rescue_contract.md) | three-episode retention control operational | 保持あり/なし各3実Godot Episode、初手と試行数の差。[Evidence](../experiment-evidence/SOC_1_repeated_heavy_rescue_evidence.md)。固定選択規則、援助要請・社会relation/T1は未接続 |
| [SOC-0 Heavy Rescue contract](../experiment-contracts/SOC_0_heavy_rescue_contract.md) | opt-in Godot World / bounded Experience operational | 単独実失敗→能力合成による共同搬送→既存Recovery。[Evidence](../experiment-evidence/SOC_0_heavy_rescue_evidence.md)。社会学習・援助要請は未接続 |
| [NERV-4D Selection Tolerance contract](../experiment-contracts/NERV_4D_selection_tolerance_contract.md) | design-only / acceptance not run | 固定個体条件0/1・1/3による許容不一致率。基準検査と反例を維持し、比較不能はDEFER |
| [NERV-4C Neural T1 Selection contract](../experiment-contracts/NERV_4C_neural_T1_selection_contract.md) | explicit finite selection operational | 15試験PASS。Food acquisitionの未使用経験検査とretain/reject/defer。[Evidence](../experiment-evidence/NERV_4C_neural_T1_selection_evidence.md)。T1-B記録で停止、実モデル対応・再構成は保留 |
| [NERV-4B Neural T1 Boundary contract](../experiment-contracts/NERV_4B_neural_T1_boundary_contract.md) | explicit T1-A intake operational | 12試験PASS。raw/neural根拠のrelation別材料と明示受付。[Evidence](../experiment-evidence/NERV_4B_neural_T1_boundary_evidence.md)。UNINSPECTEDで停止、選別・再構成は保留 |
| [NERV-4A Neural Candidate contract](../experiment-contracts/NERV_4A_neural_candidate_contract.md) | pure finite candidate operational | 16試験PASS。3〜6経験の共通関係・抑制/zero診断・神経出典付きCandidate。[Evidence](../experiment-evidence/NERV_4A_neural_candidate_evidence.md)。T1・行動接続は保留 |
| [NERV-3 Neural Bias Admission contract](../experiment-contracts/NERV_3_neural_bias_admission_contract.md) | opt-in admission / Sleep input operational | 18試験PASS、atomic受付・冪等再送・専用Bias保存。[Evidence](../experiment-evidence/NERV_3_neural_bias_admission_evidence.md)。NERV-3自体はCandidate・T1・行動へ自動接続しない |
| [NERV-1/2 Neural Gradient contract](../experiment-contracts/NERV_1_2_neural_gradient_projection_contract.md) | pure replay / shadow preview operational | 二軸の有限作用表・15試験PASS。[Evidence](../experiment-evidence/NERV_1_2_neural_gradient_projection_evidence.md)。予測誤差・本番Bias・行動接続は未実装 |
| [神経](RDL_GameAI_神経パラメーター設計図.md) | current design / status unclear | 操作的ラベル・DNA μ/σ・動的状態・派生感度。design-only |
| [Neural Individuality / Exploration Future Roadmap](RDL_GameAI_Neural_Individuality_Exploration_Future_Roadmap.md) | NERV-0 future roadmap / contract only | 少数の神経感度差から個体差・探索性を創発させる将来順序。NERV-1/2の純粋再生・shadow previewを検証済み。NERV-3のopt-in保存とSleep入力も検証済み。NERV-4Aの純粋な有限Candidateも検証済み。T1以降は保留、既定経路は非変更 |
| [睡眠](RDL_GameAI_睡眠システム設計.md) | minimal life action + S4 shadow operational | bounded安全場所でのSleep回復と、明示cycleによるS1-S3 shadow consolidation縦断を実装。行動・canonical権限なし |
| [Concept](RDL_GameAI_かわいい生き物が必死に生きる_コンセプト.md) | current design | 体験の核。schema・Phaseの正本ではない |
| [生活機能順](RDL_GameAI_実装手順予定.md) | current plan / navigation incomplete | 生活Phaseと横断系、canonical成熟度の分離 |
| [コード抽象度・道具的関数階層](RDL_GameAI_コード抽象度・道具的関数階層_案.md) | current architecture draft v0.1 | I0 PrimitiveからI6 Adapterまでのコード責務、依存方向、pure function境界。Core Tier・NPC Layer・Feature Phaseとは別軸 |
| [Base–Food循環完成計画](RDL_GameAI_Codex_BaseFood循環完成計画.md) | completed reference plan v0.3 | 神の像の粗いcueからNPC自身の予測・Goal・Trajectory・経験・自律化へ進むBase–Food参照loop |
| [Base–Food assisted contract](../experiment-contracts/BASE_FOOD_assisted_loop_contract.md) | reference baseline complete | Phase 1-8、interrupt三系統、Novelty復帰、両端preset比較まで。Evidence固定済み |
| [Base–Food completion evidence](../experiment-evidence/BASE_FOOD_reference_loop_evidence.md) | current evidence | 実Godot/HTTP 111 tests、Stage 1-4、FoodNeed shadow維持判断、Rest開始境界 |
| [ρ活用指南](RDL_GameAI_ρ活用指南.md) | operational reference / further expansion deferred | domain別Observation Adapterの利用基準、禁止する近道、v0.x停止境界 |
| [ρ v0.x Evidence](../experiment-evidence/RHO_v0_reference_evidence.md) | closed operational reference | Food非介入、Rest横断再利用、候補記述→固定selector→target差、再開条件 |
| [ρ observation contract](../experiment-contracts/RHO_observation_resolution_contract.md) | operational reference | LOW/MID/HIGH、NPC/domain別選択、packet sidecar、exact値非漏洩、default/canonical非介入 |
| [ρ Rest observation contract](../experiment-contracts/RHO_rest_observation_contract.md) | minimal diagnostic projection operational | Rest LOW/MID/HIGH、有限trend、可視休息文脈、RestNeed・sleep行動・consolidation非介入 |
| [Minimal Rest loop contract](../experiment-contracts/REST_minimal_loop_contract.md) | opt-in isolated loop operational | Godot所有RestNeed、bounded rest point、approach、short rest、回復。Sleepは別契約、Consolidation未実装 |
| [Minimal Sleep life-action contract](../experiment-contracts/SLEEP_life_action_contract.md) | opt-in bounded action operational | RestNeed + 明示window + safe place、Sleep回復。World Time / Consolidation未実装 |
| [Minimal ActiveEnergy loop contract](../experiment-contracts/ACTIVE_ENERGY_minimal_loop_contract.md) | opt-in body loop operational | 実移動で消費、short restで小回復、Sleepで大回復。EnergyReserve・行動権限は未実装 |
| [Minimal EnergyReserve loop contract](../experiment-contracts/ENERGY_RESERVE_minimal_loop_contract.md) | opt-in body reserve operational | movement・short restでは不変、Sleepで有限回復。移送・代謝・行動権限は未実装 |
| [ActiveEnergyCapacity contract](../experiment-contracts/ACTIVE_ENERGY_CAPACITY_contract.md) | opt-in finite body constraint operational | 個体別有限上限、即時clamp、回復上限、不正更新atomic rejection。行動権限なし |
| [Phase 3 Energy Evidence](../experiment-evidence/ENERGY_phase3_reference_evidence.md) | closed operational reference | ActiveEnergy・EnergyReserve・Capacityの実Godot結果、分離境界、再開条件を固定 |
| [Minimal Safety flee contract](../experiment-contracts/SAFETY_minimal_flee_contract.md) | opt-in bounded safe-target trajectory operational | static danger zone、固定safe target、圏外後も継続、Plaza到達で完了。Threat・負傷は未実装 |
| [Safety Target Selection contract](../experiment-contracts/SAFETY_target_selection_contract.md) | finite multi-candidate selection operational | safe優先、同安全度で有限距離比較、一度だけ選択。Trajectory・World truth責務を分離 |
| [Safety Danger Selection contract](../experiment-contracts/SAFETY_danger_selection_contract.md) | finite dominant-danger selection operational | high/medium/low比較、同severity時ID順。safe target・行動・負傷の権限なし |
| [Safety Moving Threat contract](../experiment-contracts/SAFETY_moving_threat_contract.md) | opt-in moving fixture operational | Godot所有位置を有限更新し、bounded exposureから同じ固定safe targetへ逃走。predator・追跡予測・負傷ではない |
| [Workbench Visualization contract](../experiment-contracts/WORKBENCH_visualization_contract.md) | V1-V3 debug projection operational | Entity図形、観測円、固定target線、danger領域、moving threat。表示はWorld・decisionへ非介入、Inspector V4は保留 |
| [Base-Food Result Causality contract](../experiment-contracts/BASE_FOOD_result_causality_contract.md) | continuous-life Phase A operational | exact replay副作用なし。successを同agentの登録済みBase deposit decision・cue・goalへ拘束 |
| [Base-Food Three-Cycle Autonomy contract](../experiment-contracts/BASE_FOOD_three_cycle_autonomy_contract.md) | continuous-life Phase C operational | 同一World/Runtime/NPCで実deposit成功2周、cueなし自律3周。事前success投入なし |
| [Multi-Agent Simulation Loop contract](../experiment-contracts/MULTI_AGENT_simulation_loop_contract.md) | continuous-life Phase D operational | selected inspectorと実行対象を分離。A/B逐次observe/decide/resolve、生活modeではmock wandering停止 |
| [Food-Safety Continuous-Life contract](../experiment-contracts/FOOD_SAFETY_continuous_life_contract.md) | continuous-life Phase E operational | Food保持帰還中に危険、Food保留、Safety完了、現関係再検査、resume/deposit。一般Need arbitrationではない |
| [Continuous Life Reference Evidence](../experiment-evidence/CONTINUOUS_LIFE_reference_evidence.md) | continuous-life Phase F operational | 別Shelter退避を含む成功、通常成功、cueなし自律完走を同一NPC/Runtime/Worldで固定。優先縦断はPhase G CI対象 |
| [Food-Rest Continuous-Life contract](../experiment-contracts/FOOD_REST_continuous_life_contract.md) | first finite integration slice operational | Food保持中の高RestNeed、Food保留、別Rest Hutでshort rest、現在packet再評価、Plaza帰還/deposit。一般Need arbitrationではない |
| [Safety Failure / Incapacitation contract](../experiment-contracts/SAFETY_incapacitation_contract.md) | Phase 5A finite failure slice operational | failed flee 3回、Godot-owned severe injury / incapacitated、bounded body snapshotによるaction拘束。Rescue / Recoveryは未実装 |
| [Rescue Bounded Discovery contract](../experiment-contracts/RESCUE_bounded_discovery_contract.md) | Phase 5B finite observation slice operational | 範囲内の別NPCへincapacitated conditionだけを投影。Rescue Goal / delivery / recoveryは未実装 |
| [Rescue Goal / Trajectory contract](../experiment-contracts/RESCUE_goal_trajectory_contract.md) | Phase 5C finite approach slice operational | target固定、approach、READY_TO_RESCUEまで。carry / delivery / recoveryは未実装 |
| [Rescue Safe-Place Delivery contract](../experiment-contracts/RESCUE_safe_delivery_contract.md) | Phase 5D finite delivery slice operational | attachment、carried movement、fixed safe target、delivery provenance、COMPLETEまで。recoveryは未実装 |
| [Rescue Staged Recovery contract](../experiment-contracts/RESCUE_staged_recovery_contract.md) | Phase 5E finite recovery slice operational | safe-place限定の4段階BodyState更新。旧Safety trajectoryをreleaseし、現在関係を再評価 |
| [Multi-Agent Rescue reference evidence](../experiment-evidence/RESCUE_multi_agent_reference_evidence.md) | Phase 5F reference vertical operational | B行動不能→A発見→一度だけ救助→搬送→段階回復。recovering conditionは再救助対象外 |
| [Sleep / Fast-Deep Experience Loop実装計画](RDL_GameAI_Sleep_FastDeep循環実装計画.md) | completed foundation plan v0.1 | S1-S4、F1、F2完了。day 1 ExperienceからSleep candidate、day 2再発見まで成立。C1同期済み、次はC2 |
| [Runtime / p5 / Godot実装ロードマップ](RDL_GameAI_Runtime_p5_Godot_実装ロードマップ.md) | active cross-surface roadmap v0.1 | Runtimeを意味論、p5をread-only観測、Godotを統合試験へ固定。F1/F2、Core同期、T1、Dynamic M_B、Godot再統合の順序と停止条件 |
| [Luanti Integration Roadmap](RDL_GameAI_Luanti_Integration_World_Backend_Transition_Roadmap.md) | active infrastructure roadmap | L0-L9、RW1-RW2、観測v1完了。Luantiを主World統合面として保持。L10/L10Bで有限M_B-informed Food行動を単独・A/Bで実装。一般Goal/Trajectoryは保留 |
| [Observation System Integration Plan](RDL_GameAI_Observation_System_Integration_Plan.md) | implemented OBS reference roadmap v0.2 | OBS-0〜6完了。個体別profile、隔離store、近景、有限遠景、最小聴覚、動的受信窓、p5表示、RW2統合回帰まで固定。感覚融合・行動接続・嗅覚は保留 |
| [OBS Common Boundary contract](../experiment-contracts/OBS_common_boundary_contract.md) | OBS-0/1 operational reference | extensionをRuntime入口でlegacy packetから分離。不正extension時もlegacy処理を継続し、run/epoch照合・sequence/time逆行拒否・有限store・GET-only snapshotへ隔離。既存意味論・action権限なし |
| [OBS Local Profile Compatibility contract](../experiment-contracts/OBS_local_profile_compatibility_contract.md) | OBS-2 operational reference | 既定radius 12でRW2互換、同距離10をradius 12/8で個体別観測差。reach・行動則・canonical権限は不変 |
| [OBS Distant Observation contract](../experiment-contracts/OBS_distant_observation_contract.md) | OBS-3 operational reference | observer-local方向区間と粗い見え方だけを有限取得。実voxel遮蔽、向き変更、未ロード非透明、exact distance/座標/World ID非漏洩を固定。行動非介入 |
| [OBS Audition Observation contract](../experiment-contracts/OBS_audition_observation_contract.md) | OBS-4 operational reference | direct band energy、壁減衰、同一cell混合、個体gain差、短期buffer overflowのPARTIAL記録を実Luantiで固定。音源同定・意味・action権限なし |
| [OBS Audition Receive Window contract](../experiment-contracts/OBS_audition_receive_window_contract.md) | OBS-4B/4C operational supplement | emit時受信、半開window、姿勢保持、遅延配送に加え、window跨ぎ分割、close冪等、late拒否、検出上限のPARTIAL記録を固定 |
| [OBS p5 Sensory Inspection contract](../experiment-contracts/OBS_p5_sensory_inspection_contract.md) | OBS-5 operational reference | agent別・channel別の最新frameを独立時刻、姿勢参照、coverage、欠落状態付きでGET-only表示。時刻同期・意味推定・action権限なし |
| [OBS Integrated Life Regression contract](../experiment-contracts/OBS_integrated_life_regression_contract.md) | OBS-6/6C/6D/6E operational reference | RW2生活とA/B別local/distant/auditionを同一World/Runtimeで併走。共通kernel、一度だけのWorld初期化、tick別window確定、4frame配送、明示ack後除去、拒否・transport失敗時保持、壁・対象消失、有限生活互換を固定。action列同一性は未主張 |
| [感覚観測の解釈・利用への接続計画](RDL_GameAI_Sensory_Interpretation_Use_Plan.md) | OBS-7A diagnostic / OBS-7B candidates operational; OBS-8 finite fixture operational | OBS-6Eを有限観測基盤として固定。比較適格性・姿勢対応不足・出典・予算・受入試験を定義。有限候補生成・専用視覚Probeは検証済み、RW2自律起動は未実装 |
| [OBS-7A Comparison Eligibility contract](../experiment-contracts/OBS_7A_comparison_eligibility_contract.md) | pure diagnostic operational | 取得時間・姿勢・profile・coverageの比較適格性。14試験と実Luanti由来replay。照合・行動・canonical権限なし |
| [OBS-7B Auditory Pattern Candidates contract](../experiment-contracts/OBS_7B_auditory_pattern_candidates_contract.md) | pure candidates / real Luanti replay operational | 隣接聴覚窓の限定目的、同一取得姿勢、粗い方向・band候補、完全性と候補数の分離、専用実Luantiの四状態と18試験。結果は[Evidence](../experiment-evidence/OBS_7B_auditory_pattern_candidates_evidence.md) |
| [OBS-8 Visual Reacquisition contract](../experiment-contracts/OBS_8_visual_reacquisition_contract.md) | finite Luanti probe / pure evaluation operational | 同一視覚チャンネル、1回の水平回転、通常周期の再取得。実測姿勢対応・操作再送を検証。[Evidence](../experiment-evidence/OBS_8_visual_reacquisition_evidence.md)。RW2自律起動は未実装 |
| [OBS-8B Continuous World Probe contract](../experiment-contracts/OBS_8B_continuous_world_probe_contract.md) | continuous-world fixture operational | 実Luanti 6ケース、生活優先・遅延応答・配送ack分離。[Evidence](../experiment-evidence/OBS_8B_continuous_world_probe_evidence.md)。自律起動は未実装 |
| [OBS-9 Observation v1 Completion contract](../experiment-contracts/OBS_9_observation_v1_completion_contract.md) | observation v1 COMPLETE | 全感覚生活＋Probeの実Luanti8run・864frame、受入10条件PASS。[Evidence](../experiment-evidence/OBS_9_observation_v1_completion_evidence.md)。観測能力追加を止め後段研究へ |
| [Luanti L0-L2 Bridge contract](../experiment-contracts/LUANTI_L0_L2_bridge_contract.md) | L0-L2 operational reference | Luanti 5.17実機でfinite observation→既存Runtime→approach/pickup→World consequence→next observationを固定 |
| [Luanti L3 Ordinary Food contract](../experiment-contracts/LUANTI_L3_ordinary_food_contract.md) | L3 operational reference | 既存BaseFoodLifePolicyでLuanti approach→pickup→Base帰還→deposit→causal result admissionを固定。exact stock非漏洩 |
| [Luanti L4 Risky Tasty Food contract](../experiment-contracts/LUANTI_L4_risky_tasty_food_contract.md) | L4 operational World reference | source付き発話と有限territory relationを観測し、Luanti-owned warning→chase→attack→medium injury→forced retreatを固定。学習・danger belief非導入 |
| [Luanti L5 Outcome Learning contract](../experiment-contracts/LUANTI_L5_outcome_learning_contract.md) | L5 operational local-learning reference | 実Luanti attack fact→Territory Experience→Outcome Gradient→3 Local Biasを固定。action・canonical非介入 |
| [Luanti L6 Sleep / Deep Candidate contract](../experiment-contracts/LUANTI_L6_sleep_deep_candidate_contract.md) | L6 operational shadow-learning reference | 3実outcome→Local Bias Profile→Deep Similarity→support-3 shadow Candidateを固定。自動昇格なし |
| [Luanti L7 Dynamic M_B Cycle contract](../experiment-contracts/LUANTI_L7_dynamic_mb_cycle_contract.md) | L7 operational dynamic-model reference | Luanti候補と独立canonical ruptureをT1-Aで合流し、明示選別→inactive M_B'→cutover→fresh REENTEREDを固定。action authorityなし |
| [Luanti L8 Multi-Agent Separation contract](../experiment-contracts/LUANTI_L8_multi_agent_separation_contract.md) | L8 Runtime/adapter separation reference | agent/Sleep/candidate/assessmentを明示参照し、A/BのExperience・candidate・model・archive・M_delta非混線を固定。実World同時生活は未主張 |
| [Luanti L9 p5 Read-Only Trace contract](../experiment-contracts/LUANTI_L9_p5_read_only_trace_contract.md) | L9 operational observation reference | agent別Experience→Bias→Sleep→Candidate→T1→modelをGET-only表示。欠落段階・未公開World位置を補完しない |
| [Luanti RW1 Multi-Agent World contract](../experiment-contracts/LUANTI_RW1_multi_agent_world_contract.md) | RW1 operational rich-World reference | 実Luanti同一WorldでA/Bが相互をbounded観測し、別Foodへ独立approach/pickup。social意味・learning・M_B actionなし |
| [Luanti RW2 Multi-Agent Food Life contract](../experiment-contracts/LUANTI_RW2_multi_agent_food_life_contract.md) | RW2 operational rich-World reference | 専用Food/BaseでA/Bが独立pickup、return、deposit、causal resultまで完了。共有資源・Sleep・M_B actionなし |
| [Core 3270982 Authority Sync contract](../experiment-contracts/CORE_3270982_authority_sync_contract.md) | C1 semantic synchronization complete | SILN・履歴、xi、dynamic theta_eff、H、M_delta、T1のGameAI authority境界。Runtime権限追加なし |
| [Canonical Review Path Projection contract](../experiment-contracts/CANONICAL_review_path_projection_contract.md) | C2 operational diagnostic projection | assessment IDごとにRIB_B/F/RIB_B'/F'/E/review/Hを追跡。candidate系を除外し、p5 GET-only表示 |
| [Canonical Theta Effective contract](../experiment-contracts/CANONICAL_theta_effective_contract.md) | C3 operational diagnostic evaluation | reviewed Hと独立provenanceのtheta_effを比較。M_delta遷移・T1・action authorityなし |
| [Canonical M_delta Transition contract](../experiment-contracts/CANONICAL_M_delta_transition_contract.md) | C4 operational phase transition | explicit review時だけnormal/M_deltaを遷移。T1・M_B'・re-entry・action authorityなし |
| [C4後 Multi-Agent / Territory Beast検証計画](RDL_GameAI_C4後_Multi-Agent_Territory_Beast検証計画.md) | Temporary validation complete | R1-R7完了。3/5/10 agents、Territory Beast、combined Experience、C1-C4回帰を固定 |
| [Territory Beast World contract](../experiment-contracts/TERRITORY_BEAST_world_contract.md) | R4-R5 operational fixture | danger labelなしのoutside/warning/chase/attack事実経路。canonical非介入 |
| [Territory Beast Experience contract](../experiment-contracts/TERRITORY_BEAST_experience_contract.md) | R6 operational local Experience | direct/observer provenanceを分離。candidate・H・theta・M_deltaへの自動接続なし |
| [T1 Material Expansion contract](../experiment-contracts/T1_material_expansion_contract.md) | T1-A operational | active M_deltaからcanonical/local材料をUNINSPECTEDで凍結。選別・再構成なし |
| [T1 Material Selection contract](../experiment-contracts/T1_material_selection_contract.md) | T1-B operational | 全材料をRETAIN/REJECT/DEFERへ明示選別。RETAINは採用ではなく再構成なし |
| [T1 Reconstruction contract](../experiment-contracts/T1_reconstruction_contract.md) | T1-C operational | retained parent/candidateからinactive M_B'を新規生成。cutover・re-entry・action authorityなし |
| [Dynamic M_B Inactive Cycle contract](../experiment-contracts/DYNAMIC_MB_inactive_cycle_contract.md) | DMB-A operational evidence | Experience/candidateとcanonical ruptureをT1-Aでのみ合流しinactive M_B'まで追跡 |
| [Dynamic M_B Cutover / Re-entry contract](../experiment-contracts/DYNAMIC_MB_cutover_reentry_contract.md) | DMB-B operational | parent archive、M_B' activation、fresh comparison window、M_delta REENTERED。game action authorityなし |
| [Dynamic M_B Multi-Agent Regression contract](../experiment-contracts/DYNAMIC_MB_multi_agent_regression_contract.md) | DMB-C complete | 2個体のcandidate/model/archive/M_delta/fresh windowを独立検証。local action不変 |
| [G1 Godot Dynamic M_B Reintegration contract](../experiment-contracts/G1_Godot_dynamic_mb_reintegration_contract.md) | G1 operational | Godot所有の身体・空間・実行動からDMB cutover、REENTERED、fresh比較までを再統合。local action不変 |
| [G2-A Long-Life Dynamic M_B contract](../experiment-contracts/G2A_long_life_dynamic_mb_contract.md) | G2-A operational | 同一Godot Worldでday 1 Food/Safety、Sleep、DMB cutover、day 2 cueなし自律まで接続。一般arbitrationなし |
| [G2-B Multi-Agent Long-Life contract](../experiment-contracts/G2B_multi_agent_long_life_contract.md) | G2-B operational | 同一World/RuntimeでA/Bが別candidate・model・archive・M_delta・habitを保ち、翌日のcueなし自律まで完走 |
| [Risky Tasty Food Reference contract](../experiment-contracts/RISKY_TASTY_FOOD_reference_contract.md) | RTF-1..4 operational reference | ordinary/tasty Food、source付き神像statement、既存Territory warning/chase/attack/injury、Food関係付きExperienceを分離維持 |
| [Outcome Gradient / Local Bias contract](../experiment-contracts/OUTCOME_GRADIENT_local_bias_contract.md) | OGB-1..5 operational reference | success/failure/mixedをrelation別gradientとagent-owned biasへ形成。相殺なし、Sleep材料のみ、canonical/action非介入 |
| [Local Bias Sleep Relation Profile contract](../experiment-contracts/LOCAL_BIAS_sleep_profile_contract.md) | OGB-6 operational reference | agent-owned Biasを専用Sleep Profileへ純粋変換。mixed/provenance保持、Similarity/Candidate/action非生成 |
| [Local Bias Deep Similarity contract](../experiment-contracts/LOCAL_BIAS_deep_similarity_contract.md) | OGB-7/8 operational reference | 同一agentの3〜6 Profileを比較しshadow candidateを最大1件形成。mixed/conflict/provenance保持、T1/M_B/action非昇格 |
| [Local Bias T1 Candidate Projection contract](../experiment-contracts/LOCAL_BIAS_t1_projection_contract.md) | OGB-9 operational reference | mixed candidateをrelation別T1-ready材料へ投影。明示T1-A投入後もUNINSPECTED、自動採用/action化なし |
| [Finite Sleep Experience Window contract](../experiment-contracts/SLEEP_experience_window_contract.md) | S1 operational reference | 同一NPC・同一sleep cycleのaccepted raw Experienceを最大6件で固定。不足状態とsource追跡を明示。Profile / candidate / canonical authorityは未実装 |
| [Sleep Relation Constraint Profile contract](../experiment-contracts/SLEEP_relation_profile_contract.md) | S2 operational reference | I1有限relation構築とI2 pure compiler。actor / target / context / action / outcomeをsource付きで派生し、candidate・canonical authorityへ非介入 |
| [Sleep Deep Similarity Shadow contract](../experiment-contracts/SLEEP_deep_similarity_shadow_contract.md) | S3 operational reference | I1 alignment、I2 pure Deep function、I3 immutable store。最大6 Profile / 15 pair、one cluster / candidate、coverage・conflict・unresolved非混同、非介入 |
| [Sleep Consolidation Vertical contract](../experiment-contracts/SLEEP_consolidation_vertical_contract.md) | S4 opt-in operational reference | cycle開始時に昼Experienceを固定し、実Sleep resultからS1-S3 shadow candidateへ接続。action / canonical非介入 |
| [Sleep Consolidation S4 Evidence](../experiment-evidence/SLEEP_consolidation_reference_evidence.md) | S4 real Godot/HTTP evidence | transit Experienceを固定window外へ保ち、3件の昼Experienceだけをcandidate sourceとして追跡 |
| [Activity Fast Retrieval contract](../experiment-contracts/FAST_activity_retrieval_contract.md) | F1 opt-in operational reference | source-aware L0 signature overlap、有限L1、top-3、raw/candidate分離、p5 read-only観測、action非介入 |
| [Fast / Deep One-Cycle Evidence](../experiment-evidence/FAST_DEEP_one_cycle_evidence.md) | F2 Runtime/HTTP evidence complete | day 1の3 Experienceから形成したcandidateをday 2 Fastで再発見。candidate ID、Sleep cycle、全source IDsを追跡 |
| [Rest Goal / Trajectory contract](../experiment-contracts/REST_trajectory_contract.md) | opt-in trajectory operational | 固定target、generic保留、同一target復帰、完了、構造的release。候補比較は独立policy、Need arbitration未実装 |
| [Rest Target Selection contract](../experiment-contracts/REST_target_selection_contract.md) | finite multi-candidate selection operational | safe優先、同安全度で有限距離band比較、一度だけ選択、ρ・Trajectory責務分離 |
| [ρ Rest Candidate Description contract](../experiment-contracts/RHO_rest_candidate_description_contract.md) | double-opt-in causal experiment operational | ρ→候補記述、固定selector→target、Trajectory固定。LOW/HIGH実Godot比較 |
| [FoodNeed M_B Admission計画](RDL_GameAI_FoodNeed_M_B_Admission実装計画.md) | PR 1-3 operational | opt-in acquisition、immutable relation、shadow F/F'/E、default-off loopback bridge。global sidecar接続は未実装 |
| [会話](RDL_GameAI_簡易会話からプレイヤー介入まで.md) | current design / phase ambiguous | intent・referent・DialogueTurn・語彙。Communication Stepは生活Phaseと別 |
| [Player](RDL_GameAI_暫定プレイヤー役割_しゃべる神の像.md) | current draft | 外部語彙・情報入力と有限な自動生活cue。直接操作・Truth権限なし |
| [設計手法](RDL_GameAI_設計手法.md) | partially stale | 設計規律・有限検証・semantic fallibility / structural integrity |
| [canonical roadmap](../../notes/experiment-roadmap.md) | partially stale | Maturityごとのimplemented slice / remaining boundary |
| [README](../../README.md) | duplicate / partially stale | 入口・実行案内。詳細は正本へ |
| [旧村設計](RDLどうぶつの森風村シミュレーター設計文書.md) | legacy / concept overlap | historical referenceとしてsource-mine対応表を保持 |

全文統合・削除対象はなし。地図・README・Layer計画内の重複詳細のみ正本へ委譲する。
旧村設計は既存参照と採掘元の対応表を残すため移動せず、現行Concept / Playerより優先しないと明示する。

## 今回の変更境界

### Rescue bounded discovery（2026-09-19）

- Phase 5B: 観測範囲内の別NPCだけが `condition = incapacitated` を受け取る有限観測slice。
- exact injury、movement capability、danger exposure履歴はobserver packetへ渡さない。
- global通知、Rescue Goal、搬送、回復、旧Safety trajectory処理はdeferred。
- 契約: `docs/experiment-contracts/RESCUE_bounded_discovery_contract.md`。

### M_B参加意味論（2026-09-17）

- Layer docs: current。5 Layerは `M_B` の外部状態系や5分割ではなく、関係の出所・更新速度・保持時間・provenanceを整理するViewへ改訂。
- Food contract: FoodNeedはsemantic `M_B` participantとしてintended。現行canonical count-sidecarへのadmissionはdeferred。
- Cross-layer contract: 現行runtimeのfrozen `M_B` をlocal変更が黙示mutationしないことの分離契約。Body / Neural / History由来relationの永久除外は主張しない。
- Runtime authority、graph mutation、θ / M_Δ / T1 cutoverは変更なし。

### Assisted-to-autonomous Base–Food方針（2026-09-18）

- 神の像はWorldの精密Food状態を粗い生活cueへ圧縮するが、NPCへaction commandを与えない。
- NPCはcueを有限観測として受け、自身のM_Bで解釈・短期予測し、Goal / Trajectory / Commitment / Phaseを形成する。
- 毎朝cue → Base–Food完遂 → 従う/無視の結果 → 経験hook → cueなしの自律起動まで検証済み。
- generic / Threat / Novelty割り込み、復帰、固定個体差、extreme tuning比較まで検証済み。
- FoodNeed shadow PR4はEvidence review後もshadow維持。次の再検討点は非Food生活loopの成立後。
- sharing / spoilage / individual IDs / hunting / social / multi-resource実装は今回含めない。

変更対象は `README.md`、`docs/design/`、`docs/experiment-contracts/`、`notes/experiment-roadmap.md` と層間分離テストの説明文。runtime / Godot挙動、Evidence、semantic referenceは変更しない。
DNA・動的神経状態・睡眠・会話・生活機能の詳細は設計候補であり、文書整合によって実装済みに昇格しない。

## 残す表記と未実装範囲

- Layer計画の改訂履歴にある旧Layer名は名称変更の記録として保持する。
- 既存Sensitivity契約の旧Layer名とExperience契約の「Next 2」は過去の有限sliceの参照表記として残す。今回は契約の再承認・内容変更を行わず、現行配置と成熟度は設計地図・canonical roadmapで示す。
- 動的神経モデル、会話、DNA、canonical game action authorityは未実装。Sleep S1-S4、finite theta_eff、M_Δ、T1-A-C、canonical evaluator cutover / re-entryは参照実装済み。

## 検証

- README、docs、notesのMarkdown 29件についてローカルリンクとコードフェンスを確認。エラーなし。
- Godot 4.7.2の実HTTP連携5件を含む既存70テスト成功、skipなし。
- runtime / godot / experimentsの追跡ファイルは差分なし。test変更は層間分離acceptanceの意味を明示するdocstringのみで、assertionと挙動は不変。
- 未解消競合なし、git diff --check成功。新規commit・pushは実施していない。


### Campaign history storage follow-up

Completed-night sharing preserves all 69,887 replay responses and six public states.
The six-agent live run reached day 30 but stopped on pending capacity; full World
export timed out. Long-run acceptance remains incomplete. See
[history-storage evidence](/docs/experiment-evidence/LUANTI_L15A_campaign_history_storage_evidence.md).


### 軽量Worldへの探索接続計画（2026-09-29）

[計画表](/docs/design/RDL_GameAI_Lightweight_World_Plan.md)を追加。DESIGN ONLY。
Python仮想World＋既存ReturnCampaign＋p5再生を段階実装する。
まず3個体・有限視覚・身体操作・増分ログを接続し、最大30日／3資源持帰りを観察する。
目標Hの接続はWorld差し替え後の別工程。canonical Sleepの統合済みとは扱わない。
Luanti長期負荷対策は保留し、節目の契約確認に残す。


### LW-1 軽量World接続（2026-09-29）

Pythonの有限2D Worldから既存ReturnCampaignへ直接接続。3個体・3日、各768観測を約2.37秒で実行。採取・持帰り・モデル形成は0件。
[契約](/docs/experiment-contracts/LW_1_planar_world.md) / [Evidence](/docs/experiment-evidence/LW_1_planar_world_evidence.md)。
p5再生は次工程、目標H・canonical Sleep接続は未実装。Luantiと同一物理・同一センサーとは扱わない。


### LW-2 記録再生

既存p5ワークベンチ配下にCanvas読取専用ビューを追加。全景／個体取得情報、時刻指定、速度変更、JSONL/gzip読込みに対応。
[検証記録](/docs/experiment-evidence/LW_2_replay_evidence.md)。Runtime・World判断は変更なし。


### LW-3 30日比較完了

M_B移動寄与disabled/enabledとも約30秒で30日完了。採取・持帰り・モデル形成0、全行動一致。
遠景partialに伴う取得不完了待機が多数で、学習効果の適用機会はなかった。
[Evidence](/docs/experiment-evidence/LW_3_paired_campaign_evidence.md)。Hは未接続、次は有限観測と判断条件の整理。


### LW 遠景角域化の限定比較

opt-in `--distant-mode patches`を追加。連続する同色・同距離帯だけを結合し、4件超過はpartialを維持。
30日disabledは完了、行動差0。有効条件はプロセス異常終了で未完了。
[Evidence](/docs/experiment-evidence/LW_3_distant_patches_evidence.md)。Runtime/Hは変更なし。


### 軽量World 疎配置

`--layout sparse`を追加し30日完走。取得不完了待機0、Cが食料を308観測・138単位移動、採取0。
資源配置は固定し物体/障害物のみ減らした。密配置は以前の完走ログとの比較。
[Evidence](/docs/experiment-evidence/LW_sparse_layout_evidence.md)。Runtime/Hは変更なし。


### LW 食料接近の場切替

`--approach-mode enabled`で、観測済み食料への接近時にsoft obstacle寄与を0.1倍。衝突・物理除外は維持。
30日完走、Cは食料0.843単位まで接近したがground partialでpickup前に待機。採取0。
[Evidence](/docs/experiment-evidence/LW_approach_field_evidence.md)。H/学習規則は変更なし。


### LW 時間を持つ採取

opt-in timed_harvestで距離1.25以内→0.5秒作業→完了時判定。30日完走、Cが12採取・1地点枯渇、帰還0。
学習の観測条件は維持しrecords/M_B0。[Evidence](/docs/experiment-evidence/LW_timed_harvest_evidence.md)。
作業中も取得を続け身体操作を抑制。新イベント形式のviewer対応は次工程。


### LW 時刻帰還の成立

opt-in skyline-subraysで塔のサンプリング隙間を軽減。採取後の探索継続・時刻帰還によりCが2回、24単位持帰り。
30日採取60、CのM_B形成あり。3回目持帰りは未達、学習効果への単独帰属なし。
[Evidence](/docs/experiment-evidence/LW_time_return_evidence.md)。H/帰還規則は変更なし。


### LW 無限資源比較

`--inexhaustible`で資源を減らさず実行。Cは同じ餌場で32/34/30採取、3日目の3回持帰りで終了。
移動距離36/30/28、M_B形成0のため学習による経路短縮とは扱わない。既存累計96上限は維持。
[Evidence](/docs/experiment-evidence/LW_inexhaustible_evidence.md)。

## 初期能力（2026-09-29）

[初期能力と経験学習の境界](RDL_GameAI_Initial_Capabilities.md): DESIGN ONLY。時刻・取得姿勢から生成する天体相当の粗い方位入力案。描画、方位adapter、記憶consumerは本更新では未実装。


2026-09-29: [初期方位感覚の有限実装](../experiment-evidence/LW_initial_orientation_evidence.md) — 昼夜共通30度幅の入力と既存再見回しの左右選択へopt-in接続。3日比較で旋回差、採取・帰還改善なし。上記DESIGN ONLYは導入前履歴。方向記憶・帰還利用・Luantiは未接続。


2026-09-29: [初期方位30日比較](../experiment-evidence/LW_initial_orientation_evidence.md) — seed20260930・3個体、あり／なし双方完走。Aの112見回し中28回が左、総移動は53/3/2で同じ、採取・配送0。B/Cの取得不完了待機は継続。改善未確認、runtime変更なし。


2026-09-29: [取得不足からの有限位置変更](../experiment-evidence/LW_incomplete_reposition_evidence.md) — opt-in実装。現在の身体観測と反復残存で方向選択、追加操作16/日。seed20260930の30日で採取0→48、配送0のまま。BでM_B形成。方向別許可と反復効果は未分離。40テストPASS、Luanti未接続。


2026-09-29: [局所帰還完了と候補拡張](../experiment-evidence/LW_local_return_evidence.md) — 有限opt-in実装。塔nearで止めず局所接近・実荷下ろし確認。帰還停滞でも位置変更。30日で48採取・48持帰り4便、Cは採取0だが帰還位置変更44操作。初回不成立も保存。48テストPASS、Luanti未接続。


2026-09-29: [全個体の資源共用](../experiment-contracts/LW_shared_resource_access.md) — 既存動作を契約・manifest・回帰で固定。所有／利用権なし、共通残量と取得競合は維持。採取規則変更なし。


2026-09-29: [入れ子の局所モデル選択](../experiment-evidence/LW_nested_local_models_evidence.md) — 有限opt-in。survey/approach/work/repositionごとに問い・結果・Hを保持し、上位Hと代替Hから位置変更を提案。30日60採取・60配送8便、Cも1単位と後半毎日の並進。58テストPASS。canonical再構成・全既存M_Bの統一・Luantiは未接続。


2026-09-29: [局所モデル3seed比較](../experiment-evidence/LW_nested_seed_evidence.md) — 追加2run＋既存1run、各3個体30日。全270個体日に並進、終日並進0なし。採取・配送72/96/60。効率は判定対象外、World配置だけ変更。

### 2026-09-29 — 成功した採取方法の翌日再訪

FINITE IMPLEMENTED / opt-in。`runtime/food_revisit.py`、[契約](../experiment-evidence/LW_food_revisit_contract.md)、[Evidence](../experiment-evidence/LW_food_revisit_evidence.md)。日課のexploration枠内で成功目印への再訪を選択。記憶・Hは日越し保持し、有限試行不成立なら探索へ。単純Worldの再訪取得4試行、自然配置の再訪取得0。一般的な場所同定/経路記憶、canonical T1採用は未実装。

### 2026-09-29 — 双方向の経路候補

FINITE IMPLEMENTED / opt-in。`runtime/directional_routes.py`。[契約・Evidence](../experiment-evidence/LW_directional_routes.md)。実往復の方向別支持、未検証逆順候補、現在目標による優先切替。自然Worldで両目的の逆順選択を確認。粗い色系列による局所運用仮説でありcanonical T1/M_B採用や一般場所同定ではない。効率改善は未成立。

### 2026-09-29 — 角度関係による有限移動場

FINITE IMPLEMENTED / opt-in。[契約](../experiment-evidence/LW_relation_field_contract.md)、[Evidence](../experiment-evidence/LW_relation_field_evidence.md)。二つ以上の目印角度間隔、現在terrain、直接目標を共通の5方向候補で評価。経路owner保持と旋回後の一歩を有限接続。正確な位置復元・全判断機構の一般調停・canonical T1採用は未実装。軽量30日で移動継続は改善、配送量は減少。

### 2026-09-29 — 経路候補の相対重み

FINITE IMPLEMENTED（関係場opt-in内）。[契約・Evidence](../experiment-evidence/LW_route_weight.md)。成功支持と局所Hによる候補間相対寄与、H>=2でも翌日以降再候補化、当日失敗除外は維持。未使用減衰・忘却・経路効率学習は未実装。65テストと軽量5日受入、長期安定改善は未検証。

### 2026-09-29 — 動く危険物体と安全確保M_B

2026-10-03 有限実装・軽量World比較済み。[計画](RDL_GameAI_Moving_Hazard_Safety_Plan.md) / [契約](../experiment-contracts/LW_moving_hazard_safety_contract.md) / [Evidence](../experiment-evidence/LW_moving_hazard_safety_evidence.md)。S1/S2およびS3先行比較。既知危険による目的保留・退避/待機/再観測・限定解除、経路support/Hの割込み非誤帰属。7run、82 tests PASS。同期実行器限定、採取中キャンセル・非同期旧権限失効・S4は未実装/未実施。遮蔽で長期unresolvedが残り、常時退避・停滞解消は未達。

### 2026-09-29 — M_B強化の非線形化

DESIGN ONLY。[提供メモと実装照合](RDL_GameAI_MB_Reinforcement_Nonlinearity.md)。raw support/effective influence/E/H分離と更新前モデルによる比較を方針化。自然な逓減は未検証、log等は補助mapping候補。現行経路重み・支持上限・更新権限は変更しない。

### 2026-09-29 — 合成的感情

HYPOTHESIS / DESIGN ONLY。[M_B・評価機・Hの相互作用仮説](RDL_GameAI_Compositional_Emotion_Hypothesis.md)。同時に働く接近／回避、退避後に残る問い、目的別の解消を分離。実装・検証なし。危険対処初版の必須範囲は拡張しない。

### 2026-09-30 — 動的ρの具体化

DESIGN ONLY。[ρ解像度遷移設計](RDL_GameAI_ρ解像度遷移設計.md) §24–27に、食料接近、障害物の縁・隙間・足元、聴覚の方向／時間粒度、再解釈と新規取得の区別を追記。軽量化と見逃し・遷移コストを比較する案。行動phase切替をdynamic ρ実装済みとはしない。runtime変更なし。

### 2026-09-30 — 世界履歴

IDEA / DESIGN ONLY。[世界履歴](RDL_GameAI_World_History_Idea.md)。実移動による草地の踏み跡から道形成、多個体による利用、道以外の痕跡を整理。環境状態と個体記憶を分離。runtime・地面観測・移動負荷は未変更。

### 2026-10-03 — 固定縄張り反応物

FINITE IMPLEMENTED。[契約・Evidence](../experiment-evidence/LW_territorial_hazard.md)。World半径検知・接近・威嚇・帰巣、個体入力は有限視覚だけ。判断と身体操作を分離。軽量World3run、91 tests PASS。動物学習・縄張り学習・負傷・Luanti移植は未実装。

### 2026-10-03 — 有限採取場と縄張り

FINITE EXPERIMENT COMPLETE。[Evidence](../experiment-evidence/LW_finite_territory.md)。有限共有資源96単位、1地点の縄張り重複、5日×3条件。既存の有限stockを利用。総採取60、残36。enabledは配送56・携行4、A/C安全未解決。関連32 tests PASS。長期・複数seed・枯渇/縄張り関係の学習は未検証/未実装。

### 2026-10-03 — 警戒モード維持根拠の評価

FINITE IMPLEMENTED。[契約・Evidence](../experiment-evidence/LW_warning_mode_review.md)。本人観測から警戒の局所Hを評価し、閾値で暫定解除。complete/partialを区別。3run・99 tests PASS。内部方法ごとのH、Core接続、Luanti、複数seedは未実施。

### 2026-10-03 — 縄張り内採取場の増加

FINITE EXPERIMENT COMPLETE。[Evidence](../experiment-evidence/LW_territory_resource_density.md)。1→3地点、総量一定、危険なし/ありの2×2比較。4run・関連41 tests PASS。可視威嚇が続く状況で退避方法の予算切れが残る。内部方法Hによる再選択は今回未追加。

### 2026-10-23 — ρ選択による観測・思考・行動の共通化

DESIGN ONLY。[設計仮説](RDL_GameAI_Rho_SILN_Common_Selection.md)。RDL_Coreの原文をcommit 86a0d4f3b83c0d08cd8bd6eba0b1ea70a637bd33で確認。B・ρによる局所近似、規則性、相転移の認識を整理し、観測・思考・行動の候補選択を共通化する案を記録。Core定義とGameAI固有のH報酬・確率選択を区別。runtime変更なし。

### 2026-10-23 — LW固定ρ近似地図とポテンシャル

FINITE IMPLEMENTED。[導入レポート](../../experiments/julia_migration/lw_integrated/rho_map_report.md)。同一観測を粗・細の連結profileでまとめ、目的方向・身体状態・障害・道から局所コストを構築。既存確率選択後の有限方向補正として導入。比較用の既定値はoff。動的ρ選択、追加観測、思考への統合は未実装。

### 2026-10-23 — 狭い拠点の初回外出

FINITE IMPLEMENTED。[検証レポート](../../experiments/rock_gate/exit_opening_report.md)。観測された隙間候補と現在の視覚log priorを粗ρモードへ接続。同一地形・6seed・3体で、3,000tick以内の外出5/18→18/18。追加確認3seedも全員通過。帰還・地形の一般化は未解決/未検証。rho_openings=offで比較可能。

### 2026-10-25 — 拠点から食料へつながる分岐道

FINITE EXPERIMENT COMPLETE。[配置と比較](../../experiments/rock_gate/food_roads_report.md)。入口から3分岐、各終点に食料24、人工道寿命3650日。World配置のみ変更。同じ3食料地点で道あり/なしを1日比較し、両条件3体とも外出。道ありは左右から採取、中央未採取、帰還改善は確認できず。構造・保存則・入力比較127項目PASS。

### 2026-10-25 — 分岐道の3日継続

FINITE EXPERIMENT COMPLETE。[3日結果](../../experiments/rock_gate/food_roads_report.md)。道あり・同一seedで3日再実行、既存1日prefix完全一致。左5/中央3/右3を採取、Aのみ帰還1回、食料depositなし。全個体のreserveは約82、終了時は全員帰還未解決。構造・保存則69項目PASS。実行約225秒、コード変更なし。

### 2026-10-25 — 分岐道の30日試験

FINITE EXPERIMENT COMPLETE。[30日結果](../../experiments/rock_gate/food_roads_report.md)。同一配置・seed、3日prefix完全一致、計算は正常完走。Cは8日末、Bは10日末、Aは18日末にreserve 0、翌日以降終日休息。Aの帰還完了カウンタ6、搬入4、最終地上食料48/倉庫2。安定した補給・往復は未成立。構造・保存則204項目PASS、約26分45秒。判断コード変更なし。

### 2026-10-25 — Hによる観測目印候補の拡張

FINITE IMPLEMENTED / 3-DAY EXPERIMENT COMPLETE。[設計](LW_Observed_Cues.md)、[試験](../../experiments/rock_gate/general_cues_report.md)。色・輪郭・光・地面などの候補を共通化、Hで曖昧な候補まで拡張。不確実性は維持。既定off、同一分岐道でonを3日検証。B/C各1回帰還、Cが2個搬入、A未帰還。scan増加、安定往復と対象の再同定は未解決。計236項目PASS、約239秒。

### 2026-10-25 — Hに応じた目印候補の遅延生成

FINITE IMPLEMENTED / 3-DAY EXPERIMENT COMPLETE。[結果](../../experiments/rock_gate/general_cues_report.md)。低Hで追加カテゴリの生成を省略。同一初期条件から3日再実行、日別状態・イベントが前回と完全一致。生成の99.97%が高Hで省略機会は限定的。約256秒（前回239秒）、高速化は未確認。103項目PASS。思考の身体消費は未導入。

### 2026-10-25 — 最大30日・全員継続不能までの試験

FINITE EXPERIMENT COMPLETE。[結果](../../experiments/rock_gate/general_cues_report.md)。全員reserve 0＋終日休息を条件に12日末で正常終了。Aは10日末、B/Cは11日末にreserve 0。地上54・倉庫1残存、帰還完了A0/B1/C2。目印候補生成の99.987%が高H、長期学習による検討省略は確認できず。3日prefix一致、119項目PASS。約21分。死亡フラグは未実装。

### 2026-10-25 — 身体維持を上位MBにした目的切り替え

FINITE IMPLEMENTED。[設計と検証](LW_Body_Parent_Purpose.md)。body_purpose=onでfood/homeをenergy-maintenance配下に接続。空腹で帰還を保留して採食、回復後に帰還を再開。拠点で確認できる在庫は利用、安全・疲労制約を維持。夜間診断で消費3→5。追加21＋既存193＝214項目PASS。上位選択の学習と長期生存改善は未検証。

### 2026-10-25 — 設定経路のコード分離

STRUCTURAL REFACTOR。[配置](../../src/lw/configured_paths/README.md)。身体維持の固定切り替えと優先例外をconfigured_pathsへ移設し、configured_関数名で明示。CLI・保存結果は互換維持。600tick統合試験のON/OFF両方で結果全体が変更前と完全一致、身体維持21項目PASS。[照合記録](../../experiments/julia_migration/lw_integrated/evidence/configured_paths/parity.json)。他の既存固定処理の棚卸しは未完了。

### 2026-10-25 — 身体要求の設定経路ONで30日試験

FINITE EXPERIMENT COMPLETE。[結果](../../experiments/rock_gate/body_parent_report.md)。body_purpose以外の入力は前回と一致。前回12日末の全員停止に対し、今回は30日完走・全日末全員reserve>0。12日目消費23→42、30日末A92/B89/C69。倉庫搬入0。目印候補生成は約99.98%が高H。設定経路の効果であり自律学習の成功とは区別。204項目PASS、約56分。

### 2026-10-25 — 観測MB地図からの有限シミュレーション

FINITE PROTOTYPE。[設計](LW_MB_Map_Simulation.md)、[1日試験](../../experiments/rock_gate/mb_map_report.md)。実行と次観測から有向関係を記録し、H・身体条件で最大4段/64展開を実施。予測不一致で辺の評価を下げる。単体で2段経路を提案、実配置1日ではグラフ形成・探索のみで提案0。再認識・接続・上限の課題が残る。142項目PASS。長期改善・多階層ρ・思考の身体消費は未検証/未実装。

### 2026-10-25 — MB観測地図の容量を10倍へ

LIMIT UPDATE。ノード128→1,280、辺512→5,120。旧上限超過時の保持、新上限での削除と参照整合、統合動作を検査して33項目PASS。最大4段/64展開・鮮度1日相当は変更なし。新容量での長期試験は未実施。[設計](LW_MB_Map_Simulation.md)。

### 2026-10-25 — 容量10倍のMB地図で3日動作確認

FUNCTIONAL RUN COMPLETE。[試験](../../experiments/rock_gate/mb_map_report.md)。288–324ノード/781–1054辺、削除0。内部探索1199回、提案・選択0。保持と探索は稼働、実配置での予測照合は未発火。身体目的ONの旧30日試験の最初3日と行動・日別状態が完全一致。69項目PASSとグラフ整合監査。約257秒、ピークRSS約1.28GB。ρ階層化は今回未導入。
### 2026-10-25 — 目的H報酬による経験経路のまとまり

FINITE PROTOTYPE。[設計](LW_MB_Reward_Chunks.md)、[3日試験](../../experiments/rock_gate/mb_chunks_report.md)。予測の信頼度と目的H報酬を分離。成功した観測経路を保持し、反復成功で強化、途中地点から再利用候補化。単体で形成・強化・候補化を確認したが実配置3日では形成0、行動は前回と完全一致。169項目PASS、約259秒。形成条件の診断と実環境での効果検証は未完了。

### 2026-10-25 — 睡眠と覚醒のMB探索を共通化

FINITE PROTOTYPE。[設計](LW_MB_Shared_Sleep.md)、[3日試験](../../experiments/rock_gate/mb_sleep_report.md)。mb_sleep=onで同じ探索本体から睡眠仮説を生成し、覚醒時に再検証して候補化。旧睡眠の実行可否による優先度補正を置換。睡眠7回・112探索が稼働したが仮説/まとまり0、全員生存・帰還0。139項目PASSと追加監査、約252秒。実環境での再利用効果、成功痕跡再生、多階層ρは未確認/未実装。

### 2026-10-25 — 帰還経験とMB候補の断絶を診断

DIAGNOSIS COMPLETE WITH BOUNDED COVERAGE。[調査](../../experiments/rock_gate/mb_diagnosis_report.md)。最初の帰還を含む5日を観測専用フックで再現し、元10日試験の先頭5日と行動・日別状態が完全一致。地図有効観測9.49%、非空経路の消失2399回。C帰還時は入口直後に1色となり経路消失、H32→0でも観測対応なし。視点によるキー分裂と離れた場所の同一キー化も確認。標本の睡眠128/覚醒23要求は深さ・鮮度を外しても未接続。10日終端ではCのみ緩和により4→313起点が帰還目標へ接続。政策は変更せず、観測保持・場所表現の改修を優先候補とする。

### 2026-10-25 — 初日を強制見回しにした4日試験

FINITE CONFIGURED PATH。[設計](LW_Initial_Home_Observation.md)、[結果](../../experiments/rock_gate/home_observation_report.md)。初日を開始位置近傍の旋回・小移動に固定し、2日目から通常探索。初日入口通過0、全員翌日外出。初日末4〜6ノード/1辺に留まり、4日末まで候補・まとまり・帰還0。全員生存、Aは初日30→11まで低下後に回復。116項目PASSと追加監査。観察材料の追加試験であり、拠点構造の学習やρ階層化の完成ではない。

### 2026-10-25 — 不確実なMB対応付けと睡眠での整理

FINITE PROTOTYPE。[設計](LW_Probabilistic_MB_Recognition.md)、[3日動作確認](../../experiments/rock_gate/probabilistic_mb_report.md)。完全一致を共通特徴と経験支持による対応候補へ置換し、既存の確率行動選択で試す。実行失敗と認識/遷移不一致を分離。MB経路の鮮度期限を撤廃、容量整理を睡眠へ移動。1特徴観測も保持。実配置で134選択（睡眠11・まとまり121・詳細探索2）、まとまり5件。不一致3・unknown131・一致確認0で、精度向上や安定帰還は未証明。166項目PASS。構造全体の認識・多階層ρ・0特徴区間の追跡は残る。

### 2026-10-26 — 経路全体を共有のMB試行として実行

FINITE PROTOTYPE。[設計](LW_Whole_Route_MB.md)、[3日確認](../../experiments/rock_gate/whole_route_report.md)。チャンク・睡眠・詳細探索の経路ID/辺列/カーソル/親目的評価を共通化。中間辺の毎回検索をやめ、開始点から選択する。強制継続なし、身体要求等で中断可能。3日45試行、終端未解決8・目的達成0、全員reserve約90、再入場0。経路途中への継続は確認したが、有効な長距離経路学習は未確認。197項目PASSと追加監査。

### 2026-10-26 — Hで経路継続・再確認・変更を選ぶ

FINITE PROTOTYPE。[設計追記](LW_Whole_Route_MB.md)、[3日試験](../../experiments/rock_gate/h_route_report.md)。親Hで候補群の重みを変え、候補数による変更票の水増しを補正。観測不足は不確実な状態として保持し、見回して再対応。3日87試行、再確認110回、仮の再対応7回、目的達成0。終了時H32が77試行で、長い継続には至らず。全員reserve約90、再入場0。213項目PASSと追加監査。

### 2026-10-26 — 経路の見積もり残差を親Hに反映

FINITE PROTOTYPE。[設計](LW_Whole_Route_MB.md)、[3日試験](../../experiments/rock_gate/estimate_route_report.md)。開始時の固定操作数/消費見積もりと実績の差・矛盾を用い、見積内の途中経路ではHを加算しない。226評価中169回が見積内、H加算要求量51。全員生存、B再入場1、経路MB目的達成0。開始前に蓄積したHは残り、高Hでの変更が依然多い。393項目PASSと追加監査。

### 2026-10-26 — 親MBの経験から見積もって行動

FINITE PROTOTYPE。[設計](LW_Parent_MB_Estimation.md)、[3日試験](../../experiments/rock_gate/parent_mb_report.md)。food/home親の通常探索・接近・経路で固定見積もりと経験学習を導入。候補の予測コストと既存学習で行動を選び、子と親の残差は重複加算しない。26目的達成から予測更新、全員生存、再入場0・経路目的達成0。初期/学習見積もりと実環境の所要時間が大きく異なる例が残る。448項目PASSと追加監査。

### 2026-10-26 — 未達・中断を打切り観測として学習

FINITE PROTOTYPE。[設計更新](LW_Parent_MB_Estimation.md)、[実装と3日確認](../../experiments/rock_gate/censored_mb_report.md)。1試行1観測で未達の下限・消費を更新し、後の達成で置換。初期値の影響は経験数で低下。現試行の見積もりは固定。達成26件/未達3件保持、Aの5632操作未達から次回上限7040を計算（実際の次回達成ではない）。全員生存、再入場0、経路目的達成0。311項目PASSと追加監査。

### 2026-10-26 — 経路の局所修正と全体破棄を分離

FINITE PROTOTYPE。[設計](LW_Local_Route_Repair.md)、[3日確認](../../experiments/rock_gate/local_repair_report.md)。同目的の局所修正は経路と固定見積もりを保持。現在の辺の両端へ暫定再接続し、追加実績の見積もり残差から全体変更を選ぶ。局所修正1602回/再接続301回、全員生存、再入場0・経路目的達成0。330項目PASSと監査。帰還改善は未確認。

### 2026-10-26 — ρ・感度・経験更新の共通設計

DESIGN ONLY。[設計](RDL_GameAI_Rho_Sensitivity_Experience.md)。区別する粒度ρ、差への感度、経験上の変動幅、未吸収の圧Hを分離。目的に応じた関係認識と、経験によるMBの適用条件・分割・統合、個体差、計算コスト、連続応答の検証案を記録。runtime変更なし。進行中の局所修正版30日試験は本案の実装検証ではない。

### 2026-10-26 — 連続Hと残差別感度

FINITE PROTOTYPE。[実装](LW_Continuous_H_Sensitivity.md)。親・経路の残差から整数丸めを除去し、BasicLoopのHをFloat64化。遅延・停滞・消費・矛盾の固定感度を個体別に設定可能。親子の重複加算防止と固定見積もりを維持。感度自動学習・動的ρは未実装。

### 2026-10-26 — 固定個性値として感度を分ける3日試験

[試験](../../experiments/rock_gate/sensitivity_spread_report.md)。感度は学習させず、A=0.5/B=1.0/C=2.0に固定。全員3日完走、最終エネルギー約91、再入場0。Aは局所修正増・H破棄減。単一seed・共有環境のため因果や最適値は未確定。69項目と監査PASS。

### 2026-10-26 — 連続Hの数値ゼロ判定を修正

[修正・再試験](../../experiments/rock_gate/zero_residual_report.md)。0.0を見積もり内と判定せず方法Hを増やす統合分岐を修正。216項目と実配置69項目、親・経路監査PASS。同条件3日で全員reserve正、再入場0。修正前30日実行は中止し、結果を区別する。

### 2026-10-26 — 木・岩・草群落の色と大きさ

FINITE PROTOTYPE。[設計](World_Color_Size_Patches.md)、[試験](../../experiments/world_features/report.md)。木/岩の固定個体差、既存食料サイトを使う実の量差、2m小区画・最大8m群落区画の草の色/高さ/密度。生態系では草の採食・回復が遮蔽へ作用。専用31・草食21・捕食16項目PASS、兎30体3日と捕食者あり3日、LW1日完走。動的ρ、隠れ場所の学習、LW人間側への草遮蔽統合は未実装。opt-in。

### 2026-10-26 — 新世界特徴のLW接続試験

[3日結果](../../experiments/rock_gate/rich_connected_report.md)。固定感度・入口形状・道を維持し、色/背景寸法/食料量を変更。B再入場1、全員reserve約90。greenがMBへ入り、場面数は729〜960へ増加。ただし経路MB選択は全員0で、再利用改善は未確認。草遮蔽はこのLW試験に未接続。69項目と親・経路監査PASS。

### 2026-10-26 — 類似基準の経験更新

FINITE PROTOTYPE。[設計](LW_Learned_Similarity.md)、[3日結果](../../experiments/rock_gate/learned_similarity_report.md)。実行済みの同種操作と前後観測から距離帯/相対配置の重みを更新。教師は固定した次観測の照合で、実行不能/観測不足は除外。固定個性感度は独立。3156経験ペア更新、経路MB選択0、行動軌跡は前回と一致。324項目と監査PASS。色対応・サイズ・動的ρ・自動統合は未学習。
