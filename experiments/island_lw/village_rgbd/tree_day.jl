# Four-house RGB-D experiment only. Camera inputs are the two existing
# exposures. No saved placement, planting order or learned map is imported.
include("tree_sight.jl")
include("tree_landmarks.jl")
include("tree_scene.jl")

const TREE_EXPOSURES=Dict{String,NamedTuple}()
const TREE_DAY_STATS=Dict{String,Dict{Symbol,Int}}()
const TREE_DAY_CHOICES=NamedTuple[]

function reset_tree_day!()
    empty!(TREE_EXPOSURES)
    empty!(TREE_DAY_CHOICES)
    empty!(TREE_DAY_STATS)
    for actor in LW.IDS
        TREE_DAY_STATS[actor]=Dict(k=>0 for k in (:captures,:readings,:multiple,:attached,
            :cue_checks,:multi_checks,:in_bin,:complete,:one_patch,:one_stem,
            :recalls,:no_reference,:references,:home_refs,:inspected,:projected,:context,:offered,:context_offered,
            :pose,:distinct,:ambiguous,:insufficient,:unfamiliar,:conflict,:unlocated,:no_cue,
            :selected,:context_selected,:read_ns,:recall_ns))
    end
end

tree_day_report()=(;actors=TREE_DAY_STATS,choices=TREE_DAY_CHOICES)
function tree_day_capture!(actor,now,images,heading)
    TREE_EXPOSURES[actor]=(;now,images,heading,reading=nothing,prior=nothing)
    TREE_DAY_STATS[actor][:captures]+=1
end

# Compare the profiles in their optical axes, then fuse the observed stem
# positions into ONE layout in the resident's frame, just as for acorn sight.
function binocular_scene(images)
    panel=GroveEye.PANEL
    trees=NamedTuple[]
    for (side,image) in enumerate(images)
        turns=side==1 ? -panel.yaw : panel.yaw
        visible=grove_landmarks((;image,panel.down,panel.hfov))
        previous=length(trees)
        paired=falses(previous)
        for t in visible.trees
            bearing=t.bearing+turns
            abs(bearing)<=90 || continue
            point=t.distance.*sincosd(bearing)
            tree=(;t...,bearing,point)
            k=0
            gap=GROVE_OPTICS.stem_span
            for j in 1:previous
                paired[j] && continue
                distance=grove_norm(trees[j].point.-point)
                if distance<gap
                    k,gap=j,distance
                end
            end
            if k==0
                push!(trees,tree)
            else
                paired[k]=true
                old=trees[k].profile
                if t.profile!==nothing && (old===nothing || t.profile.pixel<old.pixel)
                    trees[k]=tree
                end
            end
        end
    end
    # Use the same colour moments as the camp observer. Do not use faces,
    # boots, flame or the trees under comparison to register the scene.
    moments=PlaceMoments()
    if any(t->t.profile!==nothing,trees)
        place_pixels!(images) do rgb,point,h
            rgb in (0x654635,0xf1c38f) && return
            GroveEye.rgbdiff(rgb,GROVE_OPTICS.bark)<GROVE_OPTICS.bark_delta^2 && return
            GroveEye.rgbdiff(rgb,GroveEye.LEAF_COLOR)<TREE_SIGHT.leaf_delta^2 && return
            n,total,up,sq=get(moments,rgb,(0,0.0im,0.,0.))
            moments[rgb]=(n+1,total+point,up+h,sq+abs2(point)+h^2)
        end
    end
    tree_scene((;trees),place_patches(moments))
end

# The normal LW fan covers 15-degree bins. A feature describes a visible
# surface, while the stem estimate is its centre. Never split a merged cue
# into several votes or match a foreground wall to a trunk behind it.
function tree_bin(f,tree)
    f["color"]==tree.color && first(f["azimuth"])<=tree.bearing<=last(f["azimuth"]) &&
        abs(f["distance"]-tree.distance)<=GROVE_OPTICS.stem_span+tree.distance*tand(tree.half_angle)
end

function tree_day_observe!(memory,obs,now;home,food)
    actor=memory["actor"]
    frame=TREE_EXPOSURES[actor]
    @assert frame.now==now && obs["source"]=="ob:$now:$actor"
    if !isempty(ACORN_EYES[actor]["reading"].stems)
        tick=time_ns()
        stats=TREE_DAY_STATS[actor]
        reading=binocular_scene(frame.images)
        stats[:readings]+=1
        stats[:multiple]+=count(t->t.profile!==nothing,reading.trees)>=2
        # Keep an image beside each distinguishable patch. This does not
        # add a colour, change the graph key, or confer a goal on that node.
        features=copy(obs["features"])
        attached=0
        for (i,t) in enumerate(reading.trees)
            t.profile===nothing && continue
            bins=findall(f->tree_bin(f,t),features)
            length(bins)==1 || continue
            j=only(bins)
            count(other->tree_bin(features[j],other),reading.trees)==1 || continue
            scene=(anchors=reading.anchors,layout=reading.layout,focus=reading.groups[i])
            detail=(rgbd=t.profile,scene=scene,observed_us=now)
            features[j]=merge(features[j],LW.D("tree_view"=>detail))
            attached+=1
        end
        prior=nothing
        if attached>0
            # A second look in the same coarse scene can replace a slot.
            # Compare against its previous contents for this decision only.
            key=LW.mb_scene(obs;abstraction=get(memory,"scene_abstraction","standard"))
            if key!==nothing
                node=get(memory["nodes"],key.key,nothing)
                if node!==nothing && haskey(node,"tree_views")
                    prior=(node=key.key,views=copy(node["tree_views"]))
                end
                if node!==nothing || length(memory["nodes"])<LW.MB_MAP_NODE_LIMIT
                    stats[:attached]+=attached
                    obs=merge(obs,LW.D("features"=>features))
                end
            end
        end
        TREE_EXPOSURES[actor]=(;frame...,reading,prior)
        stats[:read_ns]+=time_ns()-tick
    end
    LW.mb_observe!(memory,obs,now;home,food)
end

function current_tree_cue(pool,move,obs,reading,i;checks=nothing)
    tree=reading.trees[i]
    any(f->tree_bin(f,tree),obs["features"]) || return nothing
    checks===nothing || (checks[:in_bin]+=1)
    patches=LW.landmark_patches(obs,tree.color)
    patches===nothing && return nothing
    checks===nothing || (checks[:complete]+=1)
    overlaps(p,t)=t.color==tree.color && abs(p["angle"]-t.bearing)<=p["width"]/2
    seen=filter(p->overlaps(p,tree),patches)
    length(seen)==1 || return nothing
    checks===nothing || (checks[:one_patch]+=1)
    patch=only(seen)
    count(t->overlaps(patch,t),reading.trees)==1 || return nothing
    checks===nothing || (checks[:one_stem]+=1)
    index=findfirst(c->c["kind"]=="shape" && c["label"]==tree.color &&
        c["angle"]==patch["angle"] && LW.cue_walk_direction(c,move)!==nothing,pool.items)
    index===nothing ? nothing : pool.items[index]
end

# This is a camera operation only. Shoot the same pose after consuming the
# regular batch. Neither this pose nor the world arrays go to the matcher.
function detailed_tree_picture(frame,actor,positions,stock)
    panel=GroveEye.PANEL
    parts=GroveEye.visible_parts(GroveEye.PLANTS[],stock,positions,actor)
    images=ntuple(2) do side
        yaw=frame.heading+(side==1 ? -panel.yaw : panel.yaw)
        VillageGPU.foot_image!(GroveEye.BACKEND[],positions[actor],yaw,parts;
            down=panel.down,hfov=panel.hfov)
    end
    binocular_scene(images)
end

function tree_day_links!(memory,obs,pool,move,goal,now,positions,stock)
    actor=memory["actor"]
    frame=TREE_EXPOSURES[actor]
    @assert frame.now==memory["current_us"]==now
    reading=frame.reading
    stats=TREE_DAY_STATS[actor]
    stats[:cue_checks]+=1
    (reading===nothing || count(t->t.profile!==nothing,reading.trees)<2) && return nothing
    stats[:multi_checks]+=1
    # Count individual profiles only up to the first actionable cue. A
    # later reprojection must not count again as a fresh opportunity.
    any(i->reading.trees[i].profile!==nothing &&
        current_tree_cue(pool,move,obs,reading,i;checks=stats)!==nothing,eachindex(reading.trees)) || return nothing
    stats[:recalls]+=1
    tick=time_ns()
    try
        # Actual direct sightings and successful channels for this goal.
        # Never reuse the newly attached exposure as its own reference.
        terminals=LW.mb_channel_terminals(memory,goal)
        refs=recall_landmarks(memory,goal;terminals,before=now,prior=frame.prior)
        stats[:references]+=length(refs)
        if isempty(refs)
            stats[:no_reference]+=1
            return nothing
        end
        goal=="home" && (stats[:home_refs]+=length(refs))
        width=size(first(frame.images).depth,2)
        capture(w)=w==width ? reading : detailed_tree_picture(frame,actor,positions,stock)
        attention=attend_landmarks(capture,memory,goal,move,now;
            refs,width,read_view=identity,compare=scene_comparison)
        stats[:inspected]+=attention.inspected
        current=attention.current
        links=LW.D()
        for (ref,match) in zip(refs,attention.after)
            stats[match.status]+=1
            stats[:pose]+=match.context!==nothing
            match.status==:distinct || continue
            cue=current_tree_cue(pool,move,obs,current,match.index)
            if cue===nothing
                stats[:no_cue]+=1
                continue
            end
            link=link_landmark!(links,cue,ref,match,goal)
            link===nothing && continue
            link["context"]=match.context!==nothing
            route=get(terminals,ref.node,nothing)
            route===nothing || (link["chunk"]=route.chunk)
        end
        stats[:projected]+=length(links)
        stats[:context]+=count(link->link["context"],values(links))
        links
    finally
        stats[:recall_ns]+=time_ns()-tick
    end
end

function tree_day_choice!(actor,now,goal,candidates,plan)
    is_tree(p)=p!==nothing && haskey(p,"mb_goal_cue") && get(p["mb_goal_cue"],"kind",nothing)=="tree_view"
    stats=TREE_DAY_STATS[actor]
    for option in candidates
        is_tree(option) || continue
        stats[:offered]+=1
        stats[:context_offered]+=option["mb_goal_cue"]["context"]
    end
    is_tree(plan) || return
    link=plan["mb_goal_cue"]
    @assert link["goal"]==goal && link["source"]=="ob:$now:$actor"
    stats[:selected]+=1
    stats[:context_selected]+=link["context"]
    push!(TREE_DAY_CHOICES,(;actor,sec=now÷GROVE_SECOND,goal,angle=plan["cue_angle"],
        context=link["context"],gain=link["gain"],node=link["node"],chunk=link["chunk"]))
end
