# 数値設定の配置と意味

## 季節島で選べる従来の4人設定

[island_human_profile](../../experiments/island_lw/life_human_profile.jl) の `ordinary` は、[通常LWの入力](../../experiments/fishing/inputs/shared-rod-20261207.json)にある認知側の設定値を再現する。
遅延・停滞・消費超過・矛盾の感度はA・Bが各0.5、C・Dが各1.0。移動継続で遠方の方位を使う距離設定は30。いずれも実験開始時の値で、島の地形や資源量の係数には使わない。
初期設定 `island` では全員が既定感度1.0で、この移動継続を使わない。[対応検査](../../experiments/island_lw/life_human_profile_checks.jl)で旧入力との一致を調べる。

## 採取継続と実食量の見込み

[HARVEST_INTAKE_RULES](../../src/lw/parameters.jl) は[採取後の判断](../../src/lw/decision/harvest_intake.jl)で使う認知側の暫定値。

- `unknown_return_seconds` は128世界秒。拠点を見通せない場合の加工見込みと共用する。日次計画が有効な経路では同計画の帰路見積もりを使う。
- 初回に前日分の食事記録が残っていれば、その食数に当日の残り時間の割合を掛け、身体からの見込みと平均する。研修の食事も本人の経験に含む。履歴欠落・食事なし・消化モデルなしでは身体側だけを使う。
- `learning_rate` は0.2。1日につき最初の見込みから後の食数の差を補正値へ反映する割合。短時間の見積もりには残り時間の割合を掛ける。初めに認識した在庫以上に食べた場合、予想より少なくても下方修正しない。消化モデルが無効なら実食数からの補正を行わない。
- `history_limit` は比較と日末の記録をそれぞれ直近64件に保つ。採取数や外出回数の制限には使わない。

## 思考中の歩行継続（2026-12-22、501日目の局所比較）

[実験専用の設定経路](../../src/lw/configured_paths/async_walk_probe.jl)の `ASYNC_WALK_LIMITS`。通常LWでは読み込まない。[人間4人の非同期実験](../../experiments/island_lw/README.md#life-async-walk)で `continue_walk=true` の時だけ有効。既定は無効。

- 観測から8世界秒（8,000,000 μs）を超えると打ち切る。目標・目印の残距離が1.25 LW以下になる一歩は新しい判断に委ねる。1歩ごとの距離短縮が `max(0.01, 0.25 × min(予測歩幅, 到達圏までの残距離))` LW以上を要する。距離と比率は既存の [gradient_roll](../../src/lw/decision/gradient_roll.jl) を参考にした暫定値。
- 目標が特定できない場合、実行方位が観測した歩行方向と同じなら、[移動観測](../../src/lw/perception/movement.jl)の通過確認済み1 LWまで。最初の1歩を含める。観測後にすでに移動していた場合、この区間は延長しない。
- 非同期の8ミリ秒設定は世界時計の実時間の刻み。観測の有効期間とは別に、最速進行との比較に使う。

## 覚醒中の目的別経路想起（2026-12-21）

[mb_goal_activation](../../src/lw/learning/mb_goal_activation.jl) は、人間の `mb_simulate!` で既存の探索開始条件を通った後に使う。新しい行動優先設定は設けない。

- 直接の到達記憶を1、同じ終点の成功経験を `(1+mb_chunk_depth)×mb_food_availability`、明示合流の入口を `(1+depth)/(1+cost)` とし、同じ場面には最大値を採る。空の食料場では経験からの強さが下がるが、直接の到達記憶の基準1は残る。食料は選択中の採取先との対応を要する。
- 1手ごとに場面照合と同型の支持度 `(1+実行標本+一致)/(2+実行標本+一致+不一致+実行失敗)` を掛ける。標本の少ない遷移を過信しないための暫定近似。既存の最大4手以内で最も強い連鎖を残す。本人の観測・学習で変化し、想起のたびに作り直す。
- 1分岐の想起本数は `min(8, mb_retrieval_budget(H))`。上限は従来の分岐上限、Hは覚醒探索に渡された親の値。H=2で1本、3で2本、4で3本、6で7本、7以上で8本。費用と行動の優先度に支持度を重ねて加算しない。睡眠中の整理は対象外。

## 人間LWの島の居住区（2026-12-18、選択式）

[ISLAND_DISTRICT](../../src/lw/world/island_district.jl) は初回の[生活試験](../../experiments/island_lw/README.md)用の暫定世界条件。鹿の ISLAND_TERRAIN の seed・区画幅2 LW・4096四方、ISLAND_YEAR の360日暦を共用する。

[地区の近傍索引](../../src/lw/perception/district_windows.jl) は `scene.district_windows`（地区で既定 true）で切り替える。[既存の障害物区画](../../src/ecology/herbivore/obstacle_grid.jl)の幅8 LWを共用。区画幅は計算用で、各視野・衝突半径は従来の定義を参照する。静的な配置から構築し、保存時に持ち越さない。

- 既定は東部の草地 (888,134) を局所 (0,6) に対応させ、128 LW 四方を有効にする。中心から6 LW以内の水・障害物を避けるため、条件に合わない場所は生成エラー。位置を動かしたり伐採したりしない。境界判定には従来の人間の衝突半径0.2 LWを使う。
- [夏の参加時の拠点](../../experiments/island_lw/README.md#camp-selection) は `SUMMER_CAMPS` の `east`（既定）、`coast`（1748,86）または任意の島の座標。東海岸は広場と見学路が陸上に収まり、果樹の多い候補を選んだ。海への進入は鹿と同じ区画衝突判定を使う。下見の結実予定は30日比較用に初日を除く29日分を集計する。
- 旧試験の拠点規模を踏襲。設営時の開始半径0.3 LW、身体初期値90、塔は北へ2 LW・高さ12・半径0.3、焚火は高さ6・半径1.2・光源16。加工所と廃棄所は東西に0.8 LWずつ、作業半径2.1。家と松明には既存の生成設定を使う。森林の木の高さは5〜9、岩は2 LW、半径は島から引き継ぐ。
- 木から1.4 LWの採取点は障害物から0.5 LW以上、他の採取点から3 LW以上離す。岸の釣り場の間隔は6 LW以上、既存の共有漁場半径7.5 LW、基礎確率0.10。初期量と容量は果実10・ドングリ14・魚4個/地点。粘土は CLAY_BANK の区間数×2地点を上限にする。
- 日生産量は容量の4%に果実は夏の重み、ドングリは秋の重みとそれぞれの地点の植生係数を掛ける。魚は容量の2.5%/日で一定。年内の端数を地点ごとに持ち越して整数化した暦を毎年繰り返す。初日は既定で1日目、初期在庫は満量。設定根拠は季節差を切り分けるための仮値で、収量や人口維持の較正は未実施。

### 林縁の木苺（季節島、任意接続）

- [BERRY_CROP](../../src/ecology/lw_grazing/berry_patches.jl) は森林に上下左右で接する歩行可能な草地区画ごとに確率1/8で1群落を置く。配置と結実日のずれは専用の種20261223と島の区画番号で決める。島の年内75〜120日目は3日おきに最大1食分、上限3食分。121日目に未採取分を損失へ移す。1食分は複数の実をまとめた仮の単位。
- [ISLAND_BERRY_PICKUP](../../src/lw/world/island_berries.jl) で人は赤い房を見て1食分ずつ摘む。採取後は既存の果実と同じ食品ID・味・栄養にし、2回目の日境界で腐敗。人の取り分はドングリと同じ要求量比例の抽選で整数にする。
- [外見の段階](../../src/lw/world/food_expiry.jl)は採取時の保存期間を使う。期間が1日を超え、残り日数がその半分を切り上げた日数以下なら劣化段階1。木苺は採取日は0、翌日は1。採取元の期間がない旧在庫は従来の品目別期間を使う。外見に期限や採取日は含めない。
- [DEER_BERRY](../../src/ecology/lw_grazing/deer_berry_forage.jl) の鹿の味は1.4、糖質・タンパク質・脂質の配分は85・10・5%。植物物性はセルロース0.08、木質化0.01、窒素0.40、抵抗0.05。一口の上限0.00625を他の餌と分ける。[局所試験](../../experiments/island_lw/README.md#berries)と[人が生活する島](../../experiments/island_lw/README.md#berry-life)で共通の仮値。通常の草やドングリの量は変更しない。

### 季節島の海岸での貝採り（2026-12-23）

[独立居住区](../../src/lw/world/island_settlement.jl)と[人と鹿の統合版](../../src/lw/simulation/island_life.jl)で、地区の新規生成時に海岸の採取点を追加する。収量・味・栄養はいずれもゲーム用の仮値。

- [ISLAND_DISTRICT](../../src/lw/world/island_district.jl) の `shellfish_gap` は貝の採取点同士の最小間隔10 LW。地区内で東西南北のいずれかに海が接する陸上区画の中心を使う。拠点中心から6 LWを超え、障害物表面から0.5 LW以上、既存の食料地点から3 LW以上離れた場所に限る。斜めに海が見えるだけの区画には置かない。
- `shellfish_stock` は初期量・上限ともに1地点3食分。1回の手拾いで1食分を得る。`shellfish_days` は基準4日。`shellfish_rate_tenths=(12,10,8,1)` で春1.2倍、夏1倍、秋0.8倍、冬0.1倍。1年360日を1日目から90日ずつ区切る。区画番号で初期の端数をずらし、毎日その季節の値を足して40単位で1食分を補う。満量で入らなかった食数は貯めない。未採取分は越冬する。
- 1地点の年間回復見込みは69.75食分。端数を引き継げるよう、4年279食分の予定を地区生成時に計算して繰り返す。独立居住区は日次再生が有効な場合、統合版は生活開始翌日以降、島の当日朝に合わせる。旧保存の360日表は従来の日付と回復量を維持する。[年間の局所比較](../../experiments/island_lw/shellfish_year.jl)を参照。
- [食品の定義](../../src/data/food_ids.jl)で生貝はID 9、焼き貝はID 10。生食不可。拠点で1食分を120作業tickで焼く。[加工練度](../../src/lw/game_rules/proficiency.jl)は魚と同じ `fish_cooking` を使い、手拾いでは釣り練度を上げない。採取した生貝・焼き貝の[期限](../../src/lw/world/food_quality.jl)は次の日境界。採取前の貝には期限を付けない。
- [身体モデル](../../src/body/digestion.jl)の `SHELLFISH_COMPOSITION` は1食40 Eを糖質15%、タンパク質75%、脂質10%に配分。焼き貝の基本の味は1.3。[出来立て補正](../../src/lw/game_rules/fresh_food.jl)は加工直後の＋0.5から1,800秒で線形に0まで下がる。[保存見込み](../../src/lw/learning/food_condition.jl)の初期値は生・焼きとも1日当たり0.5。個体が外観と経験から補正する。

### 季節島への生活参加（2026-12-20、段階5の初日試験）

- [教官引率](../../src/lw/configured_paths/camp_guide.jl) の `CAMP_GUIDE_RULES` は初日研修専用。集合1.25 LWは近接視覚に合わせ、先行2 LWで後続を待つ。1歩0.25 LW、障害物反発の範囲0.85 LW、見失った時は30度ずつ見回す。従来の身体条件（エネルギー正、負担0.8未満）と6地点各3回・正面±15度の視認を使う。出発後1,200秒まで、夜は打ち切る。コースの方位 `configured_camp_guide_heading` は北0度から時計回り。島の試験では塔を避けるため[局所で確認した](../../experiments/island_lw/life_tour_probe.jl)135度を指定。既定の `configured_camp_guide=false` では適用しない。

- [島の初日](../../src/lw/simulation/island_life.jl)は専用入口でだけ有効。通常の `run_integrated` は従来どおり。参加者用の時刻は0から始め、島の1日17,280秒に合わせる。東部の元の128 LW四方を生活範囲とする。
- [実験条件](../../experiments/island_lw/life_391.jl)は`LIFE_STARTS` で拠点中心 `(0, 6)` から南北±0.85 LW、B・Cは西0.65 LW、A・Dは中心と同じ東西座標に配置する。個人倉庫と教官の手元、加工設備が全員の近接範囲に入るよう、初回のA・Dだけを東0.65 LWから移した。[実演の視認検査](../../experiments/island_lw/life_seating_checks.jl)で変更前後を比較できる。身体初期値と人の乱数シードは独立居住区の初日と共通。拠点見学・教官の実演・教材支給・試食は既存の設定経路。見学以外に道順の指定はなく、固定の納品目標も設けない。
- 島の日初更新後、雪に覆われておらず、中心に既存の0.5 LWの空きがあり、手拾い1個分以上の落果がある区画を、人間用の採取点にする。距離1.25 LW以内かつ遮蔽なしの既存の手拾い条件を適用。鹿の採食で整数個の取り分が減った場合は人の利用可能数から除く。島の実際の残量は小数のまま。


### 個人の移動に合わせる読込範囲（2026-12-20、段階4の局所試験）

- [移動用の地形](../../src/lw/world/island_travel.jl)は `island_gathering` の `mobile=true` で有効。既定は無効。初期居住区と同じ一辺（東部は128 LW）で個人の足元に合わせて区画単位でずらし、島端では読込範囲だけを内側に寄せる。視力や目印の認識距離は変えない。
- 1秒に歩行か手拾いの一方。既存の `BODY_ACTION.walk_distance`（0.5 LWまで）、`HUMAN_COLLISION_RADIUS`（0.2 LW）、地表抵抗と荷重による費用を使う。島外・海・実障害物は通行不可。川は高抵抗。試験の行先・時刻は[再生入力](../../experiments/island_lw/journey_364.jl)だけに置く。


### 人と鹿の落果配分（2026-12-20、段階3の局所試験）

- [ISLAND_ACORN_PICKUP](../../src/lw/world/island_acorns.jl) は人の生ドングリ1個を地面の1.0採食量単位とする。既存の鹿側では1本の年間落果24を3回に分けるので、1回あたり人の8個分に相当する。人がまとめて拾う量の仮定。現実の1粒や身体エネルギーとは別の単位で、個体数を維持できるかの調整は未実施。
- 人は1人1秒に足元の1区画で1個まで要求。地面の残量が1個分未満、または積雪が既存の `ISLAND_WATER.snow_cover_mm` 以上（水量換算30 mm以上）のときは手拾い不可。雪に隠れた実も残量と劣化の対象。鹿の従来の採食条件は維持。
- 競合時は同じ単位に直した要求量を使い、人の合計取り分の端数を確率で丸める。上限は残量から取れる整数個。乱数は仮の種20261220、島の通算秒、区画IDから別に作り、要求順や鹿・天候の乱数に依存させない。詳細は[段階3の記録](../../experiments/island_lw/README.md#shared-acorns)。

### 東部拠点での相互観測（2026-12-20、段階2の局所試験）

- [ISLAND_SILHOUETTES](../../src/lw/perception/island_encounters.jl) の体高は鹿0.12 LW、人0.17 LW。四足と直立二足の特徴を区別するための暫定値で、年齢・個体差は未反映。距離倍率には使わない。
- [試験位置と向き](../../experiments/island_lw/encounter_checks.jl)は中心から5 LW、A東90度、B北0度、C西−90度、D南180度で静止。配置に人の衝突半径0.2 LWと鹿の既存の余白0.25 LWを使う。標準名簿と通常の配置は維持。
- 昼は人の動体センサー上限8 LW、鹿の外部刺激の視距離7.5 LWを含む。夜は対象の局所照度で倍率を決め、無照明時は人5%、鹿は既存の兎と同じ50%。人の動体判定は1秒の変位0.05 LW以上、鹿から見た人の移動は既存の鹿同士と同じく位置変化の有無で表す。

## 鹿の群れ（2026-12-15、局所）

- [河川試験の越冬記憶](../../experiments/deer_herd/README.md#winter-memory)（2026-12-19）。[DEER_BANK_WINTER](../../src/lw/configured_paths/deer_winter_memory.jl) は `:winter_banks` と `:winter_arrival` に限る暫定初期条件。既定は無効。季節4の1季分（90日）に相当する `food_days × DEER_PLACE.support_food` を前冬の経験量と仮定。既存の想起強度の上限に対して90/91。6群の設定値は島上のLW座標で、北部2群は同じ地点。年末以降の更新は通常の採食記憶に従う。`:winter_arrival` だけ、本人の移動積算と冬の採食記憶の中心との距離が `DEER_PLACE.radius`（64 LW）以下なら、同じ採食圏に到着したとみなして今冬の引力を止める。

- [水際の歩行と上陸](../../experiments/deer_herd/README.md#shore)（2026-12-18）。[DEER_SHORE](../../src/ecology/lw_grazing/deer_shore.jl) は鹿の暫定的な初期反応。各軸で `reach_cells=0.5` 区画先の8方向を調べる。直線岸の正面3方向の法線成分の和（1＋√2）で正規化し、大きさを1以下に抑える。直前の歩行方向の大きさ1を基準に、陸で水から離れる強さ `entry=1`、水中で岸に向かう強さ `landing=0.5`。渡り始めた後に引き返す力は弱めにした。通常の身体評価0〜100で不足率を求め、両方に「1＋`depletion_gain=1` × 不足率」を掛ける。季節限定の食欲補正は含めない。`SHORE_RESPONSE` の `gradient` と `recheck` は既定で有効。上陸完了の次の判断（1 LW秒後）だけ臨時再評価を加える。

- [雄の成長と母への追従](../../experiments/deer_herd/README.md#growth)（2026-12-17）。[DEER_GROWTH](../../src/ecology/lw_grazing/deer_breeding.jl) は仮の身体差。雄の安静・歩行・逃走の消費倍率は出生時1から成熟日齢360で1.10まで線形に上昇し、以後一定。初期の雄は成熟済み。母と識別したときの追加の重みは日齢360まで維持し、その後の360日で線形に消す。重み3→1、望む間隔1.8→4 LW、見失った後の接近の倍率1→0。雌は従来値。個体の係数は日初の経過日数で更新する。採食量・消化・反芻速度は据え置く。実測値への適合は未実施。
- [距離の集計](../../experiments/deer_herd/growth_audit.jl) は上記の比較専用。12 LW秒間隔の位置で判定し、近接8 LW以下、初期の雌全員から離れている状態は最短距離22 LW超。昼の詳細距離・仲間の距離を固定の物差しに使う。連続1 LW日以上と30日ごとの変化も併記する。視認や離脱の行動規則には使わない。

- [鹿の繁殖](../../experiments/deer_herd/README.md#breeding)はゲーム用の暫定値。[DEER_BREEDING_CALENDAR](../../src/lw/configured_paths/deer_rut.jl) は年内226日目を中心に最大30日に分散、超過時は日を共有。成熟雄の欲求は通年1。[DEER_LIFE](../../src/ecology/lw_grazing/deer_breeding.jl) は発情ピーク日に3 LW以内、通常の再選択間隔（12 LW秒）ごとに接触を数える。体力35以下で成立率0、75以上で体力補正1。接触600秒で時間補正0.5、最大成立率0.90。妊娠210日、母の負担は日末0.30ずつ計63。1頭ずつ生まれ、経過360日以上で繁殖対象。秋の受胎から翌春の出生、出生翌年の秋に初参加できるよう置いた。生態の実測値ではない。
- [BREEDING_TRIAL](../../experiments/deer_herd/breeding.jl) は行動20261215、地形20261216、発情順20261217、繁殖抽選20261218。既定で3年（1,080日）。局所の合格条件に出産数を使わない。

- [雄鹿の巡回の集計](../../experiments/deer_herd/rut_patrol_audit.jl) `PATROL_RULE` は行動に影響しない暫定値。既存の群れ集計に揃えた雌同士の連結距離は8 LW以下、接触は同じ雌2頭以上を120 LW秒以上（既存の再遭遇間隔）にわたり12 LW秒ごとに識別、群れの間を移ったとする変位は日中の仲間視認距離22 LW超。初期の群れ番号は混合の分析用に限る。

- [5群と雄3頭の初期配置](../../experiments/deer_herd/rut_patrol.jl)の `PATROL` は東部の陸上 (1240, 10) が中心。雌は半径100 LWの円周上の5地点に各6頭を半径3 LW、雄3頭は中心から32 LWに等間隔で配置。群れ間は相互視認範囲外、各群内は8 LW以内から始める。発情順専用の乱数は20261217。暦の秋の中心を挟む211〜240日目に1頭ずつ。移動の入力は前回の `RUT_YEARS` と同じシード・欲求。監査専用の事前位置・視認記録は通常の再選択間隔と同じ12 LW秒ごと。

- [雌3頭・雄1頭の3年試験](../../experiments/deer_herd/README.md#rut-years)の [RUT_YEARS](../../experiments/deer_herd/rut_years.jl) は行動シード20261215、東部の冬の餌場 (1240, −70) を初期配置の中心とする。雌2番の匂いは各年の秋の中心（年内226日目）をピーク初日とし、ほかの2頭の開始日は毎年試験年の外に置く。雄の探索欲求は通年1。すべて暫定条件。集計上の群れ再視認は2頭以上を同時に見ない状態が120 LW秒以上続いた後とする。30日ごとの表示は計測専用。

- [再訪後の探索の持続時間](../../experiments/deer_herd/README.md#rut-visit-h)。地点Hを使う実験では、空振りの確認から1 LW日（既存の再訪意欲の回復時間）かけて外向きの強度だけを線形に0まで弱める。別の空振りが確定するとその時点から再計算。場所への到着・目視不能・時間経過だけではHを解放しない。`fade_expansion=false` は時間による減衰を外す比較。

- [再訪後の地点H](../../experiments/deer_herd/README.md#rut-visit-h)（2026-12-16）。[DEER_VISIT_CHECK](../../src/ecology/lw_grazing/deer_encounters.jl) は暫定。再訪の区切りに遭遇と同じ120 LW秒を使う。識別可能な明るさ・距離・視線で中心を確認した累計12観測（通常の判断1区間、1 LW秒ごと）で空振り1件。見込みは地点の支持を `1+地点H` で割った値。空振りで見込みと実績0の差だけを加え、同地点での雌の識別で解放する。H=1で探索拡張は最大。[共通の指数型](../../src/common/relational_expansion.jl)（既定曲率3）の割合 f で、外向き勾配の範囲を詳細視野半径8から採食場所の半径64 LWへ広げる。強度は最大0.32に欲求と f を掛け、距離に比例して範囲の端で0にする。移動の上限や視力を変えない。

- [雄鹿の再訪](../../experiments/deer_herd/README.md#rut-visit)（2026-12-16）。[DEER_ENCOUNTER](../../src/ecology/lw_grazing/deer_encounters.jl) の暫定尺度。雌の識別には既存の詳細視野（昼8、夜4 LW以内）を使う。最終識別から120 LW秒以上空けば別の遭遇とし、雄の推定位置を昼の詳細視野半径8 LW以内でまとめる。最大16地点。遭遇 n 回の支持は n/(n+1)、場所由来の強度は最大0.32。最終識別と各場所への再訪のうち遅い方から1 LW日（17,280秒）で引力が線形に戻る。再訪のみでは支持は増えない。雄の欲求、既存の危険反応、歩行選択と方向の係数を別途適用。
- [VISIT](../../experiments/deer_herd/rut_visit.jl) は試験・集計だけの設定。最初の接触は通常の判断1区間（12秒）、遅い再登場は既存の匂い試験1区間後（1,800秒）。雌の出現時刻は雄の移動と独立。地点と各雌からいずれも22 LW超で翌朝を迎えた条件から、8 LW以内の再訪と2頭以上の同時視認を別に測る。

- [匂いの道の中点試験](../../experiments/deer_herd/README.md#rut-middle)の [MIDPOINT, LINE](../../experiments/deer_herd/rut_middle.jl) は集計・対照実験専用。最初に片側へ4 LW（1区画）、8 LW（嗅覚半径）以上進んだ向きを記録。人工の直線は東西の出発位置の中点に左右5区画ずつ、中央を含む11点。4 LWの通過時間を逃走速度から6秒とし、中央の時刻は準備時間の半分。通常の鹿の選択には渡さない。

- [雄の匂いの時間比較](../../experiments/deer_herd/README.md#rut-time)（2026-12-16）。[DEER_SCENT_TIME](../../src/ecology/lw_grazing/deer_rut.jl) は通常歩行を選び直す12 LW秒ごとに濃さを比較。前回から120秒以上空いたら比較しない。継続中は前の方向推定を毎回 `1−経過秒/120` 倍に弱める。感度の尺度は通常の1歩で生じ得る濃さの差 `0.22/8=0.0275`。この差で反応は最大の半分。雄の欲求と嗅ぎ慣れを掛ける前の濃さを使う。暫定値。

- [鹿の繁殖期の残り香](../../experiments/deer_herd/README.md#rut)（2026-12-16）。[DEER_RUT_PHASE](../../src/lw/configured_paths/deer_rut.jl) は個体別の発情開始からの相対日で、2日前0.2、前日0.5、当日1、翌日は1から0へ線形に減衰、他は0。雄の欲求は0〜1。季節や身体に連動させるまでの試験入力。
- [DEER_SCENT](../../src/ecology/lw_grazing/deer_rut.jl) は4 LW四方の区画ごとに最強の痕跡1点。逃走速度から5 LW秒ごとに記録、1日の1/4（4,320秒）で消失。8 LW未満で検知し、鮮度と距離で線形に減衰。2.64 LW以内でその雄の反応を抑え、離れてから120秒で回復。通常歩行の選択に最大4、方向に最大1.6を既存の合流・接近係数から借用。危険度1でどちらも0。いずれも暫定値。

- [季節移動の局所試験](../../experiments/deer_herd/README.md#migration)（2026-12-16）。[DEER_PLACE](../../src/ecology/lw_grazing/deer_migration.jl) は半径64 LW以内の最寄りの採食場所に実摂取量をまとめる。各個体が今季に保持する場所は最大16、満杯なら最小の場所を置換。季節末に摂取量最大の1か所を次の同じ季節に残す。想起の強さは最大0.32、安静1日分の草量で半分。中心から64 LW以内は距離に比例して弱まる。空腹・現在の草不足・直近の不成立Hの最大値から作用を20〜100%に調整し、危険度で弱める。
- [餌場の見込み差と探索](../../experiments/deer_herd/README.md#feeding-search-362)（2026-12-19、局所のみ）。[DEER_PLACE_SEARCH](../../src/ecology/lw_grazing/deer_migration.jl) は観測者別・季節別の想起地点に対する試験値。半径64 LW以内で歩行・採食の前に標準消費 × 個体の消費倍率 ÷ 標準草のエネルギー × 過去の摂取による支持率 × 身体要求（0〜1）を見込む。支持率は摂取実績 ÷（実績＋安静1日分）。実際に割り当てられた一口の場所記憶と同じ評価量を引き、胃の容量4で割った差をHに加えて下限を0とする。係数はゲーム上の近似。
- 想起の引力に `1/(1+H)` を掛ける。外向きの勾配は[共通の指数式](../../src/common/relational_expansion.jl)の比率 f（曲率3、`full_H=1`で飽和）で強さと範囲を広げる。半径は64から `outer=128` LWまで、強さは最大0.32 × f で外縁に向けて線形に弱まる。中心から8 LW未満は方向を安定させるため中心に向けても弱める。視界・歩行速度は従来どおり。
- [DEER_MIGRATION_GUIDE](../../src/lw/configured_paths/deer_migration.jl) は明示した教材への強さ0.36、経過年倍率1・0.5・以後0。春夏と秋冬で切替。行き先、母子の初期間隔、評価半径は [MIGRATION_TRIAL](../../experiments/deer_herd/migration.jl)。実験用の仮値で、実際の鹿の測定値ではない。

- [北海道型の島と四季](../../experiments/deer_herd/README.md#seasons)（2026-12-16、選択式）の数値は [deer_island.jl](../../src/ecology/lw_grazing/deer_island.jl) にある。実測値への適合は行っていない。地形は `ISLAND_TERRAIN` の一辺4096 LW、区画幅2 LW、地形seed 20261216。海岸線の頂点 `ISLAND_SHORE` は北西原点の千分率。尾根・鞍部・気候帯の位置も地図全体に対する相対位置で定義。最高標高2200m相当。集水区画が地図全体の0.13%以上で川、0.9%以上で太い川にする。北の湿原は川岸と同じ地表特性を持つ。陸上移動の消費倍率は出発区画で 1＋0.85×相対標高²。川では既存の水中速度・消費を使う。既定の島には適用しない。
- `ISLAND_TEMPERATURE` は北部・山地・西部・東部・南部・沿岸の春夏秋冬の気温目安（℃）。`ISLAND_YEAR` は360日周期、1日17,280 LW秒、各季の中心を46・136・226・316日目として余弦補間。雪の被覆率は−5℃以下で1、3℃以上で0。草の利用可能量は満雪で96%減。草の生育係数は0℃以下の0.22から15℃以上の1へ、乾燥による減少は25℃以下の0から33℃以上で79%へ連続変化する。湿原・川岸では乾燥の作用を80%緩和。森林の秋の下草補正は最大32%増。これらは世界の資源条件で、移動先の指示には使わない。

- [分裂後の草原試験](../../experiments/deer_herd/README.md#meadow)（2026-12-16）の `MEADOW` は引力3.2、群れの動きへの同期あり。島の3日末に、19頭群と14頭群の間の中心（−91, 130）から半径12または16 LW単位以内の通行可能な草地だけ残量・容量を4倍にする。前者は無人、後者は両群の端が届く条件。通常量と各7日比較。設計者が指定した局所地形で、鹿の観測範囲・移動目標・既定の地形は変更しない。

- [標準地形](../../experiments/deer_herd/habitat.jl)は `DEFAULT_SIDE=4096` LW単位で外海を含む。旧入力 `ORIGINAL_SIDE=128` の正の整数倍を指定可能。島の最小半径が中央の旧地形の四隅まで届くようにする（現設定で一辺384以上）。標準サイズでのみ島を既定とし、`island=false` で矩形に戻せる。`WIDE_SIDE=1024` は[旧境界比較](../../experiments/deer_herd/boundary.jl)の最大幅。`EDGE_BAND=1` は草区画の半幅未満に入った生存個体を移動後に数える診断専用。
- [島の海岸](../../src/ecology/herbivore/island.jl)は暫定の世界設定。短辺の半分に対して半径を `ISLAND_COAST.inner=0.58` から `outer=0.96` に正規化し、中央と周囲の海を確保する。角度4096標本で波を合成し線形補間する。`waves` は周回あたりの波数、相対振幅、位相（ラジアン）。2 LW単位の区画中心が半径を超えると外海。身体の余白は既存の0.25を使い、外海の区画に触れる移動を阻む。
- [静的障害物索引](../../src/ecology/herbivore/obstacle_grid.jl)の `OBSTACLE_BUCKET_WIDTH` は8 LW単位。局所比較で使った検索区画幅。知覚範囲を制限しない。視線は身体余白0、移動と足元は既存の0.25を含める。円の広域判定だけに丸め誤差対策の16 ULPを見込み、接触を含む最終判定は従来どおり。
- [警戒準備と逃走同期の比較](../../experiments/deer_herd/flight_day8.jl) は `step!` の `flight_mode` を既定の `:legacy`、準備のみの `:ready`、準備と同期の `:sync` で比較。後二者で前秒が警戒・逃走なら前秒の危険度を準備度とする。それ以外は0。動作を見分ける距離だけを `1 + FLIGHT.motion_detail_gain × 準備度` 倍にする。係数0.5は暫定で、夜間4〜6 LW単位。視界・遮蔽と母子識別の範囲は変えない。
- 近くの警戒姿勢から警戒への加点は `1 − 危険度` 倍にする。逃走中の実移動は別に集計し、`:sync` かつ `synchrony=true` で方向と逃走候補へ接続。走った個体の移動方角の単位ベクトルを既存の距離・母の重みで合計し、`CHOICE.half_support`（1）と重み合計の和で割る。自身が見た危険から離れる方向と合成する。方向の根拠は自己と仲間のベクトル長の大きい方を危険度で上限とし、`CHOICE.flight_risk + CHOICE.attention × 準備度` を掛ける。合成方向への仲間の正の投影に `CHOICE.synchrony × 危険度` を掛けて加える。仲間の逃走で危険記憶を更新しない。

[DeerHerd](../../src/ecology/lw_grazing/deer_herd.jl) の仮値。1 tick はLWの1秒。実測した鹿の身体値ではない。

- [鹿の三栄養素身体](../../src/ecology/lw_grazing/deer_metabolism.jl)（2026-12-17）。季節島で `--seasonal-macro` 指定時のみ。局所比較を引き継ぎ `DEER_NUTRITION` は消化した草1につき `BODY.yield × 1.03` E、糖・アミノ酸・脂肪に35・15・50%配分。1日は24時間に換算。安静分は従来の維持費に含め、地形負荷・雄の成長倍率も1回だけ計上。行動強度は安静0、逃走以上1。休息時に睡眠相当の組織修復。初期値と組織下限は共通の `MacroBody` と `MacroParameters`。採食圧・受胎条件には `BODY.energy_limit × (1 − √body_demand)` を渡す。妊娠で移す63 Eのうち組織下限を超える分は初期成獣の余力と同じ比率で配分する。

- `SENSE` は仲間の視認22、近くで姿勢・母を見分ける距離8、動く刺激の視認7.5、警戒声12。距離はLW単位。視覚は兎の広視野、静止物への距離補正と夜間係数を流用。警戒声は距離で線形減衰し12で強さ0。
- [母の連絡声](../../src/ecology/lw_grazing/deer_contact.jl)は局所試験で明示有効化。幼獣を最後に識別してから18秒を超えると、超過秒数を18で割った `u` に対して `4u/(1+u)²` で呼びかけの圧を計算。複数の子がいれば最大を使う。これに危険度の補数と発声後の回復率（通常の再評価間隔12秒で0から1に線形回復）を掛け、12で割った値を毎秒の発声確率とする。危険なし・回復済みでも36秒時点で最大1/12。群れの移動乱数とは別に抽選する。
- 到達は `SENSE.call_range` の12以内。相対音量1を[共通の音の減衰式](../../src/perception/sound_level.jl)で受音強度に換算（基準距離4）。`CONTACT.timbre_span` は声の特徴値の差0.2で類似度が1から0へ下がる幅。`CONTACT.sectors` は方角8分割。類似度×受音強度の平方根が最大の声の方角を使う。母の重み3、危険度の補数を掛け、18秒で線形減衰。母の再視認で消す。音量・特徴・方角は全て試作用の仮値。
- `HERD` は仲間との間隔4、母との間隔1.8、近接反発の距離1.3。母を最後に見た位置への引力は18秒で消える。
- [60頭の歩行同期比較](../../experiments/deer_herd/collective_walk.jl)（2026-12-16）では `build` の `attraction`（有限・非負、既定 `HERD.attraction=1.6`）を1.6、2.4、3.2に設定。歩行を選んだ後に、仲間へ向かうベクトルの係数として使う。
- `collective_walk`（既定false）は `synchrony=true` のときのみ有効。歩行のまとまりを毎秒、既存の `CHOICE.interval=12` LW秒を目安に指数平滑する。見えている仲間の距離・母子関係重みの合計を W、歩行方向の重み付き和を W で割ったものを v とする。W が0なら v はゼロ。個体ごとの履歴 m をゼロから始め、毎秒 `m += (v − m) / 12` で更新する。一致度は `clamp(v ⋅ m, 0, 1)`。歩行加点は `CHOICE.synchrony × (1 − 危険度) × 一致度 × W / (CHOICE.half_support + W)`。歩行時の整列には v の単位方向に一致度を掛けたものを使う。今見える歩行がゼロなら両方ゼロ。多数決の閾値や固定動作は設けない。
- `HERD.young_gaze_weight` は母が幼獣の所在を確認する視線の補正幅。仮値0.15ラジアン（最大約8.6度）。`bonds=true` で `young` に指定した子を識別した母に作用。最終視認からの経過秒数を同じ18秒で割った `u` が0と1の間だけ、通常の見回し方向に `0.15 × (1 − 危険度) × 4u(1 − u) × sin(最後に見た位置の方角 − 見回し方向)` を足す。複数の見失った子がいれば補正を平均する。再認識、記憶失効、危険度1で補正は0。視線の旋回上限は従来どおり。係数0で[比較試験](../../experiments/deer_herd/maternal.jl)ができる。
- `CHOICE` は個体別に位相をずらした通常の再評価間隔12秒と無次元の候補係数。警戒等の新しい証拠で随時再評価する。`BODY` は1秒あたりの移動・消費と草から体力への換算（3）。鹿の `bite` は1秒に最大0.00625（従来の1/4）。全量消化で安静消費を補うには約25%の採食時間を要する仮値。足元の草が一口に満たない場合の再評価・確保見込みにも同じ量を使う。第一胃の容量は草4。草の同時採食は共通配分。
- `RUMEN` は1秒の反芻で粗い草を最大0.00625細かくする。毎秒、更新前の粗い草の0.00025、細かい草の0.0009を発酵で利用。細かい草の0.00045が先へ進み、既に移った分の0.0025が吸収される。粗・細各1のときの定常供給が安静消費0.0047/秒に近くなる仮置き。糞への損失は未表現。
- 採食圧は胃の空き率 ×（0.18 ＋ 0.82 × 不足）。0.18 は `CHOICE.vacancy_drive`。体力の目標 `BODY.target=95` からの不足幅を `BODY.hunger_span=20` で割った値を x（下限0）とし、x ≤ 1 では不足を x、x > 1 では 1 ＋ (x − 1) / x とする。体力75を境に傾きを連続に保ち、さらに体力が減ると要求の伸びは緩やかになる。採食圧は1を超え得る。採食・草を探す移動に正、休息に負の方向で作用し、胃が満杯なら0。同期加点は別に合成する。
- 反芻は胃容量に対する粗い草の比率×`CHOICE.ruminate=8`。粗い草がないと反芻は候補外。各係数は仲間の動作と身体側の圧を比較するための仮値。
- 日常動作の同期は `CHOICE.synchrony=6` が加点の上限。`half_support=1` は同じ行動だけを観測したときに上限の半分になる距離・関係重みの合計。移動・採食・反芻・休息で証拠を分ける。危険見込みが増えるほど弱くなり、採食では一口の確保見込みと胃の空き率も掛ける。
- [実験条件](../../experiments/deer_herd/fixture.jl) にだけ初期位置、既知の母子関係、刺激の位置と時間を指定。群れの連結を集計する距離8は観察者側だけの設定。
- [幼獣を狙う捕食者の局所試験](../../experiments/deer_herd/predator_day8.jl)の `EXPOSURE` は観察180 LW秒、初期距離3.5と6。今回の夜間の鹿の刺激視認距離3.75を挟む設定。捕食者側のシードは20261215〜20261224。鹿と地形は全試行で同じ。視覚・接触判定は既存の放牧用捕食者を使用。
- [大型捕食者の比較](../../experiments/deer_herd/large_predator_day8.jl) では鹿から見た相対寸法 `silhouette_scale`（正の有限値、既定1）を仮に2とする。刺激の視認距離と危険度計算の基準距離にだけ掛ける。視野・遮蔽・接触・捕食者の速度は変えない。`LARGE_CASE.east_gap` は大型でも夜間視距離外から始めるためAの東10。初動は図の幅と同じ `TIMELINE_SECONDS`（18 LW秒）。選択には渡さない。

## 石場の局所試験（2026-12-14）

`STONE_SEARCH` は同時に見つかる石を最大4個、最後の探索から再抽選までを300シミュレーション秒とした仮値。再探索時に未取得分だけ分布へ戻す。期限内は空き枠だけ補充する。

[用途比較](../../experiments/craft/stone_choice_checks.jl)の仮評価は重量5以下から、形状×0.45＋大きさ適合×0.35＋硬さ×0.10＋粗さ×0.10−重量÷5×0.10の最大を選ぶ。石皿は平坦度と目標サイズ0.34、磨石は丸みと0.15。適合は目標からの相対偏差を1から引き、下限0とする。物性は全て既知とした。

[STONE_PROFILES](../../src/lw/world/stone_sites.jl) は地形差を確かめるゲーム用の一様分布。河原は大きさ0.08〜0.24、丸み0.50〜1、平坦度0.15〜0.85。岩場は順に0.15〜0.40、0.05〜0.65、0.20〜1。硬さと粗さは共通で0〜1。重量は大きさの3乗に仮係数100を掛けて携行負荷へ渡す。

## 素材の水分と乾燥（2026-12-28、局所）

[採取後の雨よけ](LW_Craft_Network_Plan_20261213.md#rain-shelter)は [個人宅](../../src/lw/world/personal_houses.jl)の屋根の中心と半径を共用。置き場の点が高さのある屋根の半径以内（境界を含む）なら直接の雨と日射を遮り、保管中の水分指標を保つ。外では置き場の区画の液体の雨量と蒸発要求量で１日１回更新する。屋根の所有者による違いはない。地面から離した所に置く条件。覆いまで見たかを表す `overhead_visible` は既定で無効。試験では前後とも有効にし、既存の距離・視野・遮蔽・明るさ・水分のρを適用した。

[空模様の観測](../../src/lw/perception/island_weather.jl)の `SKY_SIGHT.cloud_fraction` は雲が空を覆う度合いの暫定閾値（0.5、単位なし）。本人の区画で濃さが正の雲の `cloud_weight` を合算し、上限を１とする。日中に空が見え、区画で降水量が正なら「降水あり」。降水がなく覆う度合いが0.5以上なら「曇り」、未満なら「晴れ」。日射の低下には各雲の濃さも掛けるため、薄い雲の下では曇りに見えても明るい。観測機会 `sky_visible` は既定で無効。空が見えないとき、区画外、雲の状態を保持しない気象方式では未観測とする。[天気別の所要日数](LW_Craft_Network_Plan_20261213.md#sky-drying)は本人の観察で更新する。

[木についた枝の観察](../../src/lw/perception/island_branch.jl)の `BRANCH_SIGHT` では、近くで同じ対象を再び見たと仮定する手掛かりに、見える木の特徴、前後左右の相対位置（各0.25 LW刻み）、枝の相対サイズ（0.25刻み）を使う。実際の位置や枝の大きさをそのまま記憶しないための仮の分解能。可視範囲には既存の近距離作業観測を共用。[局所検査](LW_Craft_Network_Plan_20261213.md#passive-branch)の観測機会は気象更新と同じ１日１回。観測のない日をまたいで変化を認定しない。

[季節島の表面の湿り](LW_Craft_Network_Plan_20261213.md#branch-rain)を有効にした場合、[区画の更新](../../src/ecology/lw_grazing/island_vegetation.jl)で `SURFACE_WETNESS_MM=8` mm相当を上限とする。数日の晴天で乾くことを想定した暫定値。初期値０。１日ごとに前日値へ液体の雨量を足し、既存の気温・日照・雪被覆による蒸発要求量を引いて０〜上限に収める。地表の状態を表す指標で、土壌・積雪の収支には加算しない。[採取](../../src/lw/world/hearth.jl)では上限に対する割合を枝の含水割合とし、落ち枝は土壌の充満率との大きい方を使う。大きさに応じた含水上限は共通。

[共通計算](../../src/lw/world/moisture.jl)の `DRYING` は広げた状態の無風・日陰１秒を１とする仮の乾燥量。日照で毎秒＋２、風で＋１。熱が届く間は毎秒４で、日照と風は重ねない。枝は含水上限を大きさとし、水１単位あたり180加熱秒相当。粘土は水２単位で成形、１単位あたり日陰60秒。弱い加熱も乾燥を速める。熱段階３以上では従来どおり湿ったまま焼成できない。

`SIGHT` は含水割合が0.05以下で乾いた外見、細かいρでは2/3以上で濡れた外見。その間は湿って見える。中間のρは濡れと湿りをまとめ、粗いρでは未観測。着火には実際に乾燥した燃料が必要。[局所教材](LW_Craft_Network_Plan_20261213.md#branch-drying)は `BRANCH_FRAME_S=1` 秒で手の動きを示し、その後は既存の実演観測の最大間隔16秒で確認する。研修の観測上限は試験側で指定する。

## 教官の工程参照（2026-12-27、局所）

[設定経路](../../src/lw/configured_paths/concept_teacher.jl) は `concept_teacher` を指定した場合のみ。道具による着火には `starter_appearance` も必要。初回の `CONCEPT_TEACHER_RULES.first_trial_s=1` 秒は共通試行の最小見積もり。観察側は既存の `PEER_WORK_STAGE_SIGHT.near`、`PROCESSING_OBSERVATION_RULES` と光源視認を使う。[局所試験](LW_Craft_Network_Plan_20261213.md#concept-teacher)の３場面は１秒間隔。作業時間や技能に応じた成功確率は未設定。

## 火起こし道具（2026-12-27、局所）

[火床](../../src/lw/world/hearth.jl)の `starter_ember_s=1` は乾いた薪が燃え始める最小の熾火相当秒数。火起こしの作業時間は未設定。使用距離は直接分火と同じ `handoff_radius=1.25`。乾燥度の追加閾値や確率は設けない。[試験](../../experiments/craft/hearth_checks.jl)では拠点から0.25の地面に１組。ID 92、種類6は場面内だけの識別子。通常シーンの携行品一覧は増やさない。

## 松明・焚き火の世界側のρ（2026-12-27、局所）

[火の計算](../../src/lw/world/hearth.jl)で `kind=:hearth` は従来の火床、`:torch` は既存の [CAMP_TORCH_DEFAULTS](../../src/lw/world/camp_torches.jl) と同じ半径0.08、高さ1.4、炎の光量0.04。熾火も焚き火の光量の1/4に縮小。光の影響半径が半分になるので、熱の到達半径も仮に半分の0.625とした。範囲内の熱段階、乾燥・燃焼、灰、分火は同じ規則を使う。松明の製作や種類別の燃費差は含めない。

世界の `rho=:auto` は乾いた松明と `distant=true` の火を低、近くの焚き火を中、乾燥待ちがある火を高で計算する。区間ごとの加熱を受け取ると中以上、燃焼内訳を受け取ると高へ引き上げる。距離区分は局所試験の入力。新しい距離の閾値、更新周期、人物の判断の固定は導入しない。

## 焚き火の局所試験（2026-12-26）

[HEARTH_RULES](../../src/lw/world/hearth.jl) は世界側の仮のゲーム尺度。経過はLW秒、距離はLW座標。通常の中央焚き火と松明の設定はそのまま。個体の目的や補充時刻を決める値はない。

| 対象 | 暫定値・単位 | 試す理由 |
| --- | --- | --- |
| 枝と乾燥 | 枝の相対サイズ×480を整数に丸めた燃料。含水度0〜1×サイズ×180秒を切り上げて乾燥に必要な時間とする | 枝の差を残し、長く湿った枝は熾火だけでは乾ききらない場合を作る。弱い熾火も乾燥に寄与し、消火中は進まない |
| 燃焼と余熱 | 炎の1秒に燃料1を消費して熾火の残りを1秒増やす。上限120秒。燃料切れで毎秒1秒減り、残り30秒以上で強い熾火、1〜29秒で弱い熾火、0秒で消火 | 120秒の焼き作業に余熱だけでどこまで寄与するかを試す。乾いた燃料と残り1秒以上の火種がそろえば再燃 |
| 加熱と分火 | 熱段階は炎3、強い熾火2、弱い熾火1、消火0。半径1.25以内の設備で2以上なら焼く作業が可能。同時刻の火床間の分火も距離1.25以内 | 作業設備の近さを基準に仮置き。樹脂は既存の2以上、土器は3以上の連続180秒を使う。分火では指定した熾火秒数を元から差し引く |
| 発光 | 炎・強い熾火・弱い熾火の光源強度は0.16、0.0016、0.0001。半径0.20、高さ0.50の非固体。消火時は光源なし | 既存の照明計算で影響半径8、0.8、0.2となり、調理可能でも周囲は見えにくい条件が生まれる |
| 木灰 | 燃料60ごとに1単位、端数は次に繰り越す | 同じ枝から複数回の回収を試せる単位。既に回収した分は差し引く |

試験では樹木生成seed 20261005、初期の熾火30秒を基本とした。枝の含水度と投入、分火、作業は[試験側の指定](../../experiments/craft/hearth_checks.jl)。既定の火床は冷えている。

## 籠の局所試験（2026-12-14）

`src/lw/world/basket.jl` の `BASKET_RULES` は骨組みに蔓3本、編み込みに長草6束、容量は粘土3塊。材料不足と4塊の分割運搬を検査する仮値。重量や含水量による荷重の差は未評価。

## 土器の局所試験（2026-12-13）

`src/lw/world/materials.jl` の `CLAY_RULES` は工程の境界を試す仮値。粘土1塊に水2単位で成形可能。熱段階3未満では60秒ごとに水1単位が蒸発し、焼成の連続時間は途切れる。乾いた状態で熱段階3以上が180秒続くと硬化する。湿ったままの高熱は処理を保留する。器形の焼成品は水4単位まで保持できる。

## 共有釣り竿（2026-12-07）

`scene.fishing_rod_item_id` は省略時 `nothing`（竿不要の従来挙動）。
指定時は正の整数の既存・未消費物品IDを要求し、手持ち所有者だけが釣りを実行できる。
`configured_paths/fishing_tool.jl` の `CONFIGURED_FISHING_TOOL_RULES` は
接近距離 `1.25` 世界単位、本人の制御記録上限 `64` 件。
用途・拠点の共同置場・取得と返却は初期知識/暫定設定経路で、釣果率や報酬の値ではない。
物品の重量・所有・移転可能性は通常の物品世界へ委ねる。

今回の入力は種類 `5`、実物ID `201` を一本、拠点 `(0, 6)` に置く。
brown、size `0.8`、mass `0.4`、光量 `0` はゲーム世界の仮設定。
基本種類表には追加せず、この入力の `item_kinds` で定義する。
`acquisition_targets!` の `fishing_available=true` は既定互換のAPI引数で、
本人の観測から利用不能と分かった場合に `false` を渡す。
不足を釣場の不成果Hや捕獲失敗へ変換しない。
[接続・所有条件・検査範囲](LW_Shared_Fishing_Rod_20261207.md)を参照。

## 取引の成功経験研修・局所（2026-12-07）

`configured_trade_success_training_setup(false)` が既定。ON時は参加者、source、
開始/終了μs、最大step数を必須指定する。公開capは通常提示量の範囲0〜4。
記録は有限course内で最大step数まで保持する。このadapterは局所用で、通常dayへは下記の別adapterで接続する。
`experiments/teaching/trade_success_fixture.jl` の `TRADE_SUCCESS_FIXTURE_RULES` は
5×60秒の語彙観測、300秒から試食、310秒から接触、身体日17,280秒、
身体初期化入力`reserve=70`、余剰12個、公開上限4個、品質2の局所教材条件。
`trade_success_run.jl` の `TRADE_SUCCESS_LOCAL_RULES` は8round、128秒間隔、
逆役65秒後、応答1秒間隔の各3step。64秒の通常開始間隔と30秒提示期限を変更しない。
受諾率/報酬の上書きではなく、有限の対面機会の設定。
[結果と限界](LW_Trade_Success_Training_Local_20261207.md)を参照。

## 取引成功経験研修・通常接続（2026-12-07）

`configured_paths/trade_success_runtime.jl` の `TRADE_SUCCESS_RUNTIME_RULES`。
`scene.configured_trade_success_training=false` が既定。明示ON時だけ有効。
`configured_trade_success_training_day` は既定で語彙研修日数+1（通常6日目）、
`configured_trade_success_training_duration_seconds` は1,024秒、
`configured_trade_success_training_stock` は各人12個。夜開始が先なら有限窓を短縮する。
名簿順にAB/CDを組み、奇数番へ焼魚、偶数番へ果実を一度だけ配る。
本人による教材公開は1種類・最大4個。通常開始間隔64秒、制御記録上限128件。
集合半径・到着許容・身体要求上限は既存の `SOCIAL_LEARNING_PARENT_RULES` を共用する。
供給は資源台帳に記録し、受諾・実移転・通常学習は強制しない。
`daily.trade_success_training.total_counts` は開始からの累積値で、日ごとに加算しない。
[接続・試験条件](LW_Trade_Success_Training_Runtime_20261207.md)を参照。

## 表情の距離・ρ観測と確認（2026-12-06）

`configured_paths/communication_expression.jl`の`COMMUNICATION_FACE_RULES`。
距離尺度2世界単位、ρの基底0.25（ρ自体は0〜1）、粗い観測境界0.12。
6特徴の境界は眉上げ/眉寄せ0.65、目/口の開き0.50、口角0.40、頬0.70。
量子化の4/8段階は既存`BODY_APPEARANCE_RULES`を再利用。9形状の数値は表出の暫定原型。
物理距離・視線・顔向き・照明で解像度を制限し、未観測を0や意味ラベルへ置換しない。

`facial_communication_repair.jl`の`FACIAL_COMMUNICATION_REPAIR_RULES`は既存教示の
初期見込み0.55、確認費用0.08、注視費用はその半分、公開会話の参照窓3秒と記録上限を共用。
これらは主観効用・初期感覚の仮設定で、表情理解を学習済みとする値ではない。
`scene.facial_communication_repair=false`が既定。通常LWへの接続には
`social_vocabulary_training`と`negotiation_observation_learning`が必要。
`facial_communication_runtime.jl`の`FACIAL_COMMUNICATION_RUNTIME_RULES`は、
参加の身体要求上限0.35を既存の語彙会議、近接距離4を作業観察、
会話窓128秒を呼びかけから再利用する。1回の向き直り上限90度。
身体要求は上限を超える場合に参加しない。会話窓は128秒以上で終了する。
元の取引期限とは別で、期限を延長する値ではない。いずれも暫定の参加制御。
[局所の条件と検証](LW_Facial_Communication_Local_20261206.md)、
[通常接続と10日試験](LW_Facial_Communication_Runtime_20261206.md)参照。

## 時間見込みの余白（2026-12-05）

`src/lw/parameters.jl`の`TIME_FORECAST_RULES`。時間はシミュレーション秒。
初期余白は中心の0.5倍・最低4秒、中心の正規化下限1秒、成功経験の中心/散らばり更新率0.2。
経験後の幅は名目所要時間に対する散らばりから算出し、未達は上側の下限資料として保持する。
次の成功観測で未達の仮下限を整理する。これは保証区間・統計的信頼区間ではない。

再検討の時間残差粒度は0.25（超過時間/中心）。中心・上限ちょうどでは時間理由の再抽選なし。
上限超過0.25単位で再検討の機会が生まれるが、終了や候補変更は強制しない。
採取と受講の時間Hへ同じ粒度を適用。外部の要求pressureの従来比較は別で維持する。
初期値は粗い認知の暫定係数、既存予測可能性モデルの幅0.5/更新0.2と同程度の近似。
特定の果実へ到達するための固定動作・優先順位は追加しない。
詳細と既存の専用時間式に残る範囲は[LW時間見込み](LW_Time_Forecast_Margin_20261205.md)参照。

## 受講中の「習う」親MB（2026-12-05）

`social_teaching_course` ONの受講中に適用。`SOCIAL_LEARNING_PARENT_RULES`は初期価値4
（既存加工研修の親価値）、固定見積120秒（従来の提示窓）、身体中断境界0.8
（既存の睡眠を起こす要求境界）、集合半径0.55/到着許容0.12（既存会議設定）を共用する。
近接移動距離1.25・最大歩幅0.5は既存の拠点内接近と同尺度の暫定値として明名化する。
受講位置・目的の登録・継続価値と保留0の比較は暫定設定。見積以内で再抽選しない。
自身の授業実行時間が見積を超えた残差を自身のHにし、食事等の中断時間を数えない。
教材提示は120秒のまま、開始済みの教え合いは親の見直し/終了または夜まで継続可能。
新しい語や成功を配布しない。保存先は本人mapの`social_learning_parent`。

## 教え合う初期研修の通常LW接続（2026-12-05）

`scene.social_teaching_course=false`。既存社会語彙研修・交渉観察学習ONを要求。
研修窓120秒/日・5日・視認距離4・聴覚減衰・教示選択と学習係数は既存設定を使う。
日/題材あたり1課程で保留は終端。翌予定復習は新しい操作IDの課程。
交換/受諾/拒否/待機の語の直接教材は名簿先頭のみ、後続者は他者の実演から学ぶ。
[実装・検証](LW_Teaching_Course_Runtime_20261205.md)。

## 初期研修での教え手交代（局所、2026-12-05）

`configured_teaching_course_setup!(states, false)`が既定。
`SOCIAL_TEACHING_COURSE_RULES`は既存の初期研修期間5日、1日86,400秒、記録上限を共用する。
開始/終了時刻はμs、開始を含み終了を含まない。参加順・題材は明示教材設定。
教える選択の重みや学習係数は追加せず、`NEGOTIATION_REPAIR_RULES`をそのまま使う。
音声導入と実演を分け、本人の新発話が理解された後に次の相手へ教え手を交代する。
初期研修処理を利用する局所課程で、通常LWの時間割への接続は未実施。
[条件と結果](LW_Teaching_Course_Local_20261205.md)参照。

## 分からない反応・相手による教示（局所、2026-12-05）

`configured_negotiation_repair_setup!(state, false)`が既定。社会語彙と交渉観察学習が必要。
`NEGOTIATION_REPAIR_RULES`：成功見込み0.55、教示費用0.08、継続中の対話の効用単位1、
直前対話の参照窓3秒、予測範囲3秒。費用に身体要求ぶんを追加。いずれも作者設定の初期見込み。
窓と予測範囲は同値でも別の意味なので別フィールド。記録上限は既存128件を共用。
知覚範囲・語の学習係数・H選択式・所有権条件は変更しない。通常LWの毎tick進行は未接続。
[条件・固定scaffold・検証](LW_Negotiation_Teaching_Local_20261205.md)。

## 加入者の初期語彙除外（2026-12-05）

`scene.symbol_unseeded_actors=[]`が既定。列挙した個体だけ食品初期語と日記構成の初期4語を注入しない。
学習済み語を削除する設定ではない。通常の観察学習・使用・自作命名は継続する。
未知/重複IDはエラー。[追加30日実験](LW_Newcomer_Observation_30d_20261205.md)参照。

## 交渉動作語の観察学習（2026-12-05）

`scene.negotiation_observation_learning=false`、既存の社会語彙機能ONが必要。
手の動作の視認距離は既存`PEER_WORK_SIGHT_DISTANCE=4`世界長単位、視野・遮蔽・照明・
聴覚減衰・語の支持/H/睡眠保持は共通処理を使用。診断記録は既存128件。
新しい学習係数や交渉頻度の保証は追加しない。公開動作の分類は教材と同じ暫定固定。
[条件と検査](LW_Negotiation_Observation_Learning_20261205.md)。

## 通常交渉の学習済み動作語（2026-12-05）

`negotiation_language.jl`は既存`social_vocabulary_training=false`のON時に有効。
発話・受信・再送記録は既存`SOCIAL_VOCABULARY_TRAINING_RULES.records=128`を共用し、
聴覚・語の支持/H/忘却・数量選択の係数は変更しない。待機語は新しい待機期限を作らない。
動作→意味への設定対応と公開条件の読取りは認知学習と区別する。
[接続と局所検査](LW_Negotiation_Learned_Language_20261205.md)。

## 語彙関係の忘却を緩和（2026-12-05）

`SYMBOL_FORGETTING_RULES.retention`を0.8から0.95へ変更。未使用の語と本人MBの
関係支持を、睡眠完了の整理１回につき５％減らす。除外下限0.1、１日最大１回、
使用済み・未決試行の保持は従来どおり。語彙の共通設定であり、研修語だけの特例ではない。
初期支持1・使用なしなら下限を初めて割るのは11回から45回になる。
支持加算や非活性リンクの自動復活は追加しない。暫定の認知モデル係数で、実測生理値ではない。
[保存状態からの局所比較](LW_Slower_Lexical_Forgetting_20261205.md)。

## 拠点名・取引語彙の5日研修（局所、2026-12-04）

局所版は`configured_paths/social_vocabulary_training.jl`を明示includeして検査した。
`configured_social_training_setup!(state, false)` が既定、本人MB言語が必要。
`SOCIAL_VOCABULARY_TRAINING_RULES` は days=5、day_us=86,400,000,000μs、
各教材rounds=2、教材間隔1,000,000μs。期間末は含まない。1〜4日目は段階教示、
5日目以降は全語復習。3日へ短縮すると未実施教材が残る。
日数と時刻は局所教室の日程で、通常生活の経過・身体消費を代行しない。
語形/支持/H/睡眠保持/音の減衰は既存symbol・alphabet設定を共用し、上書きしない。
仮の拠点名は「ひだまり」、六つの取引語と動作分類は同ファイルの教材表へ隔離。
教示語を聞き手の意味表へコピーせず、本人が観測した拠点・動作のMBへ結びつける。
診断履歴上限は既存symbolの128件を共用。教示の重複IDは研修状態に保持する。
局所取引probeの比較在庫は8個、提示各1個、味例は1.0/0.2、
返答待機の比較費用0.002、既存の受諾許容帯−0.01を共用する。
`SOCIAL_VOCABULARY_TRADE_PROBE_RULES`に隔離し、通常取引の係数は変更しない。
[条件・検査・通常接続との境界](LW_Social_Vocabulary_Training_Local_20261204.md)。

同日後続の通常LW接続：`social_vocabulary_runtime.jl`、
`scene.social_vocabulary_training=false`、`social_vocabulary_training_days=5`、
`social_vocabulary_camp_name="ひだまり"`。日長は通常LWの`clock.day_us`を使う。
公開枠120秒・教材slot8秒・注視角45度・身体要求上限0.35は既存`SYMBOL_MEETING_RULES`、
各人各教材1日2frame上限は既存研修の`rounds`を再利用する。
`SOCIAL_VOCABULARY_RUNTIME_RULES.max_distance=12`は既存`social_sight`の視距離上限と
同じ世界長単位、`frame_us=1_000_000`は通常LWと同じ1秒の公開frame。
有限の教示機会であり、5日間の生活停止・習得保証・語の再注入ではない。
語彙支持/H/睡眠保持の係数は変更しない。
[観測境界・記録・未接続範囲](LW_Social_Vocabulary_Runtime_20261204.md)。

## 日記執筆による語彙関係の保持（2026-12-04）

既存の日記ON経路で `written` 使用を記録し、発話・聴取と同じ睡眠保持を使う。
この実装時点では`SYMBOL_FORGETTING_RULES`の未使用保持率0.8・除外下限0.1を変更せず、
日記用の支持加算・報酬・H係数を追加しない。使用した語と意味の組だけを次の整理で保持する。
読み出し・再保存・改訂は作用なし。[記録と二重適用防止](LW_Diary_Lexical_Use_20261204.md)。

## 組み合わせと議事録の通常LW接続（2026-12-03）

`scene.symbol_diary_combinations=false` / `scene.symbol_diary_teacher_minutes=false` が既定。
本人語彙日記と教官API会議が必要。組み合わせONでは四つの行為・段階語と概念を
`owner-action-stage-initial-v1` として一度だけ与え、初期支持は既存値2を共用する。
本人の保持経験を分類へ接続する近道であり、自然な意味獲得ではない。
周期・議題数・API上限は下記既存設定を共用し、新しい判断係数は追加しない。
[条件・記録・検査](LW_Diary_Combinations_Minutes_Runtime_20261203.md)。

## 教官の観察者用議事録（2026-12-03）

`configured_symbol_teacher_minutes(...; enabled=false)`が既定。通常LWは上記フラグで接続。
`CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES`は既存教官の最大8議題・3要求・出力1600tokenを参照。
会議後の公開確認・採用結果を普通の日本語へ要約し、本人MBには戻さない。
新しい判断係数はない。要求versionは`public-meeting-observer-minutes-v1`。
[入出力・検査・保存](LW_Teacher_Minutes_Local_20261203.md)を参照。

## 未使用の組み合わせの提案・局所限定（2026-12-03）

教官APIの `allow_new_combinations=false` が既定。明示ONだけで、公開された構成の
各部品の既知語から新しい語列を許可。通常LWも組み合わせON時だけ指定し、OFFは従来v5。
`symbol_combination_local.jl` の各局所入口も `enabled=false`、通常LWはincludeしない。
語数・語形・構成支持・解釈・H更新は既存symbol系の定義を共用し、係数は増やさない。
行為/段階の概念と初期語彙、比較提示の固定教材は局所fixtureで明示する。
要求versionは `public-topic-japanese-novel-composition-v1`。
[条件・検査・実API結果](LW_New_Combination_Local_20261203.md)を参照。

## 日記の発表合意会・教官API（2026-12-03）

`scene.symbol_diary_teacher_api=false` が既定。既存教官と本人語彙日記が必要。
`SYMBOL_DIARY_MEETING_RULES` は period_days=3、max_topics_per_actor=2。
日末の仮想教室で、直近期間の発表候補を各自最大2件選ぶ暫定設定。
`symbol_diary_meeting_period_days` / `symbol_diary_meeting_topics_per_actor` で指定可能。
移動・時間・身体消費は未モデル化。日記の行動・結果を公開特徴へ射影する規則も暫定固定。
APIは既存モデル `gpt-4.1-2025-04-14` を使い、`symbol_diary_teacher_model` で指定できる。
`CONFIGURED_SYMBOL_TEACHER_RULES` は最大8議題/一括要求、最大3回（初回+語形修正2回）、
最大出力1600token。語形は既存のひらがな/英語プロファイル定義と検査を共用する。
教官要求規約は `public-topic-japanese-composition-v5`。公開特徴の日本語説明は
`configured_paths/symbol_teacher_context.jl` に暫定固定として隔離し、未知コードは不明のままにする。
一語の1〜4拍は変更せず、公開済みの複合表現を最大4語で許可する。
語数上限は既存 `SYMBOL_EXPRESSION_RULES.max_terms` を教官と本人で共用し、定義だけを
`learning/symbol_expression_rules.jl` へ分離した（initial_support=2も変更なし）。
普通の日本語・既知構成を優先する指示と、語形/衝突/公開構成の検査を分ける。
語形修正時は検査済み提案を保持し、その語を別議題の新しい固定候補へ重複登録しない。
詳細は[日記の発表合意会](LW_Diary_Teacher_Meeting_20261203.md)。

## 日記での暫定命名（2026-12-03）

`SymbolDiary.diary_compose!(...; name_missing=false)` は既定OFF。
明示ONで、日記へ出そうとした本人の未命名MBだけを既存 `symbol_name!` へ渡す。
語形は下記の既存プロファイル・最大4拍・衝突試行数、初期支持は既存命名の1関係単位を再利用。
新しい判断係数・固定報酬・Hの更新値は追加しない。
通常LWは `scene.symbol_diary=false` と `scene.symbol_diary_naming=false` が既定。
日記ONには `symbol_mb_language=true`、命名ONには日記ONが必要。
日末1回、本人に残る語使用・最終実食・各(action,outcome)の最新1例を選ぶ暫定固定経路。
認知停止中は作成しない。執筆の世界内時間・消費は未モデル化。
[通常接続の範囲・保持費用・検証](LW_Symbol_Diary_Runtime_20261203.md)を参照。
[目的・由来記録・検証・撤去方針](LW_Diary_Provisional_Naming_Local_20261203.md)を参照。

## 基本六語の初期知識（2026-12-02）

`scene.symbol_starter_vocabulary=true`を明示した場合のみ、人と教官へ初期語彙を追加。
新規状態はOFF、省略/nullは既存設定を保持。`symbol_mb_language=true`が必要。
`SYMBOL_STARTER_VOCABULARY_RULES`のversionは`food-composition-v2`、supportは2関係支持単位。
これは作者指定の初期知識量で、観測・実食回数ではない。
語形は初回適用時のプロファイルから選ぶ。再設定・復元・忘却後も再注入しない。
名詞3語と修飾3語は`SYMBOL_STARTER_LEXEMES`、六食品への組合せは
`SYMBOL_STARTER_VOCABULARY`へ隔離した。旧`food-six-v1`の保存状態は自動変換しない。
`SYMBOL_EXPRESSION_RULES`はmax_terms=4、initial_support=2。前者は初版の構文・計算上限、
後者は一般の構成関係登録の暫定支持量で、実観測2回ではない。
各単語の1〜4拍制限と、表現全体の最大4語を区別する。
[範囲・設定例・検査](LW_Starter_Vocabulary_20261202.md)。

## 呼び名の語形プロファイル（2026-12-02）

`scene.symbol_word_profile` で `hiragana`（初期既定）/ `english` を選ぶ。
省略・nullは既存状態の設定を保持し、新規・旧設定なし状態はhiragana。
`SYMBOL_WORD_ENGLISH_FORM_RULES` は1〜4音節、32種類の語頭・5母音・19種類の語尾の
暫定組合せ。音節は書字母音1個を含むモデル単位で、日本語の拍と同一ではない。
衝突回避16候補は既存 `SYMBOL_WORD_FORM_RULES.collision_attempts` を共用する。
辞書・意味・判断係数は増やさず、全語形を受信し、本人MBで意味を学ぶ。
設定は所有者・教官の保存状態とsnapshotに保持。[切替・制限・検査](LW_Symbol_Word_Profiles_20261202.md)。

## 呼び名のひらがな・最大4拍（2026-12-02）

`configured_paths/symbol_word_forms.jl` の `SYMBOL_WORD_FORM_RULES` は
`min_moras=1, max_moras=4, collision_attempts=16`。拍数は1〜4から一様抽選し、
同じ本人が使用中の呼び名と重なる場合は同じ拍数で最大16候補まで試す。
なお重なる場合は多義を許し、全員共通の名前台帳・意味表は作らない。
通常かな69種類＋拗音33種類を発音単位とし、`ん`・`っ`も各1拍。
長さ・音の並びは作者の暫定表現規則であり、学習済みの音韻規則ではない。
既存の任意言語接続が有効なときの新規命名へ適用し、旧A〜Zは読取互換を保つ。
[規則・接続・局所検査](LW_Hiragana_Word_Forms_20261202.md)。

## 未使用の呼び名の睡眠整理（2026-12-02）

`SYMBOL_FORGETTING_RULES`（learning/symbol_relations.jl）: 未使用の関係支持を
睡眠完了の整理で0.95倍、0.1未満で想起から除外。1日最大1回、使用済み/未決試行は保持。
初版0.8から2026-12-05に緩和した（上記）。
時間経過だけでHは増やさない。意味MBと監査履歴は保持する。
`scene.symbol_unused_name_decay=true` が既定、本人MB記号ON時のみ。
係数は暫定の認知モデル設定。候補評価は使用扱いしない。
[接続範囲・忘却と合意・検証](LW_Unused_Name_Consolidation_20261202.md)。

## 教官進行の名称合意（2026-12-02）

`scene.symbol_consensus_meeting=false` が既定、ONには既存 `symbol_meeting` が必要。
ON時は持寄り会議を教官会議へ切替。`SYMBOL_CONSENSUS_RULES` は時間窓1,800秒、
10秒周期の提示2/返答3/確認4/発表5秒目、集合半径0.6・許容幅0.12世界単位、
注視角30度、診断128件。身体要求・音・視覚詳細は既存設定を共用する。
`SYMBOL_NAME_AGREEMENT_RULES.records` は既存記号履歴上限を再利用。
日程と役割、合意語の発語優先は暫定固定。支持量やHの強制加点ではない。
[接続・保存・検査条件](LW_Symbol_Consensus_Meeting_20261202.md)。

## 毎日の記号会議（2026-12-02）

`scene.symbol_meeting=false` が既定、ONには `symbol_mb_language=true` が必要。
会議の時間・順序・注視は `configured_paths/symbol_meeting.jl` の暫定設定として隔離する。
`SYMBOL_MEETING_RULES`は時間をμsで保持：会議120秒、集合20秒、発言枠8秒、
冒頭の注視準備2秒、片付け8秒。集合半径0.55・到着許容幅0.12は世界単位、
話者方向との角度差が45度を超えたら通常scanで注視、直近記録128件。
身体要求の上限はHOUSE_IDLE_RULES.max_demand（0.35以下）を共用し、空腹/睡眠/作業の優先も別途維持。
視覚は既存のsocial_sight、食品詳細距離と照度、音は既存ALPHABET_LANGUAGE_RULESを再利用。
支持・H・命名は既存SYMBOL_RELATION_RULESを使い、会議専用の受諾・語彙統一係数は加えない。
[設定値・接続範囲・検証](LW_Daily_Symbol_Meeting_20261202.md)。

## 本人MB記号の通常LW接続（2026-12-02）

`scene.symbol_mb_language=false` が既定。ONには `alphabet_trade_language=true` が必要。
`SYMBOL_MB_LANGUAGE_RULES`（configured_paths/symbol_mb_language.jl）は、教官の同じ
記号・共同注意roleについて観測上限2frame、診断記録は既存一文字版の128件を再利用。
2frameは最低確信条件ではなく、同じ提示から毎tick証拠が増えるのを防ぐ上限。
物/場所/加工動作の提示順と、完成後の系列・完成品の提示は暫定固定。教師の作業時間は延ばさない。
音の距離減衰は既存ALPHABET_LANGUAGE_RULES、関係評価はSYMBOL_RELATION_RULESとBasicLoopを共用。
新たな確信の足切りや選択温度は追加せず、最高確率の表示も暫定仮説として扱う。
[接続範囲・試験条件](LW_Symbol_MB_Language_10d_20261202.md)。

## 全種類の本人MBと記号（局所、2026-12-02）

`SYMBOL_RELATION_RULES`（learning/symbol_relations.jl）は明示includeのみ。
関係支持は1発話最大1、log1pで評価へ。結果見込みの事前重み1、現在文脈の重み1、
直近診断128件。活性は本人の認識側から渡す0〜1の暫定尺度。H/threshold・softmaxは
BasicLoopを変更せず共用し、親Hで温度を変更しない。
A〜Z一文字は暫定形式。26対象上限ではなく、使い切った後の再使用は多義性を生む。
`SYMBOL_MB_LOCAL`（configured_paths/symbol_mb_local.jl）は4回の教示、初期energy90、
近距離3・遠距離40世界単位、発話間隔1秒、経験bundle形成時刻3秒、形成用H/threshold各2。
明るさ1・向き0度、非食品の試験用kind65000・大きさ0.4。音響は既存
ALPHABET_LANGUAGE_RULESを再利用する。物・地形の固定配置はfixtureだけの観測材料。
`SYMBOL_MB_CHECK_RULES`は32 seed、教示4回、温まった分布計算の計測40回。
いずれも共同注意を揃える局所条件であり、通常の知覚・身体設定には適用しない。
[局所の条件・限界・結果](LW_Symbol_MB_Local_20261202.md)。

## 学習した一文字の通常LW接続（2026-12-01）

`scene.alphabet_trade_language=false` が既定。`ALPHABET_LANGUAGE_RULES`
（configured_paths/alphabet_language.jl）に局所版の語彙判定を移植：支持数 `>=2`、
最多外見の比率 `>=0.7`。教官からは外見ごとに実際に観測した2frameを保持し、
言語の直近記録は128件、累積counterは残す。音は共通の距離減衰で、声量1、
基準距離4世界単位、認識強度 `>=0.15`。認知・教示の暫定値で生理実測値ではない。
通常LWはexperiments/をincludeせず、保存可能な個体別辞書に証拠を置く。
発話役割・数量・加工約束の文型は暫定固定、通常の取引評価係数は変えない。
[条件・検査・30日試験](LW_Alphabet_Language_30d_20261201.md)。

## 学習した一文字による取引（局所、2026-12-01）

`ALPHABET_TRADE_LOCAL`（configured_paths/alphabet_trade_local.jl）は通常OFF・明示includeのみ。
要求・返答・受諾の費用は既存VOICE_DIALOGUE.reply_cost=0.4を共用。
開始10,000,000μs、受渡し間隔1,000,000μs、1 fixtureに1会話を暫定固定する。
`ALPHABET_TRADE_EXPERIMENT`は64 seed、計測40回、初期私的好み4/0.5。
初期配布は赤/青各1個、数量交渉は未実装。教示は既存の12機会をB/Cそれぞれに実施。
役割ジェスチャーは固定、品物の文字は各自の学習語彙から選ぶ。
[条件と検査結果](LW_Alphabet_Trade_Local_20261201.md)を参照。

## 一文字と確認ジェスチャー（局所、2026-12-01）

`ALPHABET_GESTURE_LOCAL`（configured_paths/alphabet_gesture_local.jl）は明示includeのみ・通常OFF。
文字集合A–Z、指方向の半幅30度、声量1。質問の情報取得見込み2、示す便益1・費用0.4、
反復の便益0.3・費用0.2。質問費用は既存VOICE_DIALOGUE.reply_cost=0.4を共用。
いずれも局所用の暫定固定で、通常MBの学習済み見込みではない。
`ALPHABET_EXPERIMENT`は64 seed、12会話機会、warm計測40回、初期energy90、近距離3/遠距離40。
役割はpoint/show/?固定。初期2回の曖昧な指示、最大1回の確認、話題交代、注視も設定経路。
語彙の最低支持2・最多比率0.7は既存TRADE_OBSERVATIONを再利用。
条件と計測は[一文字と確認の局所実験](LW_Alphabet_Gesture_Local_20261201.md)。

## 成果報告と第三者の取引要求（局所、2026-12-01）

`SOCIAL_REPORT_LOCAL`（configured_paths/social_report_local.jl）は通常未接続・明示includeのみ。
獲得経験履歴64、発話3,000,000μs、声量1、取得の仮説数量1個。
報告の関係係数1・経験量log1pの係数1、費用は既存VOICE_DIALOGUE.reply_cost=.4を共用。
語句役割・直近経験を話す規則は暫定。音響/注視/返答は既存VOICE_BROADCAST/VOICE_DIALOGUE。
`REPORT_FIXTURE_RULES`は食品各8個、教示3例、接触60秒、初期energy90、好み1/.2、生魚−.8、
施設半径2、遠距離40。`REPORT_EXPERIMENT`は開始61,000,000μs、64seed、交渉上限8操作、
計測40回。身体の通常値を変更する設定ではない。
条件・範囲は[報告から取引の局所実験](LW_Social_Report_Trade_Local_20261201.md)。

## H減点による選択の統一（2026-11-30）

BasicLoopは全h_modeで候補自身のH/MethodNode.thresholdを減点する（既定threshold=2）。
親Hによる温度、減点上限2、累積失敗の別減点は撤去。ログのtemperature=1、repulsion=0は
旧キーを読む診断用の定数であり、設定ノブではない。softmaxの数値安定化床−600は
`src/common/relational_selection.jl`の`RELATIONAL_SELECTION_LOG_FLOOR`へ移動し、既存値を維持。
兎も同じ変換関数を使用し、区画自身のHを既存の尺度で引く。旧temperature_scale=2は削除。
Hによる候補幅・探索半径拡張の値は変更しない。

`GOAL_ARRIVAL_VALUATION`はproposal_priority=3、alignment_strength=8（旧H=0時の値）。
到着Hによる8/(1+H/4)の全方向弱化を廃止し、到着候補自身のforecast_Hとして渡す。
既存の同一方法の移動残差を失わないよう、到着仮説Hとの最大を生成時に採用する。
減点尺度は共通thresholdであり、旧幾何減衰の除数4を流用しない。
到着仮説の棄却H>=8、保留60tick、既存のH生成は今回変更しない。
[範囲・検証・残件](LW_Selection_H_Penalty_20261130.md)。

## 加工実演からの関係学習（局所、2026-11-29）

通常LWへ未接続、明示includeする局所試験のみ。
`PROCESSING_OBSERVATION_RULES`: 連続観測の最大間隔16秒（等号は継続）、履歴64、
確信度の未知分1、作業費用の時間尺度1800秒。仮の関係形成と候補評価の近似であり身体値ではない。
`PROCESSING_DEMONSTRATION_RULES`: 教材は品質2・各1個、actor+lessonで一度だけ支給。
近距離は既存 `PEER_WORK_STAGE_SIGHT.near` に照度補正を掛け、視野・遮蔽も確認する。
`TEACHING_LOCAL_RULES`: 1日17280世界秒、課題便益1、32seed、局所作業上限600tick。
目標の指示・教官・注視・教材は固定研修、学習者の加工/保留は共通の確率選択。
詳細は[加工実演の局所試験](LW_Observed_Processing_20261129.md)。

## 初日まとめ試食（2026-11-29）

`scene.configured_tasting_one_day` 既定false。
`configured_paths/one_day_tasting.jl` の `ONE_DAY_TASTING_RULES` は
順序 `(果実, 生ドングリ, 加工ドングリ, 焼き魚, 塩焼き魚)`、品質2、試供品は不足分各1個。
これは現在世界の食品を教える暫定研修であり、未知の全食品を自動的に知る規則ではない。
通常の摂食・消化・味学習を使う。2026-12-20以降、手元の試食品を満腹で食べられない間は試食を保留し、見学などの判断に進む。教官から受け取った実演品にも適用する。消化中に試食が休息を指定することはない。完了した個体から解放し、翌日まで固定待機しない。
`configured_tasting_training` の従来3日研修、旧ドングリクエストとは排他。
詳細は[初日試食試験](LW_One_Day_Tasting_20261129.md)。

## 容量超過時の直帰／先行休息（局所、2026-11-27）

`RETURN_REST_RULES`（configured_paths/return_rest_local.jl）:
step_hours=.05、overload_gain=4、home_value=.8、field_cost=.2、delay_cost=.25、
recovery_gain=1、pause_hours=.5、horizon_hours=4。
価値は仮の共通勾配単位、時間はシミュレーション時。通常LW未接続。
[比較条件・制限・結果](LW_Return_Rest_Local_20261127.md)。

## 身体依存の疲労容量（局所、2026-11-27）

`ActivityCapacity.RULES`: 毎シミュレーション時の疲労増加
walk=.12/run=.25/work=.08/fish=.03、回復rest=.25/sleep=.35。
容量は(1−wear)×(1−damage)、容量低下でも疲労を切り捨てない。
`ACTIVITY_CAPACITY_CHOICE.fatigue_cost_gain=2` は予測疲労比率²の費用係数。
通常LW未接続、値は暫定。[条件・結果](LW_Activity_Capacity_Local_20261127.md)。

## 活動消耗の局所試験（2026-11-27）

`body/activity_wear.jl` の `ActivityWear.RULES`: 毎シミュレーション時の増加
walk=.06/run=.15/work=.04/fish=.015、修復rest=.025/sleep=.10。
通常LWへ未接続。身体能力の消耗率の暫定値で、栄養エネルギーではない。
`configured_paths/activity_wear_local.jl` の `ACTIVITY_WEAR_CHOICE`:
cost_gain=4、repair_gain=2。局所候補の費用・修復価値の暫定係数。
[試験条件と結果](LW_Activity_Wear_Local_20261127.md)。

## 拠点内の取引呼びかけ（2026-11-26）

`scene.camp_trade_calls` 既定false。`CAMP_TRADE_CALL_RULES` は
発言・集合期限128シミュレーション秒、記録128件、広告数量1個。
一日一回の自発呼びかけ。範囲は拠点中央から個人宅外縁を覆う円、最小1.25世界単位。
集合移動は既存拠点判定1.25単位と通常歩幅0.5単位を使う。
初期の配達・集合用の暫定設定で、音響や言語学習モデルの数値ではない。
[接続・固定・検査](LW_Camp_Trade_Calls_20261126.md)。

加工返答の局所版は `processing_requests=false` が既定。新しい味倍率・成功率は置かず、
既存 `food_use_forecast` の費用、`FOOD_PROCESS_TICKS` と取り出し・保管の操作数を使用。
供給側加工の期限は返答時に「加工等の見込み時間＋既存128秒」を確保する。
[局所手順と限界](LW_Camp_Processing_Reply_20261126.md)。

## 個人宅の配置（2026-11-26）

`configured_paths/personal_house_idle.jl` の `HOUSE_IDLE_RULES` は暫定帰宅・停止設定。
身体要求上限0.35、増加0.10、睡眠時再開0.80、到着半径倍率0.8、記録64件。
既定OFF。詳細は [個人宅の待機](LW_Personal_House_Idle_20261126.md)。

`src/lw/world/personal_houses.jl` の `PERSONAL_HOUSE_DEFAULTS` は世界配置用。
半径0.6・高さ0.4・余白0.4・間隔2・共有領域半径2（world距離）、探索環上限32。
`scene.personal_house_settings` で調整。新規標準地形はON、既存入力の省略はOFF。
行動や帰還を固定しない。詳細は [個人宅](LW_Personal_Houses_20261126.md)。

## 廃止した通常LW設定（2026-11-26）

`home_rest_reward`（60秒で固定+5）と`movement_inertia`（旧観測比較H）は通常LWから撤去。
古いON入力も再有効化せず、結果の`retired_action_paths`にrequested/effective=falseを記録する。
休息の身体回復・embedded_rest・gradient_rollは維持。
詳細と局所検査は[撤去記録](LW_Retired_Rest_Inertia_20261126.md)。

## 人間の行動不能と介助（2026-11-24）

MacroParameters.starvation_fatal既定true、人間MacroBridgeはfalse。
既存組織下限50で死亡ではなく行動不能、下限を上回る修復で活動可能。
scene.assisted_feeding既定trueは選択済み提供の介助摂食を簡略化する暫定固定。
援助の不足費用は取引共通security勾配を再利用する。
詳細・残存固定・検証は[行動不能と援助](LW_Human_Incapacitation_Aid_20261124.md)。

## 人側の見込み差H（2026-11-23）

BasicLoopの既定h_mode=:forecast_differenceでは温度1、H減点は既存MethodNode.thresholdで尺度化する。
新しい減点係数は追加しない。2026-11-30に旧上限2と親H温度をlegacyからも撤去した。
取引の許容幅は既存値（食品0.05、物品0.01）、acquisitionは0。許容幅は累積差へ一度適用する。
詳細・未移行範囲は [人側見込み差H](LW_Human_Forecast_Difference_H_20261123.md)。

## 糖による候補の食事見込み（2026-11-22）

`src/lw/parameters.jl` の `SUGAR_FORECAST_RULES.cost_gain=2` は、糖referenceで
正規化した不足のlog1pを候補費用へ変換する暫定認知係数。身体限界ではない。
詳細・未対応範囲は [糖予算見積もり](LW_Sugar_Candidate_Forecast_20261122.md)。

## 季節島の冬前の採食圧とドングリ（2026-12-17）

### 落果時期別の劣化（2026-12-19）

[ACORN_DECAY](../../src/ecology/lw_grazing/deer_acorn_decay.jl) は季節島の `island_forage.jl --plant-decay` で有効。鹿の行動を変えずに餌の残り方を調べるための暫定的な世界設定。実測の保存期間や発芽率には合わせていない。

- 同じ区画・同じ落果日の実をまとめ、寿命を暖かく湿った日換算で120日以上180日未満の一様分布から選ぶ。秋の落果から冬までの時間差に幅を持たせた。シード20261219と通算落果日から独立した乱数列を作り、区画番号順に割り当てる。
- 落果翌朝から1日1回、寿命を気温係数×湿り気係数だけ減らす。気温0℃以下は0.1、15℃以上は1、間は線形。空気の相対湿度の観測はないため、地表の湿り気を当日の土壌水分で近似する。0 mmで0.5、保水上限80 mmで1、間は線形。最も寒く乾いた日も0.05日分進む。
- 可食量は残り寿命に比例して減り、その日の劣化量が残り寿命以上になると0。鹿が食べた量はその時点で残っている各落果分の比率で日末に引く。年を越して保持する。271日目の半減と翌春の一斉消滅はこのモードでは適用しない。

### 暦で減少する従来の設定

[DEER_AUTUMN](../../src/ecology/lw_grazing/deer_autumn.jl) は [鹿の秋試験](../../experiments/deer_herd/README.md#autumn-forage) の `--autumn-forage` と `--early-stag-forage` で共通。すべて暫定のゲーム値。
採食判断だけ、既存の秋の係数0〜1で脂肪基準200 Eから300 Eまで補間する。夏・秋・冬の中心は年内136・226・316日目。
`STAG_FAT_LEAD_DAYS` は `--early-stag-forage` の成熟雄にだけ適用。夏の初日から準備を始める仮定で半季節（45 LW日）早め、91〜181日目に同じ勾配で上げる。181〜226日目は300 Eで保ち、以後の下降は共通。繁殖行動の期間と草・落果の暦は動かさない。
各立木の年間落果24単位は安静時の1日分の草量より少なくした。秋を3等分し181・211・241日目の開始時に各1/3、271日目に残量の半分を残し、翌年初めに消す。
同じ一口で栄養差が出るようにドングリの消化後の栄養は草の1.5倍。糖50%、アミノ酸10%、脂肪40%。胃の容量・反芻速度は草と共通。

### 季節島の気候と草の成長（2026-12-19、独立実験）

[草と水の更新](../../src/ecology/lw_grazing/island_vegetation.jl)の暫定ゲーム設定。地域・標高ごとの気温は既存の `ISLAND_YEAR` から得る。水は区画あたりの水深相当mm、草はLWの区画量。いずれも1日単位で更新する。

- `ISLAND_WATER` は気象シード20261219。春夏秋冬の降水基準は2.6、3.8、3.0、2.1 mm/日。島の西端と東端で独立に1日1回ずつ抽選し、各端の降水確率は0.40、西側は基準の1.2倍、東側は0.8倍の期待値。両端の間は線形補間する。日照は冬0.35〜夏1、雲で最大45%減る。
- −2℃以下は全量が雪、2℃以上は全量が雨。0℃を超えた分の1℃につき最大2.2 mm/日融け、水換算30 mm以上の積雪で草の96%が隠れる。土壌の保水上限は80 mm、初期は半分。超過分は流出。蒸発の基準は1.2 mm/日と正の気温1℃につき0.15 mm/日の和で、日照と雪のない割合を掛ける。川岸では80%減らす。
- `ISLAND_GRASS` は空き容量の最大20%/日を若草として追加。気温0〜15℃、土壌水分0〜40 mm、日照、積雪、25〜33℃の暑さで調整する。若草の成熟は2〜11%/日、成熟草の通常の枯死は1.1%/日。寒さ（−3℃以下で最大、8℃以上で解消）・暑さ・乾燥のうち最大の影響で生草の最大10%/日が追加で枯れる。枯草は気温と水分に応じて1.2〜4.7%/日が分解する。
- [集計](../../experiments/deer_herd/island_greenup.jl)の `VEGETATION_TRIAL` は初期化180日、計測360日。分布図は4×4区画ずつ陸上平均をとり、2以上を同じ色にする。全島・地域の日別集計は縮小や上限処理の前の値を使う。

### 季節島の移動する雨雲（2026-12-19、独立実験）

[ISLAND_CLOUDS](../../src/ecology/lw_grazing/island_rainclouds.jl) は地域ごとの乾湿差を見るためのゲーム用仮値。`moving_clouds=true` で利用する。既定はオフ。

- 従来の東西端の降水抽選を雲の発生に使う。島の一辺を1とし、入ってくる側の端で南北位置を一様に選ぶ。東西半径0.20〜0.36、南北半径0.12〜0.26。日速は島を横切る向きに0.13〜0.19、南北は−0.055〜0.055。寿命は発生日を含む6〜10日の整数。地図の外に抜けた雲は取り除く。
- 雲の中心降水量は発生時の端の降水量（西1.2、東0.8の倍率を含む）の1.35倍。局地に降る分を強める仮の係数で、年間降水量は固定しない。楕円の正規化距離の二乗を1から引き、境界以上で0。重なった雲の降水は加算、日照低下は合計で最大45%。
- 雲の中心が日ごとに通る線分上で相対標高の最大値を追う。`ISLAND_TERRAIN.mountain` の0.16以下なら減衰なし、0.87以上で降水と雲による日照低下が最大45%弱まる。過去最高の減衰を保持し、同じ尾根を通過中も重ね掛けしない。
- [実験用の集計](../../experiments/deer_herd/island_rainclouds.jl)の `RAIN_DISPLAY_LIMIT` は降水量24 mm/日以上を同色にする。収支・降水面積には丸め前の値を使用し、降水が正の区画を数える。

### 季節島の天候の揺らぎ（2026-12-19、独立実験）

[ISLAND_WEATHER](../../src/ecology/lw_grazing/island_seasonal_weather.jl) は `seasonal_weather=true` で有効。この場合は移動雲も有効になり、旧方式の東西端の発生抽選を季節別の発生抽選に置き換える。既定オフ。以下は架空の島の地域差を見るゲーム用の仮値。春夏秋冬の順に46・136・226・316日目を基準とし、年間を通して隣り合う季節の間を既存の余弦補間でつなぐ。

- 雲の進む向きは東を0、北を0.25周として0、0.25、0、−0.125周。各雲で±0.05周（18度）の揺らぎ。風上の二辺から速度の東西・南北成分の絶対値に比例して入口を選ぶ。既存の `drift_x` の範囲を速度の大きさに使う。発生後の方向は一定で、地形による減衰・寿命は移動雲と共通。
- 1日2回、各回の基準発生確率は0.39、0.46、0.38、0.42。両半径の倍率は1.07、0.72、1.18、0.96。中心の降水強度倍率は0.90、1.65、0.78、1。広い雲と局地的に強い雲を作り分ける。発生時の強さは従来の季節降水基準と確率0.40での換算を使用。西端・東端の倍率はこの方式では使わない。
- 2026-12-28追加。`ISLAND_WEATHER.rain_min_shade` は降水が始まる雲の濃さ（暫定0.25、単位なし）。発生時の濃さがこれ未満なら、移動中も降水量は０。以上なら従来の強度を使う。０にすると従来の発生条件に戻る。発生した雲のうち薄い約４分の１を対象にし、強い雲を含めて一律に間引く場合より総降水量の変化を小さくする。雲の重なりや位置で実際の曇り日数は変わる。[同じ島での比較](LW_Craft_Network_Plan_20261213.md#thin-clouds)。
- 年ごとに気温±1.25℃、さらに夏と冬は別々に±2℃、降水強度±18%を一様抽選する。前年冬と翌春の間も補間する。日付から参照する年の値は保存・再開でも同一。
- 天候の変動目標は3〜8日ごとに変更。気温±3.5℃と湿り具合±1を独立に一様抽選し、日ごとに目標との差の半分だけ変える。雲の発生確率には1＋0.8×湿り具合を掛ける。
- [比較試験](../../experiments/deer_herd/island_weather_years.jl)の `WEATHER_TRIAL` は連続3年。分布比較の単位は図の4×4画素（32×32 LW）。全島の雪に隠れていない若草を日ごとに合計し、各領域の取り分を画像用の丸め前に計算する。

### 鹿の若草と食経験（2026-12-19、局所）

[気象連動の鹿](../../experiments/deer_herd/README.md#climate-herd)でも以下の味・学習・発酵を共用する。気象の初期化は従来同様に半年（180日）。混在する草は一口に占める質量比で評価し、食べる。積雪の被覆率が最大のときは従来の `ISLAND_YEAR.snow_loss` により全段階とも4%が当日の供給になる。区画の容量と雪に隠れた在庫は保つ。

[green_metabolism](../../src/ecology/lw_grazing/deer_greenup.jl) を作った場合のみ。[草地比較](../../experiments/deer_herd/README.md#greenup) 用の仮値で、気温から成長段階を決める処理や季節島の既定値は変更しない。

- `GRASS_STAGE` の若草・成熟草・枯草の順に味は1.50・1・0.65、消化済みの単位量あたりの栄養と粗粒・細粒の発酵速度は各1.25・1・0.75倍。短い比較でも区別できるよう成熟草を中心に仮の差を置いた。三栄養素の比、反芻量と通過速度は共通。味の倍率は身体に加算しない。
- `GRASS_LEARNING` は未経験を1とし、味は1口、栄養は胃容量の1/16に相当する中立の事前値を置く。前者は実食量、後者は実消化量で重み付けした平均。即時の食感を少し強めに、味6割・栄養4割で1つの見込みを作る。個体ごとに経験を保持し、空振りや見ただけの区画では更新しない。
- `MEADOW_WAVE` は観察用の草原128四方、初期量と上限6、若草帯の幅12 LW。1日または4日を12等分し、中央から1区画ずつ計22 LW移す。帯の位置と方角は観察者用。終盤は最後の1/4、前進の集計は南北ペアの平均が歩行1秒分（0.22 LW）を超えた場合。

### 鹿のササ・若枝・樹皮（2026-12-19、季節島の選択式実験）

[browse_metabolism](../../src/ecology/lw_grazing/deer_browse.jl) を指定した場合の仮値。[北部8頭の3日比較](../../experiments/deer_herd/README.md#winter-browse)用で、実測に基づく値ではない。

- `DEER_BROWSE` のササは地形既定シードの別の乱数列から、16 LW 間隔の格子に −1〜1 の値を置き、区画ごとに補間する。林内は +0.35、草地は −0.25 を加え、0〜1 に収めてから草換算で最大1.5。群落は林内に多く、草地にも点在する。歩けない区画、岩、水、岸には置かない。
- ササの露出率は積雪水量 0〜120 mm で `1 − island_ramp` に沿って 1→0。草の被覆基準の4倍を、背のあるササが埋まる目安に置く。雪の深さは換算しない。露出した初期量から累積採食量を引き、負の場合は0。同じ積雪が続いても食べた分は戻らない。
- 木1本につき若枝8、樹皮6を、ドングリと共通の接近可能な隣接区画へ分配する。1本では1日の維持に足りない量。どちらも積雪による減少はなく、ササを含めて今回は再生しない。
- `BROWSE_PROFILE` のササ・若枝・樹皮の順に味は1.05・0.85・0.40、旧版（`plant_traits=nothing`）の消化後の栄養は1・0.90・0.55、発酵速度は0.95・0.85・0.55倍。成熟草を基準に樹皮の評価が実食後に下がる差を置いた。三栄養素配分と学習係数は草と同じ。既存の草と木の実の混合分、ササ、若枝、樹皮の各「露出残量×本人の見込み」の比で一口分を要求し、同じ区画では品目ごとに不足分を比例配分する。

### 植物の物性から鹿の消化を決める（2026-12-19）

[季節島の追加食料](../../experiments/deer_herd/README.md#plant-digestion)で `browse_metabolism` を指定した場合の既定。以下は違いを観察するためのゲーム用の仮値。鹿の食料以外にも使える[植物の表](../../src/lw/world/plant_traits.jl)と、[鹿が取り出せる量と速さ](../../src/ecology/lw_grazing/deer_plant_digestion.jl)を分けた。

| 部位・段階 | セルロース C | 木質化 W | 窒素の充足度 N | 摂食抵抗 R | 栄養倍率 | 発酵速度倍率 |
|---|---:|---:|---:|---:|---:|---:|
| 若草 | .24 | .03 | .90 | .08 | 1.229 | 1.583 |
| 成熟草 | .45 | .10 | .60 | .25 | 1.000 | 1.000 |
| 枯草 | .50 | .20 | .25 | .42 | .711 | .663 |
| ササ | .46 | .11 | .54 | .30 | .963 | .926 |
| 若枝 | .42 | .21 | .50 | .46 | .800 | .807 |
| 樹皮 | .43 | .38 | .20 | .75 | .452 | .527 |
| ドングリ | .10 | .04 | .50 | .25 | 1.204 | 1.214 |

- `PlantTraits.FORAGE` の各値は0〜1。CとWは重ならない割合として合計1以下に制限。残りを利用しやすい成分と仮定する。NとRは独立の指数。木質化度を実際のリグニン含有率に換算するものではない。
- `DEER_DIGESTION.microbe_floor=0.50`。窒素が乏しくても発酵が続く近似として、微生物の働き M を 0.5＋0.5N とする。回収効率は `1 − (C + W) + C × (1 − W) × M`、発酵速度の基準は `M / (1 + C + W + R)`。消化しやすい成分をセルロースで置き換えると効率は下がる。木質化が進むと利用できるセルロースも減る。Rは胃での処理速度だけに効き、一口の量は変更しない。
- それぞれを標準の成熟草で割って倍率にする。消化済み量に栄養倍率を掛け、従来の `BODY.yield × DEER_NUTRITION.yield_multiplier` を1回だけ適用する。速度倍率は粗粒・細粒の発酵に適用。胃の容量、咀嚼、下流への通過と吸収の速度、栄養配分は従来通り。消化済み量は処理した原料の量を表し、難消化分の排泄を別の物体にはしていない。
- 食料の評価では物性値を鹿に渡さない。草とササ・若枝・樹皮は従来通り味と消化経験から学ぶ。ドングリの選択・場所記憶に使う見込みは従来の1.5のまま。物性版の実際の消化には上表の倍率だけを使う。旧係数を使う再現試験は `plant_traits=nothing`。

## 三栄養素身体・局所試作（2026-11-20）

`src/body/macronutrients.jl` の `MacroParameters` は人間の身体と、季節島の鹿の三栄養素試験でも使用する。
量は抽象エネルギー相当E、時間はhour。糖容量45/目安30、脂肪容量400/目安200、
組織目標100/下限50、材料容量12/目安6、腸容量120。基礎費2E/h＋組織量×0.002、
活動費は強度×4E/h。消化18E/h、脂肪動員上限6E/h、安静脂肪分担0.65、
強度補正−0.35、糖不足補正+0.25。材料再利用0.75、通常損耗0.025E/h＋強度×0.06。
修復は覚醒0.025/睡眠0.30E/h、補助費0.35E/E。糖新生上限2E/h・効率0.8、
余剰糖脂肪化3E/h・効率0.85（容量超過時の即時処理はREADME参照）。
身体要求値（body_demand）の現在の重みは全栄養1/3。
`body_demand_squared=true`で各不足度を二乗してから合成（falseは等重み線形比較）。
腸抑制0.60は合成後に引く。生の不足度と二乗後の栄養別要求も別々に記録する。
旧0.65/0.20/0.15→中間0.45/0.40/0.15→1/6・3/6・2/6は履歴。
1：3：2は本来ユーザーが供給調整後の要求結果の目安として述べたもので、重み指定では
なかったため撤回。等重み・二乗で試す指示を現在の仕様とする。
食事配分・代謝・栄養変換・身体量の推移は変更しない。
主観的な空腹感とは区別する。旧hungerからの改称時は式・係数を維持し、その後に上記調整。
すべて暫定ゲーム値であり、医学生理学の測定値・従来LWの係数ではない。

`src/lw/configured_paths/body_local_cycle.jl` の `CONFIGURED_BODY_CYCLE` は検査用固定入力。
通常OFF、局所runnerのみON。5分刻み、24h×10日、16時一食90E、糖/タンパク/脂質比50/25/25%。
6時起床、8–14探索、14–16帰還、22–6睡眠。通常AIの選択には接続しない。
設定・区間はsummary.json/timeline.csvへ記録。詳しくは
[三栄養素局所実験](../../experiments/body_macronutrients/README.md)。

同局所実験の`compare.jl / DIET_COMPARISON`は同一摂取量比較用の食事入力。
混合C/P/F=50/25/25%、糖質70/15/15%、脂質15/15/70%、タンパク質15/70/15%。
全条件90E/日×10日、初期身体・固定生活・身体係数は同一。通常の食品組成や選択には未接続。

2026-11-18: `configured_paths/api_trade_agent.jl` の `CONFIGURED_API_AGENT` は
局所API個体実験専用（通常OFF）。１日12回／全24回、観測保持128件、自己メモ2000文字、
出力700token。費用・入力長を制限する暫定値で、認知の学習結果ではない。
自由表現版は教育後の日末の日記700tokenを別枠で1日1回追加。`CONFIGURED_API_EDUCATION_DAYS=3`の教育期間は日記なし（5日試験は2回）。合計判断上限は12×交流日数。
scarce局所条件はE初期果実2個・教育3日各1個・教育後補充0。独立援助要求・視覚援助は全員ON（既存判断を使用、成立の強制なし）。
３日実食教育＋２日交流、応答中の世界停止、上限時の継続／拒否を含む条件は
`experiments/simple_language/API_AGENT.md` に記載。

2026-11-11: `experiments/lw_wildlife/humans_learned_predators.jl` の
`integrated_ecology_setup` は人間接続比較用の世界条件（兎150、地上捕食者1、草1.5、栄養1.0）。
第8引数trueのみで有効。既存の生態系実験値を再使用し、通常の判断に追加しない。
固定設定と未接続範囲は `experiments/lw_wildlife/humans_current_ecology.md` に記載。

2026-11-06。現行値を保った隔離の第1段階。数値を変える改善ではない。
同じ値でも、身体限界・感覚・行動判断の意味が違うものは同じ定数へ結合しない。

以後の新規実装・変更でもこの分類を基準とする。具体的な開発規則は
[AGENTS.mdの数値設定の実装基準](../../AGENTS.md#数値設定の実装基準)に記載。
定義時に意味・単位・根拠・適用範囲を記録し、将来の状況依存の調整も基準値と分離する。

| 分類 | 定義場所 | 主な値と単位 | 意味／将来の扱い |
|---|---|---|---|
| 身体動作 | `src/body/parameters.jl` / `BODY_ACTION` | 歩行0.5、走行1.5（世界距離/tick）、作業消費0.1×RS、作業疲労0.01×SS | 既存のゲーム身体。消費・回復・実行限界をまとめる。認知の閾値ではない |
| 岸辺の釣り（低負荷版） | 同上 `fish_reserve`, `fish_strain_recovery` | 消費0.025×RS、疲労回復0.015×SS×回復係数 / tick | 加工から分離。投げる・回収を含む待ち主体の平均負荷という暫定ゲーム身体。回復係数は休息と同じ備蓄・損傷依存。基礎代謝は別途。疲労1・損傷1・必要reserve未満では不可。強制選択や休息禁止は加えない |
| 走行・登攀の限界 | 同上 `run_max_strain`, `climb_max_strain` | 各0.8、`<=`で実行可能 | 同値だが別の身体能力として保持。疲労の正規化範囲0〜1は式のまま |
| ナビゲーション時の休息判断 | `src/lw/configured_paths/parameters.jl` / `CONFIGURED_LIMITS.navigation_rest_strain` | 0.8、`>=`で休息 | 暫定固定判断。身体の作業限界1とは別。将来は残り作業や要求と比較する。今回の休息・釣り進捗リセットは未変更 |
| 集中観測 | `src/lw/parameters.jl` / `TASK_ATTENTION` | 再確認64,000,000μs、reserve低下2、動体距離8、速度0.05/ tick | 作業中の感覚と再確認。個性差なし。動体応答距離のみ下記の状況調整あり |
| 作業割込み遮断 | `src/lw/configured_paths/parameters.jl` / `TASK_INTERRUPT_RULES` | 至近距離2世界単位、不安尺度1、必要性重み1、進捗重み1 | 暫定固定。食料不安と本人の作業進捗で応答距離を縮小。学習・ホルモンではない |
| 採集試行の診断履歴 | `src/lw/parameters.jl` / `ACQUISITION_TRIAL_RULES.history_limit` | 終了試行64件/個体 | 記録容量だけの暫定上限。行動を64回で中止する規則ではない。現在試行・方法/場所要約とは別 |
| 食料不安・援助 | 同上 / `FOOD_SECURITY_RULES` | 許容比0.25、係数4、指数2、維持床70、残差帯0.1食、再確認64秒、自力重み4 | 内部の不足予測と表出不安を分離。身体の物理制約ではない。予測の床と援助の身体基準は別名 |
| 釣りゲーム | `src/lw/game_rules/fishing_parameters.jl` | 180作業tick、基礎0.25、技能加算0.20、直近32試行、事前8試行、予測確率下限0.01 | 全て現行値。予測下限は実釣果確率の保証ではない |
| 交渉の固定制限 | `src/lw/configured_paths/parameters.jl` | 条件調整3回、旧方式8回 | `configured_negotiation`の既存切替を保持。将来は継続の期待・費用で判断 |

## 既に名前付きの設定

- `src/data/food_ids.jl`: `FOOD_PROCESS_TICKS`。生ドングリ／生魚は各120作業tick。
- `src/lw/world/food_quality.jl`: `FOOD_LIFETIME_DAYS`。果実5日、未加工ドングリ360日、加工済みドングリ10日等。未加工ドングリは乾燥保管済みとする暫定世界設定（乾燥工程は省略）。既存保存ロットの期限は変更しない。
- `src/body/digestion.jl`: 栄養組成、`NUTRIENT_TARGET`等の身体・味設定。
- `experiments/fishing/river_scene.jl`: 地図別釣果率。世界の実験条件であり、個体の予測や感度ではない。
- `experiments/fishing/inputs/facial-communication-catch200-20261206.json`: 次回用の世界条件として川15地点の `fishing_base_probability` を元の40日実験の2倍へ。通常10〜16%、好条件30/40/60%。基礎率のみで、残量・技能の作用と実確率上限100%は維持。[条件と局所検査](LW_Facial_Communication_Runtime_20261206.md#fishing-catch200)。未実行の1.2倍候補と過去入力は保持し、共通の予測初期値は変更しない。

これらは配置を変えず参照先を明記した。釣り予測や身体へ重複して新しい値を作らない。
`RS`、`SS`等の既存公開名は維持。整数／浮動小数点の型、演算順、比較の等号も維持する。
設定表は読み取り専用の定数であり、シミュレーション途中の変更機能ではない。

## 援助の資源観測（2026-11-06）

`src/lw/parameters.jl` の `AID_RESOURCE_RULES` は認知側の初期仮説。
倉庫へのアクセス見込み0.75、未観測の資源可用性0.5、色あせ食料の係数0.5、
相手の困窮に対する留保係数2。相手の内部必要量や承諾を直接決める値ではない。
`reply_window_us=5_000_000` は既存の援助応答期限と同じ5秒で、
取り出し・手渡しの実行計画も要求発行時からの期限内に限る。
相手の備蓄数量は `log1p` で文脈へ格納し、種類別数量・可食量・劣化量・手持ち有無を区別する。

## 兎的生物の繁殖（2026-11-06）

`src/ecology/lw_grazing/reproduction.jl` の `RABBIT_LIFE` に世界・身体の試作用数値を集約。
1日17280tick、妊娠31日、離乳28日、成熟150日、初期180日齢、年365日／繁殖期240日、
受容14/16日、遭遇距離6、妊娠確率0.2/日、繁殖energy下限70、離乳後回復7日、産仔3〜6。
妊娠投資1energy/日、幼体消費4energy/日、授乳目標8energy、効率0.75、母体維持床35、
授乳距離1.5、幼体体高0.1／成体0.4。身体の値は実測カロリーではない。
`allocation_limit=10000` は割当数による実験停止であり、出生の候補重み・生態的上限ではない。
固定待機と授乳帰巣は `configured_rabbit_nursing!`。詳細は `LW_Wildlife_Grazing.md`。

## 未隔離の範囲

リポジトリ全域の数値を隔離済みとはしない。MB照合・探索上限・忘却、消化内部の補正、
社会評価の他の係数、見学の移動距離・時間等にはリテラルが残る。
例えば `mb_chunks` の利用抑制、`experience_bundles` の疲労区分、固定見学中断にも0.8がある。
意味と所有層を確認して段階的に移す。全てを身体の0.8へ置換してはならない。
ID、配列添字、幾何の角度変換、正規化の0/1、件数加算の1等は一律に設定化しない。

## 検証

隔離前のソースを `outputs/parameter-isolation-20261106/before` に保存し、同一入力で比較。
身体4,515項目、認知・釣り575項目、計5,090項目で数値・状態が完全一致。
身体は7行動、負荷、抵抗、遮蔽、0.8前後の境界と代謝を含む。
別途、集中・加工133項目、交渉21項目、食料不安159項目を検査。
この段階では30日試験は再実行せず、性能改善やBの救済を主張しない。

## 兎の帰巣ポテンシャル（2026-11-06）

`src/lw/configured_paths/wildlife_reproduction.jl`の`RABBIT_POTENTIAL`。
body_radius=0.25は既存の衝突身体半径と同じ世界距離、influence=1.2は表面からの反発範囲（未満）。
repulsion=1.4、progress_floor=0.15（前進力が以下なら局所回避）は試験用の固定係数。
反発は範囲端で0へ連続的に落ちる二乗形。回避角は45/90/135/180度、左右順はID偶奇。
epsilon=1e-9は零距離除算保護。巣引力は単位方向。暫定固定・繁殖ON帰巣だけに適用する。

初期妊娠の世界配置：`wildlife.initial_pregnancy_days`は妊娠済み日数の配列（既定空、各1〜30）。
`experiments/fishing/longrun.jl`のmixed-pregnancy条件は26/21/16/11/6日、初期雌5体へ適用。
開始前投資は既存pregnancy_energy_per_dayと日数の積。自然分布の実測値ではなく実験初期条件。

初期幼体: `wildlife.initial_young_count=0`（0〜6、成体数へ加算）、
`initial_young_age_days=7`（1〜27日）。実験用初期状態。身体energyは既存milk_target=8を使う。
LWランナーmixed-familyでは成体30＋7日齢5体。開始21日後が離乳境界、28日後が母親の再交尾可能時刻。

## LW捕食者接続（2026-11-06）

`configured_paths/wildlife_predation.jl` の `WILDLIFE_PREDATOR` は暫定ゲーム設定。
sight=16、cover_attenuation=0.8、scan_amplitude=π/2、scan_period=12tickは
既存方向視覚実験と同じ。body_height=0.6は捕食者の草遮蔽・人側観測用の初期体高。
event_limit=128は直近イベント保持上限で、総捕食数は別に累積する。
既存捕食FSMの移動0.22/追跡0.5/攻撃1.0、追跡60tick、攻撃3tick、回復120tick、
捕食後休息8640tick、接触半径0.55、捕食確率0.28（逃走中）/0.78は今回変更しない。
現実の種への適合値ではなく旧実験の仮設定。捕食者の生理実装時に再検討する。
`wildlife.predator_count` は既定0、現版は0/1のみ。位置指定は世界初期条件である。

## 動物単独・捕食者身体と縄張りの試験（2026-11-06）

`src/lw/configured_paths/predator_animal_trial.jl` の `PREDATOR_ANIMAL_TRIAL`。
実験専用・通常LWはOFF。基準消費600g相当/17280tick、移動追加0.1g/距離単位、
初期900g、容量1800g、狩猟開始600g未満、成体捕食900g。
幼体食料量は体高比の3乗・最低5%。全て較正前のゲーム身体パラメータ。
縄張り半径20、視認距離12、防衛差0.1、撤退速度0.3/ tickは暫定固定判断。
詳細・撤去方針・実験結果は `experiments/lw_wildlife/animals_only_report.md`。

動物単独捕食者の威嚇上限: `PREDATOR_ANIMAL_TRIAL.warning_duration_ticks=60`、
`warning_cooldown_ticks=600`。単位はシミュレーションtick。開始時刻との差が60以上で終了、
終了時刻＋600以上で再開可。暫定固定判断であり生物学的な推定値ではない。
短い見失いで期限をリセットしない。適用は動物単独ランナーのみ。通常LWは未接続。

## 捕食者マーキング試作（2026-11-06）

`PREDATOR_MARKING`（`src/lw/configured_paths/predator_marking.jl`）、動物単独 `--marking` のみ・既定OFF。
世界: cell_size=4m、lifetime_ticks=51840（3日）、deposit=1、capacity=4。
暫定観測: smell_radius=4m、sniff_interval_ticks=30、memory_limit=128。
暫定行動: mark_interval_ticks=600、arrival_radius=3m、return_min_strength=.2、
avoidance_margin=.1、local_familiarity=.5、speed=.22距離単位/tick。
値は種の測定値ではなく試作用。近傍セルだけ観測、記憶は観測時のコピー。
記憶の忘却にも3日を使用するが、世界の真の残存時刻を与えない。
距離による信号/帰路評価はstrength/(1+distance)。1は初期の距離正規化尺度。

## 捕食者の共通認知アダプター（2026-11-06）

`PREDATOR_COGNITION`（`predator_cognition_parameters.jl`）、動物単独 `--cognition`、既定OFF。
共有BasicLoopへ渡す候補評価係数: food_weight=3、rest_weight=2、rival_weight=2、
place_prior=.5、rest_benefit=.2、hunt_prior=.3、tolerance=.05。
食料相当量の正規化: food_value_scale=900、food_pressure_scale=600。
区間: episode_ticks=600、decision_ticks=60（対面区間）、移動は共通mb_travel_seconds。
場所記憶: place_limit=16、place_cell=8、arrival_radius=3、move_speed=.22、history_limit=64。
いずれも初期試験値。身体の厳密な疲労モデルや生物学的較正値ではない。
狩猟期待効用のみ実経験平均へ更新。共通関数を変更せず、局所到着と親Hを分離する。
詳細は `experiments/lw_wildlife/predator_cognition_report.md`。

## 捕食栄養倍率と収支監査（2026-11-06）

動物単独ランナー `--prey-nutrition`（既定1.0、有限の正数）。
成体の食料相当量900へ乗算し、幼体も既存の体高比による量へ同じ倍率を適用する。
1.5実験では成体1350。実測の肉重量ではなく暫定栄養単位であり、通常LWへ自動適用しない。
容量1800、消費、判断係数は独立。容量超過は既存のdiscardedに計上する。
2026-11-10: 収支検査は共通 `G.balance_diagnostic` を使用。警告幅=1e-6+1e-10×累積量、停止幅=1e-4+1e-8×累積量。非有限値は停止。旧balance_atol/rtolは過去条件互換用で、現行検査には使用しない。
長期のFloat64逐次加算誤差を許容する診断値で、資源そのものを補正しない。
各報告のbalance_residualに初期量＋摂取−残量−消費を保存する。

## 獲物の地表痕跡（2026-11-07）

`configured_paths/prey_scent.jl` の `PREY_SCENT`。通常LW・animals_onlyの既定はOFF。
`prey_scent_compare.jl`でのみON/OFFを比較する。風・拡散・個体識別なし。
cell_size=4距離単位、radius=6、deposit_interval=30tick、sniff_interval=30tick、
lifetime=17280tick（1日）、deposit=1、capacity=4、minimum_signal=.05、arrival_radius=1。
生存兎のセルへ静止中も付着、セル内で混合し、参照/再付着時に線形減衰する。
有限地図上のセル辞書は個体履歴数で増えない。嗅ぐ時は近傍25セルのみ照会。
観測はセル中心・強度・観測時刻だけ。獲物IDや現在位置は渡さない。
暫定固定の探索方位補助: hunt/SEARCH中だけ、近傍で観測した強い匂いのセルへ向ける。
視認後のCHASE/ATTACK/RECOVERと、休息・既知地点移動を上書きしない。
嗅いだセルへの到着を捕食成功として学習しない。親側は既存の捕食実績で評価する。
将来は人も含む共通の感覚・注意・MB候補選択へ移す。現時点は設定経路による試作。

## 強い獲物臭による慎重探索（2026-11-07）

`PREY_SCENT_CAUTION`、`PreyScentWorld(n;cautious=true)`で有効。既定false。
strong_signal=.6以上でSEARCH速度を0.22からspeed=.08距離単位/tickへ落とす。
前tickに嗅いだセルへの注視を次tickの既存視覚確認へ渡す。視覚は元から毎tickであり、
検査回数・視距離・解像度ρそのものは増やさない。対象を既に視認追跡していればそちらを優先。
強い匂いを慎重に調べた累積unconfirmed_ticks=120tickで視認できなければ、
その時調べているセルをcooldown_ticks=600tickだけ候補から除外し、通常探索へ戻す。
他のセルでも未確認時間は引き継ぐ。実際のCHASE/ATTACKへ移ったら未確認時間をリセット。
世界側の匂いは消さず、個体側の一時的な見込み低下として保存する。
暫定固定でありMB学習や生物学的較正値ではない。将来は残差と探索候補の更新へ置換。
観測ログ: cautious/caution_ticks（個体別）/rejected（全体）。
人には未接続。音・相手の速度に応じた発見率・攻撃幾何は今回変更しない。

## 速度による視認距離係数（2026-11-07）

`configured_paths/motion_visibility.jl` の `MOTION_VISIBILITY`。
`G.prepare!(...;motion_speed=true)`でウサギが人/捕食者を見る条件へ適用。既定falseで旧二値を維持。
stationary=.55、saturation_speed=.5距離/tick。未追跡時の係数は
0.55＋0.45×clamp(前tickの対象実変位/0.5,0,1)。追跡中は1。
静止0.55、慎重移動0.08で0.622、通常探索0.22で0.748、追走0.5以上で1。
指令速度ではなく実際に移動した量なので、障害物で動けなければ静止相当になる。
発見確率ではなく既存視認距離への倍率。草・視野・遮蔽は既存条件をそのまま使う。
速度は物理m/sでも網膜角速度でもない暫定モデルで、固定生理係数として隔離。
音、対象の姿勢/足の動き、人の観測側、捕食者が兎を見る側にはまだ適用していない。
人を対象とする場合も同じ式を利用可能だが、今回の比較は人0体。
将来は共通感覚の観測間隔・角速度・経験に応じたモデルへ置換する。

## 捕獲直前の局所見積もり（2026-11-07）

`configured_paths/predator_local_hunt.jl` の `LOCAL_HUNT`。動物単独 `local_hunt=true` のみ、既定OFF。
視認距離radius=6以内で詳しい候補を展開。実際に見えた位置履歴だけから速度を推定し、
history_ticks=20以内の履歴、velocity_cap=.7距離/tickに制限。未観測の世界速度は読まない。
horizon=3tick、attack_speed=1、approach_speed=.35、side_angle=π/3、contact_radius=.55。
攻撃の各予測stepを既存H.clearで判定するため、身体幅・水・境界の正確な短距離地形を直接参照する暫定近道。
地形観測MBによる誤差や部分遮蔽率は未実装。通常の広域探索にはこの計算を追加しない。
攻撃・接近・左右・待機を共通BasicLoopの確率選択へ渡す。
attack_priority=4、approach_priority=2、wait_priority=-1、cost_weight=.2、expected_capture=.6。
接近候補の評価には距離改善量と次の攻撃が成立する見込みの加点1を使用（暫定尺度）。
攻撃中も視認位置を更新し、次の一歩は予測位置までの距離を超えない。
見失い/予測経路不成立はabort_unseen/abort_forecastとして攻撃失敗を記録。
攻撃成否は局所BasicLoopの予測結果へ返す。移動成功は局所方法だけ更新し、捕獲成功や親報酬にはしない。
親の狩り評価は既存の実際の摂取結果を使用。休息の固定報酬問題は今回未修正。
log_limit=128の候補履歴と累積選択件数を保存。局所状態ONのチェックポイントは6要素tuple。
将来は予測地形・相手の不確実性・文脈別成功経験をより共通のMBへ統合する。

## 待機を子MB試行として保持（2026-11-07）

局所狩猟ON時のwaitを共通action_trialで保持。目標は同じ視認対象に対して
捕獲可能な局所経路が観測・予測できる状況になること。待った時間そのものを成功にしない。
wait_forecast_ticks=20tickは暫定初期見積もりで学習値ではない。選び直しで延長せず、
経過・消費を同じ試行へ加算。目標出現でachieved、見失い/範囲外/期限未達でfailed、親変更/死亡はinterrupted。
局所resolve_method!だけ更新（成功でも捕獲報酬なし・親H不変）。
親の既存狩り試行も継続して実時間・実消費を計上し、子のHを追加で転送しない。
次の候補選択では失敗したwaitの方法Hが作用する。
移動可能な後方候補withdrawも追加し、攻撃/前左右が塞がっても待機だけになりにくくする。
withdraw_priority=0、速度はapproach_speedを共用。攻撃見積もりが既に成立する時は待機候補を出さない。
これら候補/初期期限は隔離された暫定設定。親の休息報酬問題は別件で未修正。
wait_recordsには対象・status・reason・凍結見積もり・経過・消費を保存（直近128件）。
countsにwait_ticks、wait_achieved/failed/interruptedを累計。active_waitに進行中試行を保存。
比較でwaitは選択回数、wait_ticksは継続時間であり、旧版の毎tick選択回数と混同しない。

## 動物の境界反発（2026-11-07）

`src/lw/configured_paths/wildlife_boundary.jl` に暫定固定設定として隔離。
世界の境界を直接知るショートカットで、学習や視覚から生じた反発ではない。
`wildlife.boundary_gradient` は通常LWでは既定false、animals_onlyの世界生成では既定true。
scent_runは既存比較を保つため既定false。scent_motion_longrunは既定ON、
`--no-boundary-gradient` でOFF。各実行のconditionsに設定と係数を保存する。
幅8世界単位、強度2、身体余白0.25。各辺からの距離dに対し
`2*clamp(1-d/8,0,1)^2` を内向きの方向ベクトルとして足して正規化する。
速度は変えず、中央では元の向きをそのまま返す。角では二辺を合成。
ウサギの探索・逃走、捕食者の通常移動・攻撃、局所攻撃と接近候補の予測に接続。
休息・待機を移動させず、水・障害物・境界の物理衝突判定も維持する。
獲物の未来位置は従来どおり観測速度の直線外挿であり、獲物の旋回予測まで実装したわけではない。
将来は観測された地形や活動範囲の関係勾配へ置換する。現在は人の移動には適用しない。
Worldにフラグを保存するため新しいチェックポイントでON/OFFを保持できる。
旧チェックポイントは型が異なるので、その実験の凍結ソースで読み込む。

## 捕食者の固定休息利益を撤去（2026-11-07）

PREDATOR_COGNITION.rest_benefit=.2を削除。休息の期待利益は0、実績は
実際の消費/food_value_scaleを負にした値だけとする。共通resolve_prediction!で
休息による報酬追加・親H軽減・方法H軽減はいずれも0になる。
許容幅以下の消費は新たなHを増やさず、超過時は既存の共通式で増える。
休息の局所完了（相手が見えていない）は維持するが、身体回復や親目的達成の利益を意味しない。
休息候補の初期priority（rest_weight=2）、600tick区間、休息場所記憶と訪問は変更していない。
疲労/回復の実状態がないため、将来その導入時に実測された回復利益を評価する。

## 捕食経路の局所修正（2026-11-07）

局所狩猟ON（従来の実験フラグ）に適用。予測が捕獲を保証しなくても直近1歩が通行可能なら
既存攻撃を継続する。3tickの攻撃区間は延長しない。直近が塞がれた時はroute_blockedで
その方法だけ失敗として閉じ、同じ観測対象への左右・接近・後退・待機をそのtickで再選択。
子方法の失敗を親の捕食Hへ直ちに転送しない。親の試行ID・固定見積もり・時間・消費は維持。
空振り・逃げられた・物理衝突でも局所狩猟の終了処理で120tickの回復を解除し、同じ対象へ
CHASEで戻す。局所狩猟OFFの旧身体状態機械には従来の回復待ちが残る。
対象が見えている限り近い別個体へ自動交換せず保持。見失っても既存history_ticks=20内は
最後の観測地点を手掛かりとして追う。観測期限後は探索/別の観測対象へ移行可能。
未観測の現在位置や生死は読まない。局所範囲外の視認対象へはapproach_speed=.35で再接近。
親の既存600tick区間での再評価は維持し、経路修正のたびに親期限を延長しない。
初回攻撃開始には従来の捕獲見込みを要求する。今回緩和したのは開始済み攻撃の継続条件。
候補の角度・優先度・期限・地形の直接参照は既存の暫定固定設定で、将来は観測MBと身体負担の評価へ置換。
countsにuncertain_continuation、route_blocked/unseen/out_of_range、route_retryを記録。
攻撃のmissesは捕食全体の失敗ではなく、その攻撃区間の非捕獲終端として数える。

## 有利な位置からの確率捕獲（2026-11-07）

世界規則はconfigured_paths/probabilistic_capture.jlへ隔離。通常はOFF、動物実験の
scent_motion_longrun.jl --local-hunt --probabilistic-captureでON。
ONではLocalHuntの3歩先の接触予測を呼ばず、現在観測位置への通行・到達範囲だけで
攻撃機会を判定。攻撃中は視認した対象への向きを更新し、既存3tick区間の最後に1回抽選。
各tickは実際に移動し、その距離を食料消費へ計上。失敗時も休止せず同じ対象への候補へ戻る。

世界側の成立条件: 対象が生存、距離<=2.5、視線と身体幅付き直線経路が通ること。
経路は0.5単位以下で分割し水・境界・障害物を検査。条件不成立は確率0、抽選なし。
成立時の確率は base=.1 + 近さ*.4 + 未警戒*.2 + 背後度*.1 + 相対接近速度*.15 - 草遮蔽*.1、
[.05,.9]へ制限。近さ=clamp(1-distance/2.5,0,1)、背後度は獲物の向きと接近方向、
相対接近速度は実際の直近変位（1単位/tickで正規化）。警戒はALERT/FLEE。
草遮蔽は[0,1]へ制限。全係数は未較正のゲーム設定で、動物生理の再現値ではない。
抽選時の距離/確率/不成立理由を世界イベントへ診断記録するが、候補選択には渡さない。
捕獲できる範囲内の最終動作を抽象化したもので、従来の接触半径.55まで一致を要求しない。
妊娠投資の損失、死体数、捕食栄養の処理は従来の共通経路を使う。

個体側の初期予測は別定義CAPTURE_ESTIMATE。観測距離1.25以内/外と、観測速度の接近/離脱で
4文脈に分け、近距離事前値.6、遠距離.3、事前サンプル2として成功/失敗から更新。
評価への重み2。新規攻撃の期待値は選択時に固定。接近候補にも見積もりの差を加える。
世界の正確な確率や未観測の警戒状態は読まない。向き/警戒/遮蔽ごとの主観学習までは未実装。
場所がよければ必ず成功することも、成功率が低ければ試行できないことも要求しない。
局所捕獲失敗のHは方法側だけ、親の維持/捕食は実摂取と経過・消費で評価する。
capture_experienceは[試行数,成功数]で保存。countsにprobability_capture/missと
capture_draw/blocked/out_of_reach/target_unavailableを累積する。

## 捕食者MBの世代継承実験（2026-11-07）

configured_paths/predator_mb_inheritance.jlへ実験者による選抜・コピーを隔離。
通常実行では無効。predator_generations.jl SOURCE_RUN OUT GENERATIONS DAYSでのみ実行する。
生存中tick数（deadモードを除く合計）が長い個体を親に選ぶ。同率は個体番号の小さい方。
上限日数で生きている個体は寿命未確定（censored）として記録し、上限を寿命と断定しない。
新世代は同じ世界・資源・ウサギ初期配置を再生成し、親の記憶を独立deepcopyして2体へ。

継承: 親維持/局所捕食BasicLoopの方法H・閾値・報酬・失敗経験・選択順序、場所記憶、
狩り実績見積もり、獲得方法/場所の評価要約、捕獲4文脈の試行/成功数。
初期化: 身体・空腹・親H・試行/受領証/一時ログ・直近観測・追跡対象・匂い・待機。
場所のseenは親世界の最終tickを引いて相対時刻へ移し、未来の記憶にしない。
獲得評価はsites/methods要約だけコピーし、last_result_usや進行試行を持ち越さない。
子同士・親子の辞書や方法ノードは共有しない。識別子と乱数系列は子ごと・世代ごとに新規。
判断seedは20261106/20261107 + 1000*世代 + 個体番号、捕獲seedは20261106 + 1000*世代 + 個体番号。
ウサギ/地形seedは固定、捕獲乱数と判断乱数は世代ごと変更。突然変異は加えない。

これは同じ環境への記憶継承・選抜実験で、生物学的遺伝や未知マップへの汎化ではない。
生存差には初期位置・遭遇・抽選・2個体間の競合も含まれる。
選抜を繰り返しても改善を保証せず、MB効果の厳密比較には同じ乱数の未継承対照が別途必要。
各世代の初期/日末/最終状態、親と選抜理由、継承経験、打切り情報、処理時間を保存する。

世代継承ランナーの第5引数generation_offset（既定0、非負整数）で世代番号を継続できる。
例: 前回generation-3を入力し、20 30 3を指定すると第4～23世代を追加実行する。
判断/捕獲乱数も通算世代番号に従い、続行時に第1世代の系列を再利用しない。
conditionsのsourceには実際の親チェックポイントのディレクトリを記録する。

## 継承MBと未経験MBの対応比較（2026-11-07）

inheritance_paired_compare.jlで第23世代の選抜個体を固定し、これ以上の親選抜はしない。
シードコード101～110を事前指定、各コードで未経験/継承を各2体・30日上限で比較する。
地形とウサギ初期乱数は固定、判断/捕獲乱数はコードで変更し、ペア内は同じ系列を使う。
初期の世界・身体・資源を再帰的に値へ展開し、辞書をソートして内容ハッシュを比較。
乱数生成器はコピーから64個のUInt64を取り出して系列一致を検査（本体は消費しない）。
Julia Serializationのバイト列はキャッシュ/メタデータ等を含み得るため一致判定に使わない。
初期loop seedもペア内で一致を検査。動きが変われば後続の乱数消費順は分岐し得る。

主指標は各ペア2体の平均生存日数の継承－未経験差（30日打切り平均）。
早期死亡は3日以内と事前定義し、副指標として率を比較。30日生存も別記する。
2体は相互作用するため統計単位は10シードのペア。ペアを復元抽出するbootstrap10000回の
95%区間と、全2^10通りの符号反転による両側値を参考に計算する。
固定した親MB・地形での探索的比較であり、別の親や地形への一般化ではない。
実行順はシード偶奇で交互にし、速度比較を主目的にしない。

## 捕食者の単一休息地点（2026-11-07）

`PREDATOR_COGNITION.single_rest_place=true` は暫定固定の候補数制限。
`configured_paths/predator_rest_place.jl` に隔離。最初の休息地点を保持し、既存の複数記憶は
経験数・最終経験時刻・キー順で1地点へ正規化。falseで従来の複数記憶を許可する。
日次cognition出力に設定と地点を保存。帰還の強制や休息報酬の追加ではない。
将来は目的と場所選択の階層化、住処変更の学習へ置換する。

訂正（同日）：`single_rest_place` は休息場所の記憶制限ではなく想起幅1を表す。
場所固定・旧MB削除を撤回。現在の共通MB重みが最大の休息先だけを候補へ渡す。
複数地点は既存の記憶上限内で保持・更新・継承し、経験が変われば想起先も変わる。
関数名は `configured_predator_rest_candidates!`。falseで全候補を渡す。

## 共通の昼夜視覚（2026-11-07）

`src/perception/ambient_vision.jl` の `AmbientVision.RULE` に種別係数を集約。
昼の視認距離に対する夜の倍率はhuman=.05、predator=.65、rabbit=.50。
2026-12-03に人の倍率を.25から.05へ変更。通常の暗い環境で、人は近くの対象だけを視認する設定。
食料・他者の基準距離12は夜.6、通常の形状/遠景48は2.4、遠景有効時の拠点観測6は.3となる。
地面模様の距離4は夜.2となり、現在の最短サンプル距離1より短いため夜の模様サンプルは不明になる。
距離はワールド単位。昼の値と動物の係数は変えず、夜間の休息・移動禁止は追加していない。
未較正のゲーム仮設定であり、生理測定値や全種一般の夜行性を示す値ではない。
共通式 `dark_range + (1-dark_range)*illumination`。照度入力は0..1の正規化値。
現状は昼1/夜0の二段階で、0は夜の基準明るさを意味し完全無光の物理照度ではない。
通常LWはclock.day_usとphase_boundaries_us[3]で切替。動物単独の既定は17280秒/日、11520秒から夜。
日境界で昼に戻る。黄昏、月光、天候、暗順応は未実装。倍率1にすれば当該種の夜間減衰を無効にできる。
視野角・遮蔽・草・動き/追跡による既存補正へ乗算する。嗅覚・身体衝突・記憶の座標は変更しない。
人は食料、他者、危険、拠点、地面模様、目印形状、遠景、動体/野生動物、地面/携行物品へ接続。
既知の餌場の空確認は `min(1.25,12*range_factor(:human,illumination))` 内だけ。
暗くて見えない既知の餌場を、在庫なしという新観測にしない。
公開倉庫の内容閲覧は既存の拠点検査ショートカットのまま。近距離の移動可能性/地面抵抗判定も既存の身体予測として残す。
接触圏の基礎observeが返す他者の所持情報も既存のまま。全感覚経路の照度統制を完了したという意味ではない。
2026-12-03の追加監査で、`lateral_obstacles`の7方向・距離12の構造観測に照度未接続が見つかり、同日修正。
`src/lw/decision/lateral_bias.jl`の`LATERAL_OBSERVATION_RULE`は既存昼距離12・高さ下限1を集約。
通常LWから照度を渡し、hitとclearの両方を人の共通倍率で制限する（夜は.6）。
`coverage=complete`は7方向の採取完了、`sampled_range`より先は`outside_observation=unknown`。
夜に見えない岩や通路を新規観測として候補・反発場へ出さない。歩行1/走行最大1.5の身体予測とは別。
[監査と修正](LW_Composition_Walk_Audit_20261203.md#夜間の構造観測制限と拠点松明の追加)を参照。
光源自体の発光検出は既存方式を維持。同日後続変更で静止光源の局所照明を追加（下記）。
捕食者は獲物・同種相手、兎は人/捕食者の視認に共通係数を適用。
遠景の予測/間隔観測は照度が変われば新規観測し、昼の視界を夜へ流用しない。
動物のsnapshotと世代実験条件に係数を保存。構造体レイアウトは変更しない。

## 拠点の補助松明（2026-12-03）

`src/lw/world/camp_torches.jl`の`CAMP_TORCH_DEFAULTS`。判断の固定上書きではなく暫定の世界配置。
`scene.camp_torches`は省略時に`personal_houses`の真偽を継承し、明示falseで無効。
`scene.camp_torch_settings`で調整する。共有中心の四方向に最大4本、各個人宅入口横に1本。
半径.08・高さ1.4・光量.04、共有部の配置半径2.5、入口から前/横へ各.35、配置余白.15（距離はworld単位）。
障害物・家・設備・食料・水・既存光源等と重なる候補は置かない。各個体の帰還先を教える処理はない。
非衝突の視覚物体として既存の形状・発光観測へ渡す。夜の発光検出上限は28.8、視野と遮蔽に従う。
中央焚火・入口松明は保持。追加松明は巨大焚火判定に入らず、固定焚火休息・熱源を増やさない。
保存再開では入力から決定的に再生成し、配置を`world_checkpoint.camp_torches`とsummaryに記録する。

## 静止光源による局所照明（2026-12-03）

`src/lw/perception/local_lighting.jl`の`LOCAL_LIGHTING_RULE`。暫定の世界/感覚近似であり、行動の固定上書きではない。
`scene.local_lighting=true`が既定、falseでOFF。`scene.local_lighting_settings`から数値を調整。
radius_scale=20、max_radius=12、occluder_height=1（距離・高さはworld単位）。
光量Iの影響半径は`min(12,20sqrt(I))`、松明.04なら4、中央の巨大焚火16なら12。
範囲内の寄与は`(1-d²/R²)²`、範囲外は0。照度は環境照度と、遮蔽されていない各光源寄与の最大値。
光源を重ねても無制限に明るくせず、昼は1を維持。実物の照度や火の寸法との較正は未実施。

**観測者ではなく対象の地点**の照度を共通視認距離式へ渡す。火のそばから暗い遠方まで一律に見えることはない。
光源→対象は高さ1以上の形状の2D遮蔽、観測者→対象は各観測の既存の視野・遮蔽を用いる。
非衝突の炎と光源自身は自身の照射を遮らない。対象の手前表面は照らせるが裏面は影になる。
形状rayは暗い手前障害物を飛び越して奥の照らされた物を見ない。ρによる解釈は観測後に行う。

[人の目印形状](../../src/lw/perception/landmark_shapes.jl)は従来どおり高さ1 LW以上、昼の最長視距離48 LW（表面まで、境界を含む）。
観測者から物体の中心までが視距離＋物体半径を超えるものを、数値丸めの余白を残して事前に除く。
局所照明があるときは暗くても昼の範囲を残し、視線上の最前面で照度を評価する。
通常の形状と設定経路の焚火は同じ場面で候補を共有する。点光源の到達距離と遮蔽にはこの制限を使わない。
食料は[視認処理](../../src/lw/perception/movement.jl)の `FOOD_VISUAL_RANGE`（従来の昼の半径12 LW）で先に地点を絞る。
局所照明がなければ環境光に応じて半径を縮める。既知地点の空確認は視認可能かつ1.25 LW以内で、釣り場は除く。

人の地面・障害物・形状/遠景・食料/空確認・拠点・他者・物品・危険/動体・教官/会議の既存視覚へ接続。
障害物clearの拡張は`LATERAL_OBSERVATION_RULE.lit_clear_step=.5`ずつ確認し、最初の見えない点で打ち切る。
点の間は未確認で、.5より細い影を飛び越す可能性が残る。`sampled_range`は各方向の終端の最大値で、全方向の保証距離ではない。
照明下で移動・旋回した遠景予測は再観測する。静止中・昼・照明OFFの既存間隔は維持する。
光源と遮蔽物は世界構築時に一度準備し、保存復元でも再構築。規則を`world_checkpoint.local_lighting`とsummaryに記録。
個体MBへ実光源のID・配置や照明場を渡さない。聴覚・嗅覚・私有倉庫・身体衝突・行動選択規則は別。
初版は静止光源だけ。携行物は従来の発光点検出のみ、動物本人の局所照明、反射、3D影、壁/屋根、暗順応は未実装。
[実装・検証範囲](LW_Local_Lighting_20261203.md)を参照。

## 共通身体核と捕食者身体版（2026-11-07）

`src/body/physiology.jl` のexert/recoverを人と捕食者で共有。身体の更新のみを担当し、移動幾何や行動選択は含めない。
人のwalk/run/climb/rest/metabolizeが共有核を使用。人の既定係数・判定は維持。
捕食者の仮係数は `configured_paths/predator_physiology.jl` のPREDATOR_BODYに隔離。
burst上限10、休息回復burst2/tick、strain0.15/60/tick、回復低下の食料尺度360。
移動疲労0.001/実距離、攻撃疲労0.003/tick・burst消費0.6/tick。
休息の追加消費0.05*(64/17280)*18/tickを回復係数で補正。従来の基礎600/日と移動0.1/距離も継続。
食料容量1800の単位を維持し、身体reserveと旧foodは同じ収支更新の鏡像。毎実行前に一致assert、消費/捕食は一度だけ計上。
strain=1またはdamage=1で移動不能。攻撃開始には3tick分のburstが必要。実行中に不能になった攻撃は局所失敗で閉じる。
身体版はscent_runのshared_body=trueで既定ON、falseで旧実験へ戻す。
生理サイドカーはチェックポイントtupleの7番目（1〜6の既存要素は維持）、初期状態はphysiology-initial.jls。
世代コピーでは身体を新規生成し、学習済みMBだけを引き継ぐ。既存TrialPredator/PredatorMindの型レイアウトを変えず、旧学習済み保存を読める。
身体版での再開は7番目のphysiologyもanimal_trial_step!へ渡すこと。省略すると旧身体経路になる。
これは現在の動物単独・学習済み実験の接続。通常LWの単純捕食FSMや兎へ身体版を自動接続したものではない。

休息需要=strain+瞬発力の不足率。休息基礎優先度は固定2から4*需要へ置換、空腹反発は従来どおり。
需要<=1e-6ならrest/visit_rest候補は出さない。場所記憶は保持する。
休息の予定時間は回復速度から算出し1〜600tickへ制限（600は固定滞在時間ではなく既存試行上限）。
回復完了、または開始時より空腹重みが既存許容幅0.05を超えて増した時は再考。行動を強制的に狩りへ切り替えない。
休息の実績は実際の需要低下から食料消費を差し引き、見積もりと共通resolve_prediction!で比較。
昼夜は視覚条件のまま。睡眠時刻の強制、消化・死体保存・損傷発生/自然治癒は今回追加していない。

## 食料需要による無益な獲得候補の抑制（2026-11-07）

`configured_paths/predator_food_demand.jl`。動物単独の身体版で既定有効、shared_body=falseで旧挙動。
暫定固定: 既存initial_food=900を備蓄目安とし、不足量と予測基礎消費を比較する。
不足量が予測消費以下ならhunt/visit_food候補を外し、無報酬idleを候補へ追加する。
探索の消費は既存episode_ticks=600、餌場移動は移動見積もり+600、idle再評価はdecision_ticks=60。
狩りの期待値も学習見積もりを不足量で上限化し基礎消費を引く。ただし過去の低い見積もりだけで
空腹時の探索まで閉ざさない（候補の需要判定は不足量対消費）。移動追加消費はまだ予測に未算入。
経路・成功記憶は保持。待機は基礎代謝のみ、回復報酬なし。疲労回復候補や同種相手対応は残る。
胃の満腹ではなく備蓄需要の近似。消化・貯食・将来需要へ置換予定。通常LWの単純FSMには未接続。
候補のfood_demand_forecastと試行記録に予測を保存する。抑制された候補は選択記録に残らない。

## 動物単独実験の草資源倍率（2026-11-07）

既存wildlife.grass_scaleをanimal_trial_world/scent_run/世代runnerへ接続。
世代runner第7引数（既定1.0、有限正数のみ）。今回の実験では3.0を指定。
初期量とセル容量を倍率化するため、既存2日で容量分を戻す再生式の絶対再生量も同倍率。
草のセル配置・密度特徴・地形・初期個体配置・兎の消費/選択は変更しない。
これは世界資源条件であり固定行動ではない。conditions/resultに倍率を記録。
旧実験の凍結入力は変更しない。量不足と行動上の餌への到達問題は別途検証する。

## 人あり世界への学習済み捕食者の実験接続（2026-11-07）

専用runner `humans_learned_predators.jl INPUT DONOR_GENERATION OUTPUT DAYS [DONOR_INDEX=2]`。
通常LWへ自動適用せず、凍結ソースの接続点だけを変更する。人の設定経路・研修条件を入力から保持。
実験者が指定したMBを2体へ独立コピーする暫定設定。身体/急性親H/進行中試行/知覚は初期化。
人側のrosterを入力と接続し、兎は成体95+初期幼体5、草3倍、捕食者は学習済み2体。
従来の単純捕食FSMはpredator_count=0で無効化し、二重捕食・二重更新を避ける。
動物単独の更新をprepare/advanceへ分離して、人の観測と行動の間に同じ実装を接続。
兎は人と捕食者へ反応、人は兎/捕食者を動体・外見として観測。捕食者から人への攻撃、
人の狩猟、捕食者の人に対する威嚇は未接続。動物単独の相互作用と区別する。
捕食者cohort（MB・局所状態・身体・匂い・乱数）は日次checkpointの同じ直列化グラフへ追加。
人の30日生活を見るため捕食者全滅でも停止しない。実験入力/条件/凍結ソース/日別進捗を保存。

## 人の残留臭による局所反発（2026-11-07）

`configured_paths/human_scent.jl`、HUMAN_SCENTへ仮係数を隔離。
人あり専用runner第6引数trueでON、既定false。通常LW/動物単独は自動ONにしない。
暫定固定: 人臭の負の価値（捕食者3/兎2）は未学習。将来は種差・経験MBにより更新する。
4mセル、60tickごとに各人の現在セルへ0.5加算、容量4、17280tick=1日で線形消失。
場の更新だけが実在位置を使う。動物は半径8m内の残留臭セル中心と減衰強度だけを参照し、
現在の人座標、拠点ラベル、未観測の遠方マークは参照しない。風・壁による拡散遮断は未実装。
距離減衰(1-d/8)^2による外向きベクトルを、既存移動方向へ加算。多数セルの合成反発は種の係数で上限化。
捕食者は移動/追跡/飛びかかり/退避/記憶地点への移動に適用。衝突検査と実消費は既存の物理更新が担当。
兎はSEARCHの移動のみ、授乳帰巣の既存ポテンシャルに重ねる。視認によるFLEEは既存の逃走を優先。
休息/採食/睡眠中の強制移動、幼体の巣離脱、人側の固定認知停止解除はしない。侵入禁止ではない。
`HumanScentField`は捕食者cohortに保持し、日次checkpointへ保存。日次human_scentに
マーク数、deposit数、種別sample/signal/turn数を記録。回数は遭遇数ではなく関数適用回数。
専用18項目PASS（局所性・残留・減衰・実移動・保存・OFF更新一致）。wildlife CIへ追加。

## 固定の濃い拠点臭と弱い通過跡（2026-11-07）

ユーザー指定により拠点を固定匂い源に変更。上記初版の残留臭設定を本節の値で更新。
`HumanScentField(camp=scene.home)`で拠点中心の常設源を設定（強度4、半径8m、減衰なし）。
人ありrunnerの人臭ON時に接続。人が不在でも維持し、匂い源の存在は世界の固定条件。
動物へは半径内の勾配として作用し、拠点ラベルによる禁止/強制退避はしない。
`HumanScentField()`は拠点源なし。runner第6引数falseなら匂い系全体OFF（既定false）。
通過跡は60tickごと0.05、セル上限0.2、寿命600tick。通過跡の合成勾配も0.2を上限とし、
人が通る道全体を強い回避帯にしない。拠点源はこの通過跡上限の対象外。
既存の種別係数（捕食者3/兎2）・衝突/消費・移動時だけ作用する範囲は維持。
この常設源は暫定固定として設定経路に隔離。将来、居住・施設・経験の仕組みへ置換する。
条件ログfixed_camp_scent、日次human_scent.campとruleに記録、checkpointにも保存。
HumanScentFieldの保存構造を更新したため、新仕様は新規開始用。旧保存は当時の凍結コードで読む。
専用27項目PASS（人不在での維持・時間不変・弱い跡/強い拠点の分離・局所性・保存・通過跡の重複上限など）。

## 捕食者の川越し直接接近見積もり（2026-11-07）

`configured_paths/predator_water_approach.jl`、`PREDATOR_WATER_APPROACH`。
local_hunt接続時の暫定固定（enabled=true、falseで従来動作）。sample_step=0.5mは直線の最大標本間隔。
観測した獲物/最後の観測位置への線分に水面があれば、その直接接近候補を除外する。
既存局所狩猟同様、地形の実値参照を使う近道であり、認識学習の実装済み宣言ではない。
対象/現在地が変われば再評価。永久的な獲物除外、捕食親の失敗/H追加、休息への切替は行わない。
他の到達候補がなければ既存SEARCHへ戻す。外側の旧選択器による同tick再取得を防ぐ。
進行中のATTACKは既存の成否判定を維持。橋・広域迂回・泳ぎの評価は未実装。
将来は地形MBからの不確かな見積もり/迂回候補へ置換。
条件ログdirect_water_approach、LocalHunt.countsのwater_direct_rejected（候補tick）と
water_target_released（追跡解除）に記録。保存型は変更しない。

## 逃走観測からの追走/離脱（2026-11-07）

`configured_paths/predator_pursuit.jl`のPREDATOR_PURSUIT。統合実験はcohort.pursuitsを接続してON。
animal_trial_prepare!/advance!のpursuits=nothingがOFF（動物単独の既定）。人側の判断は変更なし。
連続観測位置から獲物の外向き速度を推定し、0.1m/tick超を暫定の逃走判断とする。
未観測なら判定保留。獲物の内部状態・真の速度は選択に渡さない。
共通BasicLoopでpursue/abandonを選ぶ。初期係数は進展2、疲労3、未解消残差1。
空腹、身体疲労、20tick内の予測接近率、代謝＋移動費を候補評価へ使う。
追走0.85m/tick、見積もり20tick、許容距離差0.5m、実移動1mあたり瞬発力0.2/追加疲労0.002。
既存の距離比例エネルギー消費に加えて、同じBody.exertで瞬発力と疲労を更新する。
予測は開始時固定。20tick経過時の距離残差を子MBのHへ一度だけ渡し再選択する。
獲物停止・観測喪失・身体限界・親目的変更で子を終了。捕獲範囲到達は子のみ成立、報酬0。
捕食親へ局所到達を食料獲得として転送しない。攻撃抽選と捕獲報酬は従来どおり。
離脱対象は暫定20tick再取得を抑制、停止を観測すれば早期解除。永久除外ではない。
種別速度・身体係数・判定幅・時間は暫定固定として隔離。将来は身体較正/経験/文脈へ置換。
予測不能や経路失敗を世界の真値で正解判定せず、川の暫定通行見積もりは前節のまま。
条件pursuit_decision、日次predator_pursuitsのcounts/records/Hに記録。
新sidecarもcohort内でcheckpoint保存。旧再現比較は既存状態を保持した明示移行のみ。

## 追跡の局所成功と餌場の不成果（2026-11-07）

`predator_pursuit.jl`は捕獲距離到達を追跡方法の成功証拠として渡す。
子目的と方法の未解消Hは解消するが、過去のfailure_H_totalは保持し、completion_reward=0。
食料確保の親Hや捕獲実績は接近だけで成功にしない。

`configured_paths/predator_food_site.jl`のPREDATOR_FOOD_SITEは認知版で既定enabled=true。
falseで蓄積/反発とも無効。暫定係数scale=.25、tau=3、指数上限8（数値発散防止）。
反発=.25*expm1(min(8,u/3))。u=1/3/6/9で約.099/.430/1.597/4.771。
未解消不成果uは既知餌場の半径place_cell=8m内で実際にhuntした時間600tickを1単位とする。
重なる場所には最近傍の1地点だけ帰属。同距離はキー順で決定。再選択や到着では増えない。
短時間の探索はeffort_ticksへ持ち越す。移動/休息/死亡時間は対象外。
世界の獲物数を参照せず、本人の位置と場所記憶・狩猟時間・摂取だけを使う。
捕獲で得た実摂取量/(hunt_prior .3 * food_value_scale 900)を未解消量から引く。
小型幼体67.5なら.25単位、成体1350なら5単位（容量超過分は成功栄養に含めない）。
端数は探索時間へ戻す。勾配は整数単位で更新する暫定実装で、連続感度モデルではない。

保持は既存mind.estimatesのfood_site:<site>:unresolved/effort_ticks名前空間。
旧checkpointは未登録=0から開始し、過去の空振りを推測して後付けしない。
food_site_evidenceとして日次mind報告、候補にはfood_site_repulsionを保存。
餌場visit候補のpriorityにだけ減点し、位置/到達経路/acquisitionの到達実績は維持。
食料目的以外の通過や退避経路には適用しない。huntの方向場への直接適用は未接続。
将来は場所半径/必要探索時間/期待栄養の単位を経験とρへ接続する。

## 兎の接近残差H試作（2026-11-07）

`H.RabbitApproachPolicy()`を`H.step!(...;policy=...)`または
`LWGrazing.advance!(...;grazing_policy=...)`へ渡して明示ON。既定は従来FSM。
`configured_paths/rabbit_approach_parameters.jl`のRABBIT_APPROACH:
移動見積もりspeed=.2m/tick、minimum_ticks=10、許容距離distance_band=.25m、
H上限32、個体別セル記憶上限64、診断履歴64。旧温度尺度2は2026-11-30に撤去。
自己位置と近傍8セル観測は既存のショートカットで、将来は経験/ρの見積もりへ置換。

見積もりは選択時の距離/.2（最低10tick）で固定。SEARCH実行tickだけを数え、
期限でmax(0,実距離−予測距離−.25)/max(.25,初期距離)を、そのセルのHへ一度だけ加算。
再観測/再選択ではHを消さない。目標セルへ実際に入ったときだけその接近Hを解消。
休息・採食・睡眠・警戒・逃走・授乳帰巣の強制SEARCHは接近評価を進めない。
局所到達から採食/身体維持の報酬を作らない。餌の不成果や親維持Hはこの試作では未追加。

候補は従来の草量/距離/向き/直前セルのスコアからセルHを引く。
2026-11-30以後、複数候補の比較はHで温度を変えない共通softmaxへ接続。
既定の指数候補幅（最小1、最大8）を維持。全候補へ戻す設定でも、圧0のargmaxと
圧>0の抽選への切替を撤去。同じ候補集合なら圧によらず同じ確率変換。
候補1件は乱数不要、複数なら1回抽選。旧全候補版の圧0/1候補時は乱数消費が変わる。
区画自身のH減点を使う軽量版で、BasicLoopの証拠更新本体の利用ではない。
一時的に目標から離れる隣接セルも候補で、特別な脱出/ワープ/餌場禁止はない。
記憶上限ではH最小（同値はセルID順）を忘れる。長期保持保証ではない。

policyオブジェクトが個体別H・見積もり・RNGを所有し、直列化可能。
呼出し側は同じpolicyを毎tick保持し、再開時には世界と一緒に保存する必要がある。
長期統合runner `humans_learned_predators.jl` の第7引数 `true` で接続する（省略時false）。
同じpolicyをpredator_cohort内に保持し、H・固定見積もり・RNGを日次checkpointへ保存。
日次結果のrabbit_approachには個体別H・目標・経過・見積もりを記録する。
通常LW単独runnerへの自動接続はまだしていない。
旧世界構造の変更はなく、試験では旧day-006 checkpointを読み込める。

## 捕食者の任意渡河（2026-11-08）

`predator_crossing.jl` の `PREDATOR_CROSSING`。mind.estimates["crossing_enabled"]=1でON、既定OFF。
同じ維持親MBの候補cross:east/westとして共通のchoose_method!へ渡す。
2026-11-30以後は渡河候補自身のH減点であり、親Hの平坦化はない。
priorityは食料圧−2.5−見積費用/900。Hや失敗回数による強制選択はしない。
身体備蓄が渡河見積費用の1.2倍以下、予測移動strainで1以上、着地点が岩/水なら候補を出さない。
満腹時は既存の食料需要フィルタを適用。到岸は局所成功のみ、親Hと食料報酬は変更しない。

数値：陸上.22m/tick、水中.12m/tick、水中移動消費は陸上の4倍（基礎代謝は別に1回）。
着地点は同じzの対岸+1m、到着半径.4m。予測時間は陸/水距離と速度から1.5倍余裕。
川式と自己位置を使う暫定的な完全地形知識。獲物の真の分布は参照しない。
水中では休息/期限による再選択を岸まで延期する暫定固定をconfigured_crossing_committedへ隔離。
死亡による終了は延期しない。障害物/世界境界は通り抜けない。
流速/深さ/浮力/溺水/水泳疲労の種差は未実装。兎は従来どおり水へ入らない。
将来は観測地形MB、泳ぎと上陸の身体能力、経験からの費用予測へ置換。

実験配置は `predator_crossing_layout.jl` のCROSSING_LAYOUTで隔離。
west_rabbits=20、seed=20261108、岸から3m以上の草地を選び家族単位で東西20:80へ配置。
出生/授乳情報は保持し初期位置/巣だけ変更。行動側には全体の配分を伝えない。
`crossing_longrun.jl INPUT DONOR OUTPUT DAYS [true/false]` は人なし、捕食者2、草scale3、
兎H/繁殖ON、同じ旧BのMBを継承し、渡河選択時H/確率/食料/費用と成否を記録する。
日次checkpointには世界・全MB・RNG・兎H・集計を保存。全捕食者死亡後も指定日数まで進める。

### 捕食者の基礎消費を半減（2026-11-08）

PREDATOR_ANIMAL_TRIAL.daily_foodを600→300食料相当量/日へ変更。
実カロリー/重量への較正ではなく、捕食間隔と再生のバランスを調べる暫定身体条件。
移動.1/距離、水泳移動4倍、初期備蓄900、需要目安900、容量1800、成体栄養900×実験倍率1.5は維持。
実行と費用見積もりは同じdaily_foodを参照。休息の追加費用は変更しない。
旧600の実験ソースは凍結済み。比較は同じ初期条件からの新規90日で、状態の途中移行ではない。

### 捕食者なし・草半量の比較（2026-11-08）

`crossing_longrun.jl INPUT DONOR OUTPUT DAYS [crossing=true] [predators=2] [grass_scale=3]`。
predatorsは0/2、grass_scaleは有限の正数。世界資源の既存wildlife.grass_scaleを実験引数化。
1.5は旧3.0に対し、各セルの容量・初期量・容量比例の再生量を半分にする。
草の配置、地形、兎の初期状態、繁殖率を直接変更しない。conditions.jsonへ実値を保存する。
期間上限は360日のまま。草半量は途中の状態変更ではなく初日から比較する。

第8引数 `add_predators_from_checkpoint` は捕食者なしの日末状態に2匹を追加する実験専用。
世界時刻・草・兎の身体/繁殖/乱数/Hを保存状態から保持し、草倍率の途中変更は拒否する。
捕食者は既存試験の初期位置・身体条件と指定ドナーMBで新規導入。場所記憶の時刻を導入時へ合わせる。
期間は追加日数、日次dayは追加後の日数、absolute_dayは元世界からの通算日数。

### 母個体の幼体セル採食反発（2026-11-08）

撤去済み：同日の巣穴方式へ置換。以下は実験履歴であり、現行APIではない。

`configured_paths/rabbit_nest_grazing.jl`、`RABBIT_NEST_GRAZING`。
生存する自分の離乳前の子のセルに対して、採食費用=1+4×草容量。
capacity_multiplier=4、cost_floor=1は草量と同じ評価尺度の暫定値。
現在のセル資源上限を上回るので母親はそこで採食せず探索へ移る。
近傍の採食目標評価からも差し引くが、通行禁止・授乳禁止ではない。
逃走/授乳の既存上書きを優先。他個体や離乳後/死亡後の子には適用しない。
`G.advance!(...;nest_grazing_avoidance=false)`でOFF、既定true。
子の位置・血縁・生存状態は世界データの直接参照という暫定固定。
将来は観測・巣記憶・子との関係MBからの採食勾配に置換する。
草の実量/観測値を書き換えず、行動の評価費用として接続。
crossing_longrunのconditionsにONと係数、H目標変更時はrecordsに
grazing_relation_changedを記録。保存状態のrequests/consumedでも作用を検査できる。
新生児数×母数の全組合せ検索をせず、一回の走査で母→セル集合を構築する。

### 幼体の巣穴（2026-11-08）

`configured_paths/rabbit_burrow.jl`のRABBIT_BURROW.enabled=true。
繁殖ONかつ母IDあり・28日齢未満の幼体は出生地点の穴内として扱う暫定世界規則。
掘削・入口・内部地形・自発的な出入りは省略。離乳境界で自動的に地上扱い。
捕食者の視覚と両捕獲方式（従来/確率）で保護し、人へのvisibilityも0。
授乳・餓死・匂いは既存のまま。母を含む全個体の草採食は通常ルール。
enabled=falseを凍結前に設定すると旧草上待機へ戻る。繁殖OFFでは無効。
conditions.rabbit_burrowへ設定、日次dependent/保存個体born,motherで対象を追跡可能。
将来は穴の形状・入口の観測と出入り行動へ置換する。学習による隠れ行動ではない。

捕食者なしの巣穴対照実験：crossing_longrunの第8引数の保存状態をpredators=0でも
継続可能とした。元状態に捕食者がいないこと、草倍率一致、日末境界の検査は維持。
年齢・繁殖/乱数・草・兎Hを引き継ぎ、再配置しない。donor引数は0匹時には未使用。

### 授乳前のまとめ採食と不足による再要求（2026-11-08）

`configured_paths/wildlife_reproduction.jl`のRABBIT_NURSING_PLAN。
request_energy=4（幼体1日消費分）、milk_target=8は既存身体値。
子の不足＋帰巣中の子の消費を効率.75で母体必要量へ換算し、母の留保35と帰巣消費を足す。
move_speed=.2、move_cost_per_tick=.012は既存移動の値、travel_slack=1.5は直線距離への暫定余裕。
departure_cap=85は既存通常満腹値。上限を超えた必要量を待ち続けず85で出発可能。
準備中は満腹休息より採食を優先するがgut_limit=3.8、sleep_limit=1、minimum_grass=.005は
既存の胃/睡眠/採食境界を保つ。採食速度・消化速度・身体容量は増やさない。
enabled=falseは準備/帰巣の設定介入のみ無効化し、従来の日次打切りへは戻さない。
血縁・子のenergy・巣座標・世界草量を直接参照する暫定固定。将来は観測と関係MBへ置換。
母ごとに全幼体の不足を合算。1tickの小さな補充を繰り返さないよう子energy<=4で授乳を開始し、
その場の兄弟の不足を8までまとめて補充する。供給不足なら次tick以降も再試行可能。
nursed_dayは最終授乳日の記録のみ。日次の実施済みを要求/供給の遮断に使わない。
conditions.nursing_plan、既存milk_in/out/nursing_visits/nursed_day、比較用eventsに記録。
遠方・低資源で準備が間に合わない可能性は残る。子の余命からの緊急出発は未実装。


## 2026-11-08 兎の任意渡河（暫定固定）

地域的な草不足から移動できる候補としてRabbitSwimmingPolicyを追加。通常OFF。既存RabbitApproachPolicyを包み、探索中・岸から6以内で64tickごと（個体ずらし）に検討する。空腹と局所Hで確率上昇、近傍の観測草量で低下。対岸の草量は参照しない。
川形状・着岸点の世界実状態参照は暫定固定。陸上速度0.2/水中0.1、消費0.012/0.036（各tick）。費用予測×1.5＋余力5を満たす場合のみ候補化。岸で授乳・逃避上書きがあれば中断、水中は着岸まで継続。障害物・境界は貫通せず、巣穴幼体は泳がない。流速・溺死・体温は未実装。将来は岸の観測・身体MBへ置換。
実装はsrc/lw/configured_paths/rabbit_swimming.jl。crossing_longrun.jl第9引数rabbit_swimming=trueで有効化。conditions.jsonに条件、日別にselected/arrived/swim_ticks/interrupted累計、個体記録に選択・到着を保存。途中の目的地・乱数をチェックポイントで継承。水中に取り残すためON保存状態からOFFへの切替は拒否。


## 兎近傍GPU接続（2026-11-08、実験用）

`crossing_longrun.jl` 第10引数 `cpu`（既定）/`gpu`/`gpu_audit`。通常CPU動作を維持し、GPU利用時のみOpenCL.dllへ接続。H・乱数・草更新・行動選択はCPUのまま。状態確定後、近傍観測が必要なSEARCH個体の候補を一括転送し、静的な岩との線分クリアランスを返す。川・境界条件は元のFloat64処理。
`src/ecology/herbivore/neighbor_batch.jl` の `RABBIT_NEIGHBOR_GPU_BAND=0.001`（地図座標単位）はFloat32境界再判定用の暫定数値許容帯。帯内・非有限値は元のCPU判定へ戻す。対象地図・障害物座標は絶対値1000以内に制限。任意地形に対する数学的な誤差保証ではないため、新地図ではgpu_auditでCPU照合が必要。世界・tick・観測元位置が違えばキャッシュを使わない。静的障害物が変わった場合は再初期化が必要。
実行ハンドル・キャッシュは保存状態に含めず、ロード後にバックエンドを再生成。conditionsと日別neighbor_gpuに機種・バッチ数・候補数・キャッシュ利用・境界再判定数を記録。これは計算方式の切替であり、固定行動の追加ではない。


## 2026-11-08 観測要求・結果の共通バッチ型

RabbitNeighborBatchをCPU/GPU共通に変更。要求はFloat64の始点・終点配列、結果はBool配列。個体×近傍方向の固定配列で要求位置を引き、毎tickの辞書登録・検索を除去。配列は個体数増加時のみ拡張し再利用。GPU用Float32への変換も事前確保領域へ書き込む。CPUは同じ要求に元のFloat64線分判定を適用する。観測時刻・要求生成条件・草/H更新順は変更しない。
ランナー第10引数はcpu（従来逐次、既定）/batch_cpu（共通型CPU）/gpu/gpu_audit。既存enable_rabbit_neighbor_gpu!も互換入口として残す。GPU境界帯0.001と監査は継続。計算方式のみで、新たな固定行動・観測間引きは加えない。


## 候補数によるCPU/GPU自動切替（2026-11-08）
第10引数auto/auto_auditを追加。共通要求バッチの候補数がRABBIT_NEIGHBOR_GPU_MIN_QUERIES=128以上ならGPU、それ未満ならCPU。暫定の実行系パラメータで、最適な境目の確定値ではない。個体の行動・H・観測時刻は変更しない。CPU選択時はFloat32変換・転送・GPU呼出しを行わない。GPUハンドルは初期化時に用意して再利用。cpu_batches/gpu_batchesおよび双方の候補数を日別累計で記録。既定は従来cpuを維持。30日比較ランナーはbatch_cpu→gpu→autoの順次実行、同じ66日目保存状態・泳ぎあり・捕食者なし、全日チェックポイントを三者比較。


## 2026-11-08 暦による兎の繁殖停止を既定OFF
`RABBIT_BREEDING_SEASON.enabled=false`をconfigured_paths/wildlife_reproduction.jlに追加。新規妊娠を止めていたmod(day,365)<240をconfigured_rabbit_breeding_openへ隔離し、通常は通年許可。過去条件の再現にはenabled=true、日次処理の検査・呼出しではrabbit_daily!(...;seasonal_breeding=true)を使用可能。旧year_days/season_daysは再現用に保持。成熟150日、雌雄の遭遇、エネルギー70、妊娠・回復・受容周期など他の条件は維持。暦の直接参照は暫定固定で、将来は環境・身体条件へ置換。スナップショットとcrossing_longrunのconditionsにbreeding_seasonを記録。旧凍結ソース・既存結果は変更しない。変更後の長期実験は未実施。

- 兎繁殖の身体応答: src/ecology/lw_grazing/reproduction.jl / RABBIT_REPRODUCTIVE_CONDITION。reserve_low=35、reserve_full=85（身体エネルギー）、balance_tau_days=3（日次収支EWMA時定数）、balance_scale_per_day=5（エネルギー/日）。全て暫定身体近似、enabled=true。満腹で収支0でも繁殖可能。詳細はwildlife報告の『繁殖と身体収支』。

- 分散初期集団: src/lw/configured_paths/rabbit_diverse_start.jl / RABBIT_DIVERSE_START。新規試験のdiverse指定だけON、既定baseline。100体の年齢/家族/身体状態分布を定義。ゲーム世界の初期条件であり学習規則ではない。詳細はwildlife報告。

- 草の初期残量: src/lw/configured_paths/rabbit_patchy_grass.jl / RABBIT_PATCHY_GRASS。seed20261110、区画幅20世界距離、残量比0.2〜1.0。暫定固定の世界初期条件で既定full、明示patchy時のみ。容量/再生速度は変更しない。

- 出産前巣候補: src/lw/configured_paths/rabbit_nest_preparation.jl / RABBIT_NEST_PREPARATION。lead_days=3、観測半径8、採食評価半径3、距離費0.12、選択温度0.5、移動reserve70/眠気1未満、到着半径0.6。全て暫定固定。既定ON、将来は場所MBへ置換。

- 2026-11-09 草の遮蔽への移動加点: src/lw/configured_paths/rabbit_cover_foraging.jl / RABBIT_COVER_FORAGING。enabled=true、RabbitApproachPolicyのみ適用（泳ぎラッパーを含む）。reserve_low=25、reserve_full=85、cover_target_weight=2。暫定固定の認知評価。観測coverに身体余裕を掛けて移動候補へ加点。空腹時は加点を弱め、reserve25以下で0。採食切り上げの状態上書きは撤去した。enabled=falseで旧候補評価。将来は露出・採食経験MBへ置換。crossing_longrunのconditionsに記録。

- 2026-11-09 分散初期配置: src/lw/configured_paths/rabbit_distributed_layout.jl / RABBIT_DISTRIBUTED_LAYOUT。seed=20261109、tile_width=16世界距離、bank_margin=3。真の通行可能性と草容量を参照する暫定固定の実験初期条件。親子を保持し、区画容量比例の人数割当とグループ間距離を使う。crossing_longrunの第13引数distributed（新規の既定）/legacy（旧西20東80）。継続時は再配置せずinheritedを記録。草初期残量・身体・経験は変えない。将来は準備期間での自律分散へ置換。conditions.layoutに設定・各区画配分を保存。

- 2026-11-09 薄い草からの採食離脱: src/lw/configured_paths/rabbit_sparse_departure.jl / RABBIT_SPARSE_DEPARTURE。enabled=true、density_hungry=0.005、density_comfortable=0.05、reserve_low=25、reserve_full=85。観測density（植生密度×残量比）が身体余裕に応じた線形閾値未満ならGRAZEをSEARCHへ変更。等号は採食継続。睡眠・休息・逃走や授乳overrideは従来どおり。暫定固定で将来は採食成果MBへ置換。無効化はenabled=false。conditionsへ記録。

- 2026-11-09 二層草モデル: src/ecology/herbivore/grass_layers.jl / GRASS_LAYERS。初期short割合0.6、成熟時定数4日、従来同様空容量を2日で補充、短草の遮蔽係数0.2。容量を増やさず再生はshortへ、成熟はlongへ質量移送。crossing_longrun第14引数layered（新規既定）/single。src/lw/configured_paths/rabbit_grass_layers.jl の暫定固定選択: reserve55以下かつshort_density0.02未満ならlong、long一口量は通常の0.5。経験由来ではなく将来は味/採食成果MBへ置換。層別残量・累積採食・成熟量を日次保存。World型を拡張したため旧チェックポイントは旧凍結ソースで読む。

- 2026-11-09 1m格子比較: rabbit_grid_refinement.jl、crossing_longrun第15引数cellsize=2（既定）/1。新規配置後・二層化前に親セルを4分割し容量と残量を1/4へ、植生と地形区分を継承。初期位置は保持。候補中心の軸方向範囲2mを保ち、1mでは24候補（2mは8）。草の評価量は従来4平方単位当たりへ換算。CPU/GPUバッチも候補数へ対応。実際の衝突判定は連続形状を使用。到着のセル進入判定・最低予測10tickは維持するため経路の選び直し頻度は変わり得る。新規のみ分割、継続では格子変更不可。

- 2026-11-09 格子細分化は負荷優先で撤回。通常処理は2m・8候補へ復帰、第15引数による格子選択も撤去。1m試験の凍結ソースと比較記録は保持。二層草と分散配置は維持。

- 2026-11-09 短草再生の校正: GRASS_LAYERS.regrowth_days=0.1日へ変更（指数回復の時定数）。short_capacity_fraction=0.6、長草は残り0.4で総容量維持。長草が満量でも短草再生可能、成熟は長草満量で停止する世界近似。enable_grass_layers!のrenewal=trueが既定、falseとregrowth_days=2で旧式比較。一区画容量9に1/2/4匹を固定する診断で各30日比較し採用。詳細と固定診断の限界はexperiments/lw_wildlife/grass_regrowth_calibration.md。旧保存状態は凍結ソースを使用。

- 2026-11-09 採食小移動: src/lw/configured_paths/rabbit_grazing_motion.jl / RABBIT_GRAZING_MOTION。enabled=true、interval_ticks=60（5分）、step_distance=0.1、turn_amplitude=π/4、turn_phase=2.399963229728653、候補offsets=(0,π/2,-π/2)。暫定固定で将来は採食成果MBへ置換。RabbitApproachPolicyと泳ぎラッパーのみ、採食成功・overrideなし時に実行。近傍3点の草量参照、同点は前向き優先。通常の衝突・座標更新と共通化し、移動距離当たり追加消費0.0365を適用。採食は移動前セル、探索ターゲットは小移動後に無効化。睡眠・休息・幼体待機には不適用。enabled=falseで無効化。crossing_longrun条件と日次grazing_motionに試行/成功/阻害を保存（統計はプロセス単位、継続起動では0開始）。

- 2026-11-09 巣の境界回避: RABBIT_NEST_BOUNDARY.enabled=true。境界距離8.25以上（WILDLIFE_BOUNDARY.width+body_margin）を許可。初期生成・distributed配置・巣候補・出生位置に適用。巣候補は到着半径0.6も余白へ加える。予定日に禁止帯なら出産保留し、妊娠追加コストなしで巣準備を継続。候補未確保時は日次再検討。瞬間移動なし。暫定固定で将来は場所MBへ置換。enabled=falseで解除。旧legacy配置・旧保存状態は自動移設しない。出生保留はdueが現在tick以前として記録、長期ランナーconditionsにも設定保存。今回は長期未検証。

- 2026-11-09 幼体段階採食: RABBIT_JUVENILE_GROWTH(enabled=true,start_days=18,range_at_weaning=8,burrow_radius=0.25)。18日丁度は0、18〜28日で採食口量・胃容量・消化速度を線形増加。通常代謝と幼体代謝4/日を同率混合し二重課金しない。行動半径0〜8、離乳後は制限解除。授乳は28日まで維持。巣から0.25を超えれば捕食・視覚対象、移行期は泳ぎ不可。経験由来でない暫定成長近似。enabled=falseで従来の28日一括切替へ戻す。将来は身体発達と採食経験へ置換。長期ランナーconditionsへ設定保存。生存そのものの抽選なし。

- 2026-11-09 局所ρ実験（通常OFF/未接続）: rabbit_local_rho_experiment.jl。候補なしSEARCHのforecast_ticks=10、H_trigger=1、H_limit=32。半径0.4/0.8/1.2/1.6、32方向、arrival=0.21、visit_resolution=0.4、visit_penalty=0.7、heading_bonus=0.15、distance_cost=0.1、forecast_slack=2、speed=0.2。全て暫定実験係数。親MBへの共通接続は未実装。詳細とON/OFF結果はexperiments/lw_wildlife/local_rho_mother71.md。

- 2026-11-09 局所ρ通常接続: RABBIT_LOCAL_RHO.enabled=true。RabbitApproachPolicy/泳ぎラッパーの全個体SEARCHに適用、逃走/泳ぎには不介入。通常目標あり・局所Hなしなら追加走査なし。幼体移動範囲は細候補にも適用。採食再開で局所圧を解除、他状態では中間目標中断。history_limit=64、visit_limit=256で記録を制限し累計は別保存。個体ごとのlocal_rhoをcheckpoint保存、長期日次local_rhoに発動個体数・照会点数・イベント累計を保存。RabbitApproachMemory型変更のため旧checkpointは旧凍結ソースで読む。局所ρは親MB全体のHと未統合、候補ありの停滞は従来処理のまま。

- 2026-11-09 食料確保の親H局所試験（通常未接続）: RABBIT_FOOD_PRESSURE。forecast_ticks=120、search_cost=0.012、residual_scale=4、H_limit=32、gut_conversion=3。探索開始の体力+消化見込みから固定予算1.44を差し引き、未回復分だけH化。局所到着で解除しない。候補選択時に評価、非選択中は前回値。実験は個体16のみ。既存のHゼロ/正の確率切替の不連続も作用。詳細はexperiments/lw_wildlife/food_pressure_rabbit16.md。将来は学習見積もりへ置換。

- 2026-11-09 親H選択閾値の局所比較: RABBIT_FOOD_PRESSURE_GATE(enabled=true,enter_H=1.0,exit_H=0.5)。個体16の局所ランナーのみ、通常未接続。親/局所Hの最大が1以上で確率選択、0.5以下で解除、中間は状態保持。非活動時は選択圧のみ0、生のHと候補スコアは保持。更新は候補選択時だけ。enabled=falseで旧H>0切替。暫定固定で将来は目的・経験の許容帯へ置換。実験JSONに設定/発動ログ、詳細food_pressure_threshold_rabbit16.md。

- 2026-11-09 親H閾値の通常接続: RABBIT_FOOD_PRESSURE_CONNECTION(enabled=true,history_limit=64)。全RabbitApproachPolicy（泳ぎラッパー含む）の新規目標選択時のみ、局所Hと親Hの最大に1.0/0.5ゲートを適用。falseで親H接続前へ復帰。H計算・観測の毎tick追加なし。最初の選択時の身体予備量を固定基準とする暫定近似を局所試験から維持し、試行別の学習見積もりへの置換は未実装。履歴は64件、累計選択数は別保持。日次food_pressureに集計。メモリ型変更のため旧チェックポイントは旧凍結ソースで読む。

- 2026-11-09 親H閾値の次回比較: RABBIT_FOOD_PRESSURE_GATEの暫定既定値をenter_H=4、exit_H=2へ変更。個体16の局所比較で採食再開時energy64.87を残した条件。最適値の確定ではない。同一初期条件の90日で1/0.5版と比較する。その他の式・接続・有効化条件は維持。

- 2026-11-09 摂取時の親H冷却: RABBIT_FOOD_COOLING.enabled=true。実際の採食量>0の直後に、胃内容込みの既存予備量式を再評価。栄養を別途減算しないので消化時の二重冷却なし。max(親H,保持局所H)<=解除閾値でゲート解除、局所Hそのものは食事で消さない。未初期化予測は作らない。falseで旧選択時のみ更新。暫定固定接続で将来は食料確保MB成果評価へ置換。記録intake_cooling、履歴上限64。初回予備量固定の近似は変更していない。

- 2026-11-09 摂取冷却あり次回比較: 開始H=8、解除H=4へ暫定変更。その他の親H式・初回基準・局所H合成は維持。90日比較で速度と生存を見る。最適値確定ではない。

- 2026-11-09 限界側の比較: 開始H=20、解除H=10へ暫定変更、摂取冷却ONを維持。同一条件90日で開始8版と比較。個体16の局所生存は確認済みだが一般的安全値ではない。身体・親H式・初回基準は変更なし。

- 2026-11-09 食料確保解除: RABBIT_FOOD_PRESSURE_GATE.release_on_intake=trueを既定。開始H20、解除は摂取量>0の成果で判定しH閾値を使わない。exit_H10はrelease_on_intake=falseの旧方式比較のみ。親Hの量的冷却は維持し局所Hは保持。採食中は選択ゲートを呼ばず、再度探索し候補選択した時に残存Hから再発動可能。Hが0になっても摂取前はモード保持、選択関数への圧はeps(Float64)でゼロ分岐と区別。暫定固定で将来は共通の成果/試行終了へ置換。記録food_acquired、設定はconditionsに保存。

- 2026-11-09 指数型候補幅: RABBIT_EXPONENTIAL_CANDIDATES(enabled=true,minimum=1,maximum=8,full_H=20,curvature=3)。新方式では開始/解除ゲートを迂回しmax親/局所Hを使用。正規化Hの指数曲線を整数丸めして粗順位上位Nへ限定。設定はconfigured_pathsへ隔離、将来はMB想起へ置換。falseで旧ゲート復帰。観測は全近傍のまま、限定するのは遮蔽加点/確率選択。conditionsと日次candidate_workに設定/処理件数を保存。長期効果未確認。

- 2026-11-09 授乳成立ゴール: RABBIT_NURSING_GOAL(enabled=true,completion_tolerance=1e-9)。子のenergy<=既存request_energy4で不足する同腹子をpendingへ登録、実際の乳供給でmilk_target8まで達した子だけ完了。局所到着/少量供給/危険中断では消去しない。死亡/離乳/母死亡は終了として除去。接近先は対象子の現在座標、最も低energy→距離→IDの順。既存の血縁/体力/位置への直接アクセスを使う暫定固定で将来MBへ置換。enabled=falseで巣目標に復帰。pending/targetsはRabbitLifeに保存、日次pending件数とconditions設定を記録。旧checkpointは凍結ソースで読む。

- 2026-11-09 警戒と授乳必要性の比較: RABBIT_NURSING_ALERT(enabled=true,near_distance=3,far_distance=10,history_limit=64)。ALERTのみ、必要性clamp((request_energy4-min_child_energy)/4,0,1)と危険clamp((10-最後の観測位置までの距離)/7,0,1)を比較、必要性>危険かつ既存departure_energy以上なら授乳接近を許可。同点警戒維持。FLEEや他の割込みは変更しない。母の体力不足時は警戒を解除しない。子の体力/血縁への直接参照は暫定固定、将来MBへ置換。falseで旧警戒一律優先。日次nursing_alertに検討/許可累計、直近64判断はRABBIT_NURSING_ALERT_RECORDS（プロセス内、checkpoint未保存）。

- 2026-11-09 巣穴退避: RABBIT_BURROW_REFUGE(enabled=true,near_distance=2)。離乳前で母IDを持つ幼体の自分の巣穴のみ。危険ALERT/FLEE時、巣内ならRESTで隠れ、巣外かつ距離2以内ならFLEEの向きを巣へ変更。速度は到着距離で上限、障害時は巣に近づく通行可能方向を選ぶ。通常衝突/幼体半径/境界勾配は維持。安全時は通常行動、母親/離乳後には不適用。暫定固定の既知避難先、将来避難場所MBへ置換。enabled=falseで旧危険応答。conditionsへ設定保存。物理保護の半径0.25は変更なし。

- 2026-11-09 捕食者の場外交換: `PREDATOR_POPULATION_EXCHANGE`（`predator_population_exchange.jl`）。`rabbits_per_predator=100`、`interval_ticks=17280`（既存1日）、`seed=20261109`。`crossing_longrun`第15引数ratioのみON、既定fixed。生存兎（幼体含む）のfloor(N/100)へ日次調整。未学習個体を通行可能な最外周セルへ導入、余剰は境界に近い順に場外へ。いずれも移動を省略する暫定世界条件。場外は死亡と別のpresent/statusで保持し、世界への作用を停止。設定・日次在場/死亡/流入/流出数とイベントを保存。将来は外部個体群・局所成果による移住へ置換。詳細 `experiments/lw_wildlife/predator_population_exchange.md`。

- 2026-11-09 捕食者退場幅: `PREDATOR_POPULATION_EXCHANGE.departure_margin=50`を追加。流入100k、退場N<=100k-50（kは在場捕食者数）。1体は50以下、2体は150以下で減員。中間帯は現状維持し、死亡分も流入境界未満では補充しない。日次確認・境界出現・場外停止は維持。target集計も現在在場数に依存する。初版のfloor(N/100)への強制一致を置換。

- 2026-11-09 捕食者追加間隔の短縮: 負荷抑制目的の世界側固定条件。`first_arrival_rabbits=100`を新設、`rabbits_per_predator=50`、`departure_margin=50`。k体目流入は100+50(k-1)、退場はN<=50k。日次確認は維持。既存の100匹刻みを置換し、旧結果は再解釈しない。処理時間削減の実測は未確認。

- 2026-11-09 捕食者1体・獲物栄養半減の比較条件: `crossing_longrun.jl`第16引数`prey_nutrition`を追加（既定1.5で従来維持、正の有限値のみ）。今回0.75を指定し、成体900×0.75=675、基礎消費300/日で2.25日分。移動・回復費用と容量は不変。幼体は既存体格倍率を掛ける。conditionsに倍率・成体栄養・基礎消費換算日数を保存。捕食者数1、population=fixedで流入出/補充なし。DONOR=noneなら新規MBを選べる。実験世界・身体条件であり認知の固定選択ではない。

- 2026-11-10 捕食者の高コスト水地形: `predator_terrain.jl` / `PREDATOR_TERRAIN(water_speed=0.12,water_move_multiplier=4)`。旧渡河速度/消費倍率を維持し、探索・接近・攻撃・場所移動の共通移動へ適用。world単位で既定OFF、crossing_longrunのcrossing=trueではON。始点/終点/中点の水判定で速度上限、実移動距離に移動費を一度だけ加算。岩衝突/境界は維持。水中の固定継続・専用渡河候補・水を理由とする追跡除外はON時無効。局所予測にも低速と追加距離費を反映。長距離MB見積もりの完全な水路費用積分は未実装。設定はconditions.predator_terrainへ保存。世界参照はWeakKeyDictで、checkpoint読込後はランナーで再設定。旧凍結実験は旧方式のまま。

## 2026-11-10 簡易猛禽
`raptor_trial.jl`の`RAPTOR_TRIAL`に隔離。crossing_longrun第17引数raptor=true（既定false）。
1羽、日初に兎150以上で出現、100以下で退場。木→観察→飛行→確率捕獲→現地食事→木で休息。
世界個体数・木一覧参照、飛行、固定食事/休息/退避は暫定設定でありMB学習ではない。
設定値・単位・観測近似・未接続の食べ残し・置換方針・記録は
[猛禽実験仕様](../../experiments/lw_wildlife/raptor_trial.md)に記載。

- 2026-11-10 初期兎総数: crossing_longrun第18引数initial_rabbits、既定100、範囲100..10000、新規のみ。幼体込み。diverseでは幼体15/若齢20を維持し残りは成体。raptor_initial_checks.jl 8検査PASS。

- 2026-11-10 猛禽捕獲率調整: RAPTOR_TRIAL.capture_baseを0.65→0.75。警戒減点0.25・草遮蔽係数0.3・距離/巣穴/生存の実行条件は維持。実行可能な同一状態で抽選確率+0.10（clamp範囲内）。実測捕獲率が10ポイント増える保証ではない。

- 2026-11-10 猛禽捕獲率再調整: RAPTOR_TRIAL.capture_baseを0.75→0.85。警戒減点0.25・草遮蔽係数0.3・距離/生存/巣穴判定は不変。暫定世界確率の変更で、実測成功率85%という意味ではない。

- 2026-11-10 猛禽失敗後切替: RAPTOR_TRIAL.switch_after_miss=true。直前に失敗した獲物IDだけ次候補から除外、成功/入場解除。別失敗で対象更新。他に見えなければ木変更。既存帰木・待機は維持。固定設定、将来は経験評価へ置換。

- 2026-11-10 鳥の近距離発見: RAPTOR_TRIAL.rabbit_notice_range=3（世界距離、以下を許可、Infで解除）。飛行狩り中のみ、食事中/地上捕食者は通常視覚。高度を省略した暫定近似、configured_raptor_noticeに隔離。


### 数値誤差の報告勘定（2026-11-10）

共通 `balance_diagnostic` は調整前residualと符号付きnumerical_adjustment_totalを併記する。
累積調整残高=供給−計上量、前回報告ありの場合のみincrementを計算（なしはnull）。
調整後差はresidual−調整残高。身体・資源は不変。停止判定は調整前の差に適用する。
追加の許容係数は設けず既存の警告／停止幅を使う。詳細と検証はwildlifeのraptor_trial.md。

### 兎の食料親試行と空間探索（2026-11-10）

`configured_paths/rabbit_food_search.jl` / RABBIT_FOOD_SEARCH。
既定enabled=true、forecast_ticks=120（SEARCH tickのみ）、recovery_gain=1.44（energy+3gut）、full_reserve=85、range_H=4、maximum_radius=3（区画半径）。既存の探索予算120×0.012を初期回復幅に使用する暫定認知値。経験による更新は未実装。
時間超過と未回復分から親Hを評価し、局所区画到着では終了しない。身体不変。低Hは従来8近隣、最大48観測候補（通行確認あり）。見積もり状態は親records内へ保存、構造体の保存互換維持。
検証・制限はexperiments/lw_wildlife/juvenile_trap_audit.md。
# 2026-11-10 兎の高コスト水地形

出産準備期の境界離脱: `RABBIT_MATERNAL_BOUNDARY.enabled=true`。
境界幅・身体余白・準備開始日・到達余白は既存設定を共用。母親の通常行動を内側へのSEARCHへ上書きする暫定固定。

同日の出産時期修正: `rabbit_nest_preparation.jl` の `RABBIT_BIRTH_TIMING.postpone_for_site=false`。
予定日出産を既定とし、trueは旧場所待ち比較専用。巣設置不可では出生しても穴の保護なし。
詳細 `experiments/lw_wildlife/birth_deadline_notes.md`。

`src/lw/configured_paths/rabbit_terrain.jl` の `RABBIT_TERRAIN`:
enabled=true、water_speed=0.10距離/tick、water_cost_multiplier=3.0、probe_spacing=0.5距離。
既存泳ぎ速度・探索消費比を使う暫定身体／地形設定。詳細は `experiments/lw_wildlife/rabbit_terrain_notes.md`。

## 2026-11-11 人間の観測境界の四角近似

`scene.rho_box_boundaries=false`（既定）。trueで連続観測群ごとの障害物・水の四角近似。
近距離だけでは詳細化せず、既存の確認状態・scan・直前の移動失敗でfineにする認知規則。
新しい数値閾値は追加しない。世界の衝突・身体限界や強制行動ではない。
goal_arrival/ground_continuity/有効ρが必要。詳細は
`experiments/lw_wildlife/human_box_boundaries.md`。初版は試験用で既定OFF。

## 2026-11-11 帰還観察の範囲

`HOME_ACTIVITY_RADIUS=1.25` は実座標の出入りを計数する観察専用値。
既存depositの合法範囲と合わせたもの。行動・知覚・報酬の閾値を変更しない。
定義・検証は `experiments/lw_wildlife/human_box_boundaries.md` を参照。

## 2026-11-11 休息の集中観測

scene.rest_task_focus=true（既定）、task_focusも必要。既存TASK_ATTENTIONの64秒レビュー、
reserve低下2超、動体範囲8を共用。疲労の正→0は回復による再判断。
新しい数値閾値なし。暫定継続ルールと制限はexperiments/fishing/task_focus_report.md。

## 2026-11-11 空腹感の解消予測

HUNGER_FORECAST_RULES: onset=80（reserve）、scale=20（reserve）、power=2、
delay_scale=64秒。遅れの正規化と食事の見込みの割引に使う。
配達後の定期再抽選用 review_us は撤去。見直しには採取先と共通の
TIME_FORECAST_RULES.review_residual_step（前回判断後からの空腹Hの増加が0.25以上）を使う。
scene.hunger_forecast=trueで接続、falseは旧補給固定制御との比較用。
詳細はLW_Daily_Provision_Plan.mdの連続空腹感節。

## 疲労見積もり（2026-11-11）

`src/lw/parameters.jl` の `FATIGUE_FORECAST_RULES` は通常移動の初期認知係数。
onset=.8（以上で評価）、scale=.2、delay_seconds=64秒、unknown_seconds=128秒、
continue_prior=2、risk_gain=8、record_limit=64件。身体のstrain限界1とは別。
`scene.fatigue_forecast=true`で既存MBへ接続。詳細は[疲労見積もり](LW_Fatigue_Forecast.md)。

## 未完了用件の待機（2026-11-11）

`TASK_WAIT_RULES.message_seconds=3`秒は既存の社会観測の通知寿命と一致させる値。
新しい返答期限ではない。待機期限は送信時のpending.deadlineをそのまま保持する。
task_focus有効時も、該当する返答通知または期限切れで通常観測へ戻る。
まず援助要求の返答待ちに接続。取引提案等の全待機が移行済みという意味ではない。

## 捕食者の満腹待機ゲート（2026-11-12）

`src/lw/configured_paths/predator_idle_gate.jl` の `PREDATOR_IDLE_GATE.enabled=true`。
`predator_mind_plan!(...;idle_gate=false)` で旧方式へ戻す。閾値は既存の
`PREDATOR_ANIMAL_TRIAL.initial_food` と `PREDATOR_BODY.need_band` を再利用する。
満腹待機だけを継続し、身体回復の休息を置換しない。暫定の認知省エネ設定であり、
身体・捕獲確率・餌の栄養は変更しない。詳細は `Predator_Idle_Gate_20261112.md`。

## 糞の痕跡（2026-11-12）

`configured_paths/scat_traces.jl` のSCAT_TRACE。半日個別保持、区画幅4、
兎24まとまり/日、地上捕食者6まとまり/日、区画量半減期10日。
身体エネルギーから無次元の量だけを近似し、身体収支とは独立。
任意sidecarで既定OFF。詳細は `Scat_Traces_20261112.md`。

捕食者の糞手がかり重みは `predator_scat_cue.jl` のPREDATOR_SCAT_CUE。
新鮮さ重み0.25..1、信号スケール4、量上限1。SCAT_TRACEと合わせて任意実験のみ。

捕食者replace補充は `PREDATOR_POPULATION_EXCHANGE.replacement_min_rabbits=100`。
100以上で補充、未満では補充しない。生存個体の退場条件ではない。

捕食者の消費予測は `ecology/lw_grazing/predator_cost_forecast.jl`。
既存daily_food/day_ticksとmove_food*move_speedを初期値に使い、行動別の
実消費/経過tickで更新する。新規の調整係数なし。Predator_Cost_Day55_20261112.md参照。

## 捕食者の採食不成果と空腹（2026-11-12）

`predator_foraging_pressure.jl` の `PREDATOR_FORAGING_PRESSURE`:
`enabled=true`, `hunger_gain=1.0`。暫定認知係数。
採食・餌場移動・渡河の自己消費から摂取を引いた未補填量を保持し、
既存food_value_scaleで正規化。空腹の増幅は1+hunger_gain*hunger。
選択用H=max(既存親H,未補填量/scale)*増幅。二重加算せず選択時だけ使用。
餌場反発にも同じ増幅を適用。現在地のhuntにも適用する。
既存の場所別600tick不成果・指数反発は変更しない。
固定移動/巡回禁止なし。無効化時は旧選択へ戻る。将来は維持需要の学習予測へ置換。

## 共通身体組成・捕食者局所接続（2026-11-12）

`PREDATOR_COMPOSITION`（configured_paths/predator_composition.jl）:
即利用割合1/6、脂肪割合1/2、残り消耗可能タンパク。構造維持下限300、
collapse_fraction=.5、repair_per_tick=.05。すべて暫定エネルギー相当単位。
初期総エネルギーは従来900のまま。default_chase_speed=.5は既存方向視覚モデルの初期値。
ComposedPredatorPhysiologyを明示した局所試験だけON。通常ランナーは旧型。
詳細・制限・試験条件: Shared_Body_Composition_20261112.md。

脂肪蓄積追加: storage_reserve_floor=300（即利用分の留保）、fat_capacity=900、
fat_storage_per_day=30（17280tick/日で換算）。消費/修復後に共通composition_store_fat!で転送。
初期値を生物学的較正済みとは扱わない。蓄積はタンパク修復完了・非へたり込み時のみ。

## 兎の身体組成（2026-11-12）

`RABBIT_COMPOSITION`: protein_min=15、protein_target=30、collapse_protein=22.5、
initial_fat=20、reserve_floor=35、fat_capacity=40、storage_per_day=1、repair_per_day=2、
reference_edible=50。全て正規化エネルギー相当量の暫定値。
既存energy0..100の内訳であって追加備蓄ではない。RabbitCompositionState明示時だけ有効。
離乳前の行動は既存発達処理優先。離乳時に総量不変で成体配分へ移行。
詳細と未実装範囲: Rabbit_Body_Composition_20261112.md。

2026-11-12: 身体組成ありの地上捕食者の空腹充足目安も
PREDATOR_COMPOSITION.storage_reserve_floor=300を共有する。
predator_food_deficitはavailableとの差だけを使い、脂肪・組織で満腹にしない。
消費支持の下限は既存のavailable=0。身体組成なしの基準900は維持。

2026-11-12追記: PREDATOR_COMPOSITION.fat_support_level=300（エネルギー相当量）。
糖低下時の脂肪分担率 clamp(1-available/level,0,1) の尺度。
空腹充足値と現在は同値だが、消費分担の役割なので独立設定。
共通composition_consume!の既定0は従来順序、捕食者身体組成のみ300を渡す。

2026-11-12: PREDATOR_ANIMAL_TRIAL.initial_food=1350（初期と補充に共通）。
PREDATOR_COMPOSITION.reference_energy=900, usable_protein=300,
extra_available_fraction=1/3。基準900超過分は糖1/3・脂肪2/3へ配分し組織量は増やさない。
標準初期糖300・脂肪750・タンパク600（維持下限300）、合計利用可能1350。

## 共通の指数型探索範囲（2026-11-12）

共通関数 src/common/relational_expansion.jl:
f=expm1(curvature*clamp(H/full_H,0,1))/expm1(curvature)。
兎の候補数と捕食者の探索半径が同じ関数を使用する。Hの単位・尺度は用途別。
捕食者は既存の親Hと未回収採食消費の大きい方を空腹で増幅した selection_H を読む。
ここで別のHを加算しない。歩行・視認・仮目標到達は採食成果として扱わない。

PREDATOR_SEARCH_EXPANSION: 半径4..64、full_H=2、曲率3、到着半径2、
移動所要時間の2倍で仮目標を更新、境界余白2、既定ON。
mind.estimates["search_expansion_enabled"]=0でOFF。
獲物の内部位置を参照せず、現在位置からランダム方向へ仮目標を置く。
SEARCH時のみ方角を保持し、視認追跡・匂い手掛かりは優先する。
世界境界のクランプは暫定の幾何ショートカット。将来は観測MBの区画候補へ置換する。
候補を毎tick大量列挙せず、仮目標と期限をestimatesへ保持し保存復元する。

H20の初回試験は死亡までH約1.8、最大半径約4.99に留まった。
同じ係数を異なるH尺度へそのまま流用しない。捕食者は食料評価900単位の
未回収消費を使うため、当面H2で最大とした。最適値を実証したものではない。

## 匂いヒントなし時の広域移動（2026-11-12）

PREDATOR_NO_CUE_SEARCH=(enabled=true,missing_sniffs=3,minimum_radius=32)。
実際の定期嗅覚確認で3回連続ヒントなしなら、H由来半径の下限を32へ上げる。
嗅覚未接続・未観測・休息・追跡中を不在証拠に数えない。
最後の確認からsniff_interval=30tick以内だけ判定を使用。
生存兎や痕跡の真の分布を探索側へ渡さず、observedの有無だけを使う。
匂い検出で連続不検出を解消し、遠方仮目標を失効。既存の匂い操舵が優先する。
ヒントのない地域を不在確定にはしない。暫定固定の半径・回数は将来学習見積もりへ置換。
mind.estimates["no_cue_search_enabled"]=0でHのみの方式へ戻せる。
観測結果・仮目標は既存estimatesへ保存し、保存形式の型変更なし。

### 匂い不成果の対象拡張（2026-11-12）
PREY_SCENT_CAUTION.unconfirmed_ticks=120 / cooldown_ticks=600を弱い匂いにも適用。値は据え置き。mind.estimatesのscent_all_strengthsは未指定時1（ON）、0で従来。詳細: [局所比較](Predator_Scent_Failure_20261112.md)。

### 猛禽の段階追加・栄養基準（2026-11-12）
RAPTOR_POPULATION.step=50匹。初回RAPTOR_TRIAL.arrival_rabbits=150、退場100を起点に
各スロットへ50*(slot-1)を加算。日次判定、以上で入場・以下で退場。
ecology_scat360はratio50、地上栄養倍率の既定1.0（引数6で変更可）、猛禽0.5維持。
通常crossing_longrunは第24引数single既定、ratio50で追加有効。設定経路一覧に詳細。

### 呼びかけの局所識別実験
CALL_INSPECTION: rhos=coarse/medium/fine、step=0.5世界距離、max_moves=12回、
near_lower=1.25（観測距離帯下端以下で停止）、body_radius=0.2世界距離。
実験専用の暫定値、通常OFF。設定経路call_inspection_probe.jlに隔離、詳細は
[局所試験](../../experiments/simple_language/APPEARANCE.md)。

### 局所外見の向き
実験appearance_probe.jlのAPPEARANCE_VIEWはfront_degrees=45、side_degrees=120、
minimum_observed=3。角度差の絶対値（度、境界を含む）で5/3/1要素を観測。
未観測はnothing。局所headings指定時のみ、通常未接続。生理的根拠のない暫定値。
詳細は [外見局所検査](../../experiments/simple_language/APPEARANCE.md)。

### 局所の人物確認候補
identity_confirmation_probe.jlは通常未接続の暫定固定。名前呼び費用0.1、回り込み費用0.25、
再呼出減点1/回、回り込み45度・上限8回。援助関係の重みを確認候補へ暫定流用。
[局所検査と未接続範囲](../../experiments/simple_language/APPEARANCE.md)を参照。
# 追加：取引生活の有限備蓄（2026-11-15）

`experiments/trade_living/input.json`：10日・4体、初期reserve70、
個人備蓄A果実12、B生ドングリ24、C加工ドングリ12、D塩焼き魚8。
実験用の偏った有限供給であり栄養等価ではない。食品期限は既存値。
`scene.configured_trade_living` は既定false、当実験のみtrue。

## 人物認識（診断用、2026-11-15）
`PEER_IDENTITY_RULES`：near2/middle4（世界距離）、front45/side120（度）、
minimum3（観測要素数）、records32（変化履歴上限）。量子化は2/4/8階調。
局所版の仮設定を維持。scene.peer_identity_rosterに名前と5個の0〜1特徴を明記。
既定OFF。通常の行動上のρ変更・注視コストを設定する値ではない。

## 名前呼びかけ（2026-11-15）
`IDENTITY_CALL_RULES`：range8（世界距離）、bearing_step15（度）、
interval_us64000000、lifetime_us64000000（μs）、records32件。
同じ名前につき1日1回は確認の連発防止の暫定固定。範囲の等号は受信、期限の等号は失効。
既定OFF。音響遮蔽は未導入、短い呼びかけの検査用モデル。

## 個人食料供給試験（2026-11-15）
scene.personal_food_supply：個体ごとkind/quantityを指定、未指定OFF。
初版はA果実/B生ドングリ/C加工ドングリ/D塩焼き魚を各2個/日。
初期備蓄0、初日から10回補充、合計80個。品質は既存標準2、期限は既存食品別値。
量は現在の1食20エネルギーと拠点生活消費を基準に余裕を取った実験設定。

## 味の実食研修（2026-11-15）
TASTING_TRAINING_KINDS=(1,4,8)を1日1種類、3日。
標準品質2の実食samples>0が全員そろってから通常生活30日（合計33日）。
供給は既存実験量2個/体/日。余りを保持。味の値そのものは固定しない。

## 学習した通信の取引見通し（2026-11-15）
`src/lw/decision/trade_communication.jl` の `TRADE_COMMUNICATION_RULES.prior_samples=2.0`。
既存の成立予測を2観測分として残し、学習済みの受渡し/引き戻し件数と混合する暫定値。
`item_social_plan!` の `communication=nothing` が既定で従来動作。
同じ相手・提案に結びついた現在の観測のみ適用（observed_us<=now<expires_us）。
語句とジェスチャーの同一観測は1件。未知・未観測は補正なし。能力や取引を強制しない。
通常生活からの引数供給は未接続。局所アダプターと検査はexperiments/simple_language/learned_trade*。

## 声量と距離の局所音響試験（2026-11-16）
src/perception/sound_level.jl: 相対強度I=volume/(1+(distance/reference_distance)^2)。
reference_distance既定4世界距離単位、有限な近距離強度と距離減衰を持つ暫定近似。dBではない。
experiments/simple_language/voice_broadcast.jlのVOICE_BROADCASTはreference_distance=4、
notice_strength=.04、word_strength=.15、bearing_step=15度。各閾値以上で検出/語句取得。
語句取得には別途attending=trueが必要（既定false）。音を検出しても注意や応答を強制しない。
発信音量は既定1、比較用大声4。生理学的校正ではなく実験値。通常LW・既存8単位の
聴覚判定は変更しない。反響・遮音・背景雑音・発話消費・自律声量選択は未実装。

## 音から注意・語句照合・返答の局所接続（2026-11-16）
experiments/simple_language/voice_dialogue.jlのVOICE_DIALOGUE：attention_cost=.5、
reply_cost=.4、clarification_value=1、orient_us=1000000、reply_volume=1、reply_us=2000000。
費用/価値は相対選択スコア、時間はμs。生理学的定数ではなく暫定の実験値。
注意の価値はlog1p(受信強度/notice_strength)、集中費用を差し引く。
語句照合は既存ObservedVocabularyのminimum_samples=2、minimum_share=.7を使用。
返答は固定の「話を聞きたい」「もう一度？」または沈黙。相手への同意・取引成立ではない。
通常生活に未接続。教材3観測、関心3、集中費用8、発話3秒、16シードは検査fixtureのみ。

## 返答から人物認識・交渉の局所接続（2026-11-16）
experiments/simple_language/reply_trade.jlのREPLY_TRADE：bearing_cone=15度、step_us=1000000、max_steps=8。
音の粗い方向の周辺を視認し、5要素の既存peer_identity_patch/matchを利用。
初期rhoはfine（暫定固定）、自律的な精細化や接近ではない。交渉8ステップは局所試験の
打切りであり、通常のconfigured_negotiationの逆提案上限を変更しない。
名前/外見既知・倉庫公開・返答待ち中の視認・双方の接触配置は固定検査条件。

## 第三者の競合提案（2026-11-16）
`item_social_plan!` の `compare_incoming=false` は局所比較用の明示的な切替。
true時のみ、観測済みの複数提案を同じ選択へ載せる。通常生活の呼出しは変更しない。
`experiments/simple_language/competing_trade_checks.jl` のCOMPETING_TRADEは
seeds=32、decision_us=3000000、original_units=1、interrupt_units=3。
提示1秒/2秒、相手の返答4秒、備蓄・配置は試験fixtureのみで、通常の行動規則ではない。
詳細は `experiments/simple_language/COMPETING_TRADE.md`。

## 魚の要求呼びかけ（2026-11-16）
`experiments/simple_language/want_fish.jl` のWANT_FISH：kind=8（塩焼き魚）、
word=魚、request_word=欲しい、appearance=fish-form、utterance_us=3000000、
trials=32、stock=20、teaching_samples=3。すべて局所試験用。
返答価値はlog1p(本人の魚数)×(1-clamp(既存の食料不足量,0,1))。
不足1食分で価値0へ飽和する暫定写像。返答費用はVOICE_DIALOGUEを再利用。
語句役割と魚カテゴリの対応、発話時刻は暫定固定で、学習済み構文ではない。
`item_social_plan!` のrequested_foodは既定nothing（制限なし）。指定時のみ
新規提案を要求食料を含む候補へ絞る。相手の承諾判断や逆提案は制限しない。
通常生活未接続。詳細は `experiments/simple_language/WANT_FISH.md`。

## 要求呼びかけの生活実験接続（2026-11-16）
`configured_paths/voice_request.jl` のCONFIGURED_WANT_VOICE：reply_window_us=8000000、
volume=1、wait_scan=0度。発話長はWANT_FISHの3秒、1日1回の要求機会は暫定固定。
RDL_WANT_VOICE=1のcohort実験だけ有効、通常OFF。最初の認識済み返答を選ぶ。
発話の時刻・語句・注意yaw・fineρ・待機は将来の共通候補に置換予定。
RDL_COHORT_DAYSは区間日数、既定20。詳細は `experiments/simple_language/WANT_COHORT.md`。

### API探索の暫定設定（2026-11-18）
`src/lw/configured_paths/api_navigation.jl` の `CONFIGURED_API_NAV_INTERVAL_US=600_000_000` は
API探索実験だけの再判断・行動結果集計間隔。600秒、自然認知の閾値ではない。
`RDL_API_DAILY_CALLS` 既定12、探索ランナー96。総上限は教育後日数×日上限。
上限後の移動待機は実験費用制御。通常LWではこのモジュールを読み込まない。

API field_trainingは魚研修開始時に生魚1個を1回だけ支給する暫定教材設定。
api_field_training.jlに隔離し、通常補充とは区別して食品収支へ記録する。
研修は日数ではなく既存課題の段階で修了判定し、日記開始もEの修了に従う。

API共通移動版（2026-11-18）では600秒の移動保持を廃止し、通常gradient_rollの
確認・再判断を使用する。600秒は研修観測の記録間引きだけに残る。
field_trainingのAPI選択総予算は96×要求日数（5日なら480回）を維持し日間配分を自由化。
上限到達時は試験停止と状態保存に変更。研修中も初日から日記を作成する。

### API研修教官（2026-11-18）
field_training専用・通常OFF。果実実食時1個、魚実食時生魚1個を拠点で一度だけ支給。
教材の最小単位として各1個。src/lw/configured_paths/api_field_training.jlに隔離。
teacher_grantsとreplenishmentsへ記録。生活補充・通常MBによる生産ではない。

### API通信再試行（2026-11-18）
api_transport.jl: CONFIGURED_API_RETRY_LIMIT=8（初回込み）。429のrate_limit_exceededのみ。
サービス指定待機に1秒余裕、指定なしは2^attempt秒・最大60秒。
世界の認知・身体パラメータではなく通信運用設定。待機中に世界時間は進めない。

### 人間三栄養素・LW接続（2026-11-20追加）

- `src/body/macronutrients.jl`: E・時間単位の身体パラメータ。要求は各不足の二乗、等重み。
- `src/body/macro_bridge.jl`: 初期糖32E・脂肪200E・アミノ酸8E、組織はtarget100E。
  reserve初期比は糖脂肪だけに反映。232E↔reserve100の互換投影。
  歩行強度.65、旧歩行消費比で活動強度を推定（上限1）、休息と睡眠は0。
- `src/body/digestion.jl`: `FOOD_NUTRIENT_ENERGY`はC/P/F順、可食一個20E。
  `scene.macronutrient_body=true`が消化有効時の既定。falseで旧モデル。
  新しい固定行動はなし。既存の食事・睡眠の結果を身体へ反映する。
- 詳細・互換性・未移行範囲は`experiments/body_macronutrients/README.md`参照。

### 栄養需要から取引評価（2026-11-20）

- `src/lw/decision/food_desire.jl`: `FOOD_NUTRIENT_TRADE_GAIN=1.0`。
  現在のC/P/F不足二乗と、本人の摂取経験に残る成分比の内積を価値へ換算する暫定係数。
  胃の充満率で弱める。成分未経験なら0。取引・品目・相手を強制する閾値ではない。
- 既存の記憶された味・備蓄・関係・費用との複合評価に加算。
  交渉時点の重みと需要を保持し、結果評価時に現在の身体で再計算しない。

## 人間の旧reserve撤去（2026-11-20）

現行の三栄養素人間は `src/body/human.jl`。`HumanBody` にreserveはない。
`MacroParameters.tissue_target=100`、`tissue_minimum=50`、その間の活動能力は線形。
組織下限で不可逆死亡。糖・脂肪ゼロだけでは停止しない。これらはゲーム身体の暫定値。
活動強度は既存歩行校正0.65を基準に旧行為費の比を継承し、0..1へ制限する。
活動実費は `activity_rate=4 E/hour`、時計は `24/day_seconds`。
栄養の実量更新は一実行tickに一度、候補予測ではコピーする。
味・取引・補給には栄養由来の身体要求、計画の消費には実量Eを渡す。一食20 E。
旧シーンの初期reserve入力変換と、動物/旧fixtureのBodyは隔離して残す。
以前の100/232換算・reserve0での人間認知停止の記述は旧実装の記録であり、現行には適用しない。
詳細: [新人間身体の状態・検査](LW_Human_Body_Without_Reserve_20261120.md)。

## 身体組成の外見投影（2026-11-20）

関連する摂食判断の追加：[消化待ち栄養](LW_Pending_Nutrition_Satiety_20261120.md)。
`body_signals`の`pending_nutrition`は既定false。食事候補のみtrueとして、実際の消化待ちC/P/Fを加算する。
新規係数はなく、既存の要求基準・二乗・胃内容量補正を使う。身体実量や取引評価は変更しない。

`configured_paths/expression.jl` の `BODY_APPEARANCE_RULES` は暫定の身体→外見変換。
行動の固定選択ではない。人間の roundness=脂肪/(2×脂肪基準量)、build=組織/組織基準量、
weakness=1−活動能力を0..1に収める。正常基準の丸みは0.5、肉付き1、衰弱0。
痩せと現在の空腹を同一視せず、衰弱のみ既存distressの原因にも加える。
2026-11-30更新：空腹の身体要求値を表情へ直結しない。`fatigue` はstrain・
活動容量有効時のwear・疲労量/容量の最大値を0..1に収め、distressと独立して観測する。
新しい係数は追加せず、上記の距離/ρによる量子化を共用。distressの衰弱は組織由来のみとし、
活動wearを重ねない。詳細・未変更範囲は[表情と疲労の分離](LW_Expression_Fatigue_Separation_20261130.md)。
`social_sight` の視界・遮蔽を通った個体に `body_appearance` を添付。
4以下は4段、注視対象かつfineρなら8段、遠方は1段の丸め幅（それぞれ5/9/2値）。
他者の実栄養量、生死フラグや原因の診断を公開しない。旧Bodyの外見はnothing。
身体・衝突形状・人物識別5特徴は変更しない。Godot等の描画メッシュへの反映は未実施。
`experiments/body_macronutrients/appearance_checks.jl`: 18項目PASS。
単調な外見変化、満腹直後にも残る衰弱、距離/ρ/注視、遮蔽、観測の副作用なし、保存を検査。

## H解放報酬の局所試験（2026-11-23）

experiments/local_relational_observer/h_release_reward.jl の REWARD_RULES：
success_base=0.1（完了1件の基礎強化量）、release_gain=1.0（解放Hあたり強化量）。
主観尺度の暫定実験値。通常LW未接続、既定行動への影響なし。
詳細は [H解放報酬の局所試験](LW_H_Release_Reward_Local_20261123.md)。

## H解放報酬の通常接続（2026-11-23）

通常人側は src/lw/decision/forecast_difference.jl の H_RELEASE_REWARD を使用。
success_base=0.1、release_gain=1.0。主観評価単位の暫定値であり、身体エネルギーではない。
親の解放額は該当試行が実際に加算したHを上限とし、他の未解消分は残す。
子・獲得・取引は観測による残差減少へ接続する。旧動物のlegacy更新は維持。
詳細は [通常接続10日](LW_H_Release_Reward_Integration10_20261123.md)。
# 2026-11-23 移動効率評価の接続

探索場所のH：`SEARCH_PLACE_RULES`（src/lw/parameters.jl）は初期発見見込み0.5、
不完全観測0.25、coarse 0.25、通常rho 0.5、通過0.02、採取所の存在期待尺度1。
各係数は暫定的な証拠強度であり、固定行動命令ではない。
`mb_food_search_resistance`の既定はtrue。詳細は `LW_Search_Place_H_20261123.md`。

2026-12-25 追記。[SEARCH_ACTION_BASE](../../src/lw/parameters.jl) は目標未視認時の既存の歩行 1.5・見回し 2.0 を共有する。
一般目印の見え方による一律の加点を撤去し、旧経路の直接見える形・光への歩行も同じ基礎値にした。
目印の段階は候補生成に使う。目的に合う経路、選択した食料地点の目撃方位、未知性と不成果は個別の評価に残す。

2026-12-25 追記。`goal_cues` の[目印の点灯](../../src/lw/learning/mb_cue_activation.jl)は、移動ループのHを既存の [mb_retrieval_budget](../../src/lw/learning/mb_recognition.jl) に渡す。Hが0・3・4なら目安は1・2・3件。境界と同点の目印も残し、識別できる差がなければ従来の観測段階の候補をすべて残す。部分的に見えた形でも、歩けて成功経路や往路の記憶に対応すれば観測段階を超えて比較できる。
重複除去後の上限は従来と同じ [OBSERVED_CUE_LIMIT](../../src/lw/perception/observed_cues.jl) の96件。目的別想起では関係を比較した後で上限を適用し、上限位置の同点は観測順。想起順位を行動の加点に使わない。

2026-12-21 追記。食料を自由探索する移動候補に [SEARCH_FRONTIER_RULES](../../src/lw/parameters.jl) を使用。
本人の歩行・旋回記録で作る区画の幅 `cell_lw=2` LW は数歩をまとめる仮値で、目印の観測距離の先に同じ幅を足す。
距離が不明なら一幅だけ進んだ先を見込む。探した証拠量を `seen` とし、歩行・走行の加点は
`log1p(unknown_gain/(1+seen))`。暫定の `unknown_gain=2` で未調査時の相対重みが最大3倍。
見回しの加点は0。区画ごとに対応した場面の探索Hを参照し、`log1p(H)` を一度引く。
記憶量の暫定上限 `max_cells=1280` に達したら新規区画を入れるときに登録順で最古の区画を外す。
手段決定時の採取所の空確認、実際の移動速度、視認範囲には適用しない。

2026-12-23 追記。本人が視認し、まだ採取成功経路を持たない食料地点には
[`FOOD_SIGHTING_RULES.confidence=0.5`](../../src/lw/parameters.jl) を仮置きする。
手段比較では `log1p(confidence)` を加え、空確認の倍率は既存の0.25を一度だけ使う。
日次計画と目撃場面からの経路検索にも同じ確信度を使う。再視認は同じ地点の位置を更新し、確信度や報酬を加算しない。
選択中の地点を見失っても本人の移動履歴から方向を推定できる場合、既存の歩行候補に
`confidence × cos(方向差)` を加える。既存の接近モード中と採取範囲内（1.25 LW）は重ねない。
目撃地点までの経路には、そこから食料までの観測距離を既存の `mb_travel_seconds` に通して見込む。

2026-12-25 追記。人間の[採取先の地域分け](../../src/lw/decision/food_area.jl)に
[`FOOD_AREA_RULES`](../../src/lw/parameters.jl) を使用。暫定の認知設定。

- 本人から各地点への推定距離のうち近い方に、粗いρなら `coarse_fraction=0.5`、細かいρなら `fine_fraction=0.2` を掛ける。
  地点間の推定距離がこの値以下なら同じ地域の候補。代表は元の選択確率の高い順。隣同士の連鎖で地域を広げない。
- `reach_lw=1.25` LW以下は既存の採取圏に合わせ個別に扱う。位置の根拠がない地点も独立。
  選択中の採取先が手元に見えておらず、直前の比較で手元に見えていなかった別の食料が採取圏に見えたら、探索・採取を再比較できる。
  位置記憶のみではこの再比較を起こさない。手に届くかどうかは最後に世界側が判定する。
- 地域の重みは最大の地点の重みと次点の `backup_weight=0.5` 倍の和。採取手段の総確率をこの比で配分し、地域内を元の重みの比で分ける。
  地域は判断中の仮説で、Hと報酬は従来の手段・地点へ記録。ρがoffの経路では地域分けと手元での再比較を行わない。

LWの親目的達成では既存`mb_completion_reward`の時間・消耗の等重みadvantageを使用し、
負値を0に切り詰めて方法・経路へ配分する。既存の尺度・許容帯0.1を維持し、
達成定数やH解放量は加算しない。詳細は `LW_Movement_Efficiency_20261123.md`。

## 釣りの符号付きH局所案（2026-11-25）

通常系未接続。`experiments/fishing/expectation_anxiety_probe.jl` のRULE/METHODSに
期待・不足二乗・不確実性中立帯・睡眠定着の局所係数を隔離。
個体差なし、抽象単位。現行Hの定義変更ではない。
条件と結果は [局所試験](../../experiments/fishing/EXPECTATION_ANXIETY.md) を参照。

## 取引の関係投資局所案（2026-11-25）

通常系未接続。`experiments/social_relationships/relation_investment_probe.jl` の
TRADE_PROBEへ主観価値・応答期待・不足二乗・符号付きHの仮設定を隔離。
[条件・限界](../../experiments/social_relationships/RELATION_INVESTMENT.md)を参照。

## LW関係期待の実験接続（2026-11-25）

scene.trade_relationship_investment既定false。TRADE_RELATION_FORECASTは
src/lw/learning/trade_investment.jl。未知応答見込み0.5、事前4件、将来価値1.5、
H尺度4、中立帯1標準偏差、睡眠反映0.2、記録64件。
[接続・限界・検査](../../experiments/social_relationships/INVESTMENT_INTEGRATION.md)。
既存BasicLoopのHとは別の関係予測用符号付きHで、現行仕様の一律置換ではない。

## 食品の香り（2026-11-26）

scene.food_aroma既定false。src/lw/decision/food_aroma.jlのFOOD_AROMA_RULEと
FOOD_AROMA_FEATURES。抽象3特徴、距離尺度4世界単位、一致尺度0.25、
加工/出来上がり/摂食強度1/0.7/0.6、残香60秒、想起加点係数0.35、履歴64件。
暫定の知覚近似で、行動の強制規則ではない。
[接続範囲と検査](../../experiments/social_relationships/FOOD_AROMA_INTEGRATION.md)。

## 使い道からの取引評価（2026-11-26）

scene.trade_use_outlook既定false。src/lw/decision/trade_use_outlook.jl。
食事価値は既存food_trade_evaluationと同じ基礎0.2・身体要求係数0.6、味・費用・
本人の栄養経験を使う。新しい味倍率は加えない。探索は現在の食品種×生食/加工/塩焼きのみ。
有効時の総見込みは厳密に正を採用対象とし、既存の−0.01許容帯を使わない。
[範囲・限界・検査](../../experiments/social_relationships/TRADE_USE_INTEGRATION.md)。

### 拠点呼びかけの加工見込み（2026-11-26）
- `scene.camp_trade_processing=false`：既定OFF。ONには camp_trade_calls が必要。
- 呼び手が自分で加工できる材料も受け取り候補へ。供給側も加工費用を既存の価値評価へ反映。
- 暫定固定の準備手順は configured_paths/camp_trade_processing.jl に隔離。
  安全・研修・本人の空腹対応を優先。通常の物理実行・120tick加工・保管を通す。
- 期限は既存加工見込み＋呼びかけ待ち時間を一度だけ設定。新しい数値係数は追加しない。
- 詳細・撤去方針：LW_Camp_Processing_Reply_20261126.md。

### 選択済み釣りの再評価（2026-11-27）
- 釣り選択の `next_us` は選択時の `seconds`（既存の移動・作業・加工見込み）をμsへ切り上げ変換する。
- その他の取得候補の既存64秒は今回変更しない。視界消失だけでは釣り選択を解除しない。
- 新しい確率・係数なし。到着時の「釣る／他を見る」再抽選を削除。
- 詳細と範囲：LW_Fishing_Commitment_20261127.md。

### 取得・日次計画の遂行契約（2026-11-27）
- 取得候補の固定見込み秒数による再評価期限を採取・釣り・探索へ共通化。
- 日次計画の既存64秒は再検討要否の検査間隔。可視性だけでは再抽選しない。
- execution_commitment は新たな報酬係数やH更新式を導入しない。既存の見込み・要求Hを使う。
- 見込みは1秒以上、μsへ切り上げ。過去保存の選択は既存next_usを使って互換復元する。
- 詳細：LW_Execution_Commitment_Audit_20261127.md。

## 対価未定の返答（2026-11-27、局所のみ）
`configured_camp_trade_interest` / `configured_camp_trade_tick!` の `open_terms=false`。
trueなら既知・所有済みの要求品について対価未定の会合を許す暫定固定。通常LWはOFF。
返答は移転同意ではない。加工準備は対象外。既存の数量・期限・交渉評価係数は変更なし。
詳細：[局所実験](LW_Camp_Trade_Open_Terms_20261127.md)。

## 腐敗見込みの売却候補（初版2026-11-27）
`configured_paths/camp_surplus_local.jl` は下記フラグで通常LWへ接続済み。
2026-11-29に旧`waste_relief>0`必須条件を撤去し、既存の合成評価`total>0`で候補化。
保存見込みを将来備蓄へ統合した場合も、別枠の腐敗回避加点を要求しない。
提示数量と期限はCAMP_TRADE_CALL_RULESを共用、新規係数なし。
原料魚の対象化や未提示の対価予測は未変更。[修正と前後比較](LW_Surplus_Compound_Gradient_20261129.md)。
[結果と制限](LW_Camp_Surplus_Local_20261127.md)。

同日後続更新：[売却・自発援助の合成勾配接続](LW_Sale_Aid_Compound_Selection_20261129.md)。
売却は観測済み原料も対象に、成功した交換条件と既知の希望品を含む条件付きgive/wantを評価する。
初期希望は既存 `CAMP_TRADE_CALL_RULES.offered_quantity=1` を使う1対1の暫定仮説で、
相手の支払能力・受諾の証拠ではない。新しい数量係数・成功確率・費用係数は追加しない。
機会評価ONのみ既存の確率0.5・費用0.25等を一度適用し、OFFは条件付き値を直接比較する。
自発援助は可食種類ごとに共通材料・security・困窮・関係・将来評価を使用し、別の腐敗加点を重ねない。
既存の64秒観測／期限・300秒再検討・32件記録と、共通取引の既定費用0.002は維持。
この更新に独立した固定援助フラグや新規の調整数値はない。

## 買い/売りの通常接続（2026-11-27）
scene.camp_trade_open_terms=false、camp_trade_surplus=false（camp_trade_callsが必要）。
売り候補と買い候補を既存合成評価で見送りと比較。数量・128秒期限はCAMP_TRADE_CALL_RULESを継続使用。
一日一回の暫定枠に見送りを含む。追加係数なし。今後は発話参加費用・学習による選択へ置換。
# 2026-11-27 取引機会の局所試験

`TRADE_OPPORTUNITY_RULES` (configured_paths/trade_opportunity.jl):
initial_probability=0.5（未知の成立見込み）、effort=0.25（勾配単位の呼びかけ費用）。
どちらも暫定値。通常LWは `scene.camp_trade_opportunity=false` が既定。
ONにはcamp_trade_callsとpersonal_house_idleが必要。
詳細: [回数上限なし局所試験](LW_Trade_Opportunity_Local_20261127.md)。

2026-11-29後続：[呼びかけの成立・対価見込み差H](LW_Trade_Call_Outcome_H_20261129.md)を実装し、局所検査を実施。
成立はp×benefit対成立時benefit／不成立時0、対価は成立かつ実利観測時だけbenefit対actualで照合する。
共通 `forecast_difference!` の二台帳それぞれの非負残差を合算し、台帳間で有利差を相殺しない。
新しい重み・許容誤差はなく、既定tolerance=0、確率0.5・呼びかけ費用0.25も据置。
本人の開始時評価モデルを固定し、受渡前後の本人通知で実利を計算する。検査結果は後続文書を参照。

## 活動容量の通常LW接続（2026-11-27）

2026-11-28食材調整: digestion.jl MEAL_ENERGY=40 E/個（旧20）。食品の栄養比率・消化容量と速度は維持。[2倍比較条件](LW_Food_Double_10Days_20261128.md)。

2026-11-28更新: ActivityWear.RULES.walk_per_hour=.01（生活1時間、荷重補正前）、BODY_APPRAISAL_LOCAL.reference_wear=.10。睡眠回復と他行動の率は据え置き。[10日試験条件](LW_Wear_One_Percent_10Days_20261128.md)。以下の.35記録は旧条件。

2026-11-28身体評価接続: activity_capacity=trueでBODY_APPRAISAL_LOCAL.reference_wear=.35を使用。予測評価1を再検討の基準とし、停止基準にはしない。独立fatigueによる再検討を置換。[接続条件](LW_Body_Appraisal_Integration_20261128.md)。

2026-11-28局所: BODY_APPRAISAL_LOCAL.reference_wear=.35、late_reference=1。消耗から二乗で負担を算出する比較尺度で、停止閾値ではない。通常未接続。[身体評価局所](LW_Body_Appraisal_Local_20261128.md)。

睡眠修復接続でCAPACITY_LW_RULESはreview_seconds=64、records=128に整理。作業と睡眠の値はSLEEP_REPAIR_LOCALを使用し、活動中の消耗修復率0。activity_capacityの既定falseは維持。[接続時の暫定条件](LW_Sleep_Repair_Integration_20261127.md)。以下の旧接続記録は履歴。

睡眠修復の局所比較は `SLEEP_REPAIR_LOCAL` のwork_hours=1、work_value=4、field_sleep_hours=1、horizon_hours=6、step_hours=.05（時間は生活時間）。`SLEEP_REPAIR_WEAR` は既存身体設定のrest_per_hourのみ0へ上書き。通常未接続。詳細：[局所比較](LW_Sleep_Repair_Local_20261127.md)。

`scene.activity_capacity=false`。`CAPACITY_LW_RULES`: work_hours=1生活時間、review_seconds=64シミュレーション秒、records=128件。
帰還・現地休息の係数はRETURN_REST_RULES、早期再判定を省く疲労比はFATIGUE_FORECAST_RULES.onsetを共用。
継続効用の基準1と身体要求値の加算は暫定固定。詳細：[接続と制限](LW_Activity_Capacity_Integration_20261127.md)。
# 取引広場・局所実験（2026-11-28）

`configured_paths/trade_plaza_local.jl` の `TRADE_PLAZA_LOCAL_RULES.arrival_radius=0.5` は
既知の広場へ集合する暫定固定の到着半径（世界距離、以下で到着）。通常系未接続・既定OFF。
中心座標は実験側入力。既存の相互接触判定は変更しない。
詳細： [局所検査](LW_Trade_Plaza_Local_20261128.md)。

### 短期疲労と拠点の休息場所（2026-12-26）

`scene.personal_house_idle=true` かつ `scene.fire_rest=true` で有効（ともに既定OFF）。
[休息判断](../../src/lw/decision/short_rest.jl)では短期疲労を現在の活動容量で割った比を0〜1に収めて f とする。
容量モデルがない旧入力だけは strain を使う。休息の重みは f²、続行は (1−f)²＋栄養に由来する身体要求。
比の両端で不要な行動の重みを０にし、両方が正なら対数を共通の確率変換に渡す。二乗は身体評価と同様、
小さな差への反応を抑える暫定の近似。例えば身体要求０で f=0.25、0.50、0.75 の休息確率は10%、50%、90%。
同じ休息機会の間は見送りの抽選値を保持し、場所の選択は休息を選んだ時だけ行う。

[場所の初期知識](../../src/lw/configured_paths/fire_rest.jl)は暫定固定。日中の拠点で手荷物がなく用事を済ませたとき、
既存の `HOUSE_IDLE_RULES.max_demand=.35` 以下で比較する。既知の安全な中央火（安全度１）の快適距離を
`FIRE_REST_LOCAL_RULES.comfortable_distance=2` LW、効用の上限を gain=.4 とする。
局所モデルの width=1.5、hot_distance=1.2、heat_penalty=2 は[従来の距離曲線](LW_Fire_Rest_Local_20261128.md)を参照。
`FIRE_REST_RULES` の自宅効用は home_value=.2、両候補とも１ LWあたり travel_cost=.12 を引く。火の目標点から arrival=.48 LW 以内で休む。
場所の効用を休息要求には加えず、Hや報酬も更新しない。場所の価値を経験から得る仕組みは今後の課題。

[旧条件](LW_Fire_Rest_10d_20261128.md)の128秒ごとの再抽選は廃止。焚き火では短期疲労の回復や他の用事で休息を終える。
既に帰宅を選び日次計画が閉じている場合と、備蓄から外出を見送った場合は、短期休息の見送り・回復後に
既存の自宅待機へ引き継ぐ。これは余暇の選択を学習するまでの暫定処理で、休息場所の選択には数えない。
継続すべき目的があれば元の判断に戻し、荷物なしの `home_service` で見送りを取り消さない。夜間の帰宅、活動消耗による睡眠、
休息中の軽い観測の更新間隔は別の経路。選択経過は `configured_fire_rest` の `last_drive`、`last_place`、`last_end` に記録する。
日末の `physical.fire_rest.rest_ticks` は休息計画を返した累積回数。集中継続を含む実時間は行動記録から数える。

# 食事共通評価（2026-11-29）

2026-12-06取得食材見込み: `scene.food_owned_outlook=true`が既定、`food_desire`内で使用。
`OWNED_FOOD_REVIEW_RULE`: `review_us=64_000_000`（既存の食品観測と同じ64秒）、
`history_limit=16`（診断履歴上限）、`loss_gain=1.0`（記憶した1食分のエネルギー＋既知入手努力を
食事効用へ変換する暫定倍率）。判断や摂食を固定する値ではない。
在庫・設備へのアクセス変化時と実選択前は更新し、候補不能時は間隔内再利用する。
既存`food_expiry_forecast`の共有消費枠、`food_storage_survival`の本人の保存率を共用。
[FOOD_UNKNOWN_LOSS_UNITS](../../src/lw/decision/owned_food_outlook.jl) は未経験の食品1個につき暫定1食分。採取継続と食事候補で共用する。食事では、選択前後の未経験品の予想腐敗数の差に掛け、既知の損失軽減と合わせる。価値が判明した食品は経験値だけを使う。実食記録や身体には加算しない。
[屋外で食事を見送った後](../../src/lw/decision/food_desire.jl)は従来の64秒以内でも、帰還して食事要求と胃の空きがあり、新たに食べられる候補が増えた場合に一度再判断する。見送り時の候補は食材・調理法・品質で照合する。候補が同じ場合や検査・失敗後の待機は維持する。
詳細は[魚の追跡と取得食材見込み](LW_Facial_Communication_Runtime_20261206.md#owned-food-outlook)。

scene.meal_goalは既定false。src/lw/decision/meal_goal.jlのMEAL_GOAL_RULEは
診断記録上限64を保持。味・要求の尺度は既存food_desireのものを使う。
詳細は[LW_Meal_Odor_Connection_20261129.md](LW_Meal_Odor_Connection_20261129.md)。

# 倉庫異臭（2026-11-29）

初日加工実演: `PROCESSING_TEACHING_RULES`（注視準備10秒）、
`PROCESSING_TEACHER_STATION_RULES`（材料3/5、前後提示2frame、1frame=1秒）。
`configured_processing_teaching=false` が既定の研修固定値。観測/選択は既存の
`PROCESSING_OBSERVATION_RULES` を共用。人体生理の実測値ではない。
詳細は[初日加工研修](LW_First_Day_Processing_Teaching_20261129.md)。
2026-12-07: `configured_food_spoilage_teaching=false` を追加。加工研修設備に全食品の
正常/腐敗見本を展示する初日限定の設定経路。`FOOD_SPOILAGE_TEACHING_RULES` は
公開補助役IDと拒否合図を保持。1観測に1対、同じ対は個体ごとに1回だけ。
距離は既存 `PEER_WORK_STAGE_SIGHT.near`、照度・遮蔽は通常視覚を共用し、
新しい保存寿命・損失係数は追加しない。[全食品の腐敗研修](LW_Food_Spoilage_Teaching_20261207.md)。
後続改訂で固定便益1を廃止。実食からの味、現在要求、香りの既存成分を共用する。
教官の香りも `FOOD_AROMA_RULE` を共用。[試食後の実習](LW_Teacher_Aroma_Taste_Practice_20261129.md)。

2026-11-30: 同じ `PROCESSING_TEACHING_RULES` にparent_strength=4（主観単位）、
confirmation_prior=1（結果確認の事前見込み、製品成功確率ではない）、
hold_review_seconds=64（シミュレーション秒、時間だけでは再抽選しない）、
hold_value_change=0.5（主観評価変化幅）を追加。研修の暫定固定で既定OFF。
休む価値には既存身体評価を共用。[親目的と保留](LW_Teaching_Parent_And_Hold_20261130.md)。

加工観測・待機: `social_sight.jl`のPEER_WORK_SIGHT_DISTANCE=4 world units、
`peer_work_wait.jl`のPEER_WORK_RULE（初期120秒、再評価16秒、記録64件）。
scene.observed_processing_waitは既定false。感覚・予測の暫定値で固定承諾ではない。
詳細は[LW_Observed_Processing_Wait_20261129.md](LW_Observed_Processing_Wait_20261129.md)。

魚の腐敗損失: `food_condition.jl` の `FOOD_STORAGE_LOSS_GAIN=1.0`。
予測外損失を既存MEAL_ENERGYで割った無次元の保管学習重み。暫定ゲーム係数。
身体消費ではない。詳細は [損失学習](LW_Fish_Spoilage_Loss_20261129.md)。

scene.store_odorは既定false。src/lw/decision/store_odor.jlのSTORE_ODOR_RULEに
感覚減衰・確認範囲・再検討間隔・確認費用・記録上限を集約。
世界/感覚の近似であり生理実測値ではない。詳細は[LW_Store_Odor_20261129.md](LW_Store_Odor_20261129.md)。


加工段階: PEER_WORK_STAGE_SIGHT（近距離1.25、進捗境界1/3・2/3）と PEER_WORK_STAGE_REMAINING（残り比5/6・1/2・1/6）。感覚の暫定三段階と、その区間中央による主観予測。observed_processing_waitで有効。詳細は加工観測文書を参照。

加工への質問（局所のみ）: allow_work_question=falseが既定。質問候補はbenefit/(1+質問回数)-H、返答解釈は既存PEER_WORK_STAGE_REMAININGを再利用。暫定式・限界は [質問局所実験](LW_Ask_Processing_Local_20261129.md) を参照。

加工後履行: scene.camp_future_products=false。旧soon境界（予定作業の2/3）は
2026-12-04に通常経路から撤去。本人の既知表現→相手のMB解釈へ変更し、新係数はない。
同じ意味の返答で待機期限を動かさず、完了申告と実物受渡しを区別する。
[語彙接続](LW_Work_Progress_Learned_Language_20261204.md)。旧合意・履行の記録は
[通常接続](LW_Future_Products_Run_20261129.md) を参照。

将来備蓄の局所評価: experiments/social_relationships/future_stock_local.jlのSTOCK_OUTLOOK_RULE（3日、不足重み1、手間重み0.1）。通常LWには未接続。[実験結果](LW_Future_Stock_Local_20261129.md)。

通常備蓄予測: trade_stock_outlook=false。TRADE_STOCK_RULE（3区分、不足1、手間0.1）、既存forecast_interval_usで材料更新。[接続](LW_Stock_Outlook_Run_20261129.md)。

- 2026-11-29: `FOOD_RETENTION_PRIOR` の未加工ドングリは1日当たり0.999（従来0.99）。加工済みは0.97のまま。本人の暫定的な保存見込みで、世界の正確な期限は参照せず、観測・経験で補正する。


- 出来立て局所版: `src/lw/game_rules/fresh_food.jl` の `FRESH_FOOD_RULE`。減衰1,800秒、加工ドングリ+0.2、焼き魚類+0.5。他0。暫定ゲーム感覚設定。通常LWの加工・摂食・移送へ接続済み。旧バイナリ保存の直接再開は対象外。詳細: [局所試験](LW_Fresh_Food_Local_20261129.md)。

- 2026-11-30 損失見込みの援助局所版：`experiments/social_relationships/aid_loss_model.jl` の
  `AID_LOSS_PROBE_RULES`（同種食品最大32個、不足評価係数0.5、試行費用0.002）。
  32は保存結果の正確な枝列挙の局所範囲。係数・費用は既存取引の主観尺度を再利用する暫定評価。
  試験期間17,280秒、必要量0/1食、保存確率1/0.25、試行費用0.4などは対照実験の入力であり、
  通常LWの固定行動・既定値は変えない。[共通型と局所結果](LW_Expected_Loss_Aid_Local_20261130.md)。

- 2026-11-30 再考の局所版：`experiments/local_relational_observer/deliberation_local.jl` の
  `DELIBERATION_LOCAL_RULES`。共通評価期間60秒、思考費用0.05、通常の遅延損失0.02、
  有益な確認の事前確率0.7、回避損失1.5、緊急条件の遅延損失2.0。
  時間以外は本人の主観効用単位で、生理・実時間の実測値ではない。
  条件別に確率0.2、回避損失0.02/0、行動見込み0.4/-1、追加見込み-2/0.6等を設定。
  これらは学習結果ではなく対照実験の入力。再考最大1回、最大評価を採用、同点は仮案を保持する
  実験用の固定制御を `experiments/` に隔離。通常設定は変更せず、共通選択の温度も変更しない。
  [条件・結果・未接続範囲](LW_Deliberation_Local_20261130.md)。

- 2026-11-30 援助再考の通常LW接続：`scene.aid_deliberation=false` 既定。
  `AID_DELIBERATION_RULES` は初期確認確率0.5、思考費用0.05、遅延損失係数0.02、
  履歴32件。費用は主観評価単位で、身体への追加消費や世界時間の停止ではない。
  本人の既存備蓄見込みから確認の価値を仮定し、選択後に既知食品の栄養を想起。
  再考最大1回・再考開始の価値判定は `configured_paths/aid_deliberation.jl` に隔離。
  同日後続修正で、再考後の最大評価選択は廃止。評価が変われば共通softmaxから1回再抽選、
  不変なら仮案を維持する。`RECONSIDERATION_SCORE_ROUNDING` は相対・絶対許容とも
  `8eps(Float64)`。短い浮動小数点演算の丸め同等判定であり、認知感度・選択温度ではない。
  詳細：[通常接続と10日試験](LW_Aid_Deliberation_10d_20261130.md)。
  後続の局所検証：[評価変更時の再抽選](LW_Aid_Reconsider_Softmax_Local_20261130.md)。

## 名称の齟齬と要請会議（局所、2026-12-02）

`configured_paths/symbol_repair_local.jl` の `SYMBOL_REPAIR_LOCAL_RULES`。
未知語の確認需要1、相手への確認の見込み0.55/費用0.08、教官への要請の見込み0.85/費用0.15。
本人の主観的な解決尺度の暫定初期値で、実測成功率ではない。
優先度は需要×見込み−費用、保留0に共通の方法経験・Hを合成。
既定OFF、局所explicit includeとsetupでのみ有効。通常の選択温度・語形・感覚距離は変更しない。
`SYMBOL_REQUESTED_MEETING_RULES.records` は既存名称合意の記録上限を再利用。
条件・置換予定：[要請型名称会議](LW_Requested_Name_Meeting_Local_20261202.md)。

同日後続の通常接続：`scene.symbol_requested_meeting=false` 既定。
`SYMBOL_REQUESTED_RUNTIME_RULES` は既存 `SYMBOL_MEETING_RULES` の集合半径0.55、
到着許容0.12、注視角45度、身体要求上限と履歴上限128を再利用する。
初日研修を除き、参加可能な昼間の拠点接触で動く暫定参加設定。
公開提示は実手持ちの外見・呼び名・参加可能な近隣相手の組合せにつき一度。
相手だけで修復する実行経路は未接続のため、通常接続の選択は保留/教官要請。
通常の身体・感覚の距離や選択温度は変えない。[10日接続条件](LW_Requested_Name_Meeting_Run_20261202.md)。

## 予測可能性・恐怖の学習（2026-12-03）

`src/lw/learning/predictability_model.jl` の `PREDICTABILITY_RULES`（局所試験も同じ本体）。
学習率0.2、恐怖による学習率増幅係数2、上限0.8、時間誤差移動平均率0.2、
損失正規化尺度1、時間費用0.002効用/秒、期限超過費用0.005効用/秒。
恐怖・対処可能性は0〜1。全て局所設計比較用の暫定主観値で、生理測定値ではない。
時間はシミュレーション秒。開始済み予測は凍結し、係数・恐怖も途中変更しない。
経験数は実観測1件ずつで、学習率増幅で水増ししない。通常LW既定値は変えない。
各区間600秒、時間倍率1、誤差比0.5、夜の損失0.8等は比較fixtureの明示入力。
条件・測定結果・未接続範囲は[局所実験](LW_Predictability_Fear_Local_20261203.md)を参照。
旧 `night_fear` は[撤去済み](LW_Night_Fear_Retirement_20261203.md)。新方式とは別である。

通常接続は `decision/predictability.jl` の `PREDICTABILITY_RUNTIME_RULES`。
未知の調達・帰還の事前値は各128シミュレーション秒（既存日次計画の初期尺度）、
時間の誤差比0.5、未知の活動消費率0.001エネルギー/秒は暫定値。
拠点接触は既存中心距離1.25以下。自己移動推定の場合は距離下限が1.25より大きい時だけ
退出の証拠にする。非視認だけで退出としない。
対処可能性の上限0.9は予測の確実化を抑える暫定認知値。
判断・試行の表示履歴は各128件、終了した共通試行は64件まで保持。
古い結果の再適用防止は時刻上限と現在の一試行でも維持する。
`scene.predictability_forecast=false`、観察専用の `predictability_diagnostics=false` が既定。
学習する活動負担は食事エネルギー単位で、全代謝量や実測の恐怖ではない。
選択時から帰還までの時間・活動負担を対応させ、退出確認までの遅れを別に記録する。
[通常接続・10日条件](LW_Predictability_Integration_20261203.md)を参照。

### 樹木材料（局所）

`src/lw/world/tree_resources.jl` の TREE_PROFILES は部位別の採取枠数と硬さの基準。TREE_RENEW_DAYS は採取から再生までの日数（枝60、根120、葉10、樹皮180、竹稈45）。いずれもゲーム用の仮値。通常地図には未適用。

樹木の外見は tree_resources.jl の tree_appearance と visible_tree_traits に設定。高さ7以上を高木とし、視認範囲内では樹形と高低、距離8以内（fine は24以内）で枝葉、fine かつ8以内で樹皮を観測する。距離は視線と表面の交点まで。いずれも仮値。

### 季節島の樹木の外見（2026-12-21）

`src/lw/world/tree_foliage.jl` の `TREE_FOLIAGE` はゲーム用の仮値。広葉樹・実のなる木の芽は島の春の中心より16日前から8日間、開き始めは16日間、その後の淡緑の茂りは24日間。秋の中心の10日前から混色12日間、紅葉または黄葉18日間、葉の少ない期間16日間。各期間は開始日を含み、終端で次に移る。東部の春・秋の基準気温との差1℃で、暖かいほど芽吹きを2日早め、色づきを2日遅らせる。それぞれ最大24日補正し、木の外見用乱数から毎年共通の個体差を−6〜＋6日加える。針葉樹と竹は通年緑。資源量への補正なし。

針葉樹は同じ春の芽の期間を使い、続く `conifer_shoot_days`（仮に24日間）は枝先に淡い新芽を出す。色づきと落葉は起こさず、広葉樹と共通の計算で各木の落葉終了相当日から芽吹き前日までを青緑、それ以外を深緑とする。葉の量は通年一定。竹の見え方は通年同じ。

`tree_resources.jl` の `TREE_DETAIL_RANGE` は従来の8・24 LWを再利用。枝葉を判別できる距離まで色を詳しく、fine の8以内で枝先も見せる。対象表面の照明が0なら葉の量だけ。視線の当たり判定と遮蔽は従来のまま。

### 季節島の実と採取（2026-12-21）

`src/lw/world/tree_foliage.jl` の `TREE_CROP` は年内日を使うゲーム用の仮値。木の実が見える範囲は葉と共通の `TREE_DETAIL_RANGE`。通常の8 LW以内、注視の24 LW以内で熟した実の色が分かる。注視の8 LW以内で緑の実、形、実が見当たらないことを判別する。照明が0なら未観測。

- 果実は75日目から緑。人と鹿の統合版で新規参加時に作る木は91〜180日目を含めて生産し、最初の収量が出たら赤くなる。181日目の朝に未採取分を消失として記録する。採取済みの在庫は通常の食品期限に従う。
- `island_tree_crops.jl` は地区設定 `ISLAND_DISTRICT.fruit_stock`（10食分）と `fruit_rate`（最大基準日率0.04）を共用。年内の夏の強さと区画の気候係数を掛けた生産量の端数を持ち越す。初期端数には木の区画番号を使用。同じ区画内で斜めに幹を避け、軸ごとの距離は（区画幅−既存の空き幅）÷2。該当する場所がなければ設置しない。
- ドングリは既存の `DEER_AUTUMN.fall_days`（181、211、241日目）を共用。初回落果45日前から緑、10日前から茶色、最終落果日の朝から枝にはない。地面の量と劣化は引き続き鹿と共用。枝の観測で資源は増えない。

### 川岸の粘土（局所）
`src/lw/world/clay_sites.jl` の CLAY_BANK は川を南北3区間に分け、両岸各1地点を上限に、中心線から横に2.5、障害物表面・食料地点から1.5以上離す。区間・岸ごとに80回まで試し、適地がなければ省く。初期在庫は6〜12塊、再生なし。いずれもゲーム用仮値。

### 樹脂と樹液（局所）
tree_resources.jl の TREE_EXUDATES は針葉樹の樹脂1〜3単位、広葉樹の樹液2〜4単位。木のseedで容量を固定し、採取枠ごとに30日後、7日後に再生する。数量・日数・産出分類はゲーム用の仮値。季節や食用適性は未評価。

樹液設置試験では src/lw/world/sap_collection.jl の SAP_DAYS_PER_UNIT を1日と仮定。流出日から枠ごとに再生し、土器の容量で停止。回収時に容量分まで計算し毎tick更新しない。

### 採取済み樹脂の熱変化（局所）
src/lw/world/tree_resources.jl の RESIN_RULES は実測物性ではなくゲーム用の仮値。熱段階2以上で蓄熱が毎秒2増え、未満で毎秒1減る。上限30で軟化、下限0で再硬化し、その間は直前の相を保つ。常温から15秒加熱、完全軟化から30秒冷却。高熱燃焼と劣化は未実装。

### 樹脂接着（局所）
src/lw/world/adhesion.jl の ADHESION は無次元のゲーム用仮値。木と石の浸透しやすさは0.75と0.10、木の粗さは0.5、石は生成時の値。粗さ0.5で接触係数1、両端で0.4。浸透係数0.5〜1、含水率による最大低下85%、汚れは割合分だけ低下。両面それぞれに面積比（最大1）と接着時の蓄熱比を掛ける。樹脂内部の限界は面積比×0.8。硬化後は三者の最小値まで耐える。同値の場合の破断表示はA、内部、Bの順。

### 紐と樹脂の併用（局所）
src/lw/world/binding.jl の BINDING は無次元の仮値。紐の保持限界は両面の滑り限界と紐の引張強度の最小。滑り限界は粗さにより0.35〜1、含水率で最大40%低下し、汚れのない割合と締まり具合を掛ける。併用時は両方が有効なら等分担、破断後は残りに全荷重。限界が小さい順に x,y とすると初回破断の境界は2x、結合全体が支えられる最大荷重は max(2x,y)。再加熱中の軟化した樹脂は分担しない。実測強度への換算なし。

### 植物繊維から紐（局所）
src/lw/world/fibers.jl の FIBER_PROFILES は相対長・有効断面・柔軟性を長草(0.60,0.55,0.95)、蔓(0.95,0.85,0.85)とするゲーム用仮値。ROOT_FIBER は根のsizeで長さ0.55〜1、断面0.60〜1を補間し、柔軟性を1−硬さ×0.50とする。TWIST_RULES で長さ係数0.40〜1、柔軟係数0.50〜1に換算。引張強度は有効断面×長さ係数×柔軟係数×(1−損傷率)。損傷率は試験入力で既定0。

### 枝の風応答（局所）
src/lw/world/branch_wind.jl の BRANCH_WIND は無風・そよ風・突風・嵐の仮区分。BRANCH_EXPOSURE は枝のseed・枠・世代による乱数を0.25と0.75で区切る。地形からの風の計算や材質に基づく物理量ではない。嵐時に風の当たりやすい枝だけ折れる。
