# 合成勾配への接続・迂回判断の全体監査

2026-12-03追記：旧 `night_fear` の帰還抽選とH注入を通常LWから撤去した。
以下の旧夜間恐怖の記述は監査当時の状態。現行の入力互換・検査は
[旧夜間恐怖の撤去](LW_Night_Fear_Retirement_20261203.md)を参照。

2026-11-29。調査基準 `dc3f4090416a67d72c4af6615ea508301856d4f7`。
ユーザー方針：このAIの判断は合成勾配を基本とし、それ以外の固定判断や専用の決め打ちは仮置きとする。
今回の変更は本記録、共通方針、開発・設定経路の注意事項のみ。実行コード・入力・保存状態は変更しない。

同日後続更新：以下の表は上記基準時点の監査記録。T03の援助品先頭選択とT04の対価なし売却評価は、
その後の[売却・自発援助の合成勾配接続](LW_Sale_Aid_Compound_Selection_20261129.md)で変更した。
残る入口・学習・領域間比較の制約は同文書で分離している。

## 結論

**現行AI全体が合成勾配へ統一された状態ではない。人間側の各領域内では共通評価が進んでいるが、
その前後の目的決定・候補除外・領域間優先・継続制御には専用判断が残る。**
兎の状態機械、捕食者の旧H方式、猛禽の固定行動列も別枠で残っている。

問題は関数の存在ではなく、何を比較し、どの時点で候補を失うかである。
末端で `choose_method!` を呼んでも、そこへ一つの候補しか渡らなければ他の関係と比較できない。
逆に、予測や効用を関数で計算し、共通評価へ成分として渡す処理は必要な実装である。
専用関数、argmax、if、設定フォルダー内という形だけでは問題箇所と判定しない。

優先するのは、(1) 人間の領域間優先列、(2) 欲求から取引候補までの足切り・先行一本化、
(3) 目的と記憶経路候補の固定条件。その後に動物の状態選択、H、認知停止・注意の共通化を扱う。
件数を増やすために全ての門を外すのではなく、保持する制約と仮の選択方針を分けて順番に移行する。

## 範囲と確認方法

- 通常Julia LWの `lw_day`／`run_integrated`、人間の判断・学習・観測、設定経路、
  LW接続の兎、動物長期ランナーの捕食者・猛禽について、入口・候補・選択・上書きを静的に追跡した。
- ファイル一覧は decision 48、learning 41、perception 15、simulation 8、configured_paths 103、
  ecology 39、body 13、world 19、計286個のJuliaファイル。これは所在を調べた母集団であり、
  全ファイルの全分岐を精読・実行した件数でも、非合成判断の件数でもない。
- 人間の代表設定は `C:/Users/ken_m/Documents/Codex/fresh-food-30-20261129/input.json`。
  本文の「代表条件」はその指定を現在のソースへ適用した場合の接続を指す。
  元実験の凍結ソース・結果・チェックポイントは変更せず、今回発火回数を再計測していない。
- 動物は `experiments/lw_wildlife/crossing_longrun.jl` の構築・呼出しも確認した。
  代表の人間30日入力は動物OFFなので、動物の所見を同実験での発火と解釈しない。
- 過去Python、過去CPU派生実験の全経路、API個体・言語局所ランナーの全分岐、GUIは今回の詳細監査外。
  通常LWに接続した呼びかけ・人物確認・交渉の入口は含む。全入力の動的網羅ではない。

読んだ基準： [共通方針](RDL_Common_Relational_Policy.md)、[設定経路](RDL_Configured_Paths.md)、
[速度調査の注意](LW_Performance_Investigation_Lessons_20261104.md)。
過去の[行動経路監査](LW_Action_Path_Duplicate_Audit_20261126.md)は現行ソースで確認し直し、
既に撤去した処理を現役の問題へ戻さない。

## 分類の基準

|区分|扱い|
|---|---|
|共通合成・予測の成分|関係・身体・費用・見込み差を評価へ渡す実装。専用の近似式や初期係数は暫定でも、関数であること自体は迂回ではない|
|候補前の方針|価値が低い、空腹でない、別候補がある等を理由に、比較前に別の行動を消す。共通化の主対象|
|優先・上書き|先に行動を返した領域が勝つ、選択後に別の目的へ切り替える等。仮の制御として明示する|
|遂行・計算の近似|選んだ計画の継続、候補上限、観測間隔、認知停止。全てを撤去せず、再検討条件・省略範囲を明示する|
|世界・身体・プロトコル制約|衝突、所有権、資源保存、行動不能、実際の加工材料、双方の同意、観測可能範囲等。認知の合成値が高くても破ってよいものではない|
|互換・未接続|関数が残っていても通常呼出しがないもの、別フラグで無効化されるもの。現役と分ける|

「隔離済み」は最終仕様という意味ではない。また設定フォルダーには、世界条件や共通評価へ接続した
アダプターも含まれるため、103ファイルをそのまま固定行動103件とは数えない。
以下の優先度は設計移行の順序であり、不具合の確定やCPU負荷順位ではない。

## 人間：目的・手段・移動・休息

|ID・優先|所在・現在の接続|残る判断・区分|
|---|---|---|
|H01 最優先|[day.jl:1000](../../src/lw/simulation/day.jl#L1000)、[食事:1019](../../src/lw/simulation/day.jl#L1019)、[援助:1105](../../src/lw/simulation/day.jl#L1105)、[取引:1123](../../src/lw/simulation/day.jl#L1123)|安全、研修・援助継続、食事、応答、日課、援助要請、自発援助、取引、移動という順序で先に返ったplanを採用。領域内の合成評価はあっても領域間の比較はない。通常ループ内にある未隔離の優先列。代表条件でも複数領域間で有効|
|H02 高|[return_purpose.jl:3](../../src/lw/configured_paths/return_purpose.jl#L3)、[呼出し:875](../../src/lw/simulation/day.jl#L875)|return/night期または荷量6以上から帰還開始、帰着・荷下ろしまで保持。独立OFFはなく常時接続。後段の上書きがあってもreturn_hintの材料に残る。隔離済みの固定目的選択|
|H03 高|[routine_actions.jl:6](../../src/lw/configured_paths/routine_actions.jl#L6)、[接続:1060](../../src/lw/simulation/day.jl#L1060)|夜間拠点休息、返答待ち、帰還先の収納／休息、近距離採取を直接決める。configured_routine_actions既定true、代表条件true。単一候補で共通loopを通す場合も代替比較にはならない。隔離済み|
|H04 高|[day.jl:1260](../../src/lw/simulation/day.jl#L1260)、[1284](../../src/lw/simulation/day.jl#L1284)、[1297](../../src/lw/simulation/day.jl#L1297)|目標可視時は一般目印や新規記憶経路の生成範囲を狭める。ただしactive経路ありなら可視でも記憶経路側を検討。経路候補あり＋親loopのHが閾値未満なら新規chunkを省き、chunk候補があれば新規simulateを省く。費用削減と手段の先行決定が一体。代表条件で接続。実際に有利な迂回を落としたかは未計測|
|H05 高|[mb_routes.jl:140](../../src/lw/learning/mb_routes.jl#L140)、[mb_chunks.jl:113](../../src/lw/learning/mb_chunks.jl#L113)、[mb_map.jl:158](../../src/lw/learning/mb_map.jl#L158)、[mb_sleep.jl:38](../../src/lw/learning/mb_sleep.jl#L38)|reserve引数<=20またはstrain>=.8で記憶移動候補を消す。実歩行可否とは別の固定方針。引数の実体はbody_energyの総素材投影であり、旧独立reserveでも糖だけでもない。代表条件のactivity_capacityではstrain=0なのでstrain門の発火は限定的|
|H06 中|[mb_routes.jl:200](../../src/lw/learning/mb_routes.jl#L200)、[群重み:215](../../src/lw/learning/mb_routes.jl#L215)|親Hから継続・再確認・修正・変更の群重みを作る。候補をゼロ確率にする門ではなく共通評価に入る専用prior。候補自身のH以外に継続方針を決める暫定式として管理。代表条件で接続|
|H07 中|[mb_daily_plan.jl:162](../../src/lw/learning/mb_daily_plan.jl#L162)、[daily_delivery.jl:32](../../src/lw/configured_paths/daily_delivery.jl#L32)|食料／帰還の目的集合、日境界の締切、64秒間隔、終了後の滞在が専用日次計画。daily_delivery既定OFF、代表条件ON。仮置きの宣言はあるが制御の一部がlearningに残る。計画保持・見積固定と、日課の固定目的を分離する対象|
|H08 中|[activity_capacity_lw.jl:30](../../src/lw/configured_paths/activity_capacity_lw.jl#L30)、[day.jl:934](../../src/lw/simulation/day.jl#L934)|continue/home/sleep_then_home/sleep_hereの独立選択で帰還・restを上書き。帰還中のcontinue除外、帰着後の睡眠、固定期間も残る。activity_capacity既定false、代表条件true。身体の実行限界と休み方の判断を分ける。隔離済み|
|H09 中|[task_focus.jl:36](../../src/lw/decision/task_focus.jl#L36)、[task_interrupt.jl:13](../../src/lw/configured_paths/task_interrupt.jl#L13)、[day.jl:641](../../src/lw/simulation/day.jl#L641)|釣り・加工・拠点休息の計画を保持し、64秒レビュー等まで通常観測・判断を省略。作業進捗と不安から割込み半径を決める。task_focus/rest_task_focus/task_interrupt_shieldは既定true。遂行継続は必要だが、注意遮断・解除の専用方針は一部隔離の仮置き|
|H10 中|[sleep_gate.jl:6](../../src/lw/configured_paths/sleep_gate.jl#L6)、[day.jl:616](../../src/lw/simulation/day.jl#L616)|夜間拠点restから朝まで外界認知を止めrestを実行。sleep_external_gate既定true、代表条件true。身体の睡眠作用とは別の固定継続・入力遮断。家屋・身体容量側の睡眠との接続を含めて整理する対象|
|H11 中|[personal_house_idle.jl:41](../../src/lw/configured_paths/personal_house_idle.jl#L41)、[day.jl:1167](../../src/lw/simulation/day.jl#L1167)|用事完了・身体要求<=.35等から自宅へ向かい到着後rest／認知停止。自宅座標の初期知識、最接近方向、要求増加・通信等での起動は専用規則。personal_house_idle既定false、代表条件true。隔離済みの帰宅・注意配分の代用で、要求や未完了の義務を無視してよいという設計ではない|
|H12 中|[fire_rest.jl:7](../../src/lw/configured_paths/fire_rest.jl#L7)、[day.jl:1173](../../src/lw/simulation/day.jl#L1173)|焚火／自宅の効用と距離費用を専用2択で比較し、128秒等の間は継続。既知座標・安全度1を初期設定で与える。fire_rest既定false、代表条件true。複数成分は合成しているが、一般の場所MB評価ではない。弱い引力という成分と、固定の候補・知識・遂行を分ける対象|

H05の身体参照は [human.jl:17](../../src/body/human.jl#L17) の糖・脂肪・アミノ酸・利用可能組織と活動消耗の投影。
実行可否は [同:40](../../src/body/human.jl#L40)、activity_capacity時のstrain互換値は [同:76](../../src/body/human.jl#L76)。
名前だけで「旧身体モデルが動いている」と判定しない。

## 人間：食事・加工・援助・取引

|ID・優先|所在・現在の接続|残る判断・区分|
|---|---|---|
|T01 高|[food_desire.jl:191](../../src/lw/decision/food_desire.jl#L191)、[day.jl:1019](../../src/lw/simulation/day.jl#L1019)|食事要求なし／摂食不可の条件で、廃棄・保留以外を除外。摂食不可は身体制約だが、加工まで除くことは目的範囲の方針。共通分布の独立抽選自体を非合成とせず、前段の門・上位優先・試行との接続を監査する|
|T02 高|[social_response.jl:3](../../src/lw/decision/social_response.jl#L3)、[保持費用:65](../../src/lw/decision/food_body.jl#L65)|援助応答は身体要求・不安・困窮・関係の専用合成式。応答ごとに新loopを作り、具体的な資源移転前後の取引評価や持続する方法MBとは異なる。通常コード内の部分統合。2026-11-30に[固定提供＋1を撤去](LW_Aid_Response_Motivation_20261130.md)し、既存の可視衰弱による評価を局所検証。相手からの依頼という文脈を維持した評価材料の共通化は残る|
|T03 高|[visual_aid.jl:51](../../src/lw/decision/visual_aid.jl#L51)、[同:66](../../src/lw/decision/visual_aid.jl#L66)|自発援助の品は手持ち先頭、手持ちがなければ倉庫の最初の可食品。手持ち先頭が不可食でも後続の可食品を探さない。その後securityと困窮・関係・別waste relief等で専用評価。品目比較とstock-outlook／腐敗利益の重なりは要確認。二重計上の実発生は未測定。人間関係有効・昼間・先行planなしで接続|
|T04 高|[camp_surplus_local.jl:5](../../src/lw/configured_paths/camp_surplus_local.jl#L5)|売却候補はtotal>0へ修正済みだが、security/expiry必須、可食限定、在庫−1で対価なしの評価が残る。売り募集と無償放出が同じ形。生魚の加工必要性は売却不能を意味しない。camp_trade_surplus既定false、代表条件true。隔離済み|
|T05 中|[trade_request.jl:41](../../src/lw/decision/trade_request.jl#L41)、[meal版:93](../../src/lw/decision/trade_request.jl#L93)|異なる購入品目をargmaxで一件に絞ってから買い／売り／保留比較へ渡す。通常版はweight>0も先行条件。同一関係内の数量最適化とは区別する。味見・食事観測からの想起境界は維持し、知識入口の不足は別課題にする|
|T06 高|[negotiation.jl:8](../../src/lw/configured_paths/negotiation.jl#L8)、[item_social.jl:315](../../src/lw/decision/item_social.jl#L315)|逆提案が一件でもあれば拒否候補を消す。configured_negotiation既定false、代表条件true。調整を優先する仮置きとして宣言・隔離済みだが、継続費用や不安との打切り比較を迂回する|
|T07 中|[item_social.jl:137](../../src/lw/decision/item_social.jl#L137)、[同:218](../../src/lw/decision/item_social.jl#L218)|alive・strain<.8・damage<1を要求し、strain>=.8等では交渉全体を止める門。生命・実行能力と方針閾値を分ける。別途、用途差ON/OFFで合成値の許容帯が>0／>=−.01と変わる。後者は非合成ではなく、共通評価後の入場規則として管理する|
|T08 中|[camp_trade_calls.jl:81](../../src/lw/configured_paths/camp_trade_calls.jl#L81)|買い募集の支払品を「渡しても食料不足が増えない」で先に限定。欲しい品の受領による補償はこの段階に入らない。実交換はgive/want両方の合成なので入口と尺度が違う。対価未定での募集開始をどう見積もるかがT04と共通する課題|
|T09 中|[item_social.jl:349](../../src/lw/decision/item_social.jl#L349)、[同:372](../../src/lw/decision/item_social.jl#L372)、[同:400](../../src/lw/decision/item_social.jl#L400)|所有物先頭4、可視候補先頭8、上位32案等の探索上限。ρ・経験とは別の固定計算幅として明示する。食品最大4個は世界側プロトコルにもあるため、認知側だけで一括撤去しない|
|T10 中|[camp_trade_processing.jl:6](../../src/lw/configured_paths/camp_trade_processing.jl#L6)、[day.jl:1017](../../src/lw/simulation/day.jl#L1017)|取引加工はretrieve→work→deposit、本人が空腹でない等の専用開始・優先。camp_trade_processing既定false、代表条件true。約束の遂行は必要だが、継続費用・中断との比較は仮置き。材料・設備・完成判定は世界制約として保持|
|T11 維持・近似管理|[social_relations.jl:139](../../src/lw/learning/social_relations.jl#L139)、[trade_investment.jl:3](../../src/lw/learning/trade_investment.jl#L3)|関係の係数、将来返報の初期予測・残差・睡眠強化は専用式だが、想起した経験から共通勾配へ成分として入る。関数という理由で除去せず、予測尺度・二重加算・学習契約を検証する|
|T12 後段の仮置き|[assisted_feeding.jl:6](../../src/lw/configured_paths/assisted_feeding.jl#L6)、[day.jl:1689](../../src/lw/simulation/day.jl#L1689)|選択済みgive後、行動不能の受領者を自動摂食させる補助。既定ON。援助意思の強制ではなく実行動作の代用であり、将来の介助MBへ移す。二重適用防止や摂食容量は維持する|

T04は今回の直前の[売却ゲート修正](LW_Surplus_Compound_Gradient_20261129.md)で発見した残課題。
「腐敗回避の別加点が0だから候補を消す」条件は撤去済み。今回それを再び現役として数えない。
また「未知の食品も全種類走査して候補に戻す」「他人の非公開在庫を読む」は解決策にしない。
現行 `open_stores` の既定はfalse（[day.jl:464](../../src/lw/simulation/day.jl#L464)）。
古い文書の公開倉庫trueは、その当時の条件である。

### T03・T04の後続移行（2026-11-29、開始35bb091）

T03は可食種類を列挙し、本人の材料・不足・観測困窮・関係・将来の共通合成評価で継続と比較する方式へ変更。
選択種類は取り出し後と実転送まで保持し、別waste reliefの重複加点を避ける。
T04は本人の観測済み原料も対象に、希望条件／成功した交換条件／無償放出を比較する売却見込みへ変更。
対価を実在庫へ加えず、実際の合意と移転は既存交渉で確認する。
詳細と局所検証は[変更記録](LW_Sale_Aid_Compound_Selection_20261129.md)を参照。
呼びかけのHは任意のexchangedを成功とする近似で、実対価の見込み差は未学習。
買い手側の想起・原料評価、T02・T05・T06・T08、H01は今回の移行対象外である。

同日後続（開始5f9166a）：上記の成立statusだけによるH更新を、
[成立見込みと実対価見込みの二台帳](LW_Trade_Call_Outcome_H_20261129.md)へ移行し、局所検査を実施した。
呼びかけ時の本人評価を固定し、対応する本人通知から得た実利と照合する。
配線・検査結果は同文書を参照。監査全体や残る領域間優先が移行済みとは扱わない。

## 動物：状態選択・対象選択・上書き

|ID・優先|所在・現在の接続|残る判断・区分|
|---|---|---|
|W01 高|[herbivore/decision.jl:1](../../src/ecology/herbivore/decision.jl#L1)、[approach.jl:25](../../src/ecology/herbivore/approach.jl#L25)|兎は危険→睡眠→満腹休息→草量で採食→探索のFSM。RabbitApproachPolicyもこの状態選択を呼ぶ。通常ecology内にある未隔離の固定判断|
|W02 高|[LWGrazing.jl:138](../../src/ecology/lw_grazing/LWGrazing.jl#L138)、[reaction:10](../../src/ecology/directional-vision-cpu/trial.jl#L10)、[上書き:103](../../src/ecology/motion-vision-cpu/Herbivores.jl#L103)|人・捕食者の最寄り可視対象へ距離・接近条件で逃走／警戒を直接上書き。3tick逃走・10tick警戒等。見えるという観測仕様だけでなく、対象との関係に依存しない行動決定。configured外の重要例|
|W03 高|[approach.jl:32](../../src/ecology/herbivore/approach.jl#L32)、[rabbit_exponential_candidates.jl:14](../../src/lw/configured_paths/rabbit_exponential_candidates.jl#L14)|独自セルH、距離見込み、局所到着H解除、独自softmax。既定指数候補は低Hで粗順位上位1件となり、n==1ならcover bonus前に確定。候補数増加自体は合成完了の証拠ではない。指数幅は隔離済み、本体は通常ecology|
|W04 高|[predator_cognition.jl:27](../../src/ecology/lw_grazing/predator_cognition.jl#L27)、[predator_local_hunt.jl:31](../../src/lw/configured_paths/predator_local_hunt.jl#L31)、[predator_pursuit.jl:15](../../src/lw/configured_paths/predator_pursuit.jl#L15)|捕食者のBasicLoopはh_mode=:legacy。親H／decision_Hの温度作用が残る。共通APIを使うことと、人間の見込み差方式へ移行済みは別。未移行は既存文書でも宣言済み|
|W05 高|[predator_food_demand.jl:11](../../src/lw/configured_paths/predator_food_demand.jl#L11)、[predator_cognition.jl:59](../../src/ecology/lw_grazing/predator_cognition.jl#L59)、[predator_idle_gate.jl:5](../../src/lw/configured_paths/predator_idle_gate.jl#L5)|不足−費用が非正なら狩り・餌場・渡河候補を消す。休息需要帯で休息も除外し、idle条件で再判断停止。物理不可ではなく必要度の足切り。身体版長期系で接続。一部は通常cognitionに残る|
|W06 高|[predator_local_hunt.jl:131](../../src/lw/configured_paths/predator_local_hunt.jl#L131)、[predator_pursuit.jl:81](../../src/lw/configured_paths/predator_pursuit.jl#L81)|最寄り／既存の一頭へ対象を先行固定し、局所半径外はCHASE。共通選択はその後の一頭への手段間に限る。追跡期限も暫定。local未処理の旧捕食FSMへの戻りもある。隔離・宣言済み|
|W07 中|[rabbit_local_rho_experiment.jl:29](../../src/lw/configured_paths/rabbit_local_rho_experiment.jl#L29)|粗候補なしのH>=1で細探索、32方向×4半径から専用score最大の経由点。通常Approach接続で既定ON。世界の草・幾何参照も含む暫定近道として宣言済み。共通のρ選択ではない|
|W08 中|[predator_rest_place.jl:3](../../src/lw/configured_paths/predator_rest_place.jl#L3)|休息場所は共通分布を計算するがargmax一件だけを残す。single_rest_place既定true。後段の全体選択前に休息場所間を決定的に絞る。隔離済み|
|W09 中|[prey_scent.jl:71](../../src/lw/configured_paths/prey_scent.jl#L71)、[predator_search_expansion.jl:18](../../src/lw/configured_paths/predator_search_expansion.jl#L18)|最大匂い一件でheading上書き、区画120tick不成果なら600tick除外、手掛かりなし3回で探索半径下限32。長期ランナーのcautious＋mind経路で接続。匂い観測自体と専用操舵・除外を区別する。隔離済み|
|W10 中|[wildlife_reproduction.jl:45](../../src/lw/configured_paths/wildlife_reproduction.jl#L45)、[rabbit_nest_preparation.jl:82](../../src/lw/configured_paths/rabbit_nest_preparation.jl#L82)|子の実energy・位置・血縁から最不足の子を決め、母体不足なら採食、足りれば子へSEARCH。警戒との二項比較、巣選びの専用softmaxもある。繁殖ON時の認知代用。妊娠・出生・乳変換という身体／世界過程とは分ける|
|W11 明示仮設|[raptor_trial.jl:142](../../src/lw/configured_paths/raptor_trial.jl#L142)、[scan:96](../../src/lw/configured_paths/raptor_trial.jl#L96)|木で休む→観察→狩り→現地食事→帰木のFSM。空腹・明るさ・危険距離の閾値、獲物score最大選択、失敗対象除外・木の巡回。MBなしと明記済み、長期ランナー第17引数で有効（既定OFF）。全体が仮設であり未隔離バグとは区別|

捕食者・猛禽の個体数連動出入り、初期配置、資源再生、栄養倍率は世界・実験条件として別管理する。
身体の行動不能、衝突、草の比例配分、捕獲成立の世界確率、資源保存も上表の認知判断と混同しない。

## 観測・記憶・共通器での追加確認

|ID|所在|判断|
|---|---|---|
|C01|[goal_arrival.jl:24](../../src/lw/decision/goal_arrival.jl#L24)、[home_distance.jl:16](../../src/lw/perception/home_distance.jl#L16)、[rho_map.jl:28](../../src/lw/perception/rho_map.jl#L28)|到着確信.75、矛盾H8、冷却60、近距離10/12、不確実性3、確認中／停止時fineなどは専用モード・解像度規則。観測された位置の更新式と、いつ確認へ資源を使うかの方針を分ける。goal_arrivalは行動を直接一つに固定せず候補／priorを追加する部分もある|
|C02|[sleep_maintenance.jl:5](../../src/lw/learning/sleep_maintenance.jl#L5)、[sleep_action_model.jl:38](../../src/lw/learning/sleep_action_model.jl#L38)|未使用2/3日で休眠、活動32件上限、context完全一致で再起動という旧記憶運用。条件付きの暫定索引方針。代表条件はmb_sleep ONのためday:168で無効化される。現在の主睡眠機構の問題として扱わない|
|C03|[basic_loop.jl:90](../../src/lw/decision/basic_loop.jl#L90)、[relational_gradient.jl:3](../../src/lw/decision/relational_gradient.jl#L3)|priority＋学習強度−自身H＋観測prior、確率化、遷移前後の効用差と費用を扱う共通器。関数そのものは必要。候補材料・尺度・上流の門が統一されている証明にはならない|
|C04|[incidental_items.jl:224](../../src/lw/decision/incidental_items.jl#L224)、[food_security.jl:234](../../src/lw/decision/food_security.jl#L234)|拾得観測の間隔はHと身体圧の専用式（2〜32秒）、社会注視は直近64秒の交流相手を優先し、なければ表情／距離最大の相手。行動前の注意資源を配る近似方針であり、視野・遮蔽という観測制約とは別。常時全観測へ戻す必要はない|

代表条件の通常人間loopはprobabilistic=true、h_mode=:forecast_difference。
親H温度はmodern時1であり、`method_choice`のargmaxは主に診断用、実選択は`choose_method!`の抽選である。
同一関係内の数量・幾何候補を `relational_best` で代表化する処理も、argmaxという理由だけでは撤去しない。
全候補の常時総当たりに戻すと処理負荷が増えるため、必要な候補範囲と再検討条件を別に設計する。

## 無効条件・撤去済みを区別する

|経路|現在の条件|
|---|---|
|旧拠点休息固定報酬・旧movement_inertia|[day.jl:171](../../src/lw/simulation/day.jl#L171)でeffective=false。古い入力がonでも再有効化されない。歴史用定義は残る|
|旧食品専用取引|[day.jl:472](../../src/lw/simulation/day.jl#L472)で通常controllerなし。旧定義は隔離、通常LWの並行稼働と数えない|
|旧food_preparationのeat/rest→process→retrieve|[food_preparation.jl:3](../../src/lw/configured_paths/food_preparation.jl#L3)。food_desire無効時のみ。代表条件の現行食欲経路とは別|
|fatigue_forecast・embedded_rest|独立継続／休息、帰還OR等の専用判断が残るが、代表条件はactivity_capacity=trueなので不実行。入力のembedded_rest=onだけで有効としない|
|night_fear・security_explore|夜間恐怖からの帰還確率、食料不安からの帰還解除も別の判断として残る。前者は代表条件OFF、後者はfood_security_provision=trueで旧分岐不実行。Hから目的を直接切り替える専用経路として条件を分けて管理|
|旧body_purposeラッチ|[day.jl:884](../../src/lw/simulation/day.jl#L884)の !hunger_forecast 条件。代表条件はhunger_forecast既定trueなので不実行|
|safety_methods|hazard_mode時は他目的に優先する専用系。代表条件はsafety_methods=continuousでもhazards=offなので不実行|
|旧sleep_actions／sleep_maintenance|[day.jl:168](../../src/lw/simulation/day.jl#L168)でmb_sleep時に無効化。指定値と実効値を分ける|
|兎の旧H20入口|指数候補方式が既定ONなら [rabbit_food_pressure_experiment.jl:80](../../src/lw/configured_paths/rabbit_food_pressure_experiment.jl#L80)で迂回。旧閾値を現行既定の説明へ戻さない|

`gradient_roll`も単一候補の継続になるが、既に選んだ移動の遂行と再検討であり、
新しい目的を常に固定選択することとは異なる。監査対象は継続する根拠、矛盾・停止・超過での解除、
新たな要求への応答である。継続を全て毎tickの選び直しへ戻す必要はない。

## 次の変更の進め方

1. **領域間の比較境界を明示する。** H01を中心に、食事・取引・休む等が先行条件だけで
   決まる箇所を分離する。観測、候補の構築、選択、試行開始を混ぜず、候補を集めるために
   各plannerを呼んだだけでRNG消費・経験更新・約束が発生しない構造を検討する。
2. **直近の取引の門から小さく移行する。** T04の売り募集と具体的な譲渡判断を分け、
   T05の品目一本化、T08の対価候補、T06の拒否消去を別々に検証する。
   将来の交換利益は本人が知る経験から見積もり、未観測の支払品を確実な利益にしない。
3. **目的・場所・手段の評価範囲を保つ。** H02/H04/H05の条件を、物理可否と選好へ分ける。
   近隣採取の成功で親食料目的全体を成功にせず、枯渇地点の食料関係だけを弱め、帰路関係は残す。
4. **動物は別実験で段階移行する。** W01/W02の状態決定と危険上書きをまず明示し、
   W04のH移行と生態系の栄養・個体数調整を同じ変更へ混ぜない。猛禽FSMは明示した仮設として維持可能。
5. **省計算は共通化と両立させる。** 低負荷の継続・強い関係からの候補探索を残し、
   何が起きたら範囲を広げるかを設計する。全候補の同時常時計算を統一の条件にしない。

変更ごとの局所検査では、同じ観測と記憶から「生成前の除外理由→評価した成分→合成値→
候補確率→選択後の上書き→結果の帰属」を追う。未観測を不所持／価値ゼロにしない、
反対の勾配が増した場合に選好が変わり得る、実行不能は選ばない、同じ証拠を二重加点しないことを確認する。
共通化による行動変化は許容し、変更前との全行動一致を要件にはしない。
その後に通常の数日比較で生活・取引・処理時間を確認する。

## 今回の検証と限界

今回実施したのはソースの入口・条件・呼出先と代表入力の静的照合、文書リンク・差分の確認。
新たなシミュレーション、CPU計測、各門の発火頻度測定は行っていない。
したがって「非合成が全体の何％」「この門が取引不足の何件を起こした」等は不明である。
一覧は主要実行経路を横断した移行台帳であり、未掲載箇所がない保証ではない。
今後関連箇所を変更したときはこのIDと対応文書を更新し、静的懸念と実際の行動原因を分けて記録する。
