# 考察と研究メモ

仕組みの捉え方、対話から生まれた仮説、生物研究から得た着想を残す。実装を決める前の考察を、設計・実験記録とつなぐための入口。

## 文書の置き場所

| 場所 | 内容 |
| --- | --- |
| `docs/reflections` | 考察、研究メモ、未確定の仮説、今後確かめたい問い |
| `docs/design` | 設計案、責任境界、採用した仕組みと実装範囲 |
| `docs/experiment-contracts` | 実験条件と判定方法 |
| `docs/experiment-evidence` / `experiments` | 実験結果、再現材料、検証記録 |

各考察には日付と状態（検討中・保留・設計へ反映・再検討など）を添える。研究で観測されたこと、GameAIへの解釈、未解決の問いを区別する。設計へ反映した場合は対応する文書・実験へのリンクを追記し、考察だけで実装済みと扱わない。

新規ファイル名は `YYYY-MM-DD_topic.md` を目安にする。過去の考察は元の場所と履歴を保ち、この索引から参照する。実装へ進める際の基準は[共通実装方針](../design/RDL_Common_Relational_Policy.md)。

## 考察一覧

| 日付 | 話題 | 状態 |
| --- | --- | --- |
| 2027-01-01 | [脳内シミュレートと意識の関係](2027-01-01_mental_simulation_and_consciousness.md) | 見積もりを高ρで展開し、自分が予測した状態を再び観測して今の選択を見直すという仮説。四軒村の経路計画・援助の再考・欲求の分解との接点。検討中 |
| 2026-11-30（12-31追記） | [物まねによる行動候補への吸引](2026-11-30_imitation_action_attraction.md) | 「みんながやっているからやる」を合成勾配へ接続する着想。[鹿の群れの同期と人の情動共感・物まねの共通化案](2026-11-21_residual_h_emotion.md#shared-synchrony)。保留・未実装・未検証 |
| 2026-11-21（12-31追記） | [親MB切替後の残留Hと感情](2026-11-21_residual_h_emotion.md) | 援助Hの共有問題、活性・残留・減衰、[感情による学習強度の変化と外部表現を通じた他者の学習](2026-11-21_residual_h_emotion.md#emotion-learning)、[感情の読みやすさと行動の予測可能性](2026-11-21_residual_h_emotion.md#readability-and-predictability)、[情動共感と感情の同期](2026-11-21_residual_h_emotion.md#emotional-synchrony)。保留・未実装・未検証 |
| 2026-11-20 | [Physics Labの数式をGameAIへ応用する候補](2026-11-20_physics_equations_gameai.md) | 関係拘束の合成・MB集約・目的別精度の考察、未実装・未検証 |
| 2026-10-30（11-01追記） | [目的に関係するMBの実効質量と行動の安定](2026-10-30_goal_related_mb_mass.md) | ニューラルな蓄積・必要な関係の活性化を含む設計仮説・実装保留 |
| 2026-10-30 | [関係評価の圧縮表現としての言葉と、欲求の分解](2026-10-30_language_and_desire_decomposition.md) | 将来の設計仮説・実装保留 |

## 関連する既存資料

- [目的関連の観測目印](../design/LW_Goal_Related_Cues.md)：成功経路と目的の関係を目印候補へ反映する有限実装。
- [MB強化の非線形性](../design/RDL_GameAI_MB_Reinforcement_Nonlinearity.md)：経験の証拠と、選択へ作用する強さの分離。
- [合成的感情仮説](../design/RDL_GameAI_Compositional_Emotion_Hypothesis.md)：複数の目的・身体・関係から生じる状態の考察。
- [神経パラメーター設計図](../design/RDL_GameAI_神経パラメーター設計図.md)：基準特性・現在状態・学習された関係の設計案。受容体名は操作的な近似として読む。
- [ρと感度と経験](../design/RDL_GameAI_Rho_Sensitivity_Experience.md)：何を区別するか、差への反応、経験による更新。
- [持ち運べる物と目的外行動](../design/LW_Portable_Items.md)：余裕・退屈の未解決課題、過去の実験、ADHD研究のメモ。
