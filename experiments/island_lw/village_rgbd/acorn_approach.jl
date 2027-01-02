# The observation is still a point. Only travel ends at the interaction
# area. Leave distant bearings and other food cues on their ordinary model.
function acorn_reach_estimate!(cue,span=GROVE_STRIDE)
    if cue["distance"]<=GroveEye.SURFACE_RANGE && span>0
        gap=max(0.,cue["distance"]-LW.FOOD_PICKUP_REACH)
        cue["reach_seconds"]=ceil(gap/span)
    end
    cue
end

# Odometry predicts just where to look. A stem association is not evidence
# that a particular nut is still there. Don't let an adjacent stem re-key it.
function acorn_follow_request!(eye,arrival,sec)
    prior=pop!(eye,"fixation",nothing)
    prior===nothing && return
    prior.kind==2 && prior.sec+1==sec && arrival["mode"]=="approach" &&
        arrival["entries"]==prior.episode && arrival["target"]==prior.ref || return
    point=prior.aim.-eye["delta"]
    distance=grove_norm(point)
    0<distance<=GroveEye.SURFACE_RANGE || return
    (;prior.ref,point,yaw=grove_angle(point),down=atand(GroveEye.EYE,distance),
        uncertainty=arrival["estimate"]["uncertainty"])
end

function acorn_reobserve!(frame,tracks,look,photo,heading)
    fruits=grove_read(photo).fruits
    isempty(fruits) && return frame
    error(f)=grove_norm(grove_turn(f.point,look.yaw).-look.point)
    fruit=argmin(error,fruits)
    error(fruit)<=look.uncertainty || return frame
    point=grove_turn(fruit.point,look.yaw)
    right,forward=grove_turn(point,-heading)
    ref=look.ref
    tracks.seen[ref]=point
    cue=GroveEye.D("ref"=>ref,"appearance"=>GroveEye.APP[2],"right"=>right,
        "forward"=>forward,"distance"=>grove_norm(point),"condition"=>0)
    acorn_reach_estimate!(cue)
    visible=sort!(vcat(frame.visible,[cue]);by=v->v["distance"])
    partial=length(visible)>5 || frame.coverage=="partial"
    resize!(visible,min(length(visible),5))
    merge(frame,(;visible,coverage=partial ? "partial" : "complete"))
end

function acorn_refocus!(a,eye,map,positions,heading,stock,now)
    sec=now÷GROVE_SECOND
    arrival=haskey(eye,"detour") ? eye["detour"].arrival : map["goal_arrival"]["food"]
    tracks=GroveEye.TRACKS[a]
    prior=get(eye,"fixation",nothing)
    patch=(haskey(eye,"detour") || FOOD_PURSUIT) && prior!==nothing && prior.kind!=2
    # Ordinary panels can usually see a berry, fruit or shell. Recheck a
    # patch only after it leaves the panels and only against its own track.
    look=patch ? food_look_request!(eye,tracks,arrival,sec,heading) :
        acorn_follow_request!(eye,arrival,sec)
    look===nothing && return false
    start=time_ns()
    parts=GroveEye.visible_parts(GroveEye.PLANTS[],stock,positions,a)
    photo=acorn_floor_photo(GroveEye.BACKEND[],positions[a],look.yaw,parts,look.down)
    frame=patch ? food_look_merge!(GroveEye.CURRENT[a],tracks,photo,look,heading) :
        acorn_reobserve!(GroveEye.CURRENT[a],tracks,look,photo,heading)
    GroveEye.CURRENT[a]=frame
    seen=get(tracks.seen,look.ref,nothing)
    hit=seen!==nothing
    check=(;sec,look.ref,look.yaw,look.down,width=size(photo.image.depth,2),hit,
        predicted=grove_norm(patch ? prior.aim.-eye["delta"] : look.point),
        observed=hit ? grove_norm(seen) : nothing)
    eye["camera"]=(;eye["camera"]...,recheck=check)
    push!(get!(()->NamedTuple[],ACORN_STATS[a],"rechecks"),check)
    FOOT_NS[]+=time_ns()-start
    # A failed confirmation cannot start a pickup. Ordinary inspection of
    # the scene can still supply new evidence.
    hit
end
