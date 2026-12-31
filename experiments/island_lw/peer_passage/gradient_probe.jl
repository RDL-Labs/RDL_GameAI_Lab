# Included in Main with outing.jl. Only the copied day driver calls this hook.
include("../../../src/body/contact_pain.jl")
include("../../../src/lw/decision/relative_motion.jl")
include("../../../src/lw/learning/avoidance.jl")
const gradient_rules=configured_peer_gradient(BODY_ACTION,HUMAN_COLLISION_RADIUS;enabled=true)
const peer_observations=Dict{String,NamedTuple}()
const peer_steps=NamedTuple[]
function reset_gradient!()
    empty!(peer_observations)
    empty!(peer_steps)
end

# Only in the disposable copy: finish the three late target steering
# adjustments before peer steering, so forecasts see the executed direction.
function order_peer_steering!(root)
    path=joinpath(root,"src/lw/simulation/day.jl")
    code=read(path,String)
    anchor(s)=first(only(findall(s,code)))
    hook=anchor("# Four-house peer steering")
    targets=anchor("            if haskey(plan,\"learning_target\")")
    finish=first(findprev("        end",code,anchor("# Ordered action resolution")))
    @assert hook < anchor("plans[a]=plan") < targets < finish
    block=code[targets:prevind(code,finish)]
    @assert all(occursin(k,block) for k in ("camp_trade_target","house_target"))
    write(path,code[1:prevind(code,hook)],"\n",block,code[hook:prevind(code,targets)],code[finish:end])
end

function load_gradient_probe(hooks=();before_load="",before_motion="",steering="""
    Main.gradient_walk!(a,sec,plan,yaw[a],get(social_views,a,nothing),
        get(ground_receipts,a,nothing),ground_models[a]["structures"];motion=peer_motion)
    """)
    load_outing_probe(hooks;before_load="order_peer_steering!(trial_root)\n"*before_load,steering="""
        # Four-house peer steering
        $before_motion
        peer_motion=Main.movement_intent(plan,Main.gradient_rules,
            climbs===nothing ? nothing : climbs[a],w.bodies[a].damage)
        $steering
        """)
end

# The physical action determines stride and steering capabilities. Purpose
# and target never exempt a moving actor. Climbing has discrete landings.
function movement_intent(plan,rules,climbs=nothing,damage=0.)
    rules===nothing && return nothing
    action=plan["action"]
    if action=="climb"
        climbs===nothing && return nothing
        i=plan["direction"]+1
        row=climbs[i]
        row["clear"] && row["cost"]!==nothing && row["distance"]>0 || return nothing
        return (heading=LW.ANGLES[i],span=row["distance"],climbs=climbs)
    end
    action in ("walk","run") || return nothing
    # Use the proposed step checked by day.jl, as in the walk-only trial.
    # The body still applies mobility exactly once during execution.
    full=action=="run" ? BODY_ACTION.run_distance*(1-damage) : rules.step
    span=min(full,get(plan,"approach_span",Inf))
    span>0 || return nothing
    heading=get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1])
    (;heading,span,climbs=nothing)
end

# Positions and velocities are in the observer's (right, forward) frame.
# A stationary peer need not have moved merely because we walked, turned
# or crossed a quantization boundary. Only unmatched motion is extrapolated.
function peer_estimate(p,old,receipt,rules)
    direction=sincosd(p["angle"])
    d=Float64(p["distance"])
    velocity=(0.,0.)
    if old!==nothing && receipt!==nothing
        r=old[1]-receipt["right"]
        f=old[2]-receipt["forward"]
        sn,cs=sincosd(receipt["yaw"])
        x,z=r*cs-f*sn,r*sn+f*cs
        dist=hypot(x,z)
        bearing=rem(atand(x,z)-p["angle"],360,RoundNearest)
        # Nearest point of the observed band and angular bin to the old
        # projection. A jump of band centres alone is not a speed estimate.
        projected=clamp(dist,p["range_lower"],p["range_upper"])
        angle=p["angle"]+clamp(bearing,-rules.bearing_half_bin,rules.bearing_half_bin)
        dx,dz=projected.*sincosd(angle).-(x,z)
        limit=get(rules,:max_step,rules.step)
        factor=limit/max(limit,hypot(dx,dz))
        velocity=(factor*dx,factor*dz)
        d=(d+projected)/2
    end
    (;id=p["ref"],position=d.*direction,velocity,near=p["contact"])
end

function observed_peers!(a,sight,receipt,rules)
    old=get(peer_observations,a,nothing)
    if sight===nothing || isempty(sight["peers"])
        delete!(peer_observations,a)
        return NamedTuple[]
    end
    now=sight["capture_us"]
    follows=old!==nothing && receipt!==nothing && receipt["before_us"]==old.time &&
        receipt["after_us"]==now && receipt["actor"]==a
    tracks=[peer_estimate(p,follows ? get(old.points,p["ref"],nothing) : nothing,
        receipt,rules) for p in sight["peers"]]
    peer_observations[a]=(;time=now,points=Dict(t.id=>t.position for t in tracks))
    tracks
end

# Discount the closest straight-line approach by the radial closing time.
# There is no activation radius, cone or lookup of the peer's actual plan.
function peer_pressure(track,step,rules)
    if get(rules,:relative,false)
        return relative_approach(track.position,track.velocity,step,rules.diameter,
            rules.step,rules.lookahead;proximity=get(rules,:speed_only,false) ? 0. : rules.loss).pressure
    end
    x,z=track.position
    dx,dz=step.-track.velocity
    toward=x*dx+z*dz
    toward>0 || return 0.
    gap2=(x*dz-z*dx)^2/(dx^2+dz^2)
    time=(x^2+z^2)/toward
    rules.loss/((1+gap2/rules.diameter^2)^2*(1+(time/rules.lookahead)^2))
end

# A visible body has a surface even when extrapolation suggests it will
# move away. Both estimates concern the same encounter, so count it once.
function peer_cost(track,step,rules,terrain)
    predicted=peer_pressure(track,step,rules)
    rules.body_obstacle || return predicted
    center=hypot((track.position.-step)...)
    surface=max(0.,center-rules.diameter/2)
    # Only broaden the observed surface field. The impact forecast and
    # physical discs retain the original diameter, even for strangers.
    margin=get(track,:space_margin,0.)
    clearance=terrain===nothing ? LW.RHO_DEFAULT_CLEARANCE : terrain.clearance
    reach=terrain===nothing ? clearance : terrain.range
    obstacle=LW.rho_boundary_repulsion(surface,clearance,reach+margin)
    max(obstacle,predicted)
end

function gradient_choices(tracks,heading,span,terrain,rules;climbs=nothing,observe_option=nothing,
                          sensations=(),memory=nothing,action=nothing)
    # The original walk already contains the terrain correction. Charge
    # only additional surface cost or lost road support for changing it.
    function surface(point)
        terrain===nothing && return 0.
        field=LW.rho_local_potential(terrain,point,heading)
        field.repulsion-field.road
    end
    intended=span.*sincosd(heading)
    original=surface(intended)
    function evaluate(option)
        turn,pace=option
        step=span*pace.*sincosd(heading+turn)
        pain=ContactPain.cost(sensations,step)
        visual=sum(t->peer_cost(t,step,rules,terrain),tracks;init=0.)
        risk=visual+pain
        extra=max(0.,surface(step)-original)
        # H belongs to this manoeuvre. No visible pressure, no recall.
        H=memory===nothing || visual<=0 ? 0. : avoidance_H(memory,avoidance_key(action,option))
        penalty=H*min(visual,rules.step)
        field=LW.relational_transition(0.,span*pace*cosd(turn);cost=risk+extra+penalty)
        result=(;field...,risk,extra,pain,H,penalty)
        observe_option===nothing || observe_option(option,step,result)
        result
    end
    if climbs!==nothing
        # A jump cannot stop midway. An unavailable side is no better
        # than the original landing and cannot enter the side lottery.
        straight=LW.relational_best(evaluate,((0.,1.),))
        function landing(sign)
            options=((LW.ANGLES[r["direction"]+1]-heading,1.) for r in climbs
                if r["clear"] && r["cost"]!==nothing && r["distance"]==span &&
                   sign*(LW.ANGLES[r["direction"]+1]-heading) in rules.angles)
            something(LW.relational_best(evaluate,options),straight)
        end
        return (;straight,left=landing(-1),right=landing(1))
    end
    straight=LW.relational_best(evaluate,((0.,pace) for pace in rules.paces))
    lateral(sign)=LW.relational_best(evaluate,((sign*turn,pace) for turn in rules.angles
        for pace in rules.paces if pace>0))
    (;straight,left=lateral(-1),right=lateral(1))
end

# Keep the learned side only as a preference between useful alternatives.
# Continue evaluating every visible step, even while a pass is in progress.
function gradient_choice!(a,sec,choices,side,span,heading,yaw,peer,rules;observe_distribution=nothing)
    state=outing[]
    straight=choices.straight
    best=max(choices.left.field.expected,choices.right.field.expected)
    best<=straight.field.expected && return straight
    scale=span*(1-cosd(first(rules.angles)))
    options=filter(c->choices[Symbol(c["method"])].field.expected>straight.field.expected,
        side_candidates(side,OUTING_MODE))
    for c in options
        c["priority"]+=(choices[Symbol(c["method"])].field.expected-best)/scale
    end
    pending=get(state.pending,a,nothing)
    if pending!==nothing
        # Reuse a near-tie choice, not a new random draw every second.
        key=Symbol(pending.attempt.side)
        kept=choices[key]
        selected=kept.field.expected>straight.field.expected &&
            kept.field.expected+scale>=best ? kept :
            choices.left.field.expected>choices.right.field.expected ? choices.left : choices.right
        if peer===nothing || pending.peer!=peer.id || selected!==kept
            delete!(state.near,a) # no clear attribution of success to the first side
        end
        return selected
    end
    name=choose_method!(side.loop,options,sec;observe_distribution)["method"]
    if peer===nothing
        # Touch alone carries no identity to which a pass can be attributed.
        resolve_method!(side.loop,sec,nothing,nothing;creditable=false)
        return choices[Symbol(name)]
    end
    stats=side.experience[name]
    attempt=(;side=name,source=sec,expected=(1+stats.passed)/(2+stats.executed))
    selected=choices[Symbol(name)]
    state.near[a]=peer.id
    state.pending[a]=(;peer=peer.id,attempt,axis=sincosd(yaw+heading),
        turn=first(selected.candidate),travel=0.,gradient=true)
    selected
end

function gradient_walk!(a,sec,plan,yaw,sight,receipt,structures;audit=nothing,rules=gradient_rules,
                        motion=movement_intent(plan,rules),observe_option=nothing,observe_distribution=nothing,
                        sensations=(),space_for=nothing,memory=nothing)
    state=outing[]
    memory===nothing || avoidance_sight!(memory,sec+1,sight)
    tracks=observed_peers!(a,sight,receipt,rules)
    pending=get(state.pending,a,nothing)
    if pending!==nothing
        if any(t->t.id==pending.peer,tracks)
            state.near[a]=pending.peer
        else
            # Drop only this peer's open choice before evaluating others.
            # Losing sight supplies no pass/failure evidence.
            close_pass!(state,a,sec,:unknown,pending.travel)
        end
    end
    isempty(tracks) && isempty(sensations) && return
    motion===nothing && return
    if space_for!==nothing
        # Resolve a profile once per currently seen peer, never per option.
        tracks=[merge(t,(space_margin=space_for(t.id),)) for t in tracks]
    end
    (;heading,span,climbs)=motion
    intended=span.*sincosd(heading)
    terrain=if haskey(plan,"rho_source") && structures!==nothing
        LW.rho_local_field(structures["observation"];span)
    end
    pressures=[peer_cost(t,intended,rules,terrain) for t in tracks]
    visual=sum(pressures;init=0.)
    risk=visual+ContactPain.cost(sensations,intended)
    peer=isempty(tracks) || (visual==0 && risk>0) ? nothing : tracks[argmax(pressures)]
    if risk>0
        choices=gradient_choices(tracks,heading,span,terrain,rules;climbs,observe_option,sensations,
            memory,action=plan["action"])
        selected=gradient_choice!(a,sec,choices,state.people[a].side,span,heading,yaw,peer,rules;
            observe_distribution)
        turn,pace=selected.candidate
        if memory!==nothing && visual>0
            step=span*pace.*sincosd(heading+turn)
            begin_avoidance!(memory,sec+1,plan["action"],selected.candidate,tracks,step,rules)
        end
        if climbs===nothing
            turn!=0 && (plan["approach_angle"]=heading+turn)
            pace!=1 && (plan["approach_span"]=span*pace)
        elseif turn!=0
            plan["direction"]=findfirst(==(heading+turn),LW.ANGLES)-1
        end
        remaining=selected.field.risk
    else
        turn,pace,remaining=0.,1.,0.
    end
    push!(peer_steps,(;a,t=sec+1,turn,pace,risk,remaining,near=peer!==nothing && peer.near,
        multiple=length(tracks)>1,velocity=any(t->hypot(t.velocity...)>0,tracks)))
    audit===nothing || audit(tracks,pressures,peer,risk>0 ? choices : nothing,span)
end

function gradient_summary(positions)
    changed=[s for s in peer_steps if s.turn!=0 || s.pace!=1]
    moved(s)=begin
        i=findfirst(==(s.a),LW.IDS)
        positions[s.t][i]!=positions[s.t+1][i]
    end
    (;visible=length(peer_steps),closing=count(s->s.risk>0,peer_steps),
        changed=length(changed),outside=count(s->!s.near,changed),
        multiple=count(s->s.multiple,changed),moving_estimate=count(s->s.velocity,changed),
        half=count(s->s.pace==.5,changed),hold=count(s->s.pace==0,changed),
        blocked=count(s->s.pace>0 && !moved(s),changed),
        left=count(s->s.turn<0,changed),right=count(s->s.turn>0,changed))
end
