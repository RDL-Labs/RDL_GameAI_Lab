# 暫定固定: scene.configured_processing_teaching=false（既定）の加工実演設備。
# 教官の順序・開始指示・外部動力は作者の研修設定で、自律判断や人体労働ではない。
# 通常IDS/身体/食品台帳には加えず、private worldの第1slotで実材料を実加工する。
# 世界側の設備能力・進捗・在庫はこの設定stateに留め、本人へ渡すのは通常の
# 視野・遮蔽・照度・近接条件を通った1品の外見packetだけ。教官をnpc_a等に
# 見せかけず、公開参照はteacher_robot。snapshotは観察者向けの監査出力。
# scene.food_aroma=trueの場合だけ、通常食品と共通の匂い発生/保持/残香を使う。
# 匂いの特徴は知覚であり、加工の理解・味経験・可食性を直接教えない。
# 将来は教官への要求、教材の通常受渡し、教える側の目的・身体へ置換する。
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
const PROCESSING_TEACHER_STATION_RULES=(
    kinds=(RDLBody.RAW_ACORN,RDLBody.FISH_FOOD),
    display_ticks=2, # 前後の材料/製品を最低2回の1秒frameで提示する暫定値。
    tick_us=1_000_000)

function configured_processing_teacher_station(spec,facilities,position;day_us,actor="teacher_robot")
    day_us isa Integer && !(day_us isa Bool) && day_us>0 || error("teacher station day duration")
    actor isa AbstractString && !isempty(actor) && !(actor in IDS) || error("teacher station public actor")
    length(position)==2 && all(isfinite,position) || error("teacher station position")
    aroma_enabled=get(spec,:food_aroma,false)
    aroma_enabled isa Bool || error("teacher station food_aroma must be Bool")
    station_position=(Float64(position[1]),Float64(position[2]))
    station_facilities=deepcopy(facilities)
    all(kind->food_facility_for(station_facilities,station_position,kind)!==nothing,
        PROCESSING_TEACHER_STATION_RULES.kinds) || error("teacher station requires both processing facilities")
    station_world=world(true);internal_actor=first(IDS)
    for station_actor in IDS
        station_world.inventory[station_actor]=0
        station_world.positions[station_actor]=station_position
    end
    station_world.inventory[internal_actor]=length(PROCESSING_TEACHER_STATION_RULES.kinds)
    station_stores=Dict(station_actor=>0 for station_actor in IDS)
    station_cargo=Dict(station_actor=>Any[nothing for _ in 1:station_world.inventory[station_actor]] for station_actor in IDS)
    station_spec=(typed_food=true,
        initial_inventory_kinds=[station_actor==internal_actor ? collect(PROCESSING_TEACHER_STATION_RULES.kinds) : Int[] for station_actor in IDS],
        food_batch_expiry=get(spec,:food_batch_expiry,false),game_proficiency=get(spec,:game_proficiency,true))
    station_foods=food_resources(station_spec,station_world,Any[],Int[],0,station_stores)
    station=D("actor"=>String(actor),"internal_actor"=>internal_actor,"position"=>station_position,
        "facilities"=>station_facilities,"day_us"=>Int(day_us),"world"=>station_world,
        "foods"=>station_foods,"stores"=>station_stores,"cargo"=>station_cargo,
        "status"=>"waiting","lesson_index"=>1,"phase_ticks"=>0,
        "started_us"=>nothing,"completed_us"=>nothing,"interrupted_us"=>nothing,
        "reason"=>nothing,"last_tick_us"=>nothing,"records"=>Any[],
        "aroma_enabled"=>aroma_enabled,"aroma_states"=>Dict(station_actor=>D() for station_actor in IDS),
        "aroma_memory"=>D(),"aroma_last_us"=>nothing)
    configured_processing_teacher_audit!(station)
    station
end

function configured_processing_teacher_time(station,now)
    now isa Integer && !(now isa Bool) && now>=0 || error("teacher station time")
    last_tick=get(station,"last_tick_us",nothing)
    last_tick===nothing || now>=last_tick || error("teacher station clock rewind")
    started=get(station,"started_us",nothing)
    started===nothing || now>=started || error("teacher station clock precedes start")
    last_aroma=get(station,"aroma_last_us",nothing)
    last_aroma===nothing || now>=last_aroma || error("teacher station clock precedes aroma")
    Int(now)
end

function configured_processing_teacher_aroma_update!(station,now;action="rest",status="performed",kind=0)
    get(station,"aroma_enabled",false) || return
    internal_actor=station["internal_actor"]
    aroma_state=station["aroma_states"][internal_actor]
    emission=get(aroma_state,"world_food_aroma",nothing)
    # Normal adjacent ticks keep the common transition exactly. Closing a
    # skipped/stopped cooking interval must not revive an already faded scent;
    # preserve its last actual emission time when converting it to a tail.
    transition_now=action=="rest" && emission!==nothing && emission["phase"]=="cooking" &&
        now-emission["us"]>PROCESSING_TEACHER_STATION_RULES.tick_us ? emission["us"] : now
    food_aroma_update!(aroma_state,station["aroma_memory"],
        action,status,kind,station["foods"].inventory[internal_actor],transition_now)
    nothing
end

function configured_processing_teacher_interrupt!(station,now,reason)
    station["status"]="interrupted";station["interrupted_us"]=Int(now)
    station["reason"]=String(reason)
    configured_processing_teacher_aroma_update!(station,now)
    station["status"]
end

function configured_processing_teacher_expire!(station,now)
    # The ready phase lasts while the real product is held. If the next call is
    # after expiry, start the ordinary tail at that physical day boundary, not
    # at this late observation. A stopped station tick cannot extend its scent.
    aroma_enabled=get(station,"aroma_enabled",false)
    internal_actor=station["internal_actor"];station_foods=station["foods"]
    emission=aroma_enabled ? get(station["aroma_states"][internal_actor],"world_food_aroma",nothing) : nothing
    tail_start=now
    if emission!==nothing && emission["phase"]=="ready"
        retained=[i for i in eachindex(station_foods.inventory[internal_actor])
            if station_foods.inventory[internal_actor][i]==emission["kind"]]
        if !isempty(retained)
            deadline=maximum(food_inventory_deadline(station_foods,internal_actor,i) for i in retained)
            deadline<=div(now,station["day_us"]) && (tail_start=deadline*station["day_us"])
        end
    end
    food_expire_fish!(station["foods"],station["world"],station["cargo"],Any[],Int[],
        station["stores"],0,div(now,station["day_us"]))
    if emission!==nothing && emission["phase"]=="ready" && !(emission["kind"] in station_foods.inventory[internal_actor])
        configured_processing_teacher_aroma_update!(station,tail_start)
    end
    nothing
end

function configured_processing_teacher_start!(station,now)
    now=configured_processing_teacher_time(station,now)
    station["status"]=="waiting" || return false
    configured_processing_teacher_expire!(station,now)
    if now>=station["day_us"]
        configured_processing_teacher_interrupt!(station,now,"day_ended_before_demonstration")
        return false
    end
    station["started_us"]=now;station["status"]="before";station["phase_ticks"]=0
    true
end

function configured_processing_teacher_close!(station,now)
    now=configured_processing_teacher_time(station,now)
    configured_processing_teacher_expire!(station,now)
    station["last_tick_us"]=now;station["world"].seconds=now/1_000_000
    if !(station["status"] in ("complete","interrupted"))
        configured_processing_teacher_interrupt!(station,now,"day_ended_before_demonstration_completed")
    end
    configured_processing_teacher_audit!(station)
    station["status"]
end

function configured_processing_teacher_tick!(station,now)
    now=configured_processing_teacher_time(station,now)
    last_tick=station["last_tick_us"]
    last_tick!==nothing && now-last_tick<PROCESSING_TEACHER_STATION_RULES.tick_us && return station["status"]
    station["last_tick_us"]=now;station["world"].seconds=now/1_000_000
    configured_processing_teacher_expire!(station,now)
    if station["status"] in ("complete","interrupted")
        configured_processing_teacher_aroma_update!(station,now)
        return station["status"]
    end
    now>=station["day_us"] && return configured_processing_teacher_close!(station,now)
    if station["status"]=="waiting"
        configured_processing_teacher_aroma_update!(station,now)
        return "waiting"
    end
    if station["status"]=="before"
        if station["phase_ticks"]<PROCESSING_TEACHER_STATION_RULES.display_ticks
            station["phase_ticks"]+=1
            configured_processing_teacher_aroma_update!(station,now)
            return "before"
        end
        station["status"]="working";station["phase_ticks"]=0
    end
    if station["status"]=="working"
        kind=PROCESSING_TEACHER_STATION_RULES.kinds[station["lesson_index"]]
        station_foods=station["foods"];internal_actor=station["internal_actor"]
        kind in station_foods.inventory[internal_actor] ||
            return configured_processing_teacher_interrupt!(station,now,"no_ingredient")
        food_facility_for(station["facilities"],station["position"],kind)!==nothing ||
            return configured_processing_teacher_interrupt!(station,now,"preparation_unavailable")
        # 外部動力による固定設備。人体step/代謝/人体RNGを使わず、通常と同じ
        # food_process!の120tick・品質・期限・原料→製品収支を実行する。
        work_status=food_process!(station_foods,internal_actor;kind,now)
        configured_processing_teacher_aroma_update!(station,now;action="process_food",status=work_status,
            kind=RDLBody.FOOD_PROCESS_OUTPUT[kind])
        station["phase_ticks"]+=1
        if work_status=="processed"
            push!(station["records"],D("lesson"=>station["lesson_index"],"input"=>Int(kind),
                "output"=>Int(station_foods.inventory[internal_actor][station["lesson_index"]]),
                "work_ticks"=>station["phase_ticks"],"us"=>now))
            station["status"]="after";station["phase_ticks"]=1
            configured_processing_teacher_audit!(station)
        elseif work_status!="processing"
            configured_processing_teacher_interrupt!(station,now,work_status)
        end
        return station["status"]
    end
    if station["status"]=="after"
        if station["phase_ticks"]<PROCESSING_TEACHER_STATION_RULES.display_ticks
            station["phase_ticks"]+=1
        elseif station["lesson_index"]==length(PROCESSING_TEACHER_STATION_RULES.kinds)
            station["status"]="complete";station["completed_us"]=now
        else
            station["lesson_index"]+=1;station["status"]="before";station["phase_ticks"]=1
        end
    end
    configured_processing_teacher_aroma_update!(station,now)
    station["status"]
end

function configured_processing_teacher_aroma(station,now)
    get(station,"aroma_enabled",false) || return nothing
    now=configured_processing_teacher_time(station,now)
    last_aroma=station["aroma_last_us"]
    last_aroma===nothing || now>=last_aroma || error("teacher station aroma clock rewind")
    station["aroma_last_us"]=now
    configured_processing_teacher_expire!(station,now)
    rows=food_aroma_snapshot(station["aroma_states"],station["world"].positions,
        station["foods"].inventory,now)
    isempty(rows) && return nothing
    emission=only(rows)
    # The internal human slot and recipe are not sensory data. Normal aroma
    # observation applies the common distance attenuation and learned recall.
    (actor=station["actor"],position=station["position"],features=emission.features,strength=emission.strength)
end

function configured_processing_teacher_view(station,w,observer,yaw,now;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    station["status"] in ("before","working","after","complete") || return nothing
    station["last_tick_us"]==now || return nothing
    public_actor=station["actor"];internal_actor=station["internal_actor"]
    # Copy only the scene dictionaries used by vision. No real human slot,
    # inventory, action history or RNG is mutated by this projection.
    projected_world=configured_teacher_projection(station,w)
    displayed_kind=station["foods"].inventory[internal_actor][station["lesson_index"]]
    projected_foods=(inventory=Dict(public_actor=>[displayed_kind]),)
    activity=station["status"]=="working" ?
        (nothing,nothing,"process_food",nothing,"processing") :
        (nothing,nothing,"rest",nothing,"performed")
    configured_processing_demonstration_view(projected_world,projected_foods,observer,public_actor,
        yaw,now,station["facilities"];activities=Dict(public_actor=>activity),
        visual_obstacles,illumination,lighting,peer_ids=(public_actor,))
end

function configured_teacher_projection(station,w)
    teacher=station["actor"]
    positions=copy(w.positions);positions[teacher]=station["position"]
    bodies=copy(w.bodies);bodies[teacher]=station["world"].bodies[station["internal_actor"]]
    (;positions,bodies,seconds=w.seconds,obstacles=w.obstacles)
end

function configured_processing_teacher_audit!(station)
    station_foods=station["foods"];station_world=station["world"];internal_actor=station["internal_actor"]
    all(station_actor->length(station_foods.inventory[station_actor])==length(station["cargo"][station_actor]),IDS) ||
        error("teacher station cargo mismatch")
    all(station_actor->station_actor==internal_actor || station_world.inventory[station_actor]==0,IDS) ||
        error("teacher station private roster custody")
    sum(values(station_world.inventory))==length(PROCESSING_TEACHER_STATION_RULES.kinds) ||
        error("teacher station quantity conservation")
    food_audit!(station_foods,station_world,Int[],0,station["stores"])
    food_age_audit!(station_foods)
    nothing
end

function configured_processing_teacher_snapshot(station)
    station_foods=station["foods"];internal_actor=station["internal_actor"]
    D("rule"=>"configured-processing-teacher-station-v1","actor"=>station["actor"],
        "power"=>"configured_external","position"=>collect(station["position"]),
        "status"=>station["status"],"lesson_index"=>station["lesson_index"],"phase_ticks"=>station["phase_ticks"],
        "started_us"=>station["started_us"],"completed_us"=>station["completed_us"],
        "interrupted_us"=>station["interrupted_us"],"reason"=>station["reason"],"last_tick_us"=>station["last_tick_us"],
        "inventory"=>[D("kind"=>Int(kind),"quality"=>food_quality(station_foods,internal_actor,index),
            "deadline"=>food_inventory_deadline(station_foods,internal_actor,index),
            "prepared_us"=>food_prepared_us(station_foods,internal_actor,index))
            for (index,kind) in enumerate(station_foods.inventory[internal_actor])],
        "initial"=>copy(station_foods.initial),"added"=>copy(station_foods.added),
        "processed_inputs"=>copy(station_foods.processed),"expired_by_kind"=>copy(station_foods.game.expired_by_kind),
        "work_ticks"=>station_foods.work_ticks[internal_actor],"records"=>deepcopy(station["records"]),
        "alphabet_teacher"=>haskey(station,"alphabet_teacher") ? D("production"=>copy(station["alphabet_teacher"]["production"]),
            "emitted"=>station["alphabet_teacher"]["emitted"]) : nothing)
end
