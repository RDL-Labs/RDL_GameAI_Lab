import Random
include("fire_rest_local.jl")

# 暫定固定: scene.fire_rest=false (既定)。personal_house_idle 有効時のみ。
# 自宅・安全な中央火の位置、快適さ、歩行費用は場所MB学習前の初期知識。
# 日中の用事・取引判定後、短期疲労で休む場合だけ行先を比較する。
# 記録は configured_fire_rest と physical.fire_rest。距離はLW、効用は対数重み。
const FIRE_REST_RULES=(travel_cost=.12,home_value=.2,arrival=.48)

function configured_rest_state!(map,seed)
    state=get!(()->D("rng"=>Random.MersenneTwister(seed),"choice"=>"none",
        "choices"=>0,"fire_choices"=>0,"rest_ticks"=>0,"walk_ticks"=>0),map,"configured_fire_rest")
    # A previous fixed review window is not evidence of a fatigue decision.
    if haskey(state,"until")
        delete!(state,"until");state["choice"]="none"
    end
    state
end

function configured_rest_end!(state,reason,now)
    if state["choice"]!="none"
        state["last_end"]=D("reason"=>reason,"us"=>now,"choice"=>state["choice"])
        state["choice"]="none"
    end
    nothing
end

function configured_rest_place!(state,house,fire,position,now)
    dx,dz=position[1]-fire[1],position[2]-fire[2];d=hypot(dx,dz)
    radius=FIRE_REST_LOCAL_RULES.comfortable_distance
    target=d>0 ? (fire[1]+radius*dx/d,fire[2]+radius*dz/d) : (fire[1]+radius,fire[2])
    fire_value=configured_fire_rest_bias(radius,1.;enabled=true)
    fire_score=relational_transition(0.,fire_value;
        cost=FIRE_REST_RULES.travel_cost*hypot(target[1]-position[1],target[2]-position[2])).expected
    home_score=relational_transition(0.,FIRE_REST_RULES.home_value;
        cost=FIRE_REST_RULES.travel_cost*hypot(house.x-position[1],house.z-position[2])).expected
    p=first(relational_score_distribution([fire_score,home_score]))
    state["choice"]=rand(state["rng"])<p ? "fire" : "home"
    state["target"]=target;state["choices"]+=1
    state["choice"]=="fire" && (state["fire_choices"]+=1)
    state["last_place"]=D("us"=>now,"choice"=>state["choice"],"fire_probability"=>p)
end

# Distinguish "continue" from ineligibility and from an actual house choice.
# Hold the same draw during one opportunity: neither attention reviews nor a
# tiny fluctuation in demand should produce repeated independent lotteries.
function configured_rest_decision!(map,house,fire,position,now;
        eligible,blocked,night,demand,fatigue_ratio,seed=1)
    state=configured_rest_state!(map,seed)
    if blocked || demand>HOUSE_IDLE_RULES.max_demand || night
        from_fire=state["choice"]=="fire"
        configured_rest_end!(state,night ? "night" : "interrupted",now)
        return night && from_fire && !blocked ? :home : :inactive
    end
    if state["choice"]=="fire"
        fatigue_ratio>0 && return :fire
        configured_rest_end!(state,"recovered",now)
        return :recovered
    end
    if !eligible
        configured_rest_end!(state,"left",now)
        return :inactive
    end
    if state["choice"]!="continue"
        state["draw"]=rand(state["rng"])
        state["opportunities"]=get(state,"opportunities",0)+1
        state["choice"]="continue"
    end
    gradient=short_rest_gradient(fatigue_ratio,demand)
    state["last_drive"]=D("us"=>now,"load"=>min(1.,fatigue_ratio),"demand"=>demand,
        "probability"=>gradient.probability,"draw"=>state["draw"])
    state["draw"]<gradient.probability || return :continue
    configured_rest_place!(state,house,fire,position,now)
    state["choice"]=="fire" && return :fire
    # The house controller owns travel, arrival and wake-up from here.
    configured_rest_end!(state,"house_handoff",now)
    :home
end

function configured_fire_rest!(state,position,yaw,rows,now)
    target=state["target"];dx,dz=target[1]-position[1],target[2]-position[2];d=hypot(dx,dz)
    if d<=FIRE_REST_RULES.arrival+1e-12
        state["rest_ticks"]+=1
        return D("action"=>"rest","method"=>"fire_rest","configured_rule"=>"fire_rest","configured_observation"=>true)
    end
    viable=filter(r->r["cost"]!==nothing && r["clear"],rows)
    if isempty(viable)
        configured_rest_end!(state,"blocked",now)
        return nothing
    end
    sn,cs=sincosd(yaw);forward,right=dx*sn+dz*cs,dx*cs-dz*sn
    row=viable[argmin([hypot(forward-cosd(ANGLES[parse(Int,r["ref"])+1]),right-sind(ANGLES[parse(Int,r["ref"])+1])) for r in viable])]
    state["walk_ticks"]+=1
    plan=D("action"=>"walk","direction"=>parse(Int,row["ref"]),"method"=>"fire_rest_approach","configured_rule"=>"fire_rest","configured_observation"=>true)
    if d<=1.25
        plan["approach_angle"]=rad2deg(atan(right,forward));plan["approach_span"]=min(.5,max(0.,d-FIRE_REST_RULES.arrival))
    end
    plan
end

# 暫定固定: scene.fire_rest と personal_house_idle がともに有効な日中のみ。
# 休息を見送っても、日次活動終了後の自宅待機を取り消して移動を再開しない。
# 既存の帰宅意図と計画終了・外出見送りに限定。休息場所の選択数には含めない。
# configured_fire_rest.last_end、configured_house に記録。将来は自由時間の行動MBへ。
function configured_camp_break!(map,house,fire,position,yaw,rows,now,day_us,body;
        enabled,at_home,available,free,blocked,night,seed,returning=false,provision_stay=false,entry_context=nothing,
        carry_to_store=false)
    house_state=configured_house_state!(map)
    demand=body_demand(body)
    if carry_to_store
        delivery_plan=configured_house_plan!(house_state,house,position,yaw,now,day_us,rows;
            blocked,demand,entry_context,delivery=true)
        return (;plan=delivery_plan,deferred=false)
    end
    eligible=at_home && free && (available || night)
    if enabled && house_state["mode"]=="active"
        decision=configured_rest_decision!(map,house,fire,position,now;
            eligible=eligible,blocked=blocked || !free || !(available || night),
            night,demand,fatigue_ratio=short_rest_load(body),seed)
        if decision===:continue || decision===:recovered
            daily=get(map,"daily_plan",nothing)
            task=daily===nothing ? nothing : get(daily,"active",nothing)
            finished=provision_stay || (returning && task!==nothing && get(task,"closed",false))
            finished || return (;plan=nothing,deferred=true)
            configured_rest_end!(map["configured_fire_rest"],"off_duty",now)
            eligible=true
        elseif decision===:fire
            fire_plan=configured_fire_rest!(map["configured_fire_rest"],position,yaw,rows,now)
            return (;plan=fire_plan,deferred=fire_plan===nothing)
        elseif decision===:home
            eligible=true
        end
    end
    house_plan=configured_house_plan!(house_state,house,position,yaw,now,day_us,rows;
        eligible,blocked,demand,entry_context)
    (;plan=house_plan,deferred=false)
end
