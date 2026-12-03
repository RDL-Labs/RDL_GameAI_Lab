# 暫定固定。局所実験、またはscene.configured_processing_teaching=trueで使用（既定OFF）。
# 教官の実演順序と教材1個の支給は実験設定であり、自律的な教育・生産ではない。
# 教官はfixture内のactor、または独立した加工stationの視覚投影を使う。
# 支給は実在の手持ち・期限・収支へ反映し、
# 観察者へは視認できた教材の外見と作業/場所の粗い特徴だけを渡す。
# 将来は教官への要求、教材の通常受渡し、注視対象の選択へ置換する。
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
const PROCESSING_DEMONSTRATION_RULES=(quality=2,sample_quantity=1)

function configured_processing_sample!(foods,w,cargo,ledger,actor,kind,now;lesson="processing_demo")
    foods!==nothing || error("processing demonstration requires typed food")
    kind=Int(checked_food_kind(kind))
    now isa Integer && !(now isa Bool) && now>=0 || error("processing demonstration time")
    lesson isa AbstractString && !isempty(lesson) || error("processing demonstration lesson")
    haskey(foods.inventory,actor) && haskey(w.inventory,actor) && haskey(cargo,actor) || error("unknown processing learner")
    length(foods.inventory[actor])==w.inventory[actor]==length(cargo[actor]) || error("processing sample custody mismatch")
    any(row->get(row,"source",nothing)=="processing_demonstration_sample" &&
        row["actor"]==actor && row["lesson"]==lesson,ledger) && return 0
    deadline=food_deadline(foods,kind)
    quantity=PROCESSING_DEMONSTRATION_RULES.sample_quantity
    for _ in 1:quantity
        food_push!(foods,actor,kind,PROCESSING_DEMONSTRATION_RULES.quality;deadline)
        push!(cargo[actor],nothing)
    end
    foods.added[kind]+=quantity;w.inventory[actor]+=quantity
    push!(ledger,D("source"=>"processing_demonstration_sample","lesson"=>String(lesson),
        "actor"=>actor,"kind"=>kind,"added"=>quantity,"quality"=>PROCESSING_DEMONSTRATION_RULES.quality,
        "us"=>Int(now),"deadline"=>deadline))
    quantity
end

function configured_processing_demonstration_view(w,foods,observer,teacher,yaw,now,facilities;
        activities,display_index=1,visual_obstacles=w.obstacles,illumination=1.,lighting=nothing,peer_ids=IDS)
    foods===nothing && return nothing
    observer==teacher && return nothing
    display_index isa Integer && !(display_index isa Bool) || error("processing display index")
    # The caller explicitly presents one actual held material/product. This is
    # not a view into the teacher's other possessions or personal warehouse.
    haskey(foods.inventory,teacher) && 1<=display_index<=length(foods.inventory[teacher]) || return nothing
    sight=social_sight(w,observer,yaw,now;visual_obstacles,activities,illumination,lighting,peer_ids)
    sight["capture_us"]==now || return nothing
    detail_range=local_visual_range(lighting,w.positions[teacher],illumination,PEER_WORK_STAGE_SIGHT.near)
    hypot(w.positions[teacher][1]-w.positions[observer][1],w.positions[teacher][2]-w.positions[observer][2])<=detail_range || return nothing
    peer_index=findfirst(peer->peer["ref"]==teacher && get(peer,"contact",false) &&
        get(peer,"activity",nothing)!==nothing,sight["peers"])
    peer_index===nothing && return nothing
    observed_peer=sight["peers"][peer_index]
    observer_position=w.positions[observer];teacher_position=w.positions[teacher]
    heading=yaw isa AbstractDict ? yaw[observer] : yaw
    heading_sin,heading_cos=sincosd(heading)
    observed_place=nothing;nearest_distance=Inf
    # 暫定特徴表現: 施設の色を場所tokenにする。既存の近接作業観測距離を
    # 共用し、観察者と教官の双方に近い、視野・遮蔽・照度内の外見だけを使う。
    # 能力表、recipe、施設ID、作業半径は学習入力へ渡さない。同色の場所は
    # 区別できず、誤認し得る。将来は観測した形状・道具・空間関係へ置換。
    for facility_view in food_facility_visuals(facilities)
        facility_position=(facility_view.x,facility_view.z)
        teacher_distance=hypot(teacher_position[1]-facility_position[1],teacher_position[2]-facility_position[2])
        teacher_distance<=PEER_WORK_STAGE_SIGHT.near || continue
        dx,dz=facility_position[1]-observer_position[1],facility_position[2]-observer_position[2]
        observer_distance=hypot(dx,dz)
        facility_visual_range=local_visual_range(lighting,facility_position,illumination,PEER_WORK_STAGE_SIGHT.near)
        observer_distance<=min(facility_visual_range,sight["range_limit"]) || continue
        forward=dx*heading_sin+dz*heading_cos;right=dx*heading_cos-dz*heading_sin
        angle=observer_distance==0 ? 0. : atand(right,forward)
        abs(angle)<=sight["half_fov"] || continue
        any(obstacle->segment_hit(observer_position,facility_position,obstacle,0.),visual_obstacles) && continue
        if observer_distance<nearest_distance
            nearest_distance=observer_distance
            observed_place="visible_facility:"*String(facility_view.color)
        end
    end
    observed_place===nothing && return nothing
    displayed_kind=foods.inventory[teacher][display_index]
    D("observer"=>observer,"peer"=>teacher,"source"=>sight["source"],
        "capture_us"=>Int(now),"appearance"=>RDLBody.FOOD_APPEARANCE[displayed_kind],
        "place"=>observed_place,"activity"=>observed_peer["activity"])
end

function configured_processing_work_tick!(foods,w,actor,kind,facilities,now)
    foods!==nothing || error("processing demonstration requires typed food")
    kind=Int(checked_food_kind(kind))
    now isa Integer && !(now isa Bool) && now>=0 || error("processing demonstration time")
    haskey(foods.inventory,actor) && haskey(w.inventory,actor) && haskey(w.bodies,actor) || error("unknown processing actor")
    length(foods.inventory[actor])==w.inventory[actor] || error("processing work custody mismatch")
    kind in foods.inventory[actor] || return (status="no_ingredient",energy=0.)
    RDLBody.FOOD_PROCESS_OUTPUT[kind]!=0 && food_facility_for(facilities,w.positions[actor],kind)!==nothing ||
        return (status="preparation_unavailable",energy=0.)
    # This performs one ordinary action, not an instant completed demonstration.
    # The caller still owns elapsed-time physiology/digestion, as in lw_day.
    before_body=w.bodies[actor]
    after_body,body_status,_,_=RDLBody.step(before_body,"process_food",w.inventory[actor])
    w.bodies[actor]=after_body
    energy=max(0.,body_energy(before_body)-body_energy(after_body))
    body_status=="worked" || return (status=body_status,energy=energy)
    status=food_process!(foods,actor;kind,now)
    (status=status,energy=energy)
end
