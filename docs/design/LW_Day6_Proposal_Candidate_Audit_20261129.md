# D→C 会合16件の提示候補調査

2026-11-29。基準HEAD 68e1a85。通常挙動は変更せず、凍結ソースの診断コピーで5日末から6日目を再実行。

- 元実験: `C:/Users/ken_m/Documents/Codex/stock-outlook-30-20261129`
- 診断結果: `C:/Users/ken_m/Documents/Codex/proposal-audit-day6-v2-20261129/audit.json`
- 実行: `julia --project=. --startup-file=no experiments/social_relationships/proposal_candidate_audit.jl BASE OUTPUT 6`

## 実測

16件すべて、提示評価開始時にDの食品は生ドングリ2個のみ。物品held/storedは空。
Cへの接触は成立し、公開情報は生ドングリ1個。実行中のoffer試行はなく、保留による中断ではない。
要求は加工済みドングリ(kind=4)だったが、Cの返答はrecipient_processing（input=3、output=4）。
会合側はgoal_kind=4を保持し、実際の要求対象kindを3へ変更していた。

評価16回、empty_candidates16回、candidate内部の除外ログ0件。
候補生成後に負の勾配やHで落としたのではなく、候補を評価する関数を呼ぶ前に生成対象が尽きている。

`item_social.jl` の食品交換の種候補は別品目(give_kind != want_kind)を要求する。
Dが出せる食品もCが公開した食品もkind=3なので生成されない。
物品対価もなく、過去の成功交換の物品を現在の所有物へ対応付ける経路も使えない。
買い手側で「無対価で生ドングリを求める」候補を生成する一般経路もない。
これは同じ食品の交換を許せばよいという結論ではない。

## 上流と再試行の問題

Dは自分に生ドングリがある状態で完成品を欲しがり、Cの「材料ならある」という返答で会合へ進んだ。
本人が持つ材料での加工と、相手から同じ材料を得ることの追加利益が、会合開始前に十分比較されていない。
完成品を得たいことと材料を追加で得たいことを同一視しない設計が必要。

候補なし終了はproposal_not_selectedとしてopportunity_cancelを通り、試行の期待・Hを更新しない。
そのためほぼ64秒周期で同じ会合を繰り返す。今回ここは未変更。

## 再現性と限界

元結果の6日目daily全15キーをJSONの構造比較で照合し一致。
6日末より前のイベント16,386件も順序を含め一致。
全内部状態・RNGのバイト比較は未実施。診断時間を性能比較として扱わない。
初回診断はスクリプトのglobal identityが標準関数と衝突して停止。replay_identityへ改名し、新規出力先で完走した。
元保存状態・元凍結ソース・通常コードは変更していない。
