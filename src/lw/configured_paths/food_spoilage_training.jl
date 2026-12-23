# 暫定固定: scene.configured_food_spoilage_teaching=false（既定）。初日だけ、
# 教官設備の横に全食品の正常品/腐敗見本を対で展示し、不適という公開合図を示す。
# 教材・対応付け・合図の意味は研修設定。自律的な教授/腐敗原因の発見ではない。
# 独立台帳の実食品を共通の期限処理で事前に腐らせる。人の在庫/身体/時計は不変。
# 本人へ渡すのは近接・視野・遮蔽・照度を通った外観と教官の合図だけ。
# 保存日数、自分の損失、味、採取失敗は教えない。行動/移動/注視も上書きしない。
# 将来は本人の質問、教官の通常ジェスチャーと実演選択へ置換する。
const FOOD_SPOILAGE_TEACHING_RULES=(teacher="spoilage_teacher_robot",
    rejection_cue="reject_changed_sample")

configured_food_spoilage_kinds()=Tuple(k for k in RDLBody.FOOD_KIND_IDS if k!=RDLBody.SPOILED_FOOD)

function configured_food_spoilage_samples(position;kinds=configured_food_spoilage_kinds(),aged=false)
    sample_world=world(true);sample_actor=first(IDS)
    for actor in IDS
        sample_world.inventory[actor]=actor==sample_actor ? length(kinds) : 0
        sample_world.positions[actor]=position
    end
    sample_stores=Dict(actor=>0 for actor in IDS)
    sample_foods=food_resources((typed_food=true,food_batch_expiry=true,
        initial_inventory_kinds=[actor==sample_actor ? collect(kinds) : Int[] for actor in IDS]),
        sample_world,Any[],Int[],0,sample_stores)
    # Preparation history belongs to the exhibit, never to the learner's clock.
    aged && food_expire_batches!(sample_foods,Any[],Int[],0,maximum(FOOD_LIFETIME_DAYS[k] for k in kinds))
    food_audit!(sample_foods,sample_world,Int[],0,sample_stores)
    food_age_audit!(sample_foods)
    D("world"=>sample_world,"foods"=>sample_foods,"stores"=>sample_stores,"actor"=>sample_actor)
end

function configured_food_spoilage_station(position)
    length(position)==2 && all(isfinite,position) || error("spoilage display position")
    exhibit_position=(Float64(position[1]),Float64(position[2]))
    D("position"=>exhibit_position,"actor"=>FOOD_SPOILAGE_TEACHING_RULES.teacher,
        "kinds"=>configured_food_spoilage_kinds(),
        "normal"=>configured_food_spoilage_samples(exhibit_position),
        "changed"=>configured_food_spoilage_samples(exhibit_position;aged=true))
end

function configured_food_spoilage_setup!(teacher)
    teacher===nothing && error("spoilage teaching requires teacher equipment")
    station=get!(() -> configured_food_spoilage_station(teacher["position"]),teacher,"food_spoilage_display")
    kinds=configured_food_spoilage_kinds()
    if station["kinds"]!=kinds
        # A saved pre-shellfish display keeps its authored order and endpoint.
        # Only the internal ledgers gain empty slots for newer foods.
        legacy=Tuple(k for k in kinds if k<=LEGACY_FOOD_KIND_COUNT)
        station["kinds"]==legacy || error("spoilage curriculum changed after restore")
        normal=station["normal"];changed=station["changed"]
        Tuple(normal["foods"].inventory[normal["actor"]])==legacy &&
            changed["foods"].inventory[changed["actor"]]==fill(RDLBody.SPOILED_FOOD,length(legacy)) ||
            error("spoilage samples disagree with saved curriculum")
        food_restore_kinds!(normal["foods"])
        food_restore_kinds!(changed["foods"])
    end
    station
end

function configured_food_spoilage_view(station,w,observer,yaw,now,index;
        visual_obstacles=w.obstacles,illumination=1.,lighting=nothing)
    1<=index<=length(station["kinds"]) || return nothing
    # A separate public display assistant, not a real human slot or private MB.
    teacher=station["actor"];position=station["position"]
    teacher in IDS && error("spoilage demonstrator must not impersonate a learner")
    projected_positions=copy(w.positions);projected_positions[teacher]=position
    projected_bodies=copy(w.bodies)
    projected_bodies[teacher]=station["normal"]["world"].bodies[station["normal"]["actor"]]
    projected_world=(positions=projected_positions,bodies=projected_bodies,seconds=w.seconds,obstacles=w.obstacles)
    sight=social_sight(projected_world,observer,yaw,now;visual_obstacles,illumination,lighting,peer_ids=(teacher,))
    any(peer->peer["ref"]==teacher && peer["contact"],sight["peers"]) || return nothing
    detail_range=local_visual_range(lighting,position,illumination,PEER_WORK_STAGE_SIGHT.near)
    hypot(position[1]-w.positions[observer][1],position[2]-w.positions[observer][2])<=detail_range || return nothing
    normal=station["normal"];changed=station["changed"]
    normal_kind=normal["foods"].inventory[normal["actor"]][index]
    changed_kind=changed["foods"].inventory[changed["actor"]][index]
    D("observer"=>observer,"peer"=>teacher,"capture_us"=>Int(now),"source"=>sight["source"],
        "normal_appearance"=>RDLBody.FOOD_APPEARANCE[normal_kind],
        "changed_appearance"=>RDLBody.FOOD_APPEARANCE[changed_kind],
        # Explicit taught signal, NOT an inference from not_processing or from
        # the learner reading FOOD_EDIBLE. Fresh raw fish is not called edible.
        "cue"=>FOOD_SPOILAGE_TEACHING_RULES.rejection_cue)
end

function configured_food_spoilage_observe!(map,packet,now;pair_count=length(configured_food_spoilage_kinds()))
    packet===nothing && return false
    packet["capture_us"]==now || return false
    packet["observer"]==get(map,"actor",nothing) || return false
    packet["source"]=="ob:$now:$(packet["observer"])" || return false
    packet["peer"]==FOOD_SPOILAGE_TEACHING_RULES.teacher || return false
    packet["cue"]==FOOD_SPOILAGE_TEACHING_RULES.rejection_cue || return false
    lesson=get!(() -> D("seen"=>String[],"records"=>Any[],"completed_us"=>nothing,"last_observation_us"=>nothing),map,"food_spoilage_training")
    lesson["last_observation_us"]!==nothing && now<=lesson["last_observation_us"] && return false
    normal=packet["normal_appearance"];changed=packet["changed_appearance"]
    key=packet["peer"]*":"*normal*":"*changed
    key in lesson["seen"] && return false
    food_condition_appearance_result!(map,changed,false,now;evidence="teacher_rejection")
    push!(lesson["seen"],key)
    lesson["last_observation_us"]=Int(now)
    push!(lesson["records"],D("us"=>Int(now),"peer"=>packet["peer"],"source"=>packet["source"],
        "normal_appearance"=>normal,"changed_appearance"=>changed,"cue"=>packet["cue"],
        "evidence"=>"paired_display_and_teacher_rejection","elapsed_days"=>nothing))
    length(lesson["seen"])==pair_count && (lesson["completed_us"]=Int(now))
    true
end

function configured_food_spoilage_tick!(map,station,w,observer,yaw,now;visual_obstacles=w.obstacles,illumination=1.,lighting=nothing)
    lesson=get(map,"food_spoilage_training",nothing)
    lesson!==nothing && lesson["completed_us"]!==nothing && return false
    # One unseen pair per normal observation, in authored table order. No extra
    # observation tick, no forced approach, no new sample when already completed.
    index=lesson===nothing ? 1 : length(lesson["seen"])+1
    packet=configured_food_spoilage_view(station,w,observer,yaw,now,index;visual_obstacles,illumination,lighting)
    configured_food_spoilage_observe!(map,packet,now;pair_count=length(station["kinds"]))
end

configured_food_spoilage_snapshot(map)=deepcopy(get(map,"food_spoilage_training",
    D("seen"=>String[],"records"=>Any[],"completed_us"=>nothing,"last_observation_us"=>nothing)))
