# 暫定固定: scene.house_entry_focus=false が既定。壁付き局所村の
# personal_house_idle に限る。通常の5方向では身体幅の開口が消えるため、
# 既知の家の外周まで局所反発の範囲に入ると細かく再観測する。
# 家の中心、観測深度、歩幅内の通行・消費を使う。house_lesson_actors
# で研修を完了した本人の自宅のみ、観測から覚えた入口の方向も照合する。
# plan["entry_focus"] と局所実験の entry-views.json に記録。
# 将来は帰宅MBが注意の範囲と入口らしさを経験から獲得する形へ移す。
const HOUSE_ENTRY_ANGLES=-90.:2.5:90.

# Measure the mouth from the two visible jambs. Keep a displacement relative
# to the familiar house, never the pose at which the lesson was given.
function configured_entry_trace(depth_view,opening,target,yaw)
    opening.bounded || return nothing
    rays=depth_view["samples"]
    left=findlast(r->r["angle"]<opening.lo,rays)
    right=findfirst(r->r["angle"]>opening.hi,rays)
    (left===nothing || right===nothing) && return nothing
    a,b=rays[left],rays[right]
    a["status"]==b["status"]=="hit" || return nothing
    edge(r)=r["distance"].*sincosd(r["angle"])
    mid=(edge(a).+edge(b))./2
    lateral,forward=mid.-(target["right"],target["forward"])
    sn,cs=sincosd(yaw)
    (dx=lateral*cs+forward*sn,dz=forward*cs-lateral*sn)
end

# One observed mouth and one prediction are two estimates of the same
# direction. Split the lateral cost between them, never add a second reward.
function configured_entry_recall!(memory,depth_view,target,yaw)
    depth_view["coverage"]=="complete" && !depth_view["output_limited"] || return nothing
    sn,cs=sincosd(yaw)
    trace=memory["mouth"]
    right=target["right"]+trace.dx*cs-trace.dz*sn
    forward=target["forward"]+trace.dx*sn+trace.dz*cs
    # At the threshold the exterior prediction is no longer ahead of us.
    distance=hypot(right,forward)
    forward>0 && distance>HUMAN_COLLISION_RADIUS && distance<target["distance"] || return nothing
    predicted_angle=atand(right,forward)
    ray=argmin(r->abs(r["angle"]-predicted_angle),depth_view["samples"])
    # A shorter visible prefix alone is no evidence of a wall. Keep the
    # outstanding error on this relation only, without charging each tick.
    visible=ray["distance"]>=target["distance"]
    if !visible && ray["status"]!="hit"
        return nothing
    end
    H=clamp((target["distance"]-ray["distance"])/(target["distance"]-distance),0.,1.)
    memory["H"]=H
    passages=memory["passages"]
    # One current observation competes with n observed passages.
    weight=passages/(passages+1)*(1-H)
    (;angle=predicted_angle,distance,H,weight,passages)
end

function configured_house_focus(context,target,radius,position,yaw;house_id=nothing,route_state=nothing,now=nothing)
    (;world,actor,ground,resistance,objects,window,source,illumination,lighting)=context
    view=lateral_obstacles(objects,position,yaw,source;illumination,lighting,
        circles=window===nothing ? lateral_circles(objects) : window.lateral,angles=HOUSE_ENTRY_ANGLES)
    candidates=entry_depth_samples(view,target,radius,HUMAN_COLLISION_RADIUS)
    memory=get(context,:entry_memory,nothing)
    familiar=memory!==nothing && memory["owner"]==actor && memory["house"]==house_id
    recall=familiar ? configured_entry_recall!(memory,view,target,yaw) : nothing
    body=world.bodies[actor]
    span=RDLBody.BODY_ACTION.walk_distance*(1-body.damage)
    span>0 || return (;view,choice=nothing,count=length(candidates),recall)
    surface=pop!(view,"approach_surface",nothing)
    if surface!==nothing && familiar && route_state!==nothing && body_mobility(body)>0
        stride=configured_entry_route!(route_state,house_id,target,yaw,memory,recall,
            surface,span*body_mobility(body),world.inventory[actor],now,radius*HOUSE_IDLE_RULES.arrival_fraction)
        stride===nothing || return (;view,choice=nothing,count=length(candidates),recall,stride)
    end
    # Only the proposed stride is tested in the world. Do not look through
    # the opening for a collision-free path to the hidden interior.
    choice=relational_best(candidates) do c
        offset=span.*sincosd(yaw+c.angle)
        movement_clear(world,position,position.+offset,ground,
            window===nothing ? world.obstacles : window.physical) || return nothing
        drag=resistance(position.+offset./2)
        _,status,travel,_=step(body,"walk",world.inventory[actor],drag,true)
        status=="performed" && travel>0 || return nothing
        advance=min(span,travel)
        remaining=hypot(target["forward"]-advance*cosd(c.angle),target["right"]-advance*sind(c.angle))
        # Progress toward the known goal, discounted by lateral deviation
        # from the observed mouth. A one-sided view can still be mistaken.
        miss=advance*abs(sind(c.angle-c.aim))
        if recall!==nothing
            predicted=advance*sind(min(90.,abs(c.angle-recall.angle)))
            miss+=recall.weight*(predicted-miss)
        end
        relational_transition(-target["distance"],-remaining;cost=miss)
    end
    (;view,choice,count=length(candidates),recall)
end
