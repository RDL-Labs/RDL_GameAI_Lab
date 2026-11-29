# 対価未提示でも、受取側加工の材料で返答する

開始HEAD: 96e794e。
`configured_camp_trade_interest` のopen_terms分岐で、directだけでなく
recipient_processingも交渉参加候補に残す。
本人の在庫、想起できる品目、呼び手が公開した加工可能入力の条件は維持。
未知の食品・非公開の相手在庫を追加参照しない。

暫定固定の会話アダプタ内の変更。scene.camp_trade_open_terms=trueと
scene.camp_trade_processing=trueで作用し、通常の交渉へ引き継ぐ。
返答時に所有権・身体・資源量は変えない。対価と提供の可否はその後の交渉で判断する。
供給側に無償の加工を開始させるsupplier_processingは今回追加していない。
受取側が加工する材料提供と、加工労働の受諾を分離する。

## 検査

camp_trade_processing_checks.jl: 関連490項目PASS（新規7項目を含む）。
対価未提示・受取側加工可能なら返答し、会合の受渡対象が原料、目的食品が加工品になる。
返答だけでは在庫を移さず、供給側へ加工タスクを設定しない。

14日目はhuman-meal-odor-60-20261129の13日末保存状態から再実行。
元の凍結ソース・保存状態は変更せず、実験コピーのcamp_trade_calls.jlだけを差し替える。
再現コマンド: camp_trade_audit_replay.jl BASE OUT 14 recipient-material。

## 同じDの14日目

出力: `C:/Users/ken_m/Documents/Codex/camp-material-day14-20261129`。

- us=229459000000: Dが加工ドングリを要求、対価未提示、生ドングリを自分で加工可能と公開。
- 翌秒: Cは生ドングリ5個を所持し、recipient_processingで返答。
  input=3、output=4、cost=0、wanted=nothing、stage=terms_pending。
  変更前は同じ条件でinterest=nothing、返答0だった。
- D側meeting成立。us=229523000000にproposal_evaluated selected=item_offer。
- ただしCは229470000000から自分の食事用加工を開始。
  Dのconfigured_work_waitはentries=1、ticks=67、released=1。
- us=229587000000でexpired_meeting。Cの加工完了は229589000000。
  正式提示記録・成立はこの日に0。返答・会合・提示候補までの改善と、取引成立は分ける。
- 返答直前（us<229460000000）の全イベントは変更前再実行と一致。
  返答後は行動が変化するため、一日全体の一致は要求しない。

残課題: 提示前待機と会合期限128秒の接続。忙しさで待機している間に会合が失効する。
今回この期限・待機ルールや、busy受信後の再検討は変更していない。
