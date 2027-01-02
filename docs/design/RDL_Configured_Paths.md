# 設定経路・埋め込みMB・学習経路の区別

2027-01-02　[四軒村の夜間固定待機](../../godot/four-houses/README.md#night-wait)。暗所での徘徊と睡眠の再抽選を保留するため、終日運転だけ `fixed_night_wait` は既定ON。`-AllowNightActivity` で解除する。時計の夜間に起きていて安全対応のない住人は、その場で待機する。観測・身体・食品の時計は継続する。実行は `night_wait` と記録し、今後は夜の視認性と待機場所の安全性を本人が見積もる判断で置き換える。

2026-12-30　[四軒村Bの帰路再評価](../../experiments/island_lw/log_passage/README.md#帰路記録で見積もりの頻度を比較)の対照実験。[configured_passage_replay](../../src/lw/configured_paths/passage_probe.jl) で直進中の47時点を同じ観測・同じ乱数で比較するため、毎回評価して選ぶ `always`、毎回評価し選び直しだけ保留する `deferred`、次の一歩に支障がある時だけ評価する `needed` を明示指定する。通常LWでは全て無効。位置と視点を記録に固定し、他の割り込みはないと仮定した。記録は `outputs/log-b5/replay.json`。実際の移動に接続する際は本人の進捗、観測、不確実性で再考する。

2026-12-30　[四軒村Bの直進継続と丸太越え](../../experiments/island_lw/log_passage/README.md)だけで、[試験用の設定](../../src/lw/configured_paths/passage_probe.jl)を読み込む。通常LWでは無効。既に直進を選んだ区間を与え、ほかの再考理由がなく観測した余地が区間を上回る時は比較を省く。未選択や再考時は判断を呼び出し元に返す。試験では `enrolled` と `reconsider` を明示し、将来は実際の進捗と観測の変化から渡す。移行の実績がないため歩行比でまたぐ1、跳ぶ3、登る0を仮置きし、水平速度の変化を費用に加えた。`transition=nothing` で従来の比較。見込みと発動回数は `outputs/log-b5/continuity.json`。成功や学習には算入しない。

2026-12-30　[表情の見本と注視](../../experiments/simple_language/APPEARANCE.md#peer-face)。
通常LWでは無効。表情の意味を学ぶ前に形の照合を試すため、[局所試験](../../experiments/simple_language/peer_face_probe.jl)で
既存の9種類の表情を正面で実演し、[configured_peer_face_task](../../src/lw/configured_paths/peer_tracking_probe.jl)で反応を確かめる用事と費用を与える。
`active=false` では表情のための追加注視を行わない。実際のρと照合は[結果](../../experiments/simple_language/peer_face_result.json)に記録。
将来は普段の会話から見本と確認の必要性を得る。既存の聞き返しや援助判断は変更しない。

2026-12-30　[用事に応じた人物の注視](../../experiments/simple_language/APPEARANCE.md#peer-attention)。
通常LWでは無効。下記の交差試験と同じ教材で、注視時刻の指定を外す。
交渉の進行から確認目的が生まれる部分を切り離すため、[configured_peer_contact](../../src/lw/configured_paths/peer_tracking_probe.jl)
で相手をハル、確認を逃す損失を1、ρを1段上げる費用を0.04と仮置き。試験の `focus=nothing` で用事なし。
本人が予測した識別可能性と費用で各輪郭のρを選び、[交差記録](../../experiments/simple_language/peer_attention_result.json)に残す。
将来は交渉相手と失敗の損失見込み、本人の余裕から渡す。実物の引き渡しは行わない。

2026-12-30　[似た外見の二人を追う局所試験](../../experiments/simple_language/APPEARANCE.md#peer-tracking)。
[peer_tracking_probe.jl](../../src/lw/configured_paths/peer_tracking_probe.jl) は試験からだけ読み込む暫定固定。通常LWでは無効。
同じ観測条件で追跡だけを比較するため、既知の外見と呼称を教材から渡し、確認を求めた観測を細かいρ、それ以外を粗いρにする。
距離と向きの上限は残す。試験側で経路と確認場面を指定し、結果の `traces` に `identify`、実効区分数、仮説、識別結果を記録。
出会いで覚えた外見と、相手を確かめる必要性から本人が注視する判断への置換は今後の課題。

2026-12-25　[食料視認時の接近](../../src/lw/configured_paths/visible_food_approach.jl)。食料探索中に見えている採取物を見過ごす現象の検証用。`configured_visible_food_approach` は既定true。通常LWで調達MBと到着モードが有効な場合に使い、falseで従来の比較に戻す。初日の固定見学、ドングリ課題、釣り研修、取引・表情・教え合いの研修参加中は外す。釣り場や記憶だけでは発動せず、選択中の釣り、投げ込み中、日次の帰還選択、接近失敗後の冷却を尊重する。

候補比較を視認中の採取物に絞る部分は暫定固定。同じ対象を保持できる間は再抽選しない。地点間の選択は従来の見積もり・場所H・ρに基づく。日次計画へ対象の変化を伝え、食料目的で対象が見える間は目印への継続歩行・記憶経路の再確認・帰路への誘導を挟まず、到着勾配と局所の移動候補を評価する。帰還への目的変更と疲労・安全対応は可能。本人の `acquisition.records[].visible_approach` に対象を絞って比較した時だけtrueを記録し、接近・失敗・完了は `goal_arrival.food.records` 、実際の採取は世界の受領記録で確認する。将来は探索を続ける見込みと今見えている対象に近づく見込みの比較に置き換える。

2026-12-17 [鹿の繁殖試験](../../experiments/deer_herd/README.md#breeding)。[configured_deer_breeding_year! と configured_deer_adult!](../../src/lw/configured_paths/deer_rut.jl) は `breeding_run` のみ。暫定固定として秋の発情日を割り当て、成熟時から成獣の雌として視認可能、雄なら欲求1とする。世界側は親子・同じ親を持つ組を除外する。個体には血統表や発情予定を渡さず、移動・遭遇・受胎を強制しない。身体と季節、学習による個体識別への置換を想定する。従来の `MigrationRun` をそのまま使えば無効。記録は `outputs/deer-breeding*/events.jsonl`、`days.jsonl`、`completed.json`。

2026-12-17 [複数群の試験](../../experiments/deer_herd/README.md#rut-patrol)。[configured_deer_staggered_rut!](../../src/lw/configured_paths/deer_rut.jl) は年初に雌の発情由来の匂いの開始日を専用乱数で割り当てる暫定固定。既定では呼び出さない。欲求1と雌識別は前回を継続。暦・識別は将来、身体と観測特徴による推定へ置換。初期の群れ番号・個体別視認記録は雄の判断に渡さず、群れの維持や巡回も強制しない。出力は `outputs/patrol*/calendar.json`、`days.jsonl`、`samples.bin`、`completed.json`。

2026-12-16 [季節島の3年試験](../../experiments/deer_herd/README.md#rut-years)。[configured_deer_island_rut!](../../src/lw/configured_paths/deer_rut.jl) を各年の開始時に明示して雌1頭の発情由来の匂いを秋に繰り返す。ほかの2頭も外見で雌として識別可能。雄の欲求は比較元の1に固定。暦と外見の仮設定を使い、実際の雌の位置や発情の予定は雄に渡さない。今後は身体・季節で発情と欲求を更新する。通常は無効。出力は `outputs/deer-rut-years*/days.jsonl` と `completed.json`。

2026-12-16 [雄鹿の再訪と地点H](../../experiments/deer_herd/README.md#rut-visit-h)。既存の雌の識別と場外待機・再登場をそのまま使用。`configured_deer_encounters(rut; search_H=true)` で地点の見込み差を有効にする（既定無効）。雌の実際の不在や復帰予定は渡さない。Hの手掛かりは本人の観測と推定位置。探索方向の強制は行わない。出力は `outputs/deer-rut-visit-h/results.json`。

地点Hを使う場合は `fade_expansion=true` が既定。外向きの勾配だけを時間で弱め、地点Hは残す。`false` は外向き勾配を持続させる比較用。どちらも通常の歩行の候補に作用し、再訪・離脱を強制しない。

2026-12-16 [雄鹿の遭遇場所の局所試験](../../experiments/deer_herd/README.md#rut-visit)。[configured_deer_encounters(rut)](../../src/lw/configured_paths/deer_rut.jl) で指定した外見を詳細視野で雌と認識する仮設定。通常は `encounters=nothing`。雄は識別の有無と自身の実移動量を使う。匂いの指定は独立。明示した時の既定は想起あり・再訪で一時減衰あり。`recall=false` で記録だけにし、`cool_visits=false` で再訪による減衰を外す。実験側で雌を場外に置く間だけ移動・身体更新を止め、雄の帰着と無関係に再登場時刻を指定する。将来は外見の照合と群れ自身の移動で置き換える。出力は `outputs/deer-rut-visit/results.json`。

2026-12-16 [雄の匂いの時間比較](../../experiments/deer_herd/README.md#rut-time)を追加。`rut` と方角が有効な時は既定で使い、`configured_deer_rut(...;temporal=false)` で空間勾配のみに戻せる。実験の追加対照では、雄が登場する直前の痕跡だけを対象に、付着時刻の順を反転して経過時間の並びの影響を調べる。これは試験用の入力変更で、通常の鹿には使わない。出力は `outputs/deer-rut-time/results.json`。

2026-12-16 [鹿の残り香探索](../../experiments/deer_herd/README.md#rut)の[暫定固定入力](../../src/lw/configured_paths/deer_rut.jl)。`configured_deer_rut` で雌ごとの発情開始秒と雄ごとの欲求を指定し、鹿の `step!` に同じ `rut` を毎秒渡す時だけ作用する。既定は `nothing`。将来は季節・成熟・身体収支から決める。歩行の選択と方向に近傍の残り香を加味する。実験では初期の痕跡を作るため、雄の登場前だけ警戒刺激を加える。比較用に残り香の経過時間、新しい痕跡の有無、方角の利用を切り替え、`outputs/deer-rut/results.json` に条件と視認を記録する。

2026-12-16 鹿の[季節移動の局所試験](../../experiments/deer_herd/README.md#migration)だけで[暫定固定の誘導](../../src/lw/configured_paths/deer_migration.jl)を使う。通常の鹿・季節島では無効。`migration_run` は年を四等分した季節の手掛かりを全頭に与え、`guide`（既定 `nothing`）指定時だけ教材座標と現在地から通常歩行の向きに加点する。季節の手掛かりは将来、日長・植生の変化などの観測に置換する。初年度100%、翌年50%、以降は教材を消す。研修期間の誘導はいずれ経験個体への追従に置換したい。歩行選択、逃走、報酬を上書きしない。季節別の採食場所は本人の移動と摂取から作る。比較時は `use_memory=false` で想起だけを外せる。誘導率・想起・採食・到達は `migration.json`、片方の場所記憶を消す対照操作は `transfer.json` の条件別に記録する。

2026-12-15 鹿の局所試験では[対象範囲を設定した捕食者](../../src/lw/configured_paths/deer_predator.jl)を仮置きする。
通常LW・通常の鹿群で無効。`predator_day8.jl` は幼獣のみ。`large_predator_day8.jl` は幼獣のみと全頭を比較し、全頭のとき外見の相対寸法1と2を比較。配置時に `eligible` のIDを追跡と接触判定の対象にする。
対照は配置なし。鹿全体の生存一覧と分けて扱い、鹿の選択には介入しない。将来は外見や成功見込みによる対象選択に置換する。
条件別JSONの `runs` と `example.trace` に記録。[8日目の結果](../../experiments/deer_herd/README.md)参照。

2026-12-05受講親の追加: 下記のscan/restだけの研修を、本人の「習う」親から接近/注視/聴取/再発話へ接続。
受講契機・教材場所/受講位置・順番は暫定固定。聞こえた授業機会から親を登録し、
身体・睡眠・実行中作業・約束で中断できる。中断では見積を引き延ばさず、作業時間だけを積算。
朝120秒は公開教材の提示窓であり、開始済みpeer課程はその時刻だけでは打ち切らない。
継続価値から自己Hを引き、保留を下回れば受講を終了。夜には教材側が終了する。
身体要求0.8での中断、初期価値/見積、既知教材への位置指定は仮設定であり、
学習から生まれた自律的受講とはしない。実移動・衝突・身体消費・視認/聴取は通常処理。
`social_teaching_course=false`で無効。本人mapと日別課程へ親の開始/中断/再開/確認/終了を記録。
今回の親確認は「受講した関係を一つ自分で使い相手に通じた」であり、全教材の習得ではない。
先行教え手は再発話をする受講者ではないため、この確認を自動付与しない。
将来は受講の誘い・動機・所要時間・場所の経験からこれらの設定を置換する。

2026-12-05後続: `scene.social_teaching_course=false`（既定）を追加。
ONでは初期研修の交換/受諾/拒否/待機を、教官→名簿先頭→次の受講者の順に教え合う。
既存の研修5日・各昼冒頭120秒を使い、日/題材あたり1機会。保留後に再抽選せず翌予定復習を待つ。
役割順・音声導入/実演/再発話の課程は暫定固定。授業ではscan/restのみを使う。
通常の身体消費を使い、双方の最終授業planが揃った場合だけ共有教示を進める。
語彙と観察学習ONが前提。記録は教官設備の`social_teaching_runtime`と日別`social_teaching_course`。
課程は保存再開され、期限終了は課程自身の未完質問だけを閉じる。通常取引の質問には干渉しない。
教示hookは授業ステップの間だけ有効化し、授業外の未知質問を駆動なしで蓄積させない。
将来は受講意図・相手選択・集合場所の関係MBへ置換する。
[10日実験と検査](LW_Teaching_Course_Runtime_20261205.md)参照。

2026-12-05: `social_teaching_course.jl`で初期研修用の教示・役割交代課程を局所実装。
明示setupの既定OFF。最初の教え手は既存の公開教材から学び、後続者は未受講で開始する。
参加順・題材・音声導入→実演→再発話→教え手交代の機会は暫定固定。
教える/保留、視認・聴取、本人語彙への学習・使用は既存共通処理を使う。
保留で課程を止め、成功までの再抽選・既知語の削除・語の直接配布は行わない。
`course.enabled=false`で課程停止。記録は`course.records`と本人の通信/語彙MB。
courseとstates/mapsを共に保存復元する。通常LWの毎tick時間割は未接続で、既存研修は変わらない。
将来は授業目的・自発的な聞き返し・教示相手選択へ置換する。
[局所条件と検証](LW_Teaching_Course_Local_20261205.md)参照。

2026-12-05: `negotiation_teaching.jl` の明示setupで分からない反応と相互教示を局所実装。
既定OFF、本人の社会語彙/観察学習が前提。問い声・身振り・姿勢維持・確認scanを初期能力として
仮置きする。語は教師本人のMBから発し、学習者の知覚条件を通して結ぶ。
教える/見送るは関係・会話継続・身体負担の共通選択だが、初期見込み/費用は作者設定。
記録は`negotiation_repair`、snapshotは`repair_learning`。明示setup falseで停止する。
通常生活の教示スケジュール、教示費用の身体への実消費、教示経験からの予測更新は未接続。
将来は本人の確認行動・共同注意・経験による予測へ置換。
[E40日目の局所比較](LW_Negotiation_Teaching_Local_20261205.md)を参照。

2026-12-05: 日末名称会議の加入時に限り、`configured_symbol_agreement_setup!`へ
`allow_member_join=true`を渡す。既定false、追加加入のみ対応。
名簿更新は仮設定で、旧提案を閉じるが過去の本人の語彙・合意は保持する。
加入者への知識コピー・自動同意は行わず、新規合意には新しい全員確認を必要とする。
記録は`members_joined`。将来は観測した加入表明からの更新へ置換する。
[停止原因・再開・検査](LW_Newcomer_Observation_30d_20261205.md#33日目の停止と修正)を参照。

2026-12-05: `scene.symbol_unseeded_actors=[]`を追加。新規加入者だけ暫定初期語彙を除外する。
`alphabet_language.jl`の初期化へ隔離し、日記の初期構成語にも同じ除外を適用する。
既得語彙の消去・取引強制・学習禁止は行わない。実験のconditions/preflightへ記録する。
将来は教示・共同注意で初期語彙を獲得する形へ置換する。
[30日継続の条件と検査](LW_Newcomer_Observation_30d_20261205.md)を参照。

2026-12-05: `negotiation_observation.jl`を通常の提示/応答/待機/加工約束へ接続。
`scene.negotiation_observation_learning=false`（既定）。既存の社会語彙機能が必要。
選んだ発話へ身振りを添える対応と、その動作の分類は暫定固定。観察者は自分で見聞きした
語と動作からのみ本人MBを更新する。語形・意図・在庫・取引成功の正解を注入しない。
注視機会は既存の認知稼働に制限し、強制注視・集合・同意は加えない。
記録は本人`negotiation_observation`と日別の交渉snapshot。
将来は本人の身振り選択と観測行動列の抽象化へ置換する。
[範囲・保存・局所条件](LW_Negotiation_Observation_Learning_20261205.md)。

2026-12-04: 拠点名と取引語彙の5日研修を局所追加。
局所版の`social_vocabulary_training.jl`は明示include、setupの既定OFFで検査した。
日程・共同注意・公開ジェスチャーから通信の意味分類への射影は暫定固定。
聞き手へ教官の語彙表や対象refを渡さず、各自の拠点経験/動作観測と語の共起を残す。
本人に拠点経験がない場合は教示保留。理解と受諾判断/所有権実行は別々に検査する。
本人の教示記録とsymbol memoryへ記録し、日程・意味射影を将来の目的/共同注意・
経験の抽象化へ置換する。[局所の条件・範囲](LW_Social_Vocabulary_Training_Local_20261204.md)。

同日後続：`social_vocabulary_runtime.jl`で通常LWへ接続。
`scene.social_vocabulary_training=false`（既定）、教育日数5、仮の拠点名「ひだまり」。
初5日の昼冒頭120秒に教材を8秒ずつ公開し、各人各教材1日2frameまで観測学習する。
近くで聞ける覚醒個体の注視scan/restは暫定固定。安全・身体・未決用事を優先し、
遠方への集合や全5日の認知停止は行わない。視認/聴取失敗なら語を注入しない。
通常呼びかけのbuy/sellを本人のrequest/offer語へ接続する対応も暫定固定で、
未知時に送り手の意味情報をfallbackしない。2026-12-05、交換・受諾・拒否・待機を
`negotiation_language.jl`から通常の提示/実行と加工約束へ接続した。拠点名の移動全般への接続は未実施。
動作→通信概念、公開された数量条件、相手のルーティングは暫定設定。本人の未知語を救済せず、
待機語で見積もり期限やHをリセットしない。記録は`incidental_items.negotiation_language`。
[条件・実行境界・局所検査](LW_Negotiation_Learned_Language_20261205.md)。
日別`social_vocabulary_training[actor]`、本人stateの教示/研修記録へ保存する。
教材・参加・発話機会は将来の本人の関心/共同注意/目的へ置換する。
[通常接続の条件と境界](LW_Social_Vocabulary_Runtime_20261204.md)。

2026-12-04: 通常の加工進捗の固定区分伝達を撤去した。
`camp_future_products` と `symbol_mb_language`（両方既定OFF）の接続時は、本人の
既知語・構成と相手の解釈だけを使う。自己実行結果の意味射影と質問機会は
`work_symbol_reports.jl` に残す暫定固定で、未知語fallbackはない。
将来は本人の自己認識・質問意図のMBへ置換する。
[記録・条件・検査](LW_Work_Progress_Learned_Language_20261204.md)。

2026-12-04: 日末の固定日記は `diary_write!` を通して、選んだ語とMBの関係を
共通の `written` 使用として睡眠保持へ渡す。日記既定OFF、日末一回・材料抜粋は従来の暫定固定。
表示/再保存/改訂/議事録は対象外。経験成否・H・報酬を更新せず、翌日の材料に自己再投入しない。
新しい加算係数はない。将来は本人の執筆目的から起動する。[境界・記録](LW_Diary_Lexical_Use_20261204.md)。

2026-12-03追記: 通常LWでも `scene.symbol_diary_combinations=false` と
`scene.symbol_diary_teacher_minutes=false` を明示ONにして接続可能。
行為・段階の四語と概念は一度だけ与える暫定初期知識で、本人の保持経験がある分類MBだけへ
構成を付ける。分類への射影も設定経路。初期支持は既存値を共用し、忘却後の再注入はしない。
[条件・記録先・撤去方針](LW_Diary_Combinations_Minutes_Runtime_20261203.md)。

2026-12-03: `symbol_teacher_minutes.jl` は会議後の観察者用議事録。enabled=falseが既定。
局所runner・保存記録の後処理に加え、上記フラグで通常日末にも接続する。
固定教室の公開結果を要約する設定経路で、本人の知識・H・合意へ書き戻さない。
将来の本人による記録・読解は別の認知経路とする。[記録・検査](LW_Teacher_Minutes_Local_20261203.md)。

2026-12-03: `symbol_combination_local.jl` は明示includeのみの局所教室（各入口enabled=false）。
教官APIも `allow_new_combinations=false` が既定。上記フラグOFFの通常会議は未変更。
初期の行為・段階MBと語彙・構成、公開教材と本人比較・指し返し機会は暫定固定。
教官はその既知構成から初めての語列を提案できるが、本人の解釈・比較・合意を強制しない。
未知語/構成は保留、解釈できた誤りは共通feedbackへ渡す。通常の意味獲得と共同注意へ
置換予定。[実装範囲・記録・検査](LW_New_Combination_Local_20261203.md)。

2026-12-02更新: `scene.symbol_starter_vocabulary=true`で、人と教官へ
名詞3語・修飾3語と六食品の構成関係・外見MB・食品参照を一度だけ与える。
加工ドングリは「かこう どんぐり」、焼き魚は「やき さかな」として構成する。
新規状態の既定OFF、本人MB言語が必要。
`configured_paths/symbol_starter_vocabulary.jl`に初期知識の近道として隔離。
実食・味・レシピ・需要・在庫は追加せず、通常の受信は本人MBで解釈する。
支持量2は暫定初期値で、観測2回ではない。日次再注入・固定語優先はなく、
通常学習・H・睡眠整理へ渡す。将来は初期教示での獲得へ置換する。
[語彙表・復元・検証](LW_Starter_Vocabulary_20261202.md)。

2026-12-02: `scene.symbol_word_profile` で新規命名の語形を差替え可能にした。
新規状態の既定はhiragana（1〜4拍）、englishは小文字英字の英語風造語（1〜4音節）。
語頭・母音・語尾の組合せは `symbol_word_forms_english.jl` に隔離した暫定固定で、
実際の英単語・発音・意味を提供しない。言語接続の既定OFFは維持する。
設定は本人記憶と教官に保持し、省略再設定では変更しない。切替時も既知語・MB・H・
未決試行・RNGを保持する。語彙の自動翻訳・改名は行わない。
全プロファイルの語を受け付けることと、その意味を知ることを分離する。
将来は音韻・表現選好の学習へ置換。[設定例・保存・検査](LW_Symbol_Word_Profiles_20261202.md)。

2026-12-02: `configured_paths/symbol_word_forms.jl` に呼び名の語形規則を隔離。
新規命名はひらがな1〜4拍、拗音は1拍、`ん`・`っ`は各1拍。長さの抽選と
発音可能な組合せは暫定固定であり、意味の学習や全員の名称合意とは別。
`alphabet_trade_language` / `symbol_mb_language` の既存接続時に適用し、
各フラグの既定OFFは維持。語形だけの旧生成モードは設けず、既存A〜Zは
呼び名として保持・使用できる。命名記録・日次語彙記録に生成結果を残す。
将来は聞いた音形からの音韻・長さの学習へ置換する。
[規則・変更範囲・検査](LW_Hiragana_Word_Forms_20261202.md)。

2026-12-02: 本人MBの呼び名を睡眠完了時に整理する。`symbol_unused_name_decay=true`
（本人MB記号ON時）が既定。実使用と候補計算を分離し、未使用関係だけを弱める。
整理周期・係数は暫定。教官会議では忘れた本人の公開再確認要求を観測してから
新提案へ進む役割を追加。教官からprivate記憶は参照しない。
[設定・保存・検査](LW_Unused_Name_Consolidation_20261202.md)。
2026-12-05: 未使用支持の保持率を0.8から0.95へ緩和。ON/OFF・睡眠周期・下限・
使用日の保持・語義の再学習条件は同じ。既に非活性の関係は自動復活させない。
[比較と適用範囲](LW_Slower_Lexical_Forgetting_20261205.md)。

2026-12-02: `symbol_consensus_meeting.jl` / `symbol_name_agreement.jl` は教官進行の名称合意。
`scene.symbol_consensus_meeting=false` が既定。2日目以降の開催、果実教材、集合、
確認役割、全員名簿、合意語のhome文脈優先は暫定固定。実物の視認/聴取と本人の
指し返しを通じて自分のMBへ記録し、全員確認の通知を聞くまで合意を保存しない。
未完了は翌日へ持越し、別名を保持。展示物は独立台帳の1個で初日材料を変更しない。
将来は共同注意と参加動機、関係文脈からの名称交渉へ置換する。
[仕様・記録先・検証](LW_Symbol_Consensus_Meeting_20261202.md)。

2026-12-02: `configured_paths/symbol_meeting.jl` は毎朝の記号共有会議を設定する。
`scene.symbol_meeting=false` が既定、ONには本人MB記号接続が必要。2日目からの時間枠、
集合、発言順、実物を示す/見る役割は暫定固定。参加・語義の一致・取引を学習成果として強制しない。
通常の歩行/持出し/提示tickを使い、睡眠・危険・身体要求・未決作業を優先する。
実物の視認と聴取から聞き手自身のMBへ結び付け、倉庫や他者辞書を公開しない。
状態はincidental_items内に保存、日次symbol_meetingへ診断出力。将来は目的と関係、
確認したい不一致からの会話機会へ置換する。[条件と検証](LW_Daily_Symbol_Meeting_20261202.md)。

2026-12-02: `configured_paths/symbol_mb_language.jl` を通常LWの任意接続へ追加。
`scene.symbol_mb_language=false` が既定、ONには既存一文字版/拠点呼びかけ/教官実演が必要。
物・見えた施設外見・加工動作・本人が観測できた加工関係を記号へ結び付ける。
教官の話題交代/共同注意roleと1対象2frameまでの教示は暫定固定。将来は実際の目的と
社会的注意からの指示・確認へ置換する。全地図・全履歴の自動命名ではない。
日常の要求/返答の役割文型は既存のまま、品目の発語/解釈を本人MB関係へ接続。
固定の成功/受諾は加えず、聞き手の未知語を共有食品表で補完しない。
本人のincidental_items内と教官state内に保存し、日次alphabet_language.symbol_mbへ診断出力。
[通常接続と10日試験](LW_Symbol_MB_Language_10d_20261202.md)。

2026-12-02: `configured_paths/symbol_mb_local.jl` は明示includeだけの局所fixture。
物・場所・行為・複合経験を題材に、話題順・発話機会・共同注意・実演系列を固定する。
食品以外も扱える本人MB参照の入口を検査する設定で、一般的な意味理解を保証しない。
通常LWは変更しない。記号/対象の関係評価は `learning/symbol_relations.jl`、
実験設定と観測活性の暫定変換はconfigured側へ隔離。
将来は本人の目的からの発話と、実観測による共同注意・経験形成へ置換する。
[検査・記録先・制約](LW_Symbol_MB_Local_20261202.md)。

2026-12-01: `scene.alphabet_trade_language=false` が既定。通常LWの呼びかけを
個体別に覚えたA–Zで表現・解釈する。`camp_trade_calls` と
`configured_processing_teaching` が必要。初日の実演中の命名・同一外見2観測までの
教示、既存の注視・要求/売却/返答の役割と数量/加工約束の文型は暫定固定。
`configured_paths/alphabet_language.jl` と `alphabet_camp_packets.jl` に隔離。
未知の文字を内部kindで補わず、表現できない要求は呼びかけ候補から外して保留へ渡す。
記録は個体のalphabet_languageと日別snapshot、checkpointで保持。
既存の通常直接取引・援助も残るため、記号経由の成立と全取引を区別する。
将来は通常の共同注意・自由な命名・会話からの更新・文型学習へ置換する。
[接続範囲と試験条件](LW_Alphabet_Language_30d_20261201.md)。

2026-12-01: `configured_paths/alphabet_trade_local.jl` は通常未接続・明示includeのみ（既定OFF）。
学習者B/Cが覚えた文字を逆引きし、要求・対価の返答・実物交換へ接続する局所試験。
役割ジェスチャー、対面注視、1会話の固定時刻/一対一数量、初期好み/物品配布は暫定設定。
判断は本人の語彙・可視物・私的評価から、既存差分効用と共通選択へ渡す。
記録はalphabet_trade_result.json。将来は通常の要求・会話機会・役割/数量の経験へ置換。
[接続範囲と仮置き](LW_Alphabet_Trade_Local_20261201.md)を参照。

2026-12-01: `configured_paths/alphabet_gesture_local.jl` は通常LW未接続・明示includeのみ（既定OFF）。
point/show/?の役割、確認の便益・費用、文字を私的に生成する初期規則を暫定固定として隔離。
局所fixtureの静止・注視・交互の話題・1機会最大1修復も、学習で生じた行動ではない。
聞き手へは可視物の特徴と届いた文字だけを渡す。記録はalphabet_gesture_result.json。
将来は目的・関係MB・会話経験による発話生成/確認見込みへ置換。
[範囲・結果・解除方法](LW_Alphabet_Gesture_Local_20261201.md)を参照。

2026-11-30追加: 同じ研修設定に「自分で試して結果確認」の親目的を追加。
目的開始と強度は暫定固定、選択は製品価値・親適合・身体評価を合成する。
見送りは保留で通常生活へ譲り、日末未達を成功にしない。
係数・保存・置換方針は[親目的と保留](LW_Teaching_Parent_And_Hold_20261130.md)。

2026-11-29追加: 初日加工実演は `configured_processing_teaching=false`（既定）。
独立教官ロボット、注視、教材、完成品を作る課題を設定経路へ隔離し、
材料の変化は観測MB、本人の実習/見送りは専用BasicLoopで扱う。
通常加工・実食へ接続する範囲と今後の置換は[初日加工研修](LW_First_Day_Processing_Teaching_20261129.md)を参照。
同日の後続改訂で実演→試食→実習へ変更し、教官の香りを通常観測へ接続。
試食品は外部教材として各1個を収支に記録する。固定便益1は実食に基づく評価へ置換。
条件・制約は[香り・試食版](LW_Teacher_Aroma_Taste_Practice_20261129.md)を参照。

2026-11-29：個体の判断は合成勾配を基本とし、それを迂回する固定判断・専用の決め打ち関数は
仮置きとする方針を[共通実装方針](RDL_Common_Relational_Policy.md)へ明記した。
現在の接続・未隔離箇所は[合成勾配の全体監査](LW_Composite_Gradient_Audit_20261129.md)を参照。
以下には過去の設定も含む。フラグが入力にあること、ファイルが残ること、通常実行で有効なことは別である。

2026-11-26更新: 固定の拠点休息報酬は通常LWから撤去済み。
過去の記述・単体検査は歴史的実装を指す。現在の適用範囲は[撤去記録](LW_Retired_Rest_Inertia_20261126.md)を参照。

### 四軒村で手の届くドングリの取得（局所・暫定固定）

[`configured_near_food`](../../src/lw/configured_paths/routine_actions.jl) は `configured_routine_actions`（既定有効）の一部。帰還中を除き、選んだ食料が観測上1.25 LW以内なら、その場で取得動作に移る。手を伸ばす見込みを個体自身で評価できるまで、最後の動作を固定する。

四軒村の [`-AcornReach`](../../godot/four-houses/README.md#acorn-reach)（既定無効）の `fruit` 条件では、幹と落ちた実の位置のずれを避けるため、実の画素から得た方向・距離を使う。世界は実の位置、在庫、遮蔽を検査する。取得試行は `fruit.json` の `acorn.actors.<個体>.pickup_log` に時刻・観測距離・規則・結果を残す。規則が `near_food_work` の試行だけが固定の発動であり、学習成果に数えない。対照の `shift` は従来の判定。

### 四軒村で採取を目的にした場合の対照（検査専用）

[`-AcornApproach`](../../godot/four-houses/README.md#acorn-approach) の `natural` は親目的に介入しない。Dは354秒目に帰還を選んでおり、接近そのものの検査には [`configured_acorn_goal!`](../../src/lw/configured_paths/acorn_lesson.jl) を使う。`goal` と `follow` のみ、探索時間帯で上位の行動がない場合に、その時に見えた実の観測番号を保持して帰還から食料の判断に切り替える。見失い、取得試行、別行動の介入で終了。動作や経路は指定しない。両条件で `decisions[].probe` に実際の介入を記録。これらの対照を自発的な目的変更として数えない。

[`-AcornDetour`](../../godot/four-houses/README.md#acorn-detour) は両条件とも親目的の介入を無効にする。比較側では帰還の子として視認した実への寄り道を評価する。既存の `configured_routine_actions` が有効な場合に限り、[手の届く範囲での取得](../../src/lw/configured_paths/routine_actions.jl)を子の候補にも使う。1.25 LW以内でも直帰との比較に負ければ拾わない。見失った実の推定位置だけでは拾えない。記録は `detour_offers`、`detour_steps`、`detour_results`、`pickup_log`。通常LWの帰還には接続しない。

[`-FoodDetour`](../../godot/four-houses/README.md#food-detour) は四軒村の局所比較専用で、既定は無効。上記の寄り道を木苺・果実・貝の視認にも適用する。既存の `near_food_work` は手が届く候補に取得動作を提示する。帰還中にそれを実行するかは直帰・他の寄り道との比較で決める。幹だけ、未観測の在庫、釣り場からは取得を起動しない。手の届く範囲で身体の通過幅を再要求せず、実際の距離・遮蔽・残量は実行側が検査する。教官の実演・実習と自宅の固定条件は比較間で共通。

<a id="fixed-decision"></a>
## 固定行動を追加・有効化するときの必須ルール（2026-11-03）

**固定を入れずに目的を達成できるか、先に確かめる。** 新設時も既存の判断を変更するときも、固定を外すと成立しない条件を具体的に挙げる。
本人の観測、要求、関係MB、見込みと実績の差から選択・継続・再考できるなら、共通処理を使う。期待する行動回数に合わせるための固定は加えない。
たとえば、費用を抑えるために一定間隔で状況を確認しても、確認のたびに親目的を再抽選する必要があるかは別に検討する。
[Dの往復例](LW_Performance_Investigation_Lessons_20261104.md#fixed-intervention)のように、選択肢が確率的でも再選択の時機が行動を拘束することがある。

必要性が残る場合は介入する条件と範囲を最小限にする。追加・変更・有効化の手順は次のとおり。

1. 実装・実験前に、何を固定し、何を観測するために必要か、共通の判断だけでは何が足りないかをユーザーへ説明する。
2. 行動の決め打ち、目的切替、優先例外、強制待機などの処理は
   `src/lw/configured_paths/`へ置き、`configured_`接頭辞で識別する。
   呼出し側は接続に留め、固定判断をlearningや通常の選択処理へ隠さない。
3. 適用条件、上書き・重み付け等の介入内容、ON/OFF方法、既定値、
   設定・発動の記録先、撤去またはMBへの置換方針を対応文書へ記載する。
   実装箇所にも「暫定固定」と記し、目的・設定名・既定値・適用条件・省略した判断や直接参照した状態・記録先・置換予定をコメントする。
4. 実行前の条件一覧と保存条件に、有効な固定設定を掲載する。
   発動したことを追跡できる記録を残し、設定下の結果として評価する。
5. 固定設定で成立した行動を、自律学習・埋め込みMB・共通機構の成果と混同しない。
   汎用性は固定設定を外した場合や別の行動への適用で改めて検証する。
6. 最終回答でも、固定した判断、必要な理由、適用範囲、既定の有効/無効、撤去・置換の見通しを報告する。
   実験した場合は、その設定が有効だったか、実際に発動したか、結果への影響を確認できたかを分ける。記録がない場合は未確認とする。

宣言は説明の義務であり、既に許可された作業への追加承認手続きではない。
世界側の衝突・資源保存・所有権や実験停止条件は、個体の固定行動と区別する。
実験用の地形・初期値は実験設定として分離し、すべてを行動関数へ移す必要はない。
既存実装には未分離箇所が残るため、今回の明記を全コードの対応完了宣言にしない。
未分離箇所に手を入れる際は、所在と役割を明記し、隔離を進める。

## 兎の授乳帰巣・幼体待機（2026-11-06）

`wildlife_reproduction.jl` の `configured_rabbit_nursing!`。
`scene.wildlife.reproduction=true` のときのみ有効（既定false）。幼体は離乳まで移動・採食せず、
母親は未授乳の仔の出生位置へ既存SEARCH移動で戻る。逃走・警戒と母体の栄養維持を優先する。
出生位置の直接保持、固定離乳日齢、日ごとの授乳時機は暫定設定で、MB学習ではない。
`wildlife.reproduction` 要約に出生・授乳回数・帰巣tick、各個体に親・生まれたtickを記録する。
将来は巣・子の認識と要求による共通の目的選択へ置換する。
季節・妊娠・乳変換など世界身体の定数は `RABBIT_LIFE`、計算の安全停止はそれらと区別する。

## 旧交換評価の互換隔離（2026-11-02）

`src/lw/configured_paths/legacy_trade_evaluation.jl`に、関係モデル無効時の旧Bool成否評価と、公開在庫観測がない旧実験の固定在庫仮定を隔離した。挙動は保存し、旧チェックポイント・比較実験を壊さない。現行の関係モデル有効時は`resolve_prediction!`で凍結した複合評価と実績を比較する。固定在庫仮定は公開在庫観測がない入力では今も使用されるため、撤去済みとは扱わない。

廃止した「不足がなければ交換禁止」「物の価値だけで成否を評価」は現役CIの期待値に戻さない。旧`necessity_checks.jl`は過去の呼出し用互換入口に限り、CIは`compound_trade_checks.jl`を直接実行する。過去の仕様はGit履歴で追跡できる。現行の味・必要量・援助係数などの初期値、日次開始上限、世界側の所有権・資源収支検査は別であり、今回削除しない。

2026-11-02：LWの自発的取引開始に、個体ごとに世界内1日1回の暫定上限を導入。食料専用・物を含む取引で共通の開始枠を使用する。世界が新規提案を受理した時点で消費し、その後拒否・期限切れでも戻さない。実行不能な提案は開始と数えない。承諾・拒否・逆提案は開始枠を使わず、枠使用済みでも応答可能。A→BとB→Aは各自の枠で開始できる。保存された個体のsocial状態内のtrade_daily_startで当日・使用数・累計を保持し、再開しても当日枠を復活させない。専用の設定行動シナリオはこの自発候補の制限とは別。交渉時間・注意の費用を導入するまでの設定経路であり、MBから自然発生した制限とは扱わない。

2026-10-25。GameAIにおける設計上の用語。ここでの「経路」は移動経路だけでなく、目的や行動を選ぶ判断の接続を含む。

| 区分 | 意味 | 将来の扱い |
| --- | --- | --- |
| 設定経路 | テストを成立させ、機構を切り分けて検証するため、外から便宜的に与えた固定の行動・選択処理 | 仮設。最終的には撤去し、これに依存せず動作することを目指す |
| 埋め込みMB | モデルの初期構造として持たせるMB | 設定経路とは別区分。テスト用固定処理をこの名前で恒久化しない |
| 学習経路 | 経験によって形成される判断・行動の接続 | 形成・評価・更新の対象 |

**設定経路は「埋め込みMBの別名」ではない。単に設定経路を学習可能にすれば完成、という位置づけでもない。** 将来はMB間の圧・選択・経験によって必要な振る舞いが生じ、テスト用の固定処理を外せる構造を目指す。

## 現在の具体例

### 日次の採取・帰還計画（2026-11-03）

[当日の親計画](LW_Daily_Provision_Plan.md)の「食料・拠点・一日」は、計画機構を
切り分けて検証する**局所観測用の固定設定**である。初期の選好・終了後の滞在・
見積もり初期値・再評価間隔も実験設定として明示する。
固定設定の下での成功を、目的の自律形成や他行動への汎用性の証明にしない。
経験からの段階構成、見積もり、親の費用保持、Hによる再検討、結果学習を
共通化の対象とし、加工・取引・援助などに日次帰還ルールを持ち込まない。
現行コードの完全な分離は未完了であり、learning側にある固定値も棚卸し対象とする。

[身体維持の上位目的処理](LW_Body_Parent_Purpose.md)では、身体維持を上位に置く階層の設計と、「空腹判定ならfoodへ」「reserveが80を超えたら保留していた帰還へ」という直書きの切り替えを分けて扱う。

後者、およびそのための定時休息・待機の解除は、現段階では**設定経路**である。parent名の接続や状態辞書を持つだけで、埋め込みMBや学習済みの上位選択が成立したとはみなさない。身体維持を上位に置く設計方針自体の撤去を意味するものではない。

既存の固定行動処理も、この区分で棚卸しする。ただし物理法則、身体の実行可能性制約、観測の仕様、テストの停止条件まで一律に「撤去する設定経路」とは扱わない。個別の役割を確認して区別する。全実装の分類・置換はまだ完了していない。

## 実験結果の扱い

設定経路を有効にして成立した行動は、その設定の下での結果として記録する。自律的な学習や埋め込みMBの効果として報告しない。有効/無効を明示し、撤去後に目的の切り替え・身体維持が成立するかを別途検証する。

この文書は区分と撤去方針を明記するもので、現時点で設定経路を削除する指示ではない。

## コード上の配置

設定経路は [src/lw/configured_paths](../../src/lw/configured_paths/README.md) に分離し、関数名は configured_ 接頭辞で明示する。身体維持の固定切り替えと優先例外を移設済み。既存の全固定処理の棚卸しは未完了。外部オプション・結果形式は互換性のため維持する。

2026-11-04：現行LWの直接行動分岐を再調査し、定時帰還・夜間/応答待機・近距離採取・旧非MB移動などを追加隔離。範囲、残る設定定数、検証は [固定設定の棚卸し](LW_Configured_Policy_Audit.md) に記載。

## 授乳帰巣の簡易ポテンシャル（2026-11-06）

繁殖ONの授乳帰巣のみ、`configured_rabbit_potential`を使用する。巣セルへの引力と、
岩の身体表面距離1.2未満の反発を合成する。前進成分が弱い／衝突する場合だけ横方向候補を試す。
同点の左右順は個体ID偶奇で固定。世界側の衝突判定・速度・消費は維持する。
`advance!(...; nursing_potential=false)`で旧方式、既定true（繁殖OFFでは作用なし）。
既存の巣位置直接保持と近傍幾何参照は暫定固定で、MB認知・学習の成果ではない。
将来は観測と巣MBへ置換する。全障害物への安い距離フィルタは残り、空間索引は未導入。
川・世界端は最終衝突判定と局所方向候補だけで扱う。凹地形からの脱出保証はない。
設定と発動対象は実験conditions、ON/OFFは比較result、帰巣tickは既存繁殖要約へ記録する。
授乳不足をその日の完了扱いにする既知の問題は、移動効果を分離するため未変更。


## 2026-11-08 兎の任意渡河（暫定固定）

地域的な草不足から移動できる候補としてRabbitSwimmingPolicyを追加。通常OFF。既存RabbitApproachPolicyを包み、探索中・岸から6以内で64tickごと（個体ずらし）に検討する。空腹と局所Hで確率上昇、近傍の観測草量で低下。対岸の草量は参照しない。
川形状・着岸点の世界実状態参照は暫定固定。陸上速度0.2/水中0.1、消費0.012/0.036（各tick）。費用予測×1.5＋余力5を満たす場合のみ候補化。岸で授乳・逃避上書きがあれば中断、水中は着岸まで継続。障害物・境界は貫通せず、巣穴幼体は泳がない。流速・溺死・体温は未実装。将来は岸の観測・身体MBへ置換。
実装はsrc/lw/configured_paths/rabbit_swimming.jl。crossing_longrun.jl第9引数rabbit_swimming=trueで有効化。conditions.jsonに条件、日別にselected/arrived/swim_ticks/interrupted累計、個体記録に選択・到着を保存。途中の目的地・乱数をチェックポイントで継承。水中に取り残すためON保存状態からOFFへの切替は拒否。


## 2026-11-08 暦による兎の繁殖停止を既定OFF
`RABBIT_BREEDING_SEASON.enabled=false`をconfigured_paths/wildlife_reproduction.jlに追加。新規妊娠を止めていたmod(day,365)<240をconfigured_rabbit_breeding_openへ隔離し、通常は通年許可。過去条件の再現にはenabled=true、日次処理の検査・呼出しではrabbit_daily!(...;seasonal_breeding=true)を使用可能。旧year_days/season_daysは再現用に保持。成熟150日、雌雄の遭遇、エネルギー70、妊娠・回復・受容周期など他の条件は維持。暦の直接参照は暫定固定で、将来は環境・身体条件へ置換。スナップショットとcrossing_longrunのconditionsにbreeding_seasonを記録。旧凍結ソース・既存結果は変更しない。変更後の長期実験は未実施。

## 捕食者の流入・流出（2026-11-09）

`predator_population_exchange.jl`は個体の学習ではなく、暫定の世界境界条件。
長期ランナー第15引数ratioで生存兎100匹ごとに捕食者1体へ日次調整する（既定fixedで無効）。
世界の総個体数を直接参照し、未学習個体の境界出現と余剰個体の場外退去を瞬時に行う。
場外の歩行・生態は未実装。流出を死亡にせず、履歴・捕獲累計・IDを保って活動を停止。
将来は外部個体群と局所の狩り収支による移住へ置換。
設定と結果はconditions/daily/resultのpopulation欄とmigration_eventsへ保存する。
詳細と短期試験は `experiments/lw_wildlife/predator_population_exchange.md`。

同日更新：出入りの反復を避けるため、流入100kに対し退場N<=100k-50へ変更。
1体目は100で流入・50以下で退場、2体目は200で流入・150以下で退場。
中間帯では現在の在場数を保つ。世界側の固定条件である点と、日次確認は変えない。

追加間隔を短縮：初回流入100匹は維持し、以後50匹ごとに追加する。
2体目は150匹で流入・100匹以下で退場、3体目は200匹で流入・150匹以下で退場。
負荷抑制を狙った暫定世界条件であり、個体の判断や実測済みの高速化ではない。

## 捕食者の川を高コスト地形へ（2026-11-10）

`predator_terrain.jl`へ速度0.12・移動消費4倍を隔離。世界地形と身体の暫定条件で、
川へ向かう行動や水中での継続を強制しない。通常移動の6方向（後方含む）で通行を試す。
crossing_longrunのcrossing=trueで有効、falseでは従来の水通行禁止。
新方式ONでは渡河専用候補を生成せず、旧保存の渡河試行も通常の期限再検討へ戻す。
水を理由とする獲物除外を外し、局所候補の移動/予測/衝突で水の速度と費用を扱う。
旧渡河関数は過去比較用に保持。人や兎の水地形モデルは今回変更していない。
将来は種別身体能力を持つ共通地形コストへ統合。状態認識自体は正確な世界参照の近道。
水中休息・損傷・溺死・水流などは新たに設けていない。

## 2026-11-10 簡易猛禽
`raptor_trial.jl`の`RAPTOR_TRIAL`に隔離。crossing_longrun第17引数raptor=true（既定false）。
1羽、日初に兎150以上で出現、100以下で退場。木→観察→飛行→確率捕獲→現地食事→木で休息。
世界個体数・木一覧参照、飛行、固定食事/休息/退避は暫定設定でありMB学習ではない。
設定値・単位・観測近似・未接続の食べ残し・置換方針・記録は
[猛禽実験仕様](../../experiments/lw_wildlife/raptor_trial.md)に記載。

猛禽のswitch_after_miss（既定true）は失敗直後の同じ獲物再選択を防ぐ暫定固定。configured_raptor_failed_target/scanに隔離。falseで従来、成功/再入場で解除。記録は既存target/miss/capture、条件はraptor_ruleに保存。別の幼体間の往復は許容。

猛禽の飛行高度の代替としてrabbit_notice_range=3で兎の新規観測を近距離に制限。狩り飛行時のみ。地上摂食時と既存危険記憶は維持。Infで追加制限を無効化。将来は高度・見かけサイズへ置換。

## 弱い匂いを含む不成果抑制（2026-11-12）
捕食者のcautious匂い操舵＋mindで既定ON。区画ごと120tick不成果で600tick除外。scent_all_strengths=0で旧方式。捕獲時のみ直近区画の記録を解除する暫定固定判断。保存先と将来の置換方針・局所比較は [専用記録](Predator_Scent_Failure_20261112.md) を参照。

## 猛禽50体刻みの調整（2026-11-12）
動物長期ランナーecology_scat360の既定は地上捕食栄養1.0、猛禽0.5。
猛禽ratio50は兎150/200/250体で1/2/3羽、100/150/200体以下で対応スロットが退場する。
日次・世界総数を直接参照する調整用の暫定固定。MBによる移住判断ではない。
raptor_trial.jlのRAPTOR_POPULATION.step=50に隔離。crossing_longrun第24引数ratio50で有効、
未指定singleは旧1羽方式。猛禽自体は第17引数falseでOFF（保存個体の破棄は禁止）。
各羽は独立RNGと身体を持つ。安定スロット順で処理し、捕獲済みの兎は再捕獲できない。
場外は既存の再入場時身体リセットを維持。退場済みスロットと捕獲履歴は保持する。
日別raptorは合計present/capturesとbirds配列、チェックポイントは各羽の状態/RNGを保持。
旧1羽保存はratio50への復元時に1要素へ変換、群れ保存をsingleとして捨てる復元は拒否。
将来は外部個体群・観測による移住へ置換する。長期バランスは未評価。
専用検査: experiments/lw_wildlife/raptor_population_checks.jl（7項目PASS）。
通常ecology_scat360でも既定栄養1.0・ratio50の1日試験が正常完了（verified=true）。

### 呼びかけ識別の局所注視・接近
`call_inspection_probe.jl` の configured_call_inspection_choice / move! は実験専用、通常未接続。
曖昧ならρを上げ、その後観測方角へ接近する暫定固定。身体消費を省略した位置更新を含む。
設定・停止条件・将来の共通判断への置換・結果は [局所試験](../../experiments/simple_language/APPEARANCE.md) を参照。

### 人物確認候補の局所アダプター
identity_confirmation_probe.jlのconfigured_confirm_candidates/orbit!は実験専用。
名前呼び・回り込みの固定費用と再試行抑制を用いる。通常OFF、明示includeで有効。
相手の反応は合成fixture、通常の応答や移動への接続ではない。
設定・観測の制限・置換予定は[外見局所実験](../../experiments/simple_language/APPEARANCE.md)参照。
## 成果報告を聞いた第三者からの取引（局所、2026-12-01）

`configured_paths/social_report_local.jl` の `configured_report_*`。
通常LWはincludeせず既定OFF、`report_trade_checks.jl`からのみ実験する。
暫定固定は報告/要求の語句役割、直近獲得経験の報告機会、初期の接触・味・語句・人物教示、
静止覚醒と報告者の聞き返しへの注意、交渉8操作までの診断。
関心と取引は共通選択・合成勾配を使うが、自律的に雑談習慣や文法を学んだとは扱わない。
相手の私有在庫を読むショートカットはなく、報告は伝聞、数量は未観測として残す。
記録は`report_trade_result.json`。将来は通常の経験想起・発話機会・聴覚注意へ置換。
条件・結果：[局所実験](LW_Social_Report_Trade_Local_20261201.md)。

# 追加：有限備蓄の取引生活実験

`configured_paths/trade_living.jl` の `configured_trade_living_wait`。
`scene.configured_trade_living` は既定false。既存の食事・加工・社会判断後、
未選択なら探索の代わりに待機する暫定固定。状態の正解参照なし。
`method/configured_rule=trade_living_wait` に記録し、将来は生活計画MBへ置換する。
条件は `experiments/trade_living/README.md`。通常実行へ自動適用しない。

## 人物認識の診断接続（2026-11-15）
`scene.peer_identity_roster`未指定はOFF。configured_peer_identity_memoryで全員の名前・外見を
既知として独立した本人記憶を設定する暫定固定。世界参照は初期教示のショートカット。
将来は名前教示と出会いの経験へ置換。記録はrelation.identity_observation。
行動・配送は既存方式のまま。実験範囲はexperiments/trade_living/IDENTITY.md。

## 名前呼びかけと振り向き（2026-11-15）
`configured_paths/identity_call.jl`。configured_identity_calls既定false。
trade_livingの未選択時に、曖昧な外見候補の既知名を呼ぶ／自分への呼びかけにscanで応答。
暫定固定、名前ごと1日1回。関係MBの学習で選んだ行動ではない。
記録relation.identity_observation.calls、将来は共通MBの確認行動候補へ置換。
身体処理は通常scan。旧援助要求の休息解除は変えない。詳細はtrade_living/IDENTITY.md。

## 個人倉庫への自動供給（2026-11-15）
`configured_paths/personal_food_supply.jl`。scene.personal_food_supply未指定ならOFF。
世界側の暫定固定。日初に所有者別の種類/数量を倉庫に追加しreplenishmentsへ記録。
品質/期限/資源収支を更新し、台帳で同日重複を防止。個体の判断を上書きしない。
将来は生産・配送などの世界過程へ置換。条件はexperiments/trade_living/SUPPLY.md。

## 三食品の実食研修（2026-11-15）
configured_paths/tasting_training.jl、configured_tasting_training既定false。
最初の3日を果実/加工ドングリ/塩焼き魚の実食に割り当て、実食後は翌日まで固定待機。
名前・レシピ既知と同様の初期教示用。味値は通常の身体・摂食によって記憶される。
3日後の全員の実食記録検査が失敗すれば停止。成功時に通常供給生活へ移る。
記録mb_map.tasting_trainingと既存food_taste_experiences。将来は自発的な試食へ置換。

## 齟齬から要請する名称会議（局所、2026-12-02）

`configured_paths/symbol_repair_local.jl` / `symbol_requested_meeting.jl`。
通常LWにはincludeせず既定OFF。局所で各stateを明示有効化する。
暫定固定は保留/相手確認/教官要請という役割、初期見込みと費用、
会議参加者・共同注意・教示と指し返し・告知の実行機会。
教官は公開要請と自分の感覚情報だけを使い、参加者の私有MBは参照しない。
意味の学習・方法選択は既存MBと共通選択を使用し、合意のためのH初期化はしない。
記録は本人stateのsymbol_repair / symbol_requested_meeting / symbol_mb_language。
将来は通常の交流目的と学習された教示行動へ置換。通常日次会議の条件は変更していない。
条件と検査：[要請型名称会議](LW_Requested_Name_Meeting_Local_20261202.md)。

同日後続：`symbol_requested_runtime.jl` と `scene.symbol_requested_meeting`（既定false）で通常LWへ接続。
固定日次の `symbol_meeting` / `symbol_consensus_meeting` と併用不可。
実手持ちを示す機会、教官の位置への集合、参加・展示・指し返し・告知は暫定固定。
本人の名前/外見/参加可能な近隣相手の組合せごとの提示で、日次リセットはしない。
通常の身体要求・作業・睡眠を優先し、参加不能・教材なしでは中断して試行を閉じる。
新しい意味を相手の私有在庫や分類値から補完せず、通常語句解釈の一回の判断を修復記録にも使う。
告知を聞いた本人の合意だけをhome文脈の呼び名へ接続する。既存の別名とHは保持。
通常の集計へ会議・本人修復snapshotを追加し、既存チェックポイントに保存する。
相手だけで修復する行動、学習された参加動機、長期の記録圧縮は未接続。
条件：[通常10日試験](LW_Requested_Name_Meeting_Run_20261202.md)。
