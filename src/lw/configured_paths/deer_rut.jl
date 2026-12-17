# 暫定固定。鹿の局所試験だけで、個別の発情開始秒と雄の繁殖欲求を外から指定。
# step! の rut=nothing が既定。将来は季節、成熟、身体収支から更新する。
# 発情に伴う匂いの相対値のみ。通常の体臭は含めない。行動の強制はしない。
# 1 LW日ずつ2日前、前日、当日。翌日中に線形減衰。測定値ではない。
const DEER_RUT_PHASE=(early=.2,eve=.5,peak=1.,fade_days=1)
function configured_deer_emission(tick,start_tick)
    rule=DEER_RUT_PHASE
    offset=(tick-start_tick)/ISLAND_YEAR.seconds
    offset< -2 && return 0.
    offset< -1 && return rule.early
    offset<0 && return rule.eve
    offset<1 && return rule.peak
    rule.peak*max(0.,1-(offset-1)/rule.fade_days)
end

# 雌は ID => 開始tick、雄は ID => 欲求（0〜1）。未指定の鹿には作用しない。
# 出力先は outputs/deer-rut/results.json。時刻・役割は世界側だけが参照する。
function configured_deer_rut(herd;does=(),stags=(),bearings=true,temporal=true)
    n=length(herd.alive)
    starts=Union{Nothing,Int}[nothing for _ in 1:n]
    drives=zeros(n)
    assigned=falses(n)
    for (id,start) in does
        id isa Integer && 1<=id<=n && !assigned[id] && start isa Integer || throw(ArgumentError("invalid doe or onset"))
        assigned[id]=true
        starts[id]=start
    end
    for (id,drive) in stags
        id isa Integer && 1<=id<=n && !assigned[id] && drive isa Real && 0<=drive<=1 || throw(ArgumentError("invalid stag or drive"))
        assigned[id]=true
        drives[id]=drive
    end
    # bearings=false は局所比較用。強度による歩行意欲だけを残す。
    # temporal=false は従来の空間勾配のみ。方角を使わない場合も時間比較なし。
    RutScent(starts,drives,RutMarks(),[RutNose() for _ in 1:n],bearings,temporal && bearings)
end

# 暫定固定。鹿の局所比較で、指定した雌の外見を姿勢が読める距離で識別できるとする。
# 通常は step! の encounters=nothing で無効。将来は観測特徴からの照合に置き換える。
# 雄に渡すのは詳細視認の有無だけ。発情時刻、雌の位置、個体番号は記憶に渡さない。
# recall=false は学習のみ、cool_visits=false は再訪による減衰を切る比較用。
# search_H=true は地点ごとの見込み差を使う局所試験。既定は前回の再訪のみ。
# fade_expansion=false は外向き勾配を持続させる比較。地点Hはどちらも保持。
# 出力は outputs/deer-rut-visit/results.json と outputs/deer-rut-visit-h/results.json。
function configured_deer_encounters(rut;recall=true,cool_visits=true,search_H=false,fade_expansion=true)
    does=BitVector(start!==nothing for start in rut.starts)
    DeerEncounters(does,rut.drives,[EncounterHistory() for _ in rut.drives],recall,cool_visits,
        search_H,fade_expansion)
end

# 暫定固定。季節島の複数年試験だけで年初に発情開始予定を更新する。通常は呼ばない。
# 秋の中心日を年1回の基準にし、指定した雌以外は翌年末より先に置く。
# 視認できる性別、雄の欲求、痕跡、記憶はリセットしない。将来は身体と季節から更新。
# 年ごとの記録は outputs/deer-rut-years*/days.jsonl。移動や合流は強制しない。
function configured_deer_island_rut!(rut,source,elapsed_days)
    year=ISLAND_YEAR
    elapsed_days>=0 && iszero(elapsed_days%year.days) || throw(ArgumentError("annual onset needs year boundary"))
    rut.starts[source]===nothing && throw(ArgumentError("emitter must be a doe"))
    for i in eachindex(rut.starts)
        rut.starts[i]===nothing && continue
        offset=i==source ? year.midpoints[3]-1 : 2year.days
        rut.starts[i]=(elapsed_days+offset)*year.seconds
    end
    rut
end

# 暫定固定。複数群の局所試験だけで秋の中心を挟んで1日1頭ずつ発情のピークを置く。
# 個体順は年ごとに試験専用乱数で分散。移動乱数・群れ番号・観測には触れない。
# 通常は呼ばない。将来は個体の身体と季節に接続する。出力は patrol*/calendar.json。
function configured_deer_staggered_rut!(rut,elapsed_days,calendar_rng;window=nothing)
    year=ISLAND_YEAR
    elapsed_days>=0 && iszero(elapsed_days%year.days) || throw(ArgumentError("need year boundary"))
    window===nothing || (window isa Int && window>0) || throw(ArgumentError("need a positive window in days"))
    order=shuffle!(calendar_rng,findall(!isnothing,rut.starts))
    # Only the growing population shares peak days when the window fills.
    span=window===nothing ? length(order) : min(length(order),window)
    first_day=year.midpoints[3]-span÷2
    for (slot,id) in enumerate(order)
        rut.starts[id]=(elapsed_days+first_day-1+mod(slot-1,span))*year.seconds
    end
    order
end

# 暫定固定。繁殖試験のみ。初期33頭の試験と同じ秋30日以内、成熟雄の欲求1。
# 生まれた子の雌識別・雄側の関心は成熟時から。通常の step! には追加しない。
# 将来は身体と季節の勾配へ。記録は outputs/deer-breeding*/events.jsonl。
const DEER_BREEDING_CALENDAR=(window_days=30,stag_drive=1.)
function configured_deer_breeding_window()
    span=DEER_BREEDING_CALENDAR.window_days
    first_day=ISLAND_YEAR.midpoints[3]-span÷2
    first_day:(first_day+span-1)
end

# 暫定固定。長期試験の --seasonal-drive だけで秋の繁殖暦を歩行の加点・方向に適用。
# 既定は通年。観測・記憶・地点Hの更新後に切り替え、日別の有効状態を days.jsonl に残す。
# 将来は季節・身体から欲求を更新する。elapsed は前日末までの通算日数。
configured_deer_stag_drive_active(elapsed;seasonal=false)=
    !seasonal || 1+mod(elapsed,ISLAND_YEAR.days) in configured_deer_breeding_window()

function configured_deer_breeding_year!(run,elapsed)
    cfg=DEER_BREEDING_CALENDAR
    herd=run.trial.island_run.herd
    first_peak=elapsed+first(configured_deer_breeding_window())
    for (i,animal) in pairs(run.life)
        # Schedule an immature doe only if mature before the earliest peak.
        eligible=herd.alive[i] && animal.female && deer_mature(animal,first_peak-1)
        run.rut.starts[i]=eligible ? 0 : nothing
    end
    configured_deer_staggered_rut!(run.rut,elapsed,run.calendar_rng;window=cfg.window_days)
end
function configured_deer_adult!(run,i)
    female=run.life[i].female
    run.encounters.does[i]=female
    run.rut.drives[i]=female ? 0. : DEER_BREEDING_CALENDAR.stag_drive
end
