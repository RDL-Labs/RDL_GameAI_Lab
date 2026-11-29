# 将来備蓄価値の通常LW接続・30日（2026-11-29）

scene.trade_stock_outlook=falseが既定。既存food_securityの本人の必要量見積もり、
当日食事容量、既知食品、food_storage_survivalの保存経験を使う。
既存の調達時間・不確実性は必要量の見積もりに反映される。
局所実験のexpected_dailyという将来収穫量の直接加算は未接続。
未来に必ず食料が得られるとは仮定しない。

現在の食事価値は維持。新しい備蓄評価は、当日の取り置きとその先3区分で
在庫を一度だけ消費する近似。保存率の低い物から使い、残量へ次区分の
主観保存率を掛ける。不足の正規化二乗と必要加工手間を評価する。
TRADE_STOCK_RULE: days=3、shortage_weight=1、effort_weight=.1。
食事相当量は既存food_securityに合わせ完成品1、加工可能材料.65。
未知食品は備蓄供給に数えない。作業設備や時間配分を含む詳細調理計画ではない。

取引のsecurity項をこの予測差へ置換し、別建てのwaste_reliefは0にして
保存効果の二重加点を防ぐ。現在の味・関係・援助等の項は残す。
通常提案/返答/対価・加工品の同意評価に共通のvaluation経由で作用する。
一食目的の呼びかけ品目選択にもstock_futureを加える。
予測材料はFOOD_SECURITY_RULES.forecast_interval_us間隔で再利用し、
候補ごとの交換後在庫だけを評価する。通常動作を固定で増やす設定ではない。

## 30日条件

前回future-products-30の入力を複製、初期から30日。
人間A/B/C/D、動物OFF、seed20261007、資源量・再生・初期研修は前回維持。
加工中交渉、合意後待機・質問、完成後履行、睡眠の視覚的候補除外を含む最新ソース。
追加はtrade_stock_outlook=true。所持品公開化や資源増量はしない。
出力予定: C:/Users/ken_m/Documents/Codex/stock-outlook-30-20261129。
入力: C:/Users/ken_m/Documents/Codex/stock-outlook-30-input-20261129.json。
取引成立/失敗、呼びかけ品目、備蓄差、身体、処理時間を評価する。

検査: 既存492＋備蓄接続8項目PASS。備蓄不足時の正価値、保存性の差、十分な量で飽和、二重加点防止、呼びかけ候補への接続を確認。加工品履行の591項目もPASS。
