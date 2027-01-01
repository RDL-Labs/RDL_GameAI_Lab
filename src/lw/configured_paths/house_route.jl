# 暫定固定・既定OFF。四軒村で本人の玄関記憶と RGB-D の
# approach_surface がある時だけ、開口方向の一歩選択に先立ち経路を見積もる。
# 玄関手前の整列距離は一歩、通過軸は研修で覚えた家中心からの変位。
# 位置合わせと不確実性の係数は将来、本人の通過経験で更新する。
# 記録は configured_house.entry_route と plan.entry_stride。通行判定は実行側。
const HOUSE_ROUTE_RULES=(upper=.2,unknown=.35,work=.25,tolerance=.25)

function configured_close_entry!(state,status,reason)
    route=pop!(state,"entry_route",nothing)
    route===nothing && return
    action_trial_close!(route["trial"],status,reason)
    state["last_entry_trial"]=route["trial"]
end

function configured_entry_route!(state,house_id,target,yaw,memory,recall,surface,span,load,now,arrival_radius)
    rules=HOUSE_ROUTE_RULES
    radius=HUMAN_COLLISION_RADIUS
    tolerance=rules.tolerance*radius
    sn,cs=sincosd(yaw)
    local_point(p)=(p[1]*cs-p[2]*sn,p[1]*sn+p[2]*cs)
    oriented(p)=(p[1]*cs+p[2]*sn,p[2]*cs-p[1]*sn)
    centre=(target["right"],target["forward"])
    # Retain the route in the same house-relative frame as the learned mouth.
    here=oriented((-centre[1],-centre[2]))
    route=get(state,"entry_route",nothing)
    pressure=0.
    avoided=nothing
    if route!==nothing
        if route["trial"]["key"]!=house_id
            configured_close_entry!(state,"interrupted","changed_house")
            route=nothing
        else
            pressure=route["trial"]["H"]
            next=local_point(first(route["points"]).-here)
            # New contradictory evidence can invalidate a segment even
            # if the entrance itself has just dropped out of sight.
            gap=approach_gap(surface.low,(0.,0.),next,approach_dot(next,next))
            if pressure>0 || gap<radius
                if haskey(route,"blocked_at")
                    avoided=local_point(route["blocked_at"].-here)
                end
                pressure=max(pressure,1-gap/radius)
                configured_close_entry!(state,"failed","stride_or_view_residual")
                route=nothing
            end
        end
    end
    built=route===nothing
    if built
        recall!==nothing && recall.weight>0 || return nothing
        mouth=memory["mouth"]
        axis=(mouth.dx,mouth.dz)
        depth=approach_length(axis)
        depth>radius || return nothing
        relative=local_point(axis)
        entrance=centre.+relative
        front=entrance.+(span/depth).*relative
        # If already aligned closer to the mouth, don't walk back outside.
        along=-approach_dot(entrance,relative)/depth
        lateral=approach_length(entrance.+(along/depth).*relative)
        if along<=span && lateral<=tolerance
            front=(0.,0.)
        end
        effort=1+RDLBody.BODY_ACTION.load_effort*load
        if avoided!==nothing && approach_length(avoided)>tolerance
            # A failed step is local negative evidence, not a wall ID.
            surface=merge(surface,(;low=push!(copy(surface.low),avoided)))
        end
        path=approach_chain(surface,front,radius,span,effort,pressure,rules)
        path===nothing && return nothing
        points=[oriented(p.-centre) for p in path.points]
        # Check the last two segments too. Stop forecasting when the body
        # would first be inside the learned home, not at the exact centre.
        cost,risk,ticks=path.cost,path.risk,path.ticks
        from=isempty(points) ? (0.,0.) : front
        inside=max(0.,depth-max(1,ceil(Int,(depth-arrival_radius)/span))*span)
        for place in (axis,axis.*(inside/depth))
            to=centre.+local_point(place)
            edge=approach_edge(surface,from,to,radius,span,effort,rules)
            edge===nothing && return nothing
            ticks+=edge.ticks
            risk+=edge.risk
            cost+=edge.cost
            push!(points,place)
            from=to
        end
        trial=action_trial(now,house_id,"inside_house",ticks)
        route=state["entry_route"]=D("trial"=>trial,"points"=>points,"cost"=>cost,
            "risk"=>risk,"front"=>oriented(front.-centre),"expected"=>here)
    end
    destination=first(route["points"])
    delta=destination.-here
    distance=approach_length(delta)
    distance>0 || return nothing
    turn=local_point(delta)
    stride=min(span,distance)
    route["expected"]=here.+(stride/distance).*delta
    (;built,angle=atand(turn...),span=stride,goal=destination,expected=route["expected"],
        front=route["front"],cost=route["cost"],risk=route["risk"],pressure,
        points=built ? copy(route["points"]) : nothing)
end

# Only resolved body movement supplies trial evidence. A missed stride
# belongs to this route, not to the memory that this is the entrance.
function configured_entry_result!(state,house,p,now,delta,status,attempted)
    route=state["entry_route"]
    trial=route["trial"]
    action_trial_step!(trial,1.,max(0.,-body_energy_delta(delta));now) || return
    here=p.-(house.x,house.z)
    tolerance=HOUSE_ROUTE_RULES.tolerance*HUMAN_COLLISION_RADIUS
    miss=approach_length(here.-route["expected"])
    trial["stride_H"]=max(0.,miss-tolerance)/RDLBody.BODY_ACTION.walk_distance
    trial["H"]=max(trial["H"],trial["stride_H"])
    if house_arrived(house,p)
        configured_close_entry!(state,"achieved","inside_house")
    elseif status=="blocked"
        # An intentional peer correction is not evidence for a static wall.
        route["blocked_at"]=attempted.-(house.x,house.z)
    elseif status!="performed"
        configured_close_entry!(state,"interrupted",status)
    elseif length(route["points"])>1 && approach_length(here.-first(route["points"]))<=tolerance
        popfirst!(route["points"])
    end
end
