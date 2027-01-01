# 暫定固定。四軒村の -ForageRoutes 比較のON側だけ（既定OFF）。
# 低い障害物を含め、選択済みの採取対象へ次の一歩以降も通れるか比較する。
# 本人の局所トラック・深度・身体と荷重だけで、接近歩行の方向と歩幅を
# 従来の一歩調整に優先。止まる距離は steer_structure! の直接接近と同じ。
# plan.food_stride と foodSteps に記録。将来は接近経験から間合いと経路の
# 必要性を見積もる。取得・取り置き・親目標の達成はここでは確定しない。
const FOOD_ROUTE_STANDOFF=1.0

function configured_close_food_route!(arrival,status,reason)
    route=pop!(arrival,"food_route",nothing)
    route===nothing && return
    action_trial_close!(route["trial"],status,reason)
    arrival["last_food_route"]=route["trial"]
end

function configured_food_stride!(plan,arrival,food,view,yaw,span,load,now)
    # Other candidates (including avoidance) can have the same arrival tag.
    ref=food["ref"]
    episode=arrival["entries"]
    get(plan,"goal_arrival_target",nothing)==ref==arrival["target"] || return false
    arrival["mode"]=="approach" && configured_food_observation(food) || return false
    plan["action"] in ("walk","run") && !get(plan,"gradient_roll",false) || return false
    (get(plan,"question",nothing)=="target_nearer" || get(plan,"method",nothing)=="goal_arrival:food") || return false
    target=(Float64(food["right"]),Float64(food["forward"]))
    distance=approach_length(target)
    FOOD_PICKUP_REACH<distance<=view.range && span>0 || return false
    surface=view.surface
    radius=HUMAN_COLLISION_RADIUS
    rules=HOUSE_ROUTE_RULES
    sn,cs=sincosd(yaw)
    # Compass-oriented displacements only. Translate by the *executed* step.
    local_point(p)=(p[1]*cs-p[2]*sn,p[1]*sn+p[2]*cs)
    oriented(p)=(p[1]*cs+p[2]*sn,p[2]*cs-p[1]*sn)
    route=get(arrival,"food_route",nothing)
    pressure=0.
    if route!==nothing
        trial=route["trial"]
        if trial["key"]!=(episode,ref) || trial["last_us"]!=now-1_000_000
            configured_close_food_route!(arrival,"interrupted","changed_or_unseen")
            route=nothing
        else
            next=local_point(first(route["points"]))
            gap=approach_gap(surface.low,(0.,0.),next,approach_dot(next,next))
            drift=approach_length(target.-local_point(route["target"]))
            pressure=max(trial["H"],1-gap/radius,(drift-(FOOD_PICKUP_REACH-FOOD_ROUTE_STANDOFF))/span)
            if pressure>0
                if haskey(route,"blocked")
                    surface=merge(surface,(low=push!(copy(surface.low),local_point(route["blocked"])),))
                end
                configured_close_food_route!(arrival,"failed","stride_or_view_residual")
                route=nothing
            end
        end
    end
    built=route===nothing
    if built
        goal=target.*(1-FOOD_ROUTE_STANDOFF/distance)
        effort=1+RDLBody.BODY_ACTION.load_effort*load
        path=approach_chain(surface,goal,radius,span,effort,pressure,rules)
        (path===nothing || isempty(path.points)) && return false
        trial=action_trial(now,(episode,ref),"within_reach",path.ticks)
        route=arrival["food_route"]=D("trial"=>trial,"points"=>oriented.(path.points),"target"=>oriented(target))
    end
    point=first(route["points"])
    remaining=approach_length(point)
    remaining>0 || return false
    stride=min(span,remaining)
    angle=atand(local_point(point)...)
    route["expected"]=point.*(stride/remaining)
    plan["food_stride"]=(;episode,ref,built,angle,span=stride,distance,pressure)
    plan["approach_angle"]=angle
    plan["approach_span"]=stride
    true
end

function configured_food_stride_result!(arrival,now,motion,status,delta)
    route=arrival["food_route"]
    trial=route["trial"]
    action_trial_step!(trial,1.,max(0.,-body_energy_delta(delta));now) || return
    tolerance=HOUSE_ROUTE_RULES.tolerance*HUMAN_COLLISION_RADIUS
    miss=approach_length(motion.-route["expected"])
    trial["H"]=max(trial["H"],(miss-tolerance)/RDLBody.BODY_ACTION.walk_distance)
    route["target"]=route["target"].-motion
    points=route["points"]
    for i in eachindex(points)
        points[i]=points[i].-motion
    end
    if status=="blocked"
        route["blocked"]=route["expected"].-motion
    elseif status!="performed"
        configured_close_food_route!(arrival,"interrupted",status)
    elseif approach_length(first(points))<=tolerance
        popfirst!(points)
        isempty(points) && configured_close_food_route!(arrival,"handed_off","check_observed_reach")
    end
end
