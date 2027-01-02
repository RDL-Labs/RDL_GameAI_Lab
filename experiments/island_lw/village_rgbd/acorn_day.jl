# Four-house GPU trial only. The learner receives pictures and ego-motion.
# A bark match can bias a search step or buy another exposure, never a pickup.
include("acorn_transfer.jl")

const ACORN_EYES=Dict{String,LW.D}()
const ACORN_STATS=Dict{String,LW.D}()
const LESSON_NS=Ref(UInt64(0))
const FOOT_NS=Ref(UInt64(0))
# Opt-in for the central-vs-shifted comparison only.
const ACORN_LOOK_AROUND=Ref(false)
const ACORN_APPROACH=Ref(false)
const ACORN_GOAL_REPLAY=Ref(false)

function acorn_reset!()
    LESSON_NS[]=FOOT_NS[]=0
    empty!(ACORN_EYES)
    empty!(ACORN_STATS)
end

function acorn_prepare!(maps)
    start=time_ns()
    for a in LW.IDS
        pupil=LW.mb_map_state(a)
        demonstration=grove_lesson!(pupil,configured_acorn_lesson(;enabled=true))
        practice=grove_run!(pupil,demonstration.scene)
        @assert demonstration.teacher_count==1 && practice.picked==1 && practice.inventory==[ACORN_PRESET]
        # Never copy the plot's stock, trace, clock, trial, site or instructor body.
        dest=LW.processing_observation_state!(maps[a],GATHER)
        @assert isempty(dest["relations"])
        dest["relations"]=deepcopy(LW.processing_observation_state!(pupil,GATHER)["relations"])
        learned=grove_relation(maps[a])
        ACORN_EYES[a]=LW.D("trees"=>LW.D[],"walk"=>nothing)
        ACORN_STATS[a]=LW.D("demonstrations"=>learned["demonstrations"],
            "practice_picks"=>learned["self_successes"],"tree_frames"=>0,"approach_steps"=>0,
            "front_hits"=>0,"looks"=>0,"foot_hits"=>0,"attempts"=>0,"successes"=>0,"inspections"=>Any[])
        GroveEye.ACORN_CONTACT[] && (ACORN_STATS[a]["pickup_log"]=NamedTuple[])
    end
    LESSON_NS[]+=time_ns()-start
end

acorn_report()=(;lesson_seconds=LESSON_NS[]*1e-9,foot_seconds=FOOT_NS[]*1e-9,actors=ACORN_STATS)
function grove_turn(point,angle)
    sn,cs=grove_axis(angle)
    r,f=point
    (r*cs+f*sn,f*cs-r*sn)
end
include("food_pursuit.jl")
include("acorn_approach.jl")
include("acorn_detour.jl")

# Use overlapping panels as two estimates, not two disjoint lists of
# centroids. Each estimate of a central stem can fall on the other side.
function acorn_panel!(stems,fruits,reading,turn)
    left_count=length(stems)
    matched=falses(left_count)
    for stem in reading.stems
        point=grove_turn(stem.point,turn)
        abs(grove_angle(point))<=90 || continue
        other=0
        gap=GROVE_OPTICS.stem_span
        for j in 1:left_count
            matched[j] && continue
            d=grove_norm(stems[j].point.-point)
            if d<gap
                gap=d
                other=j
            end
        end
        if other==0
            push!(stems,merge(stem,(;point)))
        else
            matched[other]=true
            # Prefer the more complete cross-section, without changing
            # the bearing of an object visible in only one panel.
            stem.diameter>stems[other].diameter && (stems[other]=merge(stem,(;point)))
        end
    end
    for fruit in reading.fruits
        point=grove_turn(fruit.point,turn)
        abs(grove_angle(point))<=90 && push!(fruits,merge(fruit,(;point)))
    end
end

function acorn_capture!(a,images,obs,delta,heading)
    # Replace the old patch rule only for acorns. Don't let a single distant
    # brown pixel create a food memory or count as a second vote.
    filter!(b->b.kind!=2,obs.clusters)
    eye=ACORN_EYES[a]
    eye["delta"]=delta
    # Actual exposure, before decisions can change yaw or schedule another
    # resolution. The main yaw bisects the two panels, not the travel vector.
    eye["camera"]=(yaw=heading,down=GroveEye.PANEL.down,width=size(first(images).depth,2),foot=nothing)
    for track in eye["trees"]
        track["offset"]=track["offset"].-delta
    end
    stems=NamedTuple[]
    fruits=NamedTuple[]
    panel=GroveEye.PANEL
    for (i,image) in enumerate(images)
        reading=grove_read((;image,panel.down,panel.hfov);field=true)
        turn=i==1 ? -panel.yaw : panel.yaw
        acorn_panel!(stems,fruits,reading,turn)
    end
    eye["reading"]=(;stems,fruits)
    eye["walk"]=nothing
    isempty(stems) || (ACORN_STATS[a]["tree_frames"]+=1)
    isempty(fruits) || (ACORN_STATS[a]["front_hits"]+=1)
end

# Viewer telemetry only. CURRENT is cleared by capture! on every tick, even
# when everyone is asleep. Never carry an old pose into a missing exposure.
function acorn_gaze(ids,current)
    map(a->haskey(current,a) ? ACORN_EYES[a]["camera"] : nothing,ids)
end

function acorn_record_gaze!()
    frames[end]=(;last(frames)...,gaze=acorn_gaze(LW.IDS,GroveEye.CURRENT))
end

function acorn_track!(tracks,point,heading)
    offset=grove_turn(point,heading)
    best=GROVE_OPTICS.stem_span
    index=0
    for (i,row) in enumerate(tracks)
        gap=grove_norm(row["offset"].-offset)
        if gap<best
            best=gap
            index=i
        end
    end
    if index==0
        push!(tracks,LW.D("inspection"=>LW.forecast_difference_state()))
        index=length(tracks)
    end
    tracks[index]["offset"]=offset
    index
end

function acorn_interest!(eye,map,heading)
    reading=eye["reading"]
    look=nothing
    for stem in reading.stems
        ref=acorn_track!(eye["trees"],stem.point,heading)
        episode=eye["trees"][ref]
        rows=grove_options(map,reading,[("tree:$ref",stem)],false,episode)
        choice=argmax(r->r["priority"],rows)
        if choice["act"]=="walk"
            old=eye["walk"]
            if old===nothing || old["priority"]<choice["priority"]
                eye["walk"]=choice
            end
        elseif choice["act"]=="look_down" && (look===nothing || choice["priority"]>look.choice["priority"])
            look=(;choice,episode)
        end
    end
    look
end

# Keep one track per estimated support. With contact enabled the selected
# target's bearing and range both refer to its nearest measured fruit.
function acorn_visible!(frame,tracks,reading,heading;contact=GroveEye.ACORN_CONTACT[])
    isempty(reading.fruits) && return frame
    clusters=GroveEye.Cluster[]
    aims=Dict{Tuple{Float64,Float64},Tuple{Float64,Float64}}()
    for fruit in reading.fruits
        point=fruit.point
        if !isempty(reading.stems)
            gap(s)=grove_norm(s.point.-fruit.point)
            stem=argmin(gap,reading.stems)
            gap(stem)<=GROVE_REACH && (point=stem.point)
        end
        if haskey(aims,point)
            contact && grove_norm(fruit.point)<grove_norm(aims[point]) && (aims[point]=fruit.point)
            continue
        end
        aims[point]=fruit.point
        push!(clusters,GroveEye.Cluster(2,point...,fruit.pixels,grove_norm(point)))
    end
    # Odometry was already applied by the regular pair of panels.
    ordinary=copy(tracks.seen)
    nuts=GroveEye.edibles!(tracks,(;clusters),(0.,0.),heading)
    for v in nuts.visible
        aim=aims[(v["right"],v["forward"])]
        tracks.seen[v["ref"]]=grove_turn(aim,heading)
        if contact
            v["right"],v["forward"]=aim
            v["distance"]=grove_norm(aim)
            ACORN_APPROACH[] && acorn_reach_estimate!(v)
        end
    end
    merge!(tracks.seen,ordinary)
    visible=sort!(vcat(frame.visible,nuts.visible);by=v->v["distance"])
    partial=length(visible)>5 || frame.coverage=="partial" || nuts.coverage=="partial"
    resize!(visible,min(length(visible),5))
    merge(frame,(;visible,coverage=partial ? "partial" : "complete"))
end

function acorn_floor_photo(backend,position,yaw,parts,down)
    hfov=GroveEye.PANEL.hfov
    image=VillageGPU.foot_image!(backend,position,yaw,parts;down,hfov)
    (;image,down,hfov)
end

# Additional sensor exposure after all ordinary GPU panels were consumed.
# No simulated action is inserted or skipped. An obscured floor is unknown.
function acorn_focus!(ids,maps,positions,yaw,stock,now)
    for a in ids
        eye=ACORN_EYES[a]
        if ACORN_APPROACH[] && acorn_refocus!(a,eye,maps[a],positions,yaw[a],stock,now)
            continue
        end
        reading=eye["reading"]
        look=acorn_interest!(eye,maps[a],yaw[a])
        if look!==nothing
            start=time_ns()
            stem=look.choice["stem"]
            angle=grove_angle(stem.point)
            parts=GroveEye.visible_parts(GroveEye.PLANTS[],stock,positions,a)
            down=grove_relation(maps[a])["view"].down
            foot_yaw=yaw[a]+angle
            photo=acorn_floor_photo(GroveEye.BACKEND[],positions[a],foot_yaw,parts,down)
            foot=(yaw=foot_yaw,down=down,width=size(photo.image.depth,2))
            if hasproperty(photo,:periphery)
                foot=(;foot...,photo.hfov,surround=size(photo.periphery.image.depth,2),
                    surround_hfov=photo.periphery.hfov)
            end
            floor=grove_read(photo)
            if ACORN_LOOK_AROUND[]
                projected=(point=(0.,grove_norm(stem.point)),)
                scan=grove_look_around(photo,floor,projected,look.choice["expected"],
                        look.episode["inspection"]["H"]) do offset
                    acorn_ground_patch(GroveEye.BACKEND[],positions[a],foot_yaw,parts,down,offset)
                end
                floor=scan.reading
                foot=(;foot...,scan.shifts)
            end
            eye["camera"]=(;eye["camera"]...,foot)
            fruits=[merge(f,(point=grove_turn(f.point,angle),)) for f in floor.fruits]
            nearby=grove_nearby(stem,(;fruits))
            look.episode["look_expected"]=look.choice["expected"]
            known=grove_inspect!(look.episode,stem,(;fruits,floor.floor_pixels),now)
            stat=ACORN_STATS[a]
            stat["looks"]+=1
            stat["foot_hits"]+=!isempty(nearby)
            inspection=(;sec=now÷GROVE_SECOND,range=grove_norm(stem.point),
                known,nuts=length(nearby),H=look.episode["inspection"]["H"])
            if ACORN_LOOK_AROUND[]
                inspection=(;inspection...,expected=look.choice["expected"],foot.shifts)
            end
            push!(stat["inspections"],inspection)
            reading=(;reading.stems,fruits=vcat(nearby,reading.fruits))
            FOOT_NS[]+=time_ns()-start
        end
        GroveEye.CURRENT[a]=acorn_visible!(GroveEye.CURRENT[a],GroveEye.TRACKS[a],reading,yaw[a])
        # With approach enabled, acorn_refocus! already consumes the fixation (including fruit).
        FOOD_PURSUIT && !ACORN_APPROACH[] && food_pursue!(a,eye,maps[a],positions,yaw[a],stock,now÷GROVE_SECOND)
    end
end

function acorn_directions!(a,candidates)
    # One best relation modifies existing feasible steps. No new vote per
    # tree, no new method identity, no replacement of a chosen action.
    walk=ACORN_EYES[a]["walk"]
    walk===nothing && return
    angle=grove_angle(walk["stem"].point)
    for c in candidates
        c["action"]=="walk" || continue
        gain=walk["priority"]*cosd(angle-LW.ANGLES[c["direction"]+1])
        c["priority"]+=gain
        c["grove_gain"]=gain
    end
end

function acorn_decision!(a,sec,visible,returning,phase,arrival,approaching,plan,load)
    for v in visible
        v["appearance"]==GroveEye.APP[2] || continue
        ref=v["ref"]
        stride=get(plan,"food_stride",nothing)
        row=(;sec,ref,load,phase,returning,approaching,probe=haskey(ACORN_EYES[a],"goal_probe"),
            mode=arrival["mode"],target=arrival["target"],travel=get(v,"reach_seconds",nothing),
            distance=v["distance"],remaining=max(0.,v["distance"]-LW.FOOD_PICKUP_REACH),
            H=arrival["H"],action=plan["action"],method=get(plan,"method",nothing),
            rule=get(plan,"configured_rule",nothing),stride)
        push!(get!(()->NamedTuple[],ACORN_STATS[a],"decisions"),row)
    end
end

function acorn_receipt!(a,map,plan,status,foods,sec)
    stats=ACORN_STATS[a]
    plan["action"]=="pickup" && pop!(ACORN_EYES[a],"goal_probe",nothing)
    status=="picked_up" && pop!(ACORN_EYES[a],"fixation",nothing)
    if plan["action"]=="walk" && status=="performed" && get(plan,"grove_gain",0.)>0
        stats["approach_steps"]+=1
    end
    plan["action"]=="pickup" || return
    ref=plan["food_ref"]
    aimed=first(GroveEye.TRACKS[a].points[ref+1])==2
    stats["attempts"]+=aimed
    success=status=="picked_up" && last(foods.inventory[a])==ACORN_PRESET
    stats["successes"]+=success
    if aimed
        if GroveEye.ACORN_CONTACT[]
            aim=get(GroveEye.TRACKS[a].seen,ref,nothing)
            push!(stats["pickup_log"],(;sec,ref,rule=get(plan,"configured_rule",nothing),
                observed=aim===nothing ? nothing : grove_norm(aim),status))
        end
        relation=grove_relation(map)
        if success
            LW.processing_self_success!(relation,1.)
        else
            relation["self_failures"]+=1
        end
    end
end
