# 暫定固定: scene.house_entry_focus=false が既定。壁付き局所村の
# personal_house_idle に限る。通常の5方向では身体幅の開口が消えるため、
# 既知の家の外周まで局所反発の範囲に入ると細かく再観測する。
# 家の中心の相対位置、観測深度、歩幅内の通行・消費だけを使用する。
# plan["entry_focus"] と局所実験の entry-views.json に記録。
# 将来は帰宅MBが注意の範囲と入口らしさを経験から獲得する形へ移す。
const HOUSE_ENTRY_ANGLES=-90.:2.5:90.

function configured_house_focus(context,target,radius,position,yaw)
    (;world,actor,ground,resistance,objects,window,source,illumination,lighting)=context
    view=lateral_obstacles(objects,position,yaw,source;illumination,lighting,
        circles=window===nothing ? lateral_circles(objects) : window.lateral,angles=HOUSE_ENTRY_ANGLES)
    candidates=entry_depth_samples(view,target,radius,HUMAN_COLLISION_RADIUS)
    body=world.bodies[actor]
    span=RDLBody.BODY_ACTION.walk_distance*(1-body.damage)
    span>0 || return (;view,choice=nothing,count=length(candidates))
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
        relational_transition(-target["distance"],-remaining;cost=miss)
    end
    (;view,choice,count=length(candidates))
end
