# 暫定固定。501日目の実験コピーのみで読み込む。continue_walk は既定で false。
# 判断中の静止を、実行済み歩行の見込み内だけ直進に置き換える。前回の観測と
# 自己移動量だけで予測。世界の位置・障害物は物理決済に使い、MBへは渡さない。
# 将来は動作の持続と割り込みを共通の実行系へ移す。通常のLWには接続しない。
# gradient_roll の観測寿命、到達距離、進捗の下限。ray は既存の歩行観測の長さ。
const ASYNC_WALK_LIMITS=(age_us=8_000_000, arrival=1.25, min_gain=.01, fraction=.25, ray=1.)
mutable struct AsyncStride
    forecast::Union{Nothing,NamedTuple}
    shifted_from::Union{Nothing,NTuple{2,Float64}}
    shifted_to::Union{Nothing,NTuple{2,Float64}}
    steps::Int
    travel::Float64
    gaps::Int
    stops::Dict{String,Int}
    kinds::Dict{String,Int}
end
configured_async_stride()=AsyncStride(nothing,nothing,nothing,0,0.,0,Dict{String,Int}(),Dict{String,Int}())
function configured_stride_stop!(stride,reason)
    stride.stops[reason]=get(stride.stops,reason,0)+1
    stride.forecast=nothing
    false
end

# Work only in the observed frame. A turn towards a cue is applied once.
# Without a point, the sole prediction is the sampled clear one-unit ray.
function configured_stride_forecast(plan,move,home,targets,phase,now)
    plan["action"]=="walk" && phase in ("exploration","return") || return nothing
    (get(plan,"safety",false) || get(plan,"configured_observation",false) ||
        haskey(plan,"mb_edge") || haskey(plan,"mb_route") || haskey(plan,"mb_chunk")) && return nothing
    leg=plan["purpose_family"]
    leg in ("food","home") || return nothing
    index=plan["direction"]+1
    row=move["energy"]["rows"][index]
    row["clear"] && row["status"]=="performed" || return nothing
    angle=get(plan,"approach_angle",ANGLES[index])
    speed=min(row["distance"],get(plan,"approach_span",Inf))
    speed>0 || return nothing
    cue=get(plan,"cue_kind","")
    if cue in ("shape","sky") && get(plan,"cue_distance",nothing)!==nothing
        bearing=plan["cue_angle"]-angle
        forward=plan["cue_distance"]*cosd(bearing)
        side=plan["cue_distance"]*sind(bearing)
        kind="landmark"
    elseif get(plan,"question","")=="target_nearer"
        target=leg=="home" ? home : isempty(targets) ? nothing : first(targets)
        (target===nothing || get(target,"distance_estimated",false) ||
            !haskey(target,"forward") || !haskey(target,"right")) && return nothing
        sn,cs=sincosd(angle)
        forward=cs*target["forward"]+sn*target["right"]
        side=cs*target["right"]-sn*target["forward"]
        kind=leg
    else
        # Do not extrapolate past the measured segment or turn this into a goal.
        angle==ANGLES[index] || return nothing
        forward=ASYNC_WALK_LIMITS.ray
        side=0.
        kind="ray"
    end
    (;kind,leg,phase,now,forward,side,speed,load=row["load"])
end

# Move the observed stationary target into the frame at execution. Between
# capture and delivery only straight motion was possible, so yaw is unchanged.
function configured_stride_accept!(stride,prediction,origin,heading,position)
    stride.forecast=nothing
    if stride.shifted_from===nothing
        @assert origin==position
        return prediction
    end
    @assert stride.shifted_from==origin && stride.shifted_to==position
    prediction===nothing && return nothing
    prediction.kind=="ray" && return nothing
    sn,cs=sincosd(heading)
    # The submitted walk can choose a new heading relative to the observed pose.
    dx,dz=position.-origin
    merge(prediction,(forward=prediction.forward-dx*sn-dz*cs,side=prediction.side-dx*cs+dz*sn))
end

function configured_stride_progress(forecast,distance)
    limits=ASYNC_WALK_LIMITS
    before=hypot(forecast.forward,forecast.side)
    after=hypot(forecast.forward-distance,forecast.side)
    arrival=forecast.kind=="ray" ? 0. : limits.arrival
    before<=arrival && return "arrival"
    forecast.kind=="ray" && distance>forecast.forward && return "ray_end"
    before-after>=max(limits.min_gain,limits.fraction*min(forecast.speed,before-arrival)) ||
        return "shortfall"
    nothing
end

function configured_stride_begin!(stride,forecast,status,actual_distance)
    stride.forecast=nothing
    (forecast===nothing || status!="performed") && return
    reason=configured_stride_progress(forecast,actual_distance)
    reason===nothing || return configured_stride_stop!(stride,reason)
    stride.forecast=merge(forecast,(forward=forecast.forward-actual_distance,))
end

function configured_stride_tick!(stride,w,a,yaw,phase,now,base_ground,ground,wear,wear_us,dry,
        home,distance,max_radius,plans,counts,previous,events)
    forecast=stride.forecast
    forecast===nothing && return false
    limits=ASYNC_WALK_LIMITS
    forecast.phase==phase || return configured_stride_stop!(stride,"phase")
    now-forecast.now<=limits.age_us || return configured_stride_stop!(stride,"age")
    w.inventory[a]==forecast.load || return configured_stride_stop!(stride,"load")
    body=w.bodies[a]
    span=RDLBody.BODY_ACTION.walk_distance
    origin=w.positions[a]
    sn,cs=sincos(deg2rad(yaw))
    endpoint=origin.+(sn*span,cs*span)
    movement_clear(w,origin,endpoint,base_ground) || return configured_stride_stop!(stride,"blocked")
    half=span*(1-body.damage)/2
    resistance=ground(origin.+(sn*half,cs*half))
    next_body,status,travel,_=step(body,"walk",w.inventory[a],resistance,true)
    status=="performed" || return configured_stride_stop!(stride,"body")
    reason=configured_stride_progress(forecast,travel)
    reason===nothing || return configured_stride_stop!(stride,reason)
    # Retain one step of room for the outstanding answer close to the goal.
    forecast.kind!="ray" && hypot(forecast.forward-travel,forecast.side)<=limits.arrival &&
        return configured_stride_stop!(stride,"near")
    destination=origin.+(sn*travel,cs*travel)
    if stride.shifted_from===nothing
        stride.shifted_from=origin
    else
        @assert stride.shifted_to==origin
    end
    stride.shifted_to=destination
    stride.steps+=1
    stride.travel+=travel
    stride.kinds[forecast.kind]=get(stride.kinds,forecast.kind,0)+1
    stride.forecast=merge(forecast,(forward=forecast.forward-travel,))
    w.bodies[a]=next_body
    w.positions[a]=destination
    distance[a]+=travel
    max_radius[a]=max(max_radius[a],hypot((destination.-home)...))
    wear===nothing || tread!(wear,"op:$now:$a",a,origin,destination,wear_us;walkable=dry)
    plans[a]=D("action"=>"walk","purpose_family"=>forecast.leg)
    counts[a]["walk"]=get(counts[a],"walk",0)+1
    sig=(phase,forecast.leg,"walk",nothing,"performed",nothing,nothing,nothing,"async_walk")
    if get(previous,a,nothing)!=sig
        push!(events,D("us"=>now,"actor"=>a,"phase"=>phase,"purpose_family"=>forecast.leg,
            "action"=>"walk","status"=>"performed","method"=>nothing,"target"=>nothing,
            "direction"=>nothing,"selection_mode"=>nothing,"configured_rule"=>"async_walk"))
        previous[a]=sig
    end
    true
end

# A delayed command is still one executed action. Never create a one-step
# graph edge or infer success of that command from earlier movement.
function configured_stride_gap!(stride,map,observed_us,now)
    @assert observed_us<now
    receipt=get(map,"receipt",nothing)
    receipt===nothing || (receipt["now"]=observed_us)
    link=get(get(map,"exploration_relations",nothing)===nothing ? D() : map["exploration_relations"],"pending",nothing)
    link!==nothing && link["now"]==now && (link["now"]=observed_us)
    stride.gaps+=1
    stride.shifted_from=nothing
    stride.shifted_to=nothing
end
