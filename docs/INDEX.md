# 分野別文書索引

[リポジトリの入口](../README.md) · [文書の読み方](README.md) · [現在の方針](policy/CURRENT.md) · [機能と接続状況](FEATURE_STATUS.md)

設計・実装記録を話題から探すための索引。2026-12-06に基準 `7f0c8dc` から整理し、同日の時間見込み10日試験と、伝達失敗から聞き返し・教示までの調査記録を追記した。対象は `docs/design` のMarkdown文書。既存ファイルと履歴をそのまま保ち、本文の主題に沿って分類した。

この索引の掲載順や分類は、実装済み・通常LWへ接続済みという判定ではない。各文書には設計案、局所試作、通常接続、試験結果、監査、後続変更前の記録が混在する。`Local` や日付は記録の来歴を探す手掛かりであり、現時点の未接続を意味しない。現在の整理は[機能と接続状況](FEATURE_STATUS.md)、方針は[現在の方針](policy/CURRENT.md)から読み、文書内の追記・後続リンクと対象リビジョンを確認する。

## 話題別の最初の入口

各行は読む順序の目安。詳細な履歴は下の全件一覧から辿れる。

| 知りたいこと | 最初に読む文書 |
| --- | --- |
| プロジェクト全体の設計と到達点 | [基礎設計（2026-12-29）](design/RDL_GameAI_Lab_Foundations_20261229.md) / [進捗と証拠](design/RDL_GameAI_Lab_Foundations_20261229.md#progress) / [今後の課題](design/RDL_GameAI_Lab_Foundations_20261229.md#next) |
| LWの世界に現象を追加する | [LW構築の基本方針](design/RDL_Common_Relational_Policy.md#lw-observable-world) / [概念ネットワークへの接続](design/LW_Craft_Network_Plan_20261213.md#concept-additions) / [枝の自然乾燥を覚える局所試験](design/LW_Craft_Network_Plan_20261213.md#passive-branch) |
| 判断・H・ρの共通方針 | [現行の共通方針](policy/CURRENT.md) → [Hの選択作用](design/LW_Selection_H_Penalty_20261130.md) / [目的・H・ρ・境界](design/LW_H_Rho_Boundary_Local_Observer_20261122.md) / [合成勾配の監査](design/LW_Composite_Gradient_Audit_20261129.md) |
| 時間見込み・探索・移動 | [時間見込みの幅と局所比較](design/LW_Time_Forecast_Margin_20261205.md) / [見込み差の共通処理と移動接続](design/LW_Common_Forecast_Navigation10_20261123.md) / [食料目的から食料源・経路へ](design/LW_Food_Goal_First_20261124.md) |
| 身体・食生活 | [旧reserveから身体成分へ](design/LW_Human_Body_Without_Reserve_20261120.md) / [食品と身体の実効収支](design/LW_Food_Nutrition_Baseline_20261120.md) / [身体評価の接続](design/LW_Body_Appraisal_Integration_20261128.md) |
| 取引・援助・相手との関係 | [個体から見た他者との関係](design/LW_Social_Relationships.md) / [複合勾配による取引](design/LW_Compound_Trade_Gradient.md) / [援助応答の動機](design/LW_Aid_Response_Motivation_20261130.md) / [取引が止まる段階の監査](design/LW_Trade_Funnel_Audit_20261201.md) |
| 発話・言語・教える／習う | [交渉への学習語彙接続](design/LW_Negotiation_Learned_Language_20261205.md) / [教える・教わる研修の接続](design/LW_Teaching_Course_Runtime_20261205.md) / [「習う」親MB](design/LW_Learning_Parent_Day5_20261205.md) / [本人語彙の日記](design/LW_Symbol_Diary_Runtime_20261203.md) |
| 睡眠・休息・記憶 | [睡眠・覚醒のMB探索](design/LW_MB_Shared_Sleep.md) / [睡眠中の外界入力停止](design/LW_Sleep_External_Gate.md) / [語彙の忘却緩和](design/LW_Slower_Lexical_Forgetting_20261205.md) |
| 世界・生態系 | [季節島をLW本体にする計画](design/LW_Seasonal_Island_Integration_Plan_20261219.md) / [世界特徴](design/World_Color_Size_Patches.md) / [物品と移転](design/LW_Portable_Items.md) / [LWへの放牧接続](design/LW_Wildlife_Grazing.md) / [個人宅の世界側基盤](design/LW_Personal_Houses_20261126.md) |
| 性能・調査方法 | [速度調査の問題と再発防止](design/LW_Performance_Investigation_Lessons_20261104.md) / [記号処理と生活行動の費用分離](design/LW_Symbol_Performance_Audit_20261203.md) / [行動経路の重複監査](design/LW_Action_Path_Duplicate_Audit_20261126.md) |
| 固定設定・数値設定 | [設定経路・埋め込みMB・学習の区別](design/RDL_Configured_Paths.md) / [数値設定の配置と意味](design/LW_Parameter_Catalog.md) |
| 実装構造・外部連携 | [リポジトリ案内](REPOSITORY_GUIDE.md) / [Juliaの責務分割](JULIA_LAYERS.md) / [Julia移行の判定範囲](design/RDL_Julia_LW_Backend_Decision.md) / [外部連携ロードマップ](design/RDL_GameAI_Runtime_p5_Godot_実装ロードマップ.md) |
| 全体構想・将来案 | [村の世界観案](design/RDL_GameAI_Village_World_20261230.md) / [全体設計地図](design/RDL_GameAI_全体設計地図.md) / [コンセプト](design/RDL_GameAI_かわいい生き物が必死に生きる_コンセプト.md) / [考察と研究メモ](reflections/README.md) |

## 設計以外の資料へ進む

| 資料 | 役割と入口 |
| --- | --- |
| 実験条件と証拠 | [experiment-contracts](experiment-contracts/) は条件・判定方法、[experiment-evidence](experiment-evidence/) は結果・検証記録。対応する同名系列を対にして読む。 |
| 意味論 | [Core T0/T1参照](semantic-reference/RDL_Core_T0_T1_reference.md)。GameAIの局所設計とCoreの意味基準を区別する。 |
| 実装構造 | [リポジトリ案内](REPOSITORY_GUIDE.md)、[Juliaレイヤー](JULIA_LAYERS.md)、[構造整理計画と実施記録](JULIA_REFACTOR_PLAN.md)。 |
| 考察・由来 | [考察と研究メモ](reflections/README.md)、[素材棚卸し](source-inventory/)、[過去のREADME](history/README-before-julia-primary-20261016.md)。 |
| 方針の由来 | [現在の方針](policy/CURRENT.md)、[元文書との対応](policy/SOURCE_MAP.md)、[共通実装方針の詳細と追記](design/RDL_Common_Relational_Policy.md)。 |
| 検査の運用 | [CI運用](../test/ci/README.md)。基礎契約検査と機能別検査の区分・実行方法。 |

実験ディレクトリには条件、比較、保存結果、旧入口が併存する。READMEに書かれた「未接続」等も、その文書の対象時点と範囲で読む。

| 分野 | 実験資料の入口 |
| --- | --- |
| 季節島の人間LW | [4人の生活初日](../experiments/island_lw/README.md#life-391) / [範囲外への遠出と再訪](../experiments/island_lw/README.md#journey) / [同じ落果を人と鹿に配分](../experiments/island_lw/README.md#shared-acorns) / [東部の4人と鹿の相互観測](../experiments/island_lw/README.md#encounters) / [共通時計で391日目を再生](../experiments/island_lw/README.md#clock-391) / [390日末の観測範囲と391日目の比較](../experiments/island_lw/README.md#window-390) / [東部の川辺の居住区、地形と人間4体の初日](../experiments/island_lw/README.md#standalone) |
| 探索・帰還 | [岩囲い・狭い入口と後続比較](../experiments/rock_gate/README.md)、[30日帰還調査](../experiments/return_30d/README.md) |
| 身体・消化 | [三栄養素身体の局所実験](../experiments/body_macronutrients/README.md)、[味・満腹・消化](../experiments/digestion_taste/README.md)、[食料供給条件](../experiments/food_supply/README.md) |
| 社会関係・取引 | [有限備蓄での取引生活](../experiments/trade_living/README.md)、[社会関係の統合報告](../experiments/social_relationships/unified_report.md) |
| 言語・教示 | [簡易言語の実験群](../experiments/simple_language/README.md)。後続の通常接続は上の言語入口と[全件一覧](#language)から辿る。 |
| 世界・生態系 | [数値CPU・生態系の独立実験](../experiments/numeric_ecology/README.md)、[LW放牧の報告](../experiments/lw_wildlife/report.md)、[鹿6頭の同期・警戒声](../experiments/deer_herd/README.md)、[鹿60頭の歩行同期](../experiments/deer_herd/README.md#collective-walk)、[北海道型の島と四季の草分布](../experiments/deer_herd/README.md#seasons)、[気候と若草の360日](../experiments/deer_herd/README.md#island-greenup)、[移動する雨雲と若草の分布比較](../experiments/deer_herd/README.md#island-clouds)、[季節島の天候・若草と鹿24頭](../experiments/deer_herd/README.md#climate-herd)、[鹿を全6気候区に配置](../experiments/deer_herd/README.md#zone-feeding)、[鹿の餌場Hを東西北の両岸で比較](../experiments/deer_herd/README.md#regional-feeding)、[餌場H版の雪解けと生存](../experiments/deer_herd/README.md#feeding-search-thaw)、[餌場Hで探索を広げた鹿](../experiments/deer_herd/README.md#feeding-search-362)、[鹿の362日目の季節記憶とH](../experiments/deer_herd/README.md#memory-362)、[ドングリの寿命と翌春の鹿](../experiments/deer_herd/README.md#acorn-decay)、[物性版の鹿の越冬](../experiments/deer_herd/README.md#plant-year)、[植物の物性と鹿の消化](../experiments/deer_herd/README.md#plant-digestion)、[北部8頭の雪上採食とササ・若枝・樹皮](../experiments/deer_herd/README.md#winter-browse)、[季節と天候の揺らぎ・若草の3年比較](../experiments/deer_herd/README.md#weather-years)、[鹿の若草の味と追従](../experiments/deer_herd/README.md#greenup)、[鹿の誘導と場所記憶](../experiments/deer_herd/README.md#migration)、[鹿の残り香探索](../experiments/deer_herd/README.md#rut)、[匂いの時間変化](../experiments/deer_herd/README.md#rut-time)、[匂いの道の中点試験](../experiments/deer_herd/README.md#rut-middle)、[雄鹿の遭遇場所と再訪](../experiments/deer_herd/README.md#rut-visit)、[空振り後の探索範囲](../experiments/deer_herd/README.md#rut-visit-h)、[雄鹿と群れの3年間](../experiments/deer_herd/README.md#rut-years)、[雄3頭と複数群](../experiments/deer_herd/README.md#rut-patrol)、[鹿24頭を3河川の両岸から放す](../experiments/deer_herd/README.md#river-banks)、[鹿の妊娠と出生](../experiments/deer_herd/README.md#breeding)、[雄の成長と母への追従](../experiments/deer_herd/README.md#growth)、[季節食料](../experiments/seasonal_food/README.md) |
| 性能・移行・外部接続 | [階層化後の負荷比較](../experiments/hierarchy_benchmark/README.md)、[Julia移行](../experiments/julia_migration/README.md)、[Luanti→Julia通信](../experiments/luanti_julia_latency/README.md) |

## 設計文書の全件一覧

2026-12-30時点のMarkdown 301件を一件ずつ掲載する。複数分野にまたがる文書は主な話題の節に置き、関連する分野は節の説明から辿れるようにした。上の入口表には同じ文書を再掲している。図版3件は参照元の設計文書に付随する資産として扱う。

- [共通判断・H・ρ・関係学習](#decision)（28件）
- [見込み・探索・移動・感覚観測](#navigation)（40件）
- [身体・食事・消化・加工](#body)（30件）
- [取引・援助・社会関係](#trade)（62件）
- [発話・言語・教示・日記](#language)（49件）
- [睡眠・休息・記憶整理](#sleep)（16件）
- [世界・物品・生態系](#world)（20件）
- [性能・横断監査・検証運用](#audit)（14件）
- [設定経路・数値設定・初期条件](#config)（14件）
- [実装構造・外部連携・移行](#architecture)（15件）
- [全体構想・計画・整理履歴](#general)（13件）

<a id="decision"></a>

### 共通判断・H・ρ・関係学習

合成勾配、候補自身のH、予測差・報酬、認識と関係の強さを扱う。動物のHは[世界・生態系](#world)、援助判断への適用は[取引・援助](#trade)、時間見込みは[探索・移動](#navigation)も参照。

- [現在の目的との関係拘束が強い候補から点灯する共通設計](design/LW_Goal_Activation.md)
- [達成証拠と予測差による報酬（2026-10-26）](design/LW_Completion_Prediction_Reward.md)
- [合成勾配への接続・迂回判断の全体監査](design/LW_Composite_Gradient_Audit_20261129.md)
- [連続Hと残差別感度の有限実装](design/LW_Continuous_H_Sensitivity.md)
- [仮選択と再考の局所実験](design/LW_Deliberation_Local_20261130.md)
- [H解放報酬の通常LW接続・10日試験](design/LW_H_Release_Reward_Integration10_20261123.md)
- [試行ごとのH解放と成功MB強化：局所試験](design/LW_H_Release_Reward_Local_20261123.md)
- [目的から組む局所関係構造：H・ρ・境界の役割](design/LW_H_Rho_Boundary_Local_Observer_20261122.md)
- [人側共通選択：各MB自身の見込み差H](design/LW_Human_Forecast_Difference_H_20261123.md)
- [観測された遷移から類似基準を学ぶ](design/LW_Learned_Similarity.md)
- [MBの勾配地図の記録](design/LW_MB_Gradient_Records.md)
- [候補MBごとのHと再検討見込みの混合](design/LW_MB_Local_H_Mixture_20261123.md)
- [不確実な対応付け・実行結果学習・睡眠整理](design/LW_Probabilistic_MB_Recognition.md)
- [候補の細分化による選択重みの水増しを避ける](design/LW_Relation_Candidate_Mass_20261122.md)
- [探索場所の食料見込みとH](design/LW_Search_Place_H_20261123.md)
- [Hの選択作用を候補自身の減点へ統一](design/LW_Selection_H_Penalty_20261130.md)
- [共通実装方針：関係拘束の強さを頼りに世界を渡る](design/RDL_Common_Relational_Policy.md)
- [情報処理モードと神経科学研究への接続メモ](design/RDL_GameAI_Cognitive_Mode_Research_Map.md)
- [合成的感情 — M_B・評価機・Hの相互作用仮説](design/RDL_GameAI_Compositional_Emotion_Hypothesis.md)
- [RDL_GameAI FoodNeed M_B Admission 実装計画](design/RDL_GameAI_FoodNeed_M_B_Admission実装計画.md)
- [M_B強化の非線形化 — 反復成功・評価差・飽和](design/RDL_GameAI_MB_Reinforcement_Nonlinearity.md)
- [RDL_GameAI — Neural Individuality / Exploration Emergence Future Roadmap](design/RDL_GameAI_Neural_Individuality_Exploration_Future_Roadmap.md)
- [ρ・差への感度・経験更新の共通設計](design/RDL_GameAI_Rho_Sensitivity_Experience.md)
- [ρの選択による観測・思考・行動の共通化](design/RDL_GameAI_Rho_SILN_Common_Selection.md)
- [RDL_GameAI 感情・履歴・関係拘束モデル](design/RDL_GameAI_感情・履歴・関係拘束モデル.md)
- [RDL_GameAI — 神経パラメーター設計図](design/RDL_GameAI_神経パラメーター設計図.md)
- [RDL GameAI ρ解像度遷移設計](design/RDL_GameAI_ρ解像度遷移設計.md)
- [RDL GameAI ρ活用指南](design/RDL_GameAI_ρ活用指南.md)

<a id="navigation"></a>

### 見込み・探索・移動・感覚観測

目的と手段、経路・食料源の選択、予測可能性、照明・目印・感覚観測を扱う。身体費用は[身体・食生活](#body)、教示中の移動増加の診断は[性能・監査](#audit)に置く。

- [日没予測から生じる恐怖H（2026-10-26）](design/LW_Anticipatory_Night_Fear.md)
- [見込み差の共通処理・探索と移動接続、10日実験](design/LW_Common_Forecast_Navigation10_20261123.md)
- [当日の食料確保・帰還をまとめる親計画](design/LW_Daily_Provision_Plan.md)
- [選択・遂行・再検討の共通化調査](design/LW_Execution_Commitment_Audit_20261127.md)
- [新身体・援助H分離後の探索再接続](design/LW_Exploration_Macro_Reconnection_20261122.md)
- [探索中の帰還見通し（2026-10-26）](design/LW_Exploration_Return_Outlook.md)
- [選択した釣りを実行へ接続する](design/LW_Fishing_Commitment_20261127.md)
- [食料目的 → 食料源 → 経路](design/LW_Food_Goal_First_20261124.md)
- [食料探索の未発見経験による抵抗（試験版）](design/LW_Food_Search_Resistance.md)
- [目的との関係が強い観測対象を選ぶ比較案](design/LW_Goal_Related_Cues.md)
- [Gradient continuation experiment](design/LW_Gradient_Continuation.md)
- [松明・焚火で照らされた周囲の観測](design/LW_Local_Lighting_20261203.md)
- [周囲照明ON/OFFの夜間行動・9日目局所比較](design/LW_Local_Lighting_Night_Behavior_20261203.md)
- [局所修正と全体経路の保持](design/LW_Local_Route_Repair.md)
- [観測MB地図の有限シミュレーション](design/LW_MB_Map_Simulation.md)
- [目的成功によるMB経路のまとまり](design/LW_MB_Reward_Chunks.md)
- [移動を手段として評価する局所変更](design/LW_Movement_Efficiency_20261123.md)
- [観測特徴を目印候補にする有限実装](design/LW_Observed_Cues.md)
- [探索目標の選択と、拠点からの関係形成](design/LW_Outbound_Relations.md)
- [LW 親MBの経験から見積もりを立てる](design/LW_Parent_MB_Estimation.md)
- [D初日の帰宅停滞：到着境界の浮動小数点誤差](design/LW_Personal_House_D_Arrival_20261126.md)
- [所要見積もりと実行余裕を分ける](design/LW_Plan_Resource_Budget.md)
- [予測可能性・恐怖・学習と出発前見積もり（局所）](design/LW_Predictability_Fear_Local_20261203.md)
- [予測可能性・恐怖学習の通常LW接続と10日試験](design/LW_Predictability_Integration_20261203.md)
- [Predictive skyline observation (experimental)](design/LW_Predictive_Skyline.md)
- [場面表現を粗くする比較実験](design/LW_Scene_Abstraction_Trial.md)
- [LW：距離・時間・身体消耗の暫定尺度](design/LW_Time_Distance_Profile.md)
- [余白のある時間見込み・初期状態から通常10日](design/LW_Time_Forecast_Margin_10Day_20261206.md)
- [時間見込みの余白とD９日目の局所比較](design/LW_Time_Forecast_Margin_20261205.md)
- [LW 経路全体を一つのMB試行として扱う](design/LW_Whole_Route_MB.md)
- [初期能力と経験学習の境界](design/RDL_GameAI_Initial_Capabilities.md)
- [Luanti L13 — 未知の餌場の探索・再訪・M_Bによる探索選択](design/RDL_GameAI_Luanti_Exploration_Plan.md)
- [図付き・主観的移動地形システム拡張計画書 v0.2](design/RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.2.md)
- [図付き・主観的移動地形システム拡張計画書 v0.3](design/RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.3.md)
- [図付き・主観的移動地形システム拡張計画書 v0.7](design/RDL_GameAI_Luanti_Subjective_Movement_Terrain_Extension_Plan_v0.7.md)
- [L15A案 — 主観的移動地形システム 実装計画](design/RDL_GameAI_Luanti_Subjective_Movement_Terrain_Plan.md)
- [移動の次工程 — 停滞の再評価から探索・学習へ](design/RDL_GameAI_Movement_Next_Steps.md)
- [動く危険物体と安全確保M_B — 有限統合計画](design/RDL_GameAI_Moving_Hazard_Safety_Plan.md)
- [RDL_GameAI — 観測システム整備・導入計画](design/RDL_GameAI_Observation_System_Integration_Plan.md)
- [感覚観測の解釈・利用への接続計画](design/RDL_GameAI_Sensory_Interpretation_Use_Plan.md)

<a id="body"></a>

### 身体・食事・消化・加工

身体状態と収支、疲労・活動容量、食料の用途・腐敗・感覚を扱う。加工研修は[言語・教示](#language)、加工品の約束は[取引・援助](#trade)、睡眠修復は[睡眠・休息](#sleep)を参照。

- [取得食材の共有消費枠・保持損失とD25/C36局所検査](design/LW_Facial_Communication_Runtime_20261206.md#owned-food-outlook)

- [Aの35〜38日目：脂肪の枯渇と食後の再蓄積](design/LW_A_Fat_Depletion_20261128.md)
- [身体接続10日試験の悪化調査](design/LW_Activity_Capacity_Body_Audit_20261127.md)
- [活動消耗・帰宅見積もりの通常LW接続](design/LW_Activity_Capacity_Integration_20261127.md)
- [身体依存の疲労容量と行程見積もり：局所試験](design/LW_Activity_Capacity_Local_20261127.md)
- [活動で身体を消耗し、休息で修復する局所試験](design/LW_Activity_Wear_Local_20261127.md)
- [身体評価接続・10日試験](design/LW_Body_Appraisal_Integration_20261128.md)
- [実限界より早く悪化する身体評価の局所実験](design/LW_Body_Appraisal_Local_20261128.md)
- [身体維持を上位目的にする有限MB](design/LW_Body_Parent_Purpose.md)
- [180日試験の74日目停止：消化台帳の累積誤差](design/LW_Digestion_Ledger_Stop74_20261124.md)
- [廃棄時の腐敗損失認識への接続](design/LW_Disposal_Loss_Connection_20261129.md)
- [疲労休息と継続の見積もり比較](design/LW_Fatigue_Forecast.md)
- [魚の腐敗損失と入手労力の期待値](design/LW_Fish_Spoilage_Loss_20261129.md)
- [腐敗経験から釣り候補への間接減点：30日結果の調査](design/LW_Fish_Spoilage_Acquisition_Audit_20261207.md)
- [全食品の腐敗見本を観察する初日研修](design/LW_Food_Spoilage_Teaching_20261207.md)
- [食材栄養2倍・10日試験](design/LW_Food_Double_10Days_20261128.md)
- [食品の基準と現行身体での実効収支](design/LW_Food_Nutrition_Baseline_20261120.md)
- [出来立ての味：局所試験](design/LW_Fresh_Food_Local_20261129.md)
- [人間の旧 reserve を身体成分へ置換](design/LW_Human_Body_Without_Reserve_20261120.md)
- [食事を親目的にした局所試験](design/LW_Meal_Goal_Probe_20261129.md)
- [食事評価と倉庫異臭のLW接続・60日試験](design/LW_Meal_Odor_Connection_20261129.md)
- [消化待ち栄養による追加摂食の抑制](design/LW_Pending_Nutrition_Satiety_20261120.md)
- [倉庫の異臭](design/LW_Store_Odor_20261129.md)
- [食事までの糖予算による候補見積もり](design/LW_Sugar_Candidate_Forecast_20261122.md)
- [糖基準の食料確保と脂肪の予備扱い](design/LW_Sugar_Provisioning_20261122.md)
- [多次元の関係地形としての概念ネットワーク構築計画（魚料理・貝・灰汁抜き・土器・繊維加工）](design/LW_Craft_Network_Plan_20261213.md) ／ [素材・操作の追加ルール](design/LW_Craft_Network_Plan_20261213.md#concept-additions)
- [種類別食料と拠点での加工](design/LW_Typed_Food_Processing.md)
- [歩行消耗1%・身体評価10%の10日試験](design/LW_Wear_One_Percent_10Days_20261128.md)
- [歩行1%版Dの食料・睡眠追跡](design/LW_Wear1_D_Trace_20261128.md)
- [兎の共通身体組成・捕食栄養への接続（2026-11-12）](design/Rabbit_Body_Composition_20261112.md)
- [共通身体組成：捕食者の局所接続（2026-11-12）](design/Shared_Body_Composition_20261112.md)

<a id="trade"></a>

### 取引・援助・社会関係

- [取引成功経験研修を接続した通常LW・30日試験](design/LW_Trade_Success_Training_Runtime_20261207.md)

- [実物の受け渡しを経験する取引研修・局所試験](design/LW_Trade_Success_Training_Local_20261207.md)

相手の観測、呼びかけ・接近・交換・約束・待機、援助と本人側の評価を扱う。記号や学習語彙を介する交渉は[言語・教示](#language)、Hと再考の共通機構は[共通判断](#decision)も参照。

- [Aへの援助：Bの携帯食料と倉庫](design/LW_A_Aid_Stock_Audit_20261128.md)
- [加工後の完成品について合意して待つ局所実験](design/LW_Agreed_Processing_Local_20261129.md)
- [援助再考の通常LW接続と10日試験](design/LW_Aid_Deliberation_10d_20261130.md)
- [再考後softmax版：通常LWの10日試験](design/LW_Aid_Reconsider_Softmax_10d_20261130.md)
- [再考で評価が変わった場合だけsoftmaxを行う](design/LW_Aid_Reconsider_Softmax_Local_20261130.md)
- [援助要求Hと提供判断の分離](design/LW_Aid_Response_H_Separation_20261122.md)
- [援助応答の固定加点撤去と観測された動機](design/LW_Aid_Response_Motivation_20261130.md)
- [自分の提供候補を公開する代替食品交渉](design/LW_Alternative_Food_Counter_20261128.md)
- [加工中の見込みを聞く局所実験（2026-11-29）](design/LW_Ask_Processing_Local_20261129.md)
- [10日試験の呼びかけ15件：返答がなかった理由](design/LW_Camp_Call_No_Reply_Audit_20261129.md)
- [拠点で行動不能になったCへの援助観察](design/LW_Camp_Incapacitation_Aid_Replay24_25_20261124.md)
- [栄養2倍試験 C–A の交渉未開始](design/LW_Camp_Meeting_Contact_Audit_20261128.md)
- [視認した待ち合わせ相手への接近](design/LW_Camp_Peer_Approach_20261128.md)
- [加工後の見込みから呼びかけへ返答する局所実験](design/LW_Camp_Processing_Reply_20261126.md)
- [腐敗見込みからの売り出し・局所実験（2026-11-27）](design/LW_Camp_Surplus_Local_20261127.md)
- [拠点内の呼びかけと交換経験からの相手予測](design/LW_Camp_Trade_Calls_20261126.md)
- [対価未定の呼びかけ・局所実験（2026-11-27）](design/LW_Camp_Trade_Open_Terms_20261127.md)
- [焚火周辺の集合と人物観測：表情分離版30日](design/LW_Campfire_Gathering_30d_20261201.md)
- [複合勾配による取引判断](design/LW_Compound_Trade_Gradient.md)
- [Dの2件の拒否：所有量と評価前の候補除外](design/LW_D_Refusal_Audit_20261128.md)
- [D→C 会合16件の提示候補調査](design/LW_Day6_Proposal_Candidate_Audit_20261129.md)
- [序盤の援助集中：備蓄不安と接触機会の調査](design/LW_Early_Aid_Anxiety_Audit_20261201.md)
- [共通の損失見込みと、保持・援助の局所比較](design/LW_Expected_Loss_Aid_Local_20261130.md)
- [空腹表情なし・疲労分離版の10日結果](design/LW_Expression_Fatigue_10d_20261130.md)
- [空腹表情なし・疲労分離版の30日結果](design/LW_Expression_Fatigue_30d_20261201.md)
- [空腹の表情直結を外し、疲労を独立して観測する](design/LW_Expression_Fatigue_Separation_20261130.md)
- [固定の表情と、観測からの食料援助候補](design/LW_Expressions_And_Visual_Aid.md)
- [焚火休息・人物接近・名前呼びの10日接続](design/LW_Fire_Name_Call_10d_20261128.md)
- [焚火休息10日：返答3回から交渉0回](design/LW_Fire_Reply_Audit_20261128.md)
- [食料の将来不足と共通の他者観測](design/LW_Food_Security_And_Social_Attention.md)
- [加工後履行・待機・質問の通常LW接続（2026-11-29）](design/LW_Future_Products_Run_20261129.md)
- [現在の欲求と将来備蓄の交換評価・局所実験（2026-11-29）](design/LW_Future_Stock_Local_20261129.md)
- [個人宅30日・取引提示0の調査](design/LW_House_Private_Trade_Audit_20261126.md)
- [人間の行動不能と援助の足切り撤去](design/LW_Human_Incapacitation_Aid_20261124.md)
- [交換経験による物同士の関係](design/LW_Item_Exchange_Relations.md)
- [待ち合わせ相手を呼ぶ局所検査](design/LW_Meeting_Call_Local_20261128.md)
- [通常LWの食品専用取引経路を撤去](design/LW_Mixed_Trade_Only_20261126.md)
- [加工の視覚観測と待機判断](design/LW_Observed_Processing_Wait_20261129.md)
- [睡眠観測による通常取引の候補除外（2026-11-29）](design/LW_Observed_Sleep_Trade_20261129.md)
- [加工中の交渉と会合期限の撤去](design/LW_Processing_Conversation_20261129.md)
- [腐敗した生魚3個：売り出し時刻の調査（2026-11-27）](design/LW_Raw_Fish_Expiry_Call_Audit_20261127.md)
- [対価未提示でも、受取側加工の材料で返答する](design/LW_Recipient_Material_Reply_20261129.md)
- [売却の対価予測と自発援助品の合成勾配選択](design/LW_Sale_Aid_Compound_Selection_20261129.md)
- [LW：個体から見た他者との関係](design/LW_Social_Relationships.md)
- [成果の報告を聞いた第三者から取引へ：局所実験](design/LW_Social_Report_Trade_Local_20261201.md)
- [将来備蓄価値の通常LW接続・30日（2026-11-29）](design/LW_Stock_Outlook_Run_20261129.md)
- [3個補充・新身体30日：交換提示0件の調査](design/LW_Supply3_Trade_Entry_Audit_20261120.md)
- [売却候補の合成勾配判定と腐敗経験の前後比較](design/LW_Surplus_Compound_Gradient_20261129.md)
- [睡眠・同時加工開始に対する提示前待機](design/LW_Trade_Busy_Wait_20261128.md)
- [呼びかけの成立見込みと対価見込みを分けるH](design/LW_Trade_Call_Outcome_H_20261129.md)
- [売却・援助・呼びかけHを接続した通常LW 10日試験](design/LW_Trade_Compound_10Days_20261129.md)
- [通常LWと取引・コミュニケーションの接続監査](design/LW_Trade_Connection_Audit_20261126.md)
- [表情分離版30日：取引が少ない段階の調査](design/LW_Trade_Funnel_Audit_20261201.md)
- [取引提案の差分化（2026-11-28）](design/LW_Trade_Net_Transfer_20261128.md)
- [回数上限なし・見込み低下・自宅帰還の通常LW 10日比較](design/LW_Trade_Opportunity_10Days_20261127.md)
- [回数上限を外す取引機会の局所試験](design/LW_Trade_Opportunity_Local_20261127.md)
- [取引広場の局所検査](design/LW_Trade_Plaza_Local_20261128.md)
- [取引が少ない理由の調査](design/LW_Trade_Scarcity_Audit_20261129.md)
- [RDL_GameAI — 自己との関係拘束モデル](design/RDL_GameAI_自己との関係拘束モデル.md)
- [SOC-0 社会依存の最小縦断実験](design/SOC_0_social_dependency_plan.md)

<a id="language"></a>

### 発話・言語・教示・日記

記号と本人MBの対応、名称合意、交渉語彙、教える／習う親目的、本人日記と観察者向け議事録を扱う。語彙忘却は[睡眠・記憶整理](#sleep)、処理費用と歩行増加の診断は[性能・監査](#audit)に置く。

- [A–Zと固定ジェスチャーによる確認・対応学習（局所）](design/LW_Alphabet_Gesture_Local_20261201.md)
- [学習したA–Zを通常LWへ接続する30日試験](design/LW_Alphabet_Language_30d_20261201.md)
- [覚えた一文字による要求・対価返答・実物交換（局所）](design/LW_Alphabet_Trade_Local_20261201.md)
- [余白版10日：伝達失敗から聞き返し・教示までの追跡](design/LW_Communication_Repair_Audit_20261206.md)
- [表情の距離・ρ観測から確認・教示への局所接続](design/LW_Facial_Communication_Local_20261206.md)
- [表情からの聞き返し・教示を通常LWへ接続する10日試験](design/LW_Facial_Communication_Runtime_20261206.md)
- [現行通常LW・30日試験の開始記録](design/LW_Current_Language_30d_20261204.md)
- [毎日の記号会議（暫定設定、2026-12-02）](design/LW_Daily_Symbol_Meeting_20261202.md)
- [組み合わせ・教官議事録を接続した30日試験](design/LW_Diary_Combinations_Minutes_30d_20261203.md)
- [日記の組み合わせ表現と観察者用議事録のLW接続](design/LW_Diary_Combinations_Minutes_Runtime_20261203.md)
- [日記で使った語とMBの関係を保持する](design/LW_Diary_Lexical_Use_20261204.md)
- [日記から未命名MBへ暫定記号を置く：局所実験](design/LW_Diary_Provisional_Naming_Local_20261203.md)
- [日記の発表合意会と教官API](design/LW_Diary_Teacher_Meeting_20261203.md)
- [日記執筆による語彙保持の30日試験](design/LW_Diary_Written_Retention_30d_20261204.md)
- [初日の加工実演・本人実習・試食](design/LW_First_Day_Processing_Teaching_20261129.md)
- [呼び名をひらがな最大4拍へ変更](design/LW_Hiragana_Word_Forms_20261202.md)
- [本人の既知語彙だけの日記：局所試作](design/LW_Known_Vocabulary_Diary_Local_20261203.md)
- [「習う」親MB版・初期状態から通常10日](design/LW_Learning_Parent_10Day_20261205.md)
- [「習う」を保持する親MBと同じ5日目の比較](design/LW_Learning_Parent_Day5_20261205.md)
- [交渉語彙接続版の30日生活試験](design/LW_Negotiation_Language_30d_20261205.md)
- [交換・受諾・拒否・待機の研修語を通常交渉へ接続](design/LW_Negotiation_Learned_Language_20261205.md)
- [他者の交渉を見聞きして動作語を覚える](design/LW_Negotiation_Observation_Learning_20261205.md)
- [「分からない」反応から教示・再発話へ：Eの40日目の局所試験](design/LW_Negotiation_Teaching_Local_20261205.md)
- [既知語から新しい組み合わせを提案する局所実験](design/LW_New_Combination_Local_20261203.md)
- [新人Eが受諾語を学べなかった理由](design/LW_Newcomer_Accept_Observation_Audit_20261205.md)
- [経験済み4体と語彙を持たないEの30日継続](design/LW_Newcomer_Observation_30d_20261205.md)
- [加工の実演を観測し、自分でも試す局所研修](design/LW_Observed_Processing_20261129.md)
- [初日にまとめて実食する味の研修](design/LW_One_Day_Tasting_20261129.md)
- [各自の命名と、齟齬から要請する名称会議](design/LW_Requested_Name_Meeting_Local_20261202.md)
- [要請型名称会議を通常LWへ接続する10日試験](design/LW_Requested_Name_Meeting_Run_20261202.md)
- [拠点名・取引語彙研修の通常LW接続](design/LW_Social_Vocabulary_Runtime_20261204.md)
- [５日社会語彙研修接続・通常LW 30日試験](design/LW_Social_Vocabulary_Training_30d_20261204.md)
- [拠点名・取引語彙を教える5日研修の局所試験](design/LW_Social_Vocabulary_Training_Local_20261204.md)
- [基本語と組合せを初期知識として持たせる](design/LW_Starter_Vocabulary_20261202.md)
- [名称合意・未使用名の睡眠整理を接続した30日試験](design/LW_Symbol_Consensus_Decay_30d_20261202.md)
- [教官が進行する名称合意会議](design/LW_Symbol_Consensus_Meeting_20261202.md)
- [本人語彙の日記を通常LWの日末へ接続](design/LW_Symbol_Diary_Runtime_20261203.md)
- [本人MBと記号の通常LW接続・10日試験](design/LW_Symbol_MB_Language_10d_20261202.md)
- [食品表に依存しない記号と本人MBの局所接続](design/LW_Symbol_MB_Local_20261202.md)
- [ひらがな・英語風の呼び名を差し替える](design/LW_Symbol_Word_Profiles_20261202.md)
- [教官の香り・試食から本人の加工選択へ](design/LW_Teacher_Aroma_Taste_Practice_20261129.md)
- [教官APIによる観察者用の議事録](design/LW_Teacher_Minutes_Local_20261203.md)
- [初期研修の教える・教わる流れと役割交代（局所）](design/LW_Teaching_Course_Local_20261205.md)
- [教える・教わる初期研修の通常LW接続と10日試験](design/LW_Teaching_Course_Runtime_20261205.md)
- [加工研修接続版の通常LW10日試験](design/LW_Teaching_Integrated_10d_20261130.md)
- [加工研修の親目的と保留（2026-11-30）](design/LW_Teaching_Parent_And_Hold_20261130.md)
- [加工の進捗問答を本人の語彙MBへ接続](design/LW_Work_Progress_Learned_Language_20261204.md)
- [RDL GameAI 簡易言語設計案 v0.1](design/RDL_GameAI_Simple_Language_Design_v0_1.md)
- [RDL_GameAI — 簡易会話からプレイヤー介入まで](design/RDL_GameAI_簡易会話からプレイヤー介入まで.md)

<a id="sleep"></a>

### 睡眠・休息・記憶整理

身体回復、休息場所、外界入力の停止、関係の圧縮と語彙保持を扱う。個人宅の固定待機は[設定経路](#config)、睡眠観測に基づく取引判断は[取引・援助](#trade)も参照。

- [休息要求の埋め込み事前評価（2026-10-26）](design/LW_Embedded_Rest_Prior.md)
- [焚火休息・通常LW 10日](design/LW_Fire_Rest_10d_20261128.md)
- [焚火周囲の弱い休息吸引：局所モデル](design/LW_Fire_Rest_Local_20261128.md)
- [睡眠と覚醒のMB探索共通化](design/LW_MB_Shared_Sleep.md)
- [睡眠時の類似関係圧縮：第一段階](design/LW_Relation_Compression.md)
- [疲労容量を超えても近い家へ戻る見積もり：局所試験](design/LW_Return_Rest_Local_20261127.md)
- [睡眠中の外界入力停止（2026-11-04）](design/LW_Sleep_External_Gate.md)
- [睡眠修復版のLW10日試験](design/LW_Sleep_Repair_Integration_20261127.md)
- [睡眠だけで身体消耗を修復する局所比較](design/LW_Sleep_Repair_Local_20261127.md)
- [語彙関係の忘却を弱める](design/LW_Slower_Lexical_Forgetting_20261205.md)
- [忘却緩和版・５日研修を含む30日生活試験](design/LW_Slower_Lexical_Forgetting_30d_20261205.md)
- [使わない呼び名の睡眠整理](design/LW_Unused_Name_Consolidation_20261202.md)
- [L15A後続 — 探索・帰還・睡眠を数日通す初版](design/RDL_GameAI_Exploration_Return_Sleep_Plan.md)
- [RDL_GameAI — Sleep / Fast-Deep Experience Loop 実装計画](design/RDL_GameAI_Sleep_FastDeep循環実装計画.md)
- [RDL_GameAI — 活動時高速類似と内向時間深層比較 案](design/RDL_GameAI_活動時高速類似と内向時間深層比較_案.md)
- [RDL_GameAI — 睡眠システム設計](design/RDL_GameAI_睡眠システム設計.md)

<a id="world"></a>

### 世界・物品・生態系

世界の資源・物品・住宅、兎・捕食者、痕跡と世界履歴を扱う。共通身体組成は[身体・食生活](#body)、生態系の実行費用は[性能・監査](#audit)に置く。

- [季節島をLW本体にして、人間を途中参加させる計画](design/LW_Seasonal_Island_Integration_Plan_20261219.md)
- [季節島の樹木の芽吹き・結実・落果・紅葉・落葉と人間の観測](design/LW_Island_Tree_Foliage_20261221.md)
- [個人宅の世界側の土台](design/LW_Personal_Houses_20261126.md)
- [LW：汎用的な落ち物と移転操作](design/LW_Portable_Items.md)
- [拠点に一本の共有釣り竿・所有と取得返却](design/LW_Shared_Fishing_Rod_20261207.md)
- [LWの同じ世界で兎を放牧する](design/LW_Wildlife_Grazing.md)
- [捕食者の消費見積もりと55日目の餌場不成果](design/Predator_Cost_Day55_20261112.md)
- [捕食者：餌場不成果・空腹による再検討（2026-11-12）](design/Predator_Foraging_H_Day55_20261112.md)
- [捕食者の満腹待機中の再判断を抑える](design/Predator_Idle_Gate_20261112.md)
- [匂いヒントなしの探索拡張：局所検査（2026-11-12）](design/Predator_No_Cue_Search_20261112.md)
- [個体2・5の実配置と捕獲機会（2026-11-12）](design/Predator_Opportunity_Audit_20261112.md)
- [弱い・古い匂いの不成果評価（2026-11-12）](design/Predator_Scent_Failure_20261112.md)
- [個体2・5の匂い強度・鮮度診断（2026-11-12）](design/Predator_Scent_Strength_Audit_20261112.md)
- [Hによる共通指数型探索：局所比較 2026-11-12](design/Predator_Search_Expansion_Local_20261112.md)
- [2.5D SILN World — 独立した物理構造帯](design/RDL_GameAI_25D_SILN_World_Plan.md)
- [RDL_GameAI C4後 Multi-Agent / Territory Beast検証計画](design/RDL_GameAI_C4後_Multi-Agent_Territory_Beast検証計画.md)
- [Luanti — 有限資源群の枯渇・再探索・特徴関係の長期学習](design/RDL_GameAI_Luanti_Resource_Patch_Learning_Plan.md)
- [世界履歴 — 相互作用の痕跡が次の条件になる](design/RDL_GameAI_World_History_Idea.md)
- [糞の痕跡：半日の個別情報と区画への統合](design/Scat_Traces_20261112.md)
- [木・岩・草群落の有限な世界特徴](design/World_Color_Size_Patches.md)

<a id="audit"></a>

### 性能・横断監査・検証運用

計算費用、重複処理、経路横断の監査と検証運用を扱う。個別機能の原因調査は各分野にも置いている。計測対象・凍結ソース・行動条件の違いは各報告で確認する。

- [判断の時機・候補・実行に入り込む固定処理の調査（季節島442日目と局所試験）](../experiments/island_lw/fixed_decision_audit.md)
- [人間LWの各行動に残る並行経路・旧処理の監査](design/LW_Action_Path_Duplicate_Audit_20261126.md)
- [候補見積もり・予算辞書の呼出し内再利用](design/LW_Candidate_Estimate_Reuse_20261112.md)
- [既存CIの互換性と試験条件の修正](design/LW_CI_Compatibility_20261112.md)
- [複合語10日試験の歩行増大を調べる](design/LW_Composition_Walk_Audit_20261203.md)
- [歴代IDの蓄積と生態系の実行費用](design/LW_Historical_Actor_Cost_Audit_20261112.md)
- [親MB版10日：5・9・10日目の歩行・見回し増加](design/LW_Learning_Parent_Activity_20261205.md)
- [近傍障害物場の候補間共有（2026-11-03）](design/LW_Local_Obstacle_Field.md)
- [速度調査で判明した固定休息・睡眠入力の問題と再発防止](design/LW_Performance_Investigation_Lessons_20261104.md)
- [帰路検証の重複診断と待ち列併合の比較](design/LW_Queue_Merge_Performance.md)
- [帰還見通し・候補評価の重複調査](design/LW_Return_Outlook_Duplicate_Audit.md)
- [二重ソート削減・39/41日目の比較](design/LW_Single_Sort_Comparison39_41.md)
- [softmax実装・呼出し一覧（2026-11-23）](design/LW_Softmax_Inventory_20261123.md)
- [記号処理の直接費用と生活行動の変化を分ける](design/LW_Symbol_Performance_Audit_20261203.md)
- [返答待ち修正版60日試験の重い日を調査](design/LW_Wait_Fix_Performance39_41.md)

<a id="config"></a>

### 設定経路・数値設定・初期条件

固定設定の区分・数値の置き場所・初期経験と、過去の固定処理の変更記録を扱う。他分野の文書にも設定経路は含まれるため、この節だけで有効設定の全一覧とはしない。

- [ドングリ持ち帰り研修クエスト](design/LW_Acorn_Training_Quest.md)
- [初日の拠点外観観察（固定設定）](design/LW_Camp_Exterior_Observation.md)
- [拠点の安全地帯](design/LW_Camp_Safe_Zone.md)
- [設定経路：持ち帰りで一日の外出目標を達成](design/LW_Configured_Daily_Delivery.md)
- [LW固定設定の棚卸し（2026-11-04）](design/LW_Configured_Policy_Audit.md)
- [帰還後、夜までの認知停止（実験用固定設定）](design/LW_Configured_Post_Return_Idle.md)
- [疲労版60日実験の固定切替監査](design/LW_Fixed_Interrupt_Audit60.md)
- [初日の拠点見回し（設定経路）](design/LW_Initial_Home_Observation.md)
- [旧夜間恐怖の通常LW接続撤去](design/LW_Night_Fear_Retirement_20261203.md)
- [拠点での倉庫観測（初版の設定経路）](design/LW_Open_Stores.md)
- [数値設定の配置と意味](design/LW_Parameter_Catalog.md)
- [個人宅への帰宅・待機・睡眠（暫定設定）](design/LW_Personal_House_Idle_20261126.md)
- [固定休息報酬と旧慣性の通常LWからの撤去](design/LW_Retired_Rest_Inertia_20261126.md)
- [設定経路・埋め込みMB・学習経路の区別](design/RDL_Configured_Paths.md)

<a id="architecture"></a>

### 実装構造・外部連携・移行

Julia移行、LW・Luanti・Godot等の境界、レイヤー構成と将来の実行方式を扱う。各文書の判定は記載された基準リビジョンと対象範囲に限って読む。

- [Codexへの引継ぎ — 完全同値・コピー必須方針の見直し](design/Codex_RDL_Julia_Policy_Change_Handoff_v0.1.md)
- [LW 非同期個体・分散世界の将来設計案](design/LW_Async_Distributed_World_Plan.md)
- [軽量Worldと探索Runtime接続計画](design/RDL_GameAI_Lightweight_World_Plan.md)
- [RDL_GameAI — Luanti Integration / World Backend Transition Roadmap](design/RDL_GameAI_Luanti_Integration_World_Backend_Transition_Roadmap.md)
- [RDL_GameAI NPC レイヤー別設計計画 v0.3](design/RDL_GameAI_NPC_レイヤー別設計計画.md)
- [RDL_GameAI NPC レイヤリング Profile v0.1](design/RDL_GameAI_NPC_レイヤリング_Profile.md)
- [Runtime全体接続の棚卸し — 2026-09-28](design/RDL_GameAI_Runtime_Integration_Audit_20260928.md)
- [四軒村のGodotカメラと3D再生、OpenCLとの600秒比較](../godot/four-houses/README.md)
- [RDL_GameAI — Runtime / p5 / Godot 実装ロードマップ](design/RDL_GameAI_Runtime_p5_Godot_実装ロードマップ.md)
- [RDL_GameAI — コード抽象度・道具的関数階層 案](design/RDL_GameAI_コード抽象度・道具的関数階層_案.md)
- [RDL用語と実装と可視化の対応設計](design/RDL_Implementation_Visualization_Mapping.md)
- [RDL GameAI / Julia 実装方針変更](design/RDL_Julia_Behavioral_Fidelity_Policy.md)
- [Julia LW backend decision](design/RDL_Julia_LW_Backend_Decision.md)
- [LW Julia completion audit — completed for standalone major-function migration](design/RDL_Julia_LW_Completion_Audit.md)
- [LW-Julia integration map and next work](design/RDL_Julia_LW_Integration_Status.md)
- [RDL GameAI / Julia LW 最適化実験計画](design/RDL_Julia_LW_Optimization_Experiment_Plan.md)

<a id="general"></a>

### 全体構想・計画・整理履歴

複数分野にまたがる設計地図・コンセプト・計画と、統合や公開時の記録を置く。旧文書の「現行」「完了」は当時の範囲を示す。

- [四軒村の住人視点と花を踏む損失の比較（Bの帰路3秒目）](../experiments/island_lw/flower_passage/README.md)
- [四軒村のすれ違いで個人の左右の癖が生まれるか（BとCの帰路11秒目）](../experiments/island_lw/peer_passage/README.md)
- [左寄り4人と右寄り4人を混ぜたときの統一と逆転](../experiments/island_lw/peer_passage/README.md#mixing)
- [四軒村の玄関から探索・帰還して食料を持ち帰れるか](../experiments/island_lw/peer_passage/README.md#outing)
- [四軒村で避けようとして接触した12場面と、最初の一歩の評価](../experiments/island_lw/peer_passage/README.md#contacts)
- [人が見えた時から接近の見込みで進路を調整したときの接触・帰還比較](../experiments/island_lw/peer_passage/README.md#gradient)
- [移動手段を問わず視認した人に反発する四軒村の6シードと接触直前の再現](../experiments/island_lw/peer_passage/README.md#movement)
- [相互に視認したAとBの接触、相手の速度推定と進路19案の得点](../experiments/island_lw/peer_passage/README.md#mutual)
- [身体のすり抜け防止と痛みによる反発、AとBの25秒目からの比較](../experiments/island_lw/peer_passage/README.md#pain)
- [本人から見た親しさとパーソナルスペース、AとBの片側だけ親しい場合](../experiments/island_lw/peer_passage/README.md#space)
- [四軒村の壁・丸太・幹をLWの通行と視線に接続した600秒比較](../experiments/island_lw/village_obstacles/README.md)
- [広めの四軒村で住人の色画像と深度から食料を見つけて帰れるか、4人の600秒比較](../experiments/island_lw/village_rgbd/README.md)
- [四軒村の主観画像をCPUとGPUで描いた場合の処理時間と全画素の照合](../experiments/island_lw/village_rgbd/README.md#gpu)
- [四軒村のGPU視覚で4人の1日を追い、採取・帰還・入庫と移動停止中の観測量を集計](../experiments/island_lw/village_rgbd/README.md#gpu-day)
- [Cが止まった2,040秒目の地形と画像の通行判定、葉と枝の影響](../experiments/island_lw/village_rgbd/README.md#c-passage)
- [背景樹木の枝と葉を上げ、同じCの停止地点から120秒間の視界と移動を比較](../experiments/island_lw/village_rgbd/README.md#raised-crown)
- [Cが足元のドングリを拾えなかった理由、画像の推定距離と採取判定の照合](../experiments/island_lw/village_rgbd/README.md#c-harvest)
- [教官のドングリ採取を観察したCが、別の木へ近づいて足元を見て拾う局所試験](../experiments/island_lw/village_rgbd/README.md#acorn-lesson)
- [四軒村の4人がドングリ採取を学んだ後の1日。GPUでの足元観測と生活中の採取・帰還・入庫](../experiments/island_lw/village_rgbd/README.md#acorn-day)
- [四軒村で木・岩・家の位置関係をひとまとまりのMBとして照合する。初日散策の記憶、取引5配置、村外32視点と一部を隠した対照](../experiments/island_lw/village_rgbd/README.md#trade-place)
- [四軒村の遠方探索。季節島を192 LW四方に拡張し、近場の在庫を変えて探索・村の認識・帰還・入庫を比較](../experiments/island_lw/village_rgbd/README.md#far-field)
- [遠方探索でBが止まった1,093秒。空の採取木の画像と身体の通行判定、候補生成と親・手段のH](../experiments/island_lw/village_rgbd/README.md#far-b)
- [四軒村を住人の目線で見る。正面と足元の切り替え](../gui-p5/village/README.md#pov)
- [四軒村のGPU試行を実行中に観察する。発見時の吹き出しと行動記録の照合](../gui-p5/village/README.md#live)
- [四軒村の記録を3Dで見る。採取・荷下ろしの動作と、在宅・就寝時の窓明かり](../gui-p5/village/README.md#harvest)
- [四軒村の6シード比較、親しさによる再接触と食料探索からの帰還](../experiments/island_lw/peer_passage/README.md#space-outings)
- [片方が走るすれ違い、相対速度への反発と回避後に更新するH](../experiments/island_lw/peer_passage/README.md#relative-motion)
- [何度も接触するBから食料ももらうAの警戒と援助への信頼](../experiments/island_lw/peer_passage/README.md#passage-trust)
- [自由歩行で相手への警戒が強まるか、再接触と帰還の6シード比較](../experiments/island_lw/peer_passage/README.md#trust-outings)
- [ゲームの世界観案　季節の島に暮らす、小さな村（2026-12-30）](design/RDL_GameAI_Village_World_20261230.md)
- [RDL Game AI Lab の基礎設計と到達点（2026-12-29）](design/RDL_GameAI_Lab_Foundations_20261229.md)
- [Design Document Status](design/DOCUMENT_STATUS.md)
- [2026-11-06 統合変更の整理](design/Integration_Changes_20261106.md)
- [2026-11-23 変更整理・公開時の確認](design/LW_Change_Publication_20261123.md)
- [RDL_GameAI — Codex Base–Food循環完成計画](design/RDL_GameAI_Codex_BaseFood循環完成計画.md)
- [RDL_GameAI — Codex M_B統合整理計画書](design/RDL_GameAI_Codex_M_B統合整理計画書.md)
- [RDL_GameAI — かわいい生き物が必死に生きる](design/RDL_GameAI_かわいい生き物が必死に生きる_コンセプト.md)
- [RDL_GameAI — 暫定プレイヤー役割「しゃべる神の像」](design/RDL_GameAI_暫定プレイヤー役割_しゃべる神の像.md)
- [RDL_GameAI — 実装手順予定](design/RDL_GameAI_実装手順予定.md)
- [RDL_GameAI 設計手法](design/RDL_GameAI_設計手法.md)
- [RDL_GameAI 全体設計地図](design/RDL_GameAI_全体設計地図.md)
- [RDLどうぶつの森風村シミュレーター設計文書](design/RDLどうぶつの森風村シミュレーター設計文書.md)
