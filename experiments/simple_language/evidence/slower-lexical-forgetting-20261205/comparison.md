# 語彙の保持率：保存状態からの局所比較

5日末の本人記憶のコピーへ、25回の睡眠整理だけを適用。通常生活や会話の再シミュレーションではありません。新しい観測・学習はなし。保存時の使用印と未解決解釈は維持しています。語との関係が失効した合意も、通常処理と同じく同期して閉じています。

無使用と、5回ごとに既知のrequest/offerのみ使用印を付ける仮設定を分けています。

| 使用条件 | 保持率 | 個体 | 初期既知 / 7 | 25回後 / 7 | 初めて表現を失った日（概念） |
| --- | ---: | --- | ---: | ---: | --- |
| 新しい使用なし | 0.8 | npc_a | 7 | 0 | camp:22, request:22, offer:23, exchange:18, accept:18, decline:19, wait:19 |
| 新しい使用なし | 0.8 | npc_b | 7 | 0 | camp:21, request:21, offer:22, exchange:22, accept:22, decline:22, wait:22 |
| 新しい使用なし | 0.8 | npc_c | 7 | 0 | camp:21, request:22, offer:18, exchange:22, accept:22, decline:22, wait:22 |
| 新しい使用なし | 0.8 | npc_d | 3 | 0 | camp:15, request:17, offer:18 |
| 新しい使用なし | 0.9 | npc_a | 7 | 7 | なし |
| 新しい使用なし | 0.9 | npc_b | 7 | 7 | なし |
| 新しい使用なし | 0.9 | npc_c | 7 | 7 | なし |
| 新しい使用なし | 0.9 | npc_d | 3 | 1 | camp:25, request:30 |
| 新しい使用なし | 0.95 | npc_a | 7 | 7 | なし |
| 新しい使用なし | 0.95 | npc_b | 7 | 7 | なし |
| 新しい使用なし | 0.95 | npc_c | 7 | 7 | なし |
| 新しい使用なし | 0.95 | npc_d | 3 | 3 | なし |
| 5回ごとrequest/offer使用印 | 0.8 | npc_a | 7 | 0 | camp:22, request:26, offer:27, exchange:18, accept:18, decline:19, wait:19 |
| 5回ごとrequest/offer使用印 | 0.8 | npc_b | 7 | 0 | camp:21, request:24, offer:26, exchange:22, accept:22, decline:22, wait:22 |
| 5回ごとrequest/offer使用印 | 0.8 | npc_c | 7 | 0 | camp:21, request:26, offer:21, exchange:22, accept:22, decline:22, wait:22 |
| 5回ごとrequest/offer使用印 | 0.8 | npc_d | 3 | 0 | camp:15, request:19, offer:21 |
| 5回ごとrequest/offer使用印 | 0.9 | npc_a | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.9 | npc_b | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.9 | npc_c | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.9 | npc_d | 3 | 2 | camp:25 |
| 5回ごとrequest/offer使用印 | 0.95 | npc_a | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.95 | npc_b | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.95 | npc_c | 7 | 7 | なし |
| 5回ごとrequest/offer使用印 | 0.95 | npc_d | 3 | 3 | なし |

不活性化した個別の語/ref、各日の支持、実施review数と使用印はcomparison.jsonに保存。targets、各語/複合語のHと予測履歴、RNG、pending/completedは不変を確認。元保存ファイルも変更していません。
