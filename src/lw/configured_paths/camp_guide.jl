# 暫定固定: scene.configured_camp_guide=false (既定)。初日の実習と見学の競合を避ける。
# 教官ロボだけが履修台帳・集合距離・観測済み段階を参照し、指定順で引率する。
# 本人の移動は見えた教官への追従。将来は経験者との合図、目的MBと集団移動で置換する。
const CAMP_GUIDE_RULES=(budget_us=1200_000_000,contact=1.25,lead=2.,stride=.25,
    clearance=.85,turn=30.,min_energy=0.,max_strain=.8)

function configured_camp_guide_setup!(teacher,spec,experience)
    enabled=get(spec,:configured_camp_guide,false)
    check(enabled isa Bool,"camp_guide_flag")
    enabled || return
    check(teacher!==nothing && experience && !get(spec,:configured_camp_exterior,false),
        "camp_guide_requires_processing_and_six_stop_camp_course")
    heading=get(spec,:configured_camp_guide_heading,0.)
    check(heading isa Real && !(heading isa Bool) && isfinite(heading),"camp_guide_heading")
    sn,cs=sincosd(heading)
    home=Tuple(spec.home)
    stops=[home.+(x*cs+z*sn,z*cs-x*sn) for (x,z) in CONFIGURED_CAMP_STOPS]
    push!(stops,teacher["position"])
    teacher["camp_guide"]=D("phase"=>"assembly","stops"=>stops,"stage"=>0,
        "ready_us"=>D(),"departed_us"=>nothing,"ended_us"=>nothing,"reason"=>nothing,
        "walking_ticks"=>0,"blocked_ticks"=>0,"regroup_ticks"=>0,"stops_us"=>Int[])
end

configured_camp_guide_active(g)=g!==nothing && g["ended_us"]===nothing
configured_guide_fit(body)=body_energy(body)>CAMP_GUIDE_RULES.min_energy &&
    body.strain<CAMP_GUIDE_RULES.max_strain

# Both walking paths use the ordinary sampled obstacle gradient. The teacher
# alone knows the itinerary. Segment checks include district bounds and radius.
function configured_guide_steer(angle,obstacles)
    obstacles===nothing && return angle
    steering=structure_descent(angle,obstacles,nothing;clearance=CAMP_GUIDE_RULES.clearance)
    steering===nothing ? angle : steering.angle
end

function configured_guide_advance!(teacher,g,w,spec,ground,now,illumination,lighting)
    p=teacher["position"]
    target=g["stops"][g["stage"]]
    dx,dz=target.-p
    d=hypot(dx,dz)
    if d<=1e-6
        g["phase"]=g["stage"]==length(g["stops"]) ? "arrival" : "view"
        push!(g["stops_us"],now)
        return
    end
    heading=atand(dx,dz)
    rays=lateral_obstacles(spec.obstacles,p,heading,"guide:$now";illumination,lighting)
    turn=configured_guide_steer(0.,rays)
    span=min(d,CAMP_GUIDE_RULES.stride)
    for offset in (turn,0.,45.,-45.,90.,-90.)
        q=p.+span.*sincosd(heading+offset)
        movement_clear(w,p,q,ground) || continue
        teacher["position"]=q
        teacher["world"].positions[teacher["internal_actor"]]=q
        g["walking_ticks"]+=1
        return
    end
    g["blocked_ticks"]+=1
end

# One barrier per tick, before any learner selects an action. Readiness is
# earned by the previous ticks, never by iterating through IDS in a lucky order.
function configured_camp_guide_tick!(teacher,maps,states,w,spec,ground,thinking,now,night;
        illumination=1.,lighting=nothing)
    g=get(teacher,"camp_guide",nothing)
    configured_camp_guide_active(g) || return nothing
    rules=CAMP_GUIDE_RULES
    if night || (g["departed_us"]!==nothing && now-g["departed_us"]>=rules.budget_us)
        g["reason"]=night ? "night" : "tour_timeout"
        g["phase"]="interrupted";g["ended_us"]=now
        return nothing
    end
    near(a,p,r)=hypot((w.positions[a].-p)...)<=r && !any(o->segment_hit(w.positions[a],p,o,0.),w.obstacles)
    fit(a)=a in thinking && configured_guide_fit(w.bodies[a])
    landmark(a)=states[a]["camp_landmark"]
    together(r)=all(a->fit(a) && near(a,teacher["position"],r),IDS)
    if g["phase"]=="assembly"
        for a in IDS
            lesson=maps[a]["processing_teaching"]
            lesson["completed_us"]===nothing && continue
            length(lesson["lessons"])==length(PROCESSING_TEACHER_STATION_RULES.kinds) || continue
            get!(g["ready_us"],a,lesson["completed_us"])
        end
        if teacher["status"]=="complete" && length(g["ready_us"])==length(IDS) && together(rules.contact)
            g["departed_us"]=now;g["stage"]=1;g["phase"]="walking"
        end
    elseif g["phase"]=="view"
        if all(a->landmark(a)["stage"]>g["stage"],IDS) && together(rules.contact)
            g["stage"]+=1;g["phase"]="walking"
        end
    elseif g["phase"]=="arrival" && together(rules.contact) &&
            all(a->near(a,Tuple(spec.home),rules.contact),IDS)
        g["ended_us"]=now;g["phase"]="returned"
        for a in IDS
            s=landmark(a)
            s["tour_completed"]=true;s["stage"]=length(CONFIGURED_CAMP_STOPS)
            push!(s["records"],D("us"=>now,"kind"=>"guided_return"))
        end
        return nothing
    end
    if g["phase"]=="walking"
        if together(rules.lead)
            configured_guide_advance!(teacher,g,w,spec,ground,now,illumination,lighting)
        else
            g["regroup_ticks"]+=1
        end
    end
    (course=g,scene=configured_teacher_projection(teacher,w),actor=teacher["actor"])
end

function configured_camp_guide_plan!(frame,s,a,yaw,now,view,at_home,obstacles;
        illumination=1.,lighting=nothing)
    g=frame.course
    assembling=g["phase"]=="assembly"
    p=D("configured_observation"=>true,"method"=>assembling ? "configured_camp_assembly" : "configured_camp_landmark_tour")
    scan(angle)=merge(p,D("action"=>"scan","scan_angle"=>angle))
    if assembling && !haskey(g["ready_us"],a)
        # A held practice stays pending. Looking around may change the observed
        # work context. No new lottery, forced success or recovery by resting.
        return scan(CAMP_GUIDE_RULES.turn)
    end
    peers=social_sight(frame.scene,a,yaw,now;illumination,lighting,peer_ids=(frame.actor,))["peers"]
    peer=isempty(peers) ? nothing : only(peers)
    if g["phase"]=="view" && s["stage"]==g["stage"]
        if peer!==nothing && peer["contact"]
            s["met_guide_at"]=g["stage"]
        end
        # Once gathered, turn away from the guide to find the actual fire.
        if get(s,"met_guide_at",0)==g["stage"]
            return configured_camp_stop_view!(s,g["stage"],now÷1_000_000,view,p)
        end
    end
    if peer===nothing
        s["guide_unseen_ticks"]=get(s,"guide_unseen_ticks",0)+1
        return scan(CAMP_GUIDE_RULES.turn)
    end
    angle=peer["angle"]
    if peer["contact"] && !(g["phase"]=="arrival" && !at_home)
        return scan(assembling ? CAMP_GUIDE_RULES.turn : angle)
    end
    abs(angle)>45 && return scan(angle)
    angle=configured_guide_steer(angle,obstacles)
    merge(p,D("action"=>"walk","direction"=>argmin(abs.(ANGLES.-angle))-1,
        "approach_angle"=>angle,"approach_span"=>CAMP_GUIDE_RULES.stride))
end
