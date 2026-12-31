# Four-house RGB-D trial only. Follow an observed food cue independently
# of the motor axis. The last measurement buys one look, never evidence.
const FOOD_PURSUIT=get(ENV,"LW_VILLAGE_TRACK_FOOD","1")=="1"
const FOOD_NECK_STEERING=get(ENV,"LW_VILLAGE_NECK_STEERING","1")=="1"
# Approximate sight heights for the four visual prototypes (APP order, LW).
# Only the direction of the eye depends on these, never reach or identity.
const FOOD_SIGHT_HEIGHT=(.40,.08,1.34,.055)
food_pitch(kind,point)=atand(GroveEye.EYE-FOOD_SIGHT_HEIGHT[kind],grove_norm(point))

function food_fixate!(eye,tracks,sec,episode,ref)
    aim=get(tracks.seen,ref,nothing)
    (aim===nothing || iszero(grove_norm(aim))) && return
    kind=first(tracks.points[ref+1])
    # Limit the neck to the existing frontal half-space. The eyes may
    # briefly see farther to the side than the head can point.
    neck=clamp(grove_angle(grove_turn(aim,-eye["camera"].yaw)),-90.,90.)
    pursuit=(;ref,episode,east=aim[1],north=aim[2],down=food_pitch(kind,aim),neck)
    eye["camera"]=(;eye["camera"]...,pursuit)
    eye["fixation"]=(;ref,episode,sec,kind,aim)
end

# Only a step already chosen to close on this observed food can use
# the neck as its attraction axis. Other routes keep their own heading.
function food_step_angle(camera,plan,goal)
    hasproperty(camera,:pursuit) && goal!==nothing || return
    ref=camera.pursuit.ref
    get(plan,"goal_arrival_target",nothing)==ref && get(goal,"ref",nothing)==ref || return
    plan["action"] in ("walk","run") && !get(plan,"gradient_roll",false) || return
    (get(plan,"question",nothing)=="target_nearer" || get(plan,"method",nothing)=="goal_arrival:food") || return
    camera.pursuit.neck
end

function food_step!(plan,goal,obstacles,structures,w,a,yaw,drag)
    eye=ACORN_EYES[a]
    camera=eye["camera"]
    angle=food_step_angle(camera,plan,goal)
    angle===nothing && return LW.steer_structure!(plan,goal,obstacles,structures,w,a,yaw,drag)
    applied=LW.steer_structure!(plan,goal,obstacles,structures,w,a,yaw,drag;attraction_angle=angle)
    steering=(;support=atand(goal["right"],goal["forward"]),applied,
        angle=applied ? plan["approach_angle"] : nothing,groups=get(plan,"structure_groups",0))
    eye["camera"]=(;camera...,steering)
    applied
end

# Called on every effective approach, not just the first "!" in an episode.
function acorn_track_food!(actor,sec,episode,observed)
    haskey(GroveEye.CURRENT,actor) || return
    food_fixate!(ACORN_EYES[actor],GroveEye.TRACKS[actor],sec,episode,observed["ref"])
end

# Invert pixel_ray for the half of the two panels used by decode. A miss
# inside the normal field is not a reason to sample the same view again.
function food_in_panels(point,kind,heading)
    panel=GroveEye.PANEL
    side,ahead=grove_turn(point,-heading)
    ahead<0 && return false
    lateral,depth=grove_turn((abs(side),ahead),-panel.yaw)
    vertical,axial=grove_turn((FOOD_SIGHT_HEIGHT[kind]-GroveEye.EYE,depth),panel.down)
    span=axial*tand(panel.hfov/2)
    abs(lateral)<=span && 2abs(vertical)<=span
end

function food_look_request!(eye,tracks,arrival,sec,heading)
    prior=pop!(eye,"fixation",nothing)
    prior===nothing && return
    (;ref,episode,kind,aim)=prior
    # If the normal or foot exposure already saw it, use those pixels.
    sec==prior.sec+1 && arrival["mode"]=="approach" && arrival["entries"]==episode &&
        arrival["target"]==ref && !haskey(tracks.seen,ref) || return
    point=aim.-eye["delta"]
    (iszero(grove_norm(point)) || food_in_panels(point,kind,heading)) && return
    (;ref,kind,yaw=grove_angle(point),down=food_pitch(kind,point))
end

# Decode just the sought appearance in a tilted exposure. Reuse the
# multi-pixel test and separate hand/support estimates for acorns.
function food_look_clusters(photo,kind,turn)
    clusters=GroveEye.Cluster[]
    if kind==2
        reading=grove_read(photo;field=true)
        stems=[merge(s,(point=grove_turn(s.point,turn),)) for s in reading.stems]
        fruits=[merge(f,(point=grove_turn(f.point,turn),)) for f in reading.fruits]
        return (;stems,fruits)
    end
    (;image,down,hfov)=photo
    rows,cols=size(image.depth)
    extent=tand(hfov/2)
    sn,cs=sincosd(down)
    for col in 1:cols, row in 1:rows
        t=image.depth[row,col]
        t>0 || continue
        x,y,z=GroveCam.pixel_ray((col-.5)/cols,(row-.5)/rows,extent,sn,cs)
        GroveEye.appearance(image.rgb[row,col],GroveEye.EYE+y*t)==kind || continue
        point=grove_turn((x*t,z*t),turn)
        grove_norm(point)<=12 && GroveEye.accumulate!(clusters,kind,point...)
    end
    foreach(GroveEye.estimate_patch!,clusters)
    (;clusters)
end

function food_look_merge!(frame,tracks,photo,look,heading)
    # Match against the already advanced local tracks in isolation. Do not
    # leak a neighbour, advance odometry twice or clear normal observations.
    local_tracks=GroveEye.Tracks(copy(tracks.points),empty(tracks.seen))
    reading=food_look_clusters(photo,look.kind,look.yaw-heading)
    cues=look.kind==2 ?
        acorn_visible!((visible=Any[],coverage="complete"),local_tracks,reading,heading) :
        GroveEye.edibles!(local_tracks,reading,(0.,0.),heading)
    ref=look.ref
    i=findfirst(v->v["ref"]==ref,cues.visible)
    i===nothing && return frame
    visible=sort!(vcat(frame.visible,[cues.visible[i]]);by=v->v["distance"])
    partial=length(visible)>5 || frame.coverage=="partial" || cues.coverage=="partial"
    resize!(visible,min(length(visible),5))
    tracks.seen[ref]=local_tracks.seen[ref]
    tracks.points[ref+1]=local_tracks.points[ref+1]
    merge(frame,(;visible,coverage=partial ? "partial" : "complete"))
end

function food_pursue!(a,eye,map,positions,heading,stock,sec)
    haskey(eye,"fixation") || return
    tracks=GroveEye.TRACKS[a]
    look=food_look_request!(eye,tracks,map["goal_arrival"]["food"],sec,heading)
    look===nothing && return
    parts=GroveEye.visible_parts(GroveEye.PLANTS[],stock,positions,a)
    (;yaw,down)=look
    hfov=GroveEye.PANEL.hfov
    image=VillageGPU.foot_image!(GroveEye.BACKEND[],positions[a],yaw,parts;down,hfov)
    GroveEye.CURRENT[a]=food_look_merge!(GroveEye.CURRENT[a],tracks,(;image,down,hfov),look,heading)
    recheck=(;yaw,down,width=size(image.depth,2),ref=look.ref,hit=haskey(tracks.seen,look.ref))
    eye["camera"]=(;eye["camera"]...,recheck)
end
