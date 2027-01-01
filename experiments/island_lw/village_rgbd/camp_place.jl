# Local four-house probe. Inputs are the owner's forward RGB-D pair,
# observed flame, and executed self-motion. Complex plane = right + i*forward.
# Provisional visual scales in LW. Keep the village (visual near band)
# separate from the smaller area for considering an exchange.
const PLACE_OPTICS=(village=8., range=12., surface_min=.10, min_pixels=3, spread=.75)

const PlaceMoments=Dict{UInt32,Tuple{Int,ComplexF64,Float64,Float64}}

# Retain a frame relative to the first observed flame and the observer's
# heading at that instant. No absolute position, compass or other observer.
place_learner()=(motion=LW.home_distance_state(),angle=Ref(0.),first_us=Ref{Union{Int,Nothing}}(nothing))

function place_learning_frame!(learner,now,flame,right,forward,turn)
    place_move!(learner,now,right,forward,turn)
    LW.observe_home_distance!(learner.motion,flame)
    learner.motion["known"] || return nothing
    if isnothing(learner.first_us[])
        learner.first_us[]=now
    else
        learner.angle[]+=turn
    end
    origin=complex(learner.motion["right"],learner.motion["forward"])
    (;rotation=cispi(-learner.angle[]/180),origin)
end

function place_pixels!(emit,images;reach=PLACE_OPTICS.range)
    # Pool the colours of compact surfaces, not object IDs. The same material
    # spread over the whole forest is a poor reference. Exclude the detected
    # flame and clothing so they cannot count again as stationary landmarks.
    for (side,image) in enumerate(images)
        optics=PairEyes.OPTICS[size(image.depth,2)][side]
        for i in eachindex(image.depth)
            depth=image.depth[i]
            depth>0 || continue
            x,y,z,angle,_=optics[i]
            (side==1 ? -90<=angle<0 : 0<=angle<=90) || continue
            height=PairEyes.EYE+y*depth
            height>PLACE_OPTICS.surface_min || continue
            observed=complex(x,z)*depth
            abs(observed)<=reach || continue
            rgb=image.rgb[i]
            PairEyes.appearance(rgb,height)==0 || continue
            emit(rgb,observed,height)
        end
    end
end

function place_surfaces!(groups,images,rotation,origin)
    place_pixels!(images) do rgb,observed,height
        point=(observed-origin)*rotation
        n,total,up,squares=get(groups,rgb,(0,0.0im,0.,0.))
        groups[rgb]=(n+1,total+point,up+height,squares+abs2(point)+height^2)
    end
    groups
end

function place_patches(groups::PlaceMoments;minimum_samples=PLACE_OPTICS.min_pixels)
    patches=Dict{UInt32,Tuple{ComplexF64,Float64}}()
    for (rgb,(n,total,up,squares)) in groups
        n>=minimum_samples || continue
        variance=squares/n-abs2(total/n)-(up/n)^2
        variance<=PLACE_OPTICS.spread^2 && (patches[rgb]=(total/n,up/n))
    end
    patches
end

place_patches(images)=place_patches(place_surfaces!(PlaceMoments(),images,1.,0.0im))

function place_recall(memory,visible)
    (memory===nothing || isempty(memory)) && return nothing
    # Each separated pair proposes a rotation. Its support is the consistency
    # of ALL shared patches with a single offset, once per colour.
    scale=PLACE_OPTICS.spread
    common=sort!(collect(intersect(keys(visible),keys(memory))))
    old=[memory[c][1] for c in common]
    current=[visible[c][1] for c in common]
    height_gap=[visible[c][2]-memory[c][2] for c in common]
    best=nothing
    for i in eachindex(common),j in 1:i-1
        baseline=old[i]-old[j]
        observed=current[i]-current[j]
        min(abs(baseline),abs(observed))>2scale || continue
        rotation=sign(observed/baseline)
        offsets=current.-rotation.*old
        center=(offsets[i]+offsets[j])/2
        strength=map(eachindex(common)) do k
            max(0.,1-(abs2(offsets[k]-center)+height_gap[k]^2)/scale^2)
        end
        strength[i]*strength[j]>0 || continue
        support=sum(strength)
        best!==nothing && best.support>=support && continue
        estimate=sum(strength.*offsets)/support
        best=(;support,estimate,rotation,matched=count(>(0),strength),width=scale/sqrt(support))
    end
    best
end

function place_boundary(sources,radius)
    isempty(sources) && return (state="unknown",inside=0.,outside=0.)
    inside=outside=total=0.
    for cue in sources
        delta=radius-abs(cue.point)
        evidence=delta/hypot(delta,cue.width)
        weight=1/cue.width^2
        inside+=weight*max(0.,evidence)
        outside+=weight*max(0.,-evidence)
        total+=weight
    end
    place_balance(inside/total,outside/total)
end

function place_balance(inside,outside)
    # Neither missing support nor a tie is positive evidence for outside.
    unknown=max(0.,1-inside-outside)
    state=abs(inside-outside)<=unknown ? "unknown" : inside>outside ? "inside" : "outside"
    (;state,inside,outside)
end

function place_observe!(owner,flame,visible;area=nothing)
    motion=owner.motion
    scene=place_recall(owner.memory,visible)
    sources=NamedTuple{(:point,:width),Tuple{ComplexF64,Float64}}[]
    # A fresh flame replaces the old bearing of the SAME flame. Recall and
    # motion are never fed back as additional observations for learning.
    if flame!==nothing
        LW.observe_home_distance!(motion,flame)
    end
    # Use a remembered scene alone only during a gap. The same visual
    # association in consecutive frames is not an independent second vote.
    previous=nothing
    if motion["known"] && (motion["anchors"]>0 || scene===nothing)
        push!(sources,(point=complex(motion["right"],motion["forward"]),width=motion["uncertainty"]))
        flame===nothing && (previous=abs(first(sources).point))
    end
    if scene!==nothing
        push!(sources,(point=scene.estimate,width=scene.width))
    end
    village=place_boundary(sources,PLACE_OPTICS.village)
    if area!==nothing
        # The same picture can support both memories. It should never
        # cast two independent votes, or create a bearing to the hearth.
        inside=max(village.inside,area.familiarity*area.certainty)
        total=max(1.,inside+village.outside)
        village=place_balance(inside/total,village.outside/total)
    end
    # Do not average opposite bearings into a fictitious nearby hearth.
    weights=[1/c.width^2 for c in sources]
    distance=isempty(sources) ? nothing : sum(weights[i]*abs(sources[i].point) for i in eachindex(sources))/sum(weights)
    bearing=isempty(sources) ? nothing : sources[argmax(weights)].point
    if motion["anchors"]==0 && scene!==nothing
        # Retain a measured scene for self-motion, never an already fused posterior.
        motion["known"]=true
        motion["forward"]=imag(scene.estimate)
        motion["right"]=real(scene.estimate)
        motion["uncertainty"]=scene.width
    end
    near=village.state=="inside" && distance!==nothing && distance<=LW.CAMP_TRADE_NEAR
    record=(;village...,near,distance,
        flame=flame===nothing ? nothing : flame["distance"],
        previous,
        scene=scene===nothing ? nothing : abs(scene.estimate),
        matched=scene===nothing ? 0 : scene.matched)
    (;record=hasproperty(owner,:neighborhood) ? (;record...,area) : record,bearing)
end

function place_move!(owner,now,right,forward,turn)
    receipt=TradeD("operation"=>now,"right"=>right,"forward"=>forward,"yaw"=>turn)
    LW.home_distance_advance!(owner.motion,receipt)
end
