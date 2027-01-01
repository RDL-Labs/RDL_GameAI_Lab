# A single current RGB-D exposure. First group the observed bark band,
# then assign other samples by horizontal distance in the viewer's frame.
# Neither the render list nor the direction of a remembered tree is used.
function grove_landmarks(photo)
    stems=grove_read(photo;field=true).stems
    parts=[CartesianIndex{2}[] for _ in stems]
    clusters=GroveEye.Cluster[]
    (;image,down,hfov)=photo
    rows,cols=size(image.depth)
    extent=tand(hfov/2)
    sn,cs=sincosd(down)
    for pixel in CartesianIndices(image.depth)
        t=image.depth[pixel]
        t>0 && isfinite(t) || continue
        color=image.rgb[pixel]
        color in (GroveCam.GROUND_COLOR,GroveCam.SKY_COLOR) && continue
        row,col=Tuple(pixel)
        x,y,z=GroveCam.pixel_ray((col-.5)/cols,(row-.5)/rows,extent,sn,cs)
        h=GroveEye.EYE+y*t
        observed=(x*t,z*t)
        if GroveEye.appearance(color,h)==5
            GroveEye.accumulate!(clusters,5,observed...)
            continue
        end
        h>first(GROVE_OPTICS.trunk_band) || continue
        GroveEye.rgbdiff(color,GROVE_OPTICS.bark)<GROVE_OPTICS.bark_delta^2 ||
            GroveEye.rgbdiff(color,GroveEye.LEAF_COLOR)<TREE_SIGHT.leaf_delta^2 || continue
        # Two optical spans cover an overhanging crown. Equidistant pixels
        # cannot be assigned to either stem from this observation.
        best=(2GROVE_OPTICS.stem_span)^2
        index=0
        for (i,stem) in enumerate(stems)
            error=sum(abs2,observed.-stem.point)
            if error<best
                best=error
                index=i
            elseif error==best
                index=0
            end
        end
        index>0 && push!(parts[index],pixel)
    end
    trees=map(eachindex(stems)) do i
        stem=stems[i]
        bearing=grove_angle(stem.point)
        distance=grove_norm(stem.point)
        clipped=any(p->p[2] in (1,cols) || p[1]==1,parts[i])
        profile=clipped ? nothing : tree_signature(photo;samples=parts[i],bearing)
        (;bearing,distance,profile,color=GroveEye.hue(stem.color),
            half_angle=atand(stem.diameter/2,distance))
    end
    (;trees,hearth=GroveEye.camp((;clusters)))
end

# Use the ordinary tree_views slots alongside the coarse scene. A query
# cannot overwrite a detailed reference with a currently unresolved tree.
function landmark_frame(reading,actor,now;remember=false)
    features=LW.D[]
    for tree in reading.trees
        (;bearing,distance,half_angle)=tree
        feature=LW.D("color"=>tree.color,"azimuth"=>[bearing-half_angle,bearing+half_angle],
            "distance"=>distance,"range_band"=>distance<=8 ? "near" : distance<=24 ? "mid" : "far")
        if remember && tree.profile!==nothing
            feature["tree_view"]=(rgbd=tree.profile,)
        end
        push!(features,feature)
    end
    if reading.hearth!==nothing
        fire=reading.hearth
        angle=atand(fire["right"],fire["forward"])
        push!(features,LW.D("color"=>"red","azimuth"=>[angle,angle],
            "distance"=>fire["distance"],"range_band"=>"near"))
    end
    LW.D("features"=>features,"source"=>"ob:$now:$actor","coverage"=>"complete")
end

function remember_landmark!(memory,photo,now)
    reading=grove_landmarks(photo)
    obs=landmark_frame(reading,memory["actor"],now;remember=true)
    LW.mb_observe!(memory,obs,now;home=reading.hearth!==nothing)
end

function recall_landmarks(memory,goal;terminals=LW.D(),before=nothing,prior=nothing)
    connections=LW.mb_goal_seeds(memory,goal,terminals)
    references=NamedTuple[]
    for (node,strength) in connections
        strength>0 || continue
        views=prior!==nothing && prior.node==node ? prior.views : get(memory["nodes"][node],"tree_views",nothing)
        views===nothing && continue
        for view in values(views)
            hasproperty(view,:rgbd) || continue
            before!==nothing && get(view,:observed_us,before)>=before && continue
            push!(references,(;node,strength,profile=view.rgbd,scene=get(view,:scene,nothing)))
        end
    end
    references
end

# Local optical tolerance (LW per component) and price of an extra
# exposure in units of the goal relation. Same price at every bearing.
const LANDMARK_LOOK=(residual_pixels=1.,cost=GROVE_LOOK_COST)

function landmark_measurements(reference,reading)
    profiles=[tree.profile for tree in reading.trees]
    errors=[p===nothing ? Inf : tree_difference(p,reference.profile) for p in profiles]
    (;profiles,errors)
end

function landmark_comparison(reference,reading,measurements=landmark_measurements(reference,reading))
    (;profiles,errors)=measurements
    match=tree_match(reference.profile,profiles;distances=errors)
    empty_result=(;status=:insufficient,index=nothing,benefit=0.,confidence=0.)
    match.status==:insufficient && return empty_result
    best=minimum(errors)
    compatible=Int[]
    for (i,p) in enumerate(profiles)
        p===nothing && continue
        pixel=max(p.pixel,reference.profile.pixel)
        # No forced identification when none of the outlines is plausible.
        rms=errors[i]/sqrt(length(tree_features(p)))
        rms<=LANDMARK_LOOK.residual_pixels*pixel &&
            errors[i]-best<=TREE_SIGHT.edge_uncertainty_px*pixel && push!(compatible,i)
    end
    isempty(compatible) && return merge(empty_result,(status=:unfamiliar,))
    if match.status==:distinct && match.nearest in compatible
        pixel=max(reference.profile.pixel,profiles[match.nearest].pixel)
        return (;status=:distinct,index=match.nearest,benefit=0.,
            confidence=exp(-best/(sqrt(length(tree_features(reference.profile)))*pixel)))
    end
    # Estimate the reduction of uncertainty using only today's footprint,
    # the optics and the resolution of the remembered example.
    coarse=maximum(i->profiles[i].pixel,compatible)
    predicted=max(reference.profile.pixel,coarse*first(GroveEye.WIDTHS)/last(GroveEye.WIDTHS))
    benefit=reference.strength*(1-1/length(compatible))*max(0.,1-predicted/coarse)
    merge(empty_result,(;status=:ambiguous,benefit))
end

function attend_landmarks(capture,memory,goal,move,now;cost=LANDMARK_LOOK.cost,
                          read_view=grove_landmarks,compare=landmark_comparison,
                          refs=recall_landmarks(memory,goal),width=first(GroveEye.WIDTHS))
    low,high=GroveEye.WIDTHS
    initial=read_view(capture(width))
    before=[compare(r,initial) for r in refs]
    # All competing hypotheses share the same image. Do not add up the
    # value of duplicate memories or consult the high-res view in advance.
    feasible=!isempty(before) && any(initial.trees) do t
        cue=LW.D("approach"=>true,"distance"=>t.distance,"angle"=>t.bearing)
        LW.cue_walk_direction(cue,move)!==nothing
    end
    benefit=feasible && width==low ? maximum((row.benefit for row in before);init=0.) : 0.
    plan=LW.relational_best((low,high)) do width
        width==low ? LW.relational_transition(0.,0.) :
            LW.relational_transition(0.,benefit;cost)
    end
    inspected=plan.candidate==high
    current=inspected ? read_view(capture(high)) : initial
    after=inspected ? [compare(r,current) for r in refs] : before
    (;actor=memory["actor"],goal,now,refs,before,after,current,inspected,benefit,cost=plan.field.cost)
end

# Attach the evidence to a currently visible patch, never to a world tree.
# An unresolved association is no reason to suppress normal exploration.
function landmark_options!(memory,goal,attention,move,now;H=0.,threshold=2.)
    (memory["actor"],goal,now)==(attention.actor,attention.goal,attention.now) ||
        throw(ArgumentError("landmark exposure does not belong to this decision"))
    reading=attention.current
    obs=landmark_frame(reading,memory["actor"],now)
    LW.mb_observe!(memory,obs,now;home=reading.hearth!==nothing)
    pool=LW.observed_cues(obs,nothing,nothing,move,nothing,obs["source"];level=0,goal_recall=true)
    links=LW.D()
    for (reference,match) in zip(attention.refs,attention.after)
        match.status==:distinct || continue
        tree=reading.trees[match.index]
        # A merged colour patch is not a unique pointing direction.
        cues=filter(c->c["kind"]=="shape" && c["label"]==tree.color &&
            isapprox(c["angle"],tree.bearing;atol=eps(180.)),pool.items)
        length(cues)==1 || continue
        cue=only(cues)
        link_landmark!(links,cue,reference,match,goal)
    end
    stats=LW.cue_stats()
    activation=LW.mb_cue_activation(memory,pool,move,goal,H,threshold,now,stats;shape_links=links)
    LW.cue_candidates!(stats,pool,move,H,threshold;activation)
end

function link_landmark!(links,cue,reference,match,goal)
    strength=reference.strength*match.confidence
    key=cue["key"]
    haskey(links,key) && links[key]["strength"]>=strength && return
    links[key]=LW.D("goal"=>goal,"source"=>cue["source"],"label"=>cue["label"],
        "node"=>reference.node,"chunk"=>nothing,"strength"=>strength,
        "confidence"=>match.confidence,"gain"=>log1p(strength),"kind"=>"tree_view")
    links[key]
end
