include("../../perception/load.jl")
isdefined(@__MODULE__, :LocalLightingField) || include("local_lighting.jl")
# Near-field visual action category, world units; provisional sensory range.
const PEER_WORK_SIGHT_DISTANCE=4.0
# Sensory approximation: material/handwork appearance, not an exposed timer.
const PEER_WORK_STAGE_SIGHT=(near=1.25,early_end=1/3,late_start=2/3)
function peer_work_appearance(foods,actor)
    foods===nothing && return nothing
    recipe,done=get(foods.progress,actor,(0,0))
    kind=recipe==RDLBody.SALTED_FISH ? RDLBody.FISH_FOOD : Int(recipe)
    kind in RDLBody.FOOD_KIND_IDS || return nothing
    total=RDLBody.FOOD_PROCESS_TICKS[kind];total>0 || return nothing
    fraction=done/total
    fraction<PEER_WORK_STAGE_SIGHT.early_end ? "early" : fraction<PEER_WORK_STAGE_SIGHT.late_start ? "middle" : "late"
end
# World geometry is consumed here only. The decision layer receives a current,
# coarse visual bearing/range and the existing observed peer reference. Identity
# recognition is still an initial ability; this does not infer another's mind.
function social_sight(w,actor,yaw,now;visual_obstacles=w.obstacles,max_distance=12.,half_fov=90.,max_peers=16,expressions=nothing,rho="coarse",attention=nothing,activities=nothing,food_work=nothing,sleeping=(),illumination=AmbientVision.illumination(w.seconds),lighting=nothing,peer_ids=IDS)
    check(actor in IDS,"social_sight_actor")
    check(now isa Integer && !(now isa Bool) && now>=0,"social_sight_time")
    heading=yaw isa AbstractDict ? yaw[actor] : yaw
    check(heading isa Real && isfinite(heading),"social_sight_heading")
    check(max_distance isa Real && isfinite(max_distance) && max_distance>0 &&
        half_fov isa Real && isfinite(half_fov) && 0<half_fov<=180 &&
        max_peers isa Integer && !(max_peers isa Bool) && 1<=max_peers<=64,"social_sight_limits")
    ambient_range=max_distance*AmbientVision.range_factor(:human,illumination)
    p=w.positions[actor];sn,cs=sincosd(heading);peers=Any[]
    # An explicitly projected scene may contain a public stationary demonstrator.
    # The ordinary roster and all sensory gates remain unchanged by default.
    for other in peer_ids
        other==actor && continue
        q=w.positions[other];dx,dz=q[1]-p[1],q[2]-p[2]
        distance=hypot(dx,dz);distance<=max_distance || continue
        peer_visual_range=local_visual_range(lighting,q,illumination,max_distance)
        distance<=peer_visual_range || continue
        forward,right=dx*sn+dz*cs,dx*cs-dz*sn
        angle=distance==0 ? 0. : atand(right,forward)
        abs(angle)<=half_fov || continue
        any(o->segment_hit(p,q,o,0.),visual_obstacles) && continue
        lower,upper=distance<=1.25 ? (0.,1.25) : distance<=2 ? (1.25,2.) :
            distance<=4 ? (2.,4.) : distance<=8 ? (4.,8.) : (8.,Float64(peer_visual_range))
        upper=min(upper,Float64(peer_visual_range))
        appearance_rules=BODY_APPEARANCE_RULES
        resolution=distance<=appearance_rules.near_distance ?
            (attention==other && rho=="fine" ? appearance_rules.attended_steps : appearance_rules.near_steps) : appearance_rules.distant_steps
        emitted_appearance=configured_body_appearance(w.bodies[other])
        observed_appearance=emitted_appearance===nothing ? nothing :
            map(value->round(resolution*value)/resolution,emitted_appearance)
        # Visible distant appearance is coarse; near attended faces can be refined. Quantized
        # appearance never includes reserve, damage, inventory or cause labels.
        face=if distance<=peer_visual_range
            emitted=expressions===nothing ? configured_expression(w.bodies[other]) : expressions[other]
            # Older/custom emissions did not expose fatigue. Missing is unknown,
            # not evidence that the observed person is rested.
            emitted_fatigue=get(emitted,:fatigue,nothing)
            (calm=round(resolution*emitted.calm)/resolution,
             distress=round(resolution*emitted.distress)/resolution,fear=round(resolution*emitted.fear)/resolution,
             fatigue=emitted_fatigue===nothing ? nothing : round(resolution*emitted_fatigue)/resolution)
        else
            nothing
        end
        activity=nothing
        if activities!==nothing && distance<=PEER_WORK_SIGHT_DISTANCE
            signature=get(activities,other,())
            activity=length(signature)<5 ? nothing : signature[3]=="process_food" && signature[5]=="processing" ? "processing" : "not_processing"
        end
        stage=activity=="processing" && (distance<=PEER_WORK_STAGE_SIGHT.near || (rho=="fine" && attention==other)) ? peer_work_appearance(food_work,other) : nothing
        push!(peers,D("ref"=>other,"activity"=>activity,"work_stage"=>stage,"sleeping"=>distance<=PEER_WORK_SIGHT_DISTANCE ? other in sleeping : nothing,"angle"=>clamp(15round(angle/15),-half_fov,half_fov),
            "expression"=>face,
            "body_appearance"=>observed_appearance,
            "range_lower"=>lower,"range_upper"=>upper,"distance"=>(lower+upper)/2,
            "contact"=>distance<=1.25))
    end
    sort!(peers;by=x->(x["distance"],x["ref"]))
    dropped=max(0,length(peers)-max_peers)
    resize!(peers,min(length(peers),max_peers))
    D("actor"=>actor,"source"=>"ob:$now:$actor","capture_us"=>Int(now),
        "coverage"=>dropped==0 ? "complete" : "partial","capacity_dropped"=>dropped,
        # With local light this is only the possible upper bound. Each peer was
        # screened at its own lit position, not at the observer's position.
        "range_limit"=>Float64(lighting===nothing ? ambient_range : max_distance),"half_fov"=>Float64(half_fov),"peers"=>peers)
end
