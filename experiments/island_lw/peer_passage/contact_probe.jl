# Local LW only. A simultaneous world pass after the last choice, before
# committing distance, ground traces, receipts, or updating any experience.
include("gradient_compare.jl")
include("gradient_probe.jl")
include("../../../src/lw/world/body_contact.jl")

function install_contact!(root)
    path=joinpath(root,"src/lw/simulation/day.jl")
    code=read(path,String)
    step_anchor="d=min(d,get(plan,\"approach_span\",d))"
    climb_anchor="expected=climbs[a][plan[\"direction\"]+1]"
    write_position="w.positions[a]=(p[1]+s*d,p[2]+c*d);distance[a]+=d"
    @assert length(findall(step_anchor,code))==length(findall(climb_anchor,code))==1
    @assert length(findall(write_position,code))==2
    # Keep climbing discrete. A conflicting landing is blocked before
    # charging the climb, never turned into a landing inside an obstacle.
    code=replace(code,climb_anchor=>climb_anchor*"\n                Main.climb_blocked(a) && (actual[\"clear\"]=false)")
    at=first(only(findall(step_anchor,code)))
    last_write=last(findnext(write_position,code,at))
    replacement="""
    $step_anchor
                    w.positions[a],d=Main.commit_contact(a,p,s,c,d)
                    distance[a]+=d"""
    write(path,code[1:prevind(code,at)],replacement,code[nextind(code,last_write):end])
end

function load_contact_probe()
    load_gradient_probe(("sections=harvest_sleep ? Dict"=>
        """if hasproperty(Main.outing[], :observe_geometry)
            if sec==0 && hasproperty(Main.outing[].observe_geometry,:lesson)
                Main.outing[].observe_geometry.lesson(mb_maps)
            end
            Main.outing[].observe_geometry.view(sec,w,yaw,high,food,stock,moves,social_views,homes,
                base_resistance_at,visual_illumination,local_lighting,skyline_mode)
        end
        """,
        "camp_break=configured_camp_break!("=>"""
        # Matched local comparison only. Hold other residents on their
        # baseline observation policy, without replaying or forcing actions.
        if hasproperty(Main.outing[], :observe_geometry)
            focus_actor=get(Main.outing[].observe_geometry,:focus_actor,nothing)
            focus_actor!==nothing && a!=focus_actor && (entry_context=nothing)
            if hasproperty(Main.outing[].observe_geometry,:delivery_gates) && carry_to_store
                push!(Main.outing[].observe_geometry.delivery_gates,(;sec,actor=a,at_home,at_store,
                    wake=a in house_woken_ids,pending=haskey(pending,a),busy=house_busy,interrupted=a in house_delivery_interrupts))
            end
        end
        """,
        "if house_target[\"distance\"]<=HOUSE_IDLE_RULES.direct_range"=>"""
        if hasproperty(Main.outing[], :observe_geometry) && hasproperty(Main.outing[].observe_geometry,:house)
            Main.outing[].observe_geometry.house(sec,a,plan,moves[a]["energy"]["rows"],
                lateral_views[a],ground_continuity ? ground_models[a]["structures"] : nothing,w)
        end
        """,
        "configured_house_approach!(plan,house_target,"=>"""
        if hasproperty(Main.outing[], :observe_geometry)
            Main.outing[].observe_geometry.direct(sec,w,a,yaw[a],plan,base_resistance_at)
            # Experimental control only. Restore the former unconditional
            # near-house redirect, keeping the new geometry fully solid.
            Main.outing[].observe_geometry.legacy && (check_house_path=false)
        end
        """,
        "sample_span=get(plan,\"approach_span\","=>"""
        if hasproperty(Main.outing[], :observe_geometry)
            Main.outing[].observe_geometry.step(sec,a,p,q,clear,plan)
        end
        """,
        "daily_cargo_before=w.inventory[a]"=>"""
        if hasproperty(Main.outing[], :observe_geometry) && hasproperty(Main.outing[].observe_geometry,:storage)
            Main.outing[].observe_geometry.storage(:before,sec,a,w,stores,foods,cargo,mb_maps,plan,nothing)
        end
        """,
        "sig=(phase,leg,action,get(plan,\"target\",nothing),status,get(plan,\"method\",nothing)"=>"""
        if hasproperty(Main.outing[], :observe_geometry) && hasproperty(Main.outing[].observe_geometry,:storage)
            Main.outing[].observe_geometry.storage(:after,sec,a,w,stores,foods,cargo,mb_maps,plan,status,storage_stats["home_activity"])
        end
        """,
        "w.seconds=sec+1"=>
        "Main.contact_frame!(sec,w,plans,yaw,base_resistance_at,resistance_at,low,high)\n        ",);
        before_load="""install_contact!(trial_root)
        isdefined(Main,:install_village_rgbd!) && Main.install_village_rgbd!(trial_root)
        """,before_motion="""
        Main.configured_running_step!(plan,a,sec+1,get(Main.outing[],:running,nothing))
        """,steering="""
        Main.contact_steer!(a,sec,plan,yaw[a],get(social_views,a,nothing),
            get(ground_receipts,a,nothing),ground_models[a]["structures"],peer_motion,
            relations===nothing ? nothing : relations[a])
        """)
end

function contact_state(seed,setting)
    merge(outing_state(seed,false),(;setting_contact=setting,
        touches=setting===nothing ? nothing : Set{Tuple{String,String}}(),
        sensed=Dict{String,Vector{NamedTuple}}(),resolved=NamedTuple[],
        steering=Dict{Tuple{Int,String},NamedTuple}()))
end

# The sensor input is only the last bodily sample in the actor's frame,
# with no associated identity, position or intended movement of another.
function contact_steer!(a,sec,plan,yaw,sight,receipt,structures,motion,owner=nothing)
    samples=get(outing[].sensed,a,())
    fixture=get(outing[],:running,nothing)
    active=fixture!==nothing && fixture.relative && sec+1>=fixture.t
    rules=active ? merge(gradient_rules,(relative=true,max_step=fixture.max_step,
        speed_only=fixture.speed_only)) : gradient_rules
    memory=active ? outing[].avoidance[a] : nothing
    memory===nothing || avoidance_sight!(memory,sec+1,sight)
    spacing=get(outing[],:personal_space,nothing)
    space_for=spacing===nothing ? nothing : spacing(sec+1,owner)
    if hasproperty(outing[],:passage)
        @assert spacing===nothing
        space_for=outing[].passage.observe(sec+1,owner,sight,memory)
    end
    options=NamedTuple[]
    function record(option,step,field)
        turn,pace=option
        row=(;turn,pace,progress=motion.span*pace*cosd(turn),visual=field.risk-field.pain,
            field.pain,field.extra,score=field.expected)
        push!(options,active ? merge(row,(;field.H,field.penalty)) : row)
    end
    function record_motion(tracks,pressures,peer,choices,span)
        outing[].tracks[(sec+1,a)]=tracks
    end
    count_before=length(peer_steps)
    gradient_walk!(a,sec,plan,yaw,sight,receipt,structures;motion,sensations=samples,rules,memory,
        audit=fixture===nothing ? nothing : record_motion,observe_option=record,space_for)
    evaluated=length(peer_steps)>count_before
    turn,pace=evaluated ? (last(peer_steps).turn,last(peer_steps).pace) :
        motion===nothing ? (nothing,nothing) : (0.,1.)
    paid=isempty(options) ? 0. : only(o for o in options if (o.turn,o.pace)==(turn,pace)).pain
    outing[].steering[(sec+1,a)]=(;id=a,action=plan["action"],method=get(plan,"method",nothing),
        yaw,heading=motion===nothing ? nothing : motion.heading,turn,pace,
        pain=sum(s->s.level,samples;init=0.),paid,samples,options)
end

# Reproduce day.jl's planned stride including body limits and terrain.
# step is a pure prediction here. Only day.jl commits the body update.
function proposed_stride(w,a,plan,yaw,base,ground,low,high)
    action=get(plan,"action",nothing)
    action in ("walk","run","climb") || return (delta=BodyContact.STILL,yaw=yaw,climb=false)
    climb=action=="climb"
    angle=LW.ANGLES[plan["direction"]+1]
    turn=climb ? angle : get(plan,"approach_angle",angle)
    after=mod(yaw+turn+180,360)-180
    s,c=sincos(deg2rad(after))
    if climb
        d=LW.climb_sample(w,a,yaw,plan["direction"],low,high,base)["distance"]
    else
        p=w.positions[a]
        b=w.bodies[a]
        run=action=="run"
        stride=run ? BODY_ACTION.run_distance : BODY_ACTION.walk_distance
        span=get(plan,"approach_span",run ? stride*(1-b.damage) : stride)
        clear=LW.movement_clear(w,p,(p[1]+s*span,p[2]+c*span),base)
        sample=get(plan,"approach_span",stride*(1-b.damage))
        resistance=(run ? base : ground)((p[1]+s*sample/2,p[2]+c*sample/2))
        _,_,d,_=LW.step(b,action,w.inventory[a],resistance,clear)
        d=min(d,get(plan,"approach_span",d))
    end
    (;delta=(s*d,c*d),yaw=after,climb)
end

function contact_frame!(sec,w,plans,yaw,base,ground,low,high)
    state=outing[]
    rules=state.setting_contact
    points=[w.positions[a] for a in LW.IDS]
    strides=[proposed_stride(w,a,get(plans,a,nothing)===nothing ? D() : plans[a],
        yaw[a],base,ground,low,high) for a in LW.IDS]
    velocities=[s.delta for s in strides]
    blocked=Set{Int}()
    local result
    empty!(state.sensed)
    if rules===nothing
        paths=[[p,p.+v] for (p,v) in zip(points,velocities)]
        result=(;paths,times=[0.,1.],travel=[hypot(v...) for v in velocities],impacts=NamedTuple[])
    else
        empty!(state.touches)
        clear=(_,p,q)->LW.movement_clear(w,p,q,base)
        while true
            result=BodyContact.solve(points,velocities,gradient_rules.diameter;clear)
            conflicts=[k for hit in result.impacts for k in (hit.i,hit.j)
                if strides[k].climb && velocities[k]!=BodyContact.STILL]
            isempty(conflicts) && break
            union!(blocked,conflicts)
            for k in conflicts
                velocities[k]=BodyContact.STILL
            end
        end
        for hit in result.impacts
            for (i,j,normal) in ((hit.i,hit.j,hit.normal),(hit.j,hit.i,.-hit.normal))
                a=LW.IDS[i]
                push!(state.touches,(a,LW.IDS[j]))
                rules.pain || continue
                sample=ContactPain.sensation(normal,strides[i].yaw,hit.speed,rules.reference_speed)
                push!(get!(() -> NamedTuple[],state.sensed,a),sample)
            end
        end
    end
    push!(state.resolved,(;result...,velocities,blocked))
end

climb_blocked(a)=findfirst(==(a),LW.IDS) in last(outing[].resolved).blocked

function commit_contact(a,p,s,c,d)
    frame=last(outing[].resolved)
    i=findfirst(==(a),LW.IDS)
    @assert first(frame.paths[i])==p && frame.velocities[i]==(s*d,c*d)
    # Keep unaltered steps bit-for-bit even if another pair split the tick.
    if !any(e->i in (e.i,e.j),frame.impacts)
        return (p[1]+s*d,p[2]+c*d),d
    end
    last(frame.paths[i]),frame.travel[i]
end
