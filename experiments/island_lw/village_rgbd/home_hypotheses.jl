# Optional night experiment. A location is the current egocentric vector
# to the remembered hearth. Keep the last displaced hypothesis in the same
# moving frame so a later observation can recall it with its own residual.
mutable struct LocationBelief
    id::Int
    motion::LW.D
    balance::LW.D
    links::Vector{Float64} # one per remembered fragment, final slot for the hearth itself
    missed::Vector{Float64} # strongest outstanding negative evidence for each remembered cue
end
LocationBelief(id,motion,slots)=LocationBelief(id,motion,LW.forecast_difference_state(),zeros(slots),zeros(slots))
mutable struct HomeHypotheses
    active::LocationBelief
    previous::Union{Nothing,LocationBelief}
    next_id::Int
    review::Union{Nothing,NamedTuple}
    penalize::Bool # matched control logs residuals but omits their effect on ranking
end
function HomeHypotheses(motion,mode,anchors)
    slots=mode=="binding_h" ? length(anchors)+1 : 0
    HomeHypotheses(LocationBelief(1,motion,slots),nothing,2,nothing,mode!="continuity")
end

location_origin(motion)=complex(motion["right"],motion["forward"])
location_H(belief)=belief.balance["H"]::Float64
location_R(belief)=sum(belief.links)
location_effective(R,H)=max(0.,R-H)
location_effective(belief)=location_effective(location_R(belief),location_H(belief))

# R is expressed in units of one fully supported relation. A familiar
# fragment contributes only its best corroborated match to this hypothesis.
# No repeated credit from the same stationary image. The IDs are local
# indices in this resident's rehearsal, never world IDs.
function location_binding!(belief,anchors,pose,direct,width)
    if direct
        confidence=PLACE_OPTICS.spread/hypot(PLACE_OPTICS.spread,width)
        belief===nothing && return confidence
        belief.links[end]=max(belief.links[end],confidence)
    else
        belief===nothing && return sum(anchors[j].binding*fit for (_,j,fit) in pose.best.pairs)
        for (_,j,fit) in pose.best.pairs
            belief.links[j]=max(belief.links[j],anchors[j].binding*fit)
        end
    end
    location_R(belief)
end

function location_review(belief,review)
    isempty(belief.links) && return review
    merge(review,(;R=location_R(belief),effective=location_effective(belief)))
end

# Same precision and self-motion odds as position_h, but multiply each
# by its remaining support. Normalization preserves ties, including when
# both supports are exhausted. No second H deduction or new cutoff.
function binding_comparison(R,H,other_R,other_H,old_width,width,evidence)
    adjusted_width=width*hypot(1.,evidence.gap/evidence.joint)
    unit=max(old_width,adjusted_width)
    incumbent=adjusted_width/unit
    challenger=old_width/unit
    raw=challenger*other_R-incumbent*R
    adjusted=challenger*location_effective(other_R,other_H)-incumbent*location_effective(R,H)
    raw,adjusted
end

# Normalized spatial discrepancy. A wide, ambiguous observation is weak
# evidence. Agreement pays down only this hypothesis's outstanding H.
function location_evidence!(belief,measured,width)
    gap=abs(location_origin(belief.motion)-measured)
    joint=hypot(belief.motion["uncertainty"],width)
    confidence=PLACE_OPTICS.spread/hypot(PLACE_OPTICS.spread,width)
    residual=confidence*(gap-joint)/hypot(gap,joint)
    before=location_H(belief)
    LW.forecast_difference!(belief.balance,max(0.,residual),min(before,max(0.,-residual)))
    (;gap,joint,before,after=location_H(belief))
end

# Only an independently supported position can replace the motion forecast.
# A visibility check may later weaken it without supplying a new position.
function reconsider_location!(beliefs,pose,flame,anchors)
    active=beliefs.active
    use_binding=!isempty(active.links)
    prior=active.motion["known"]
    previous=beliefs.previous
    if flame===nothing && pose===nothing
        beliefs.review=location_review(active,(;event="unknown",id=active.id,H=location_H(active)))
        return
    end
    direct=flame!==nothing
    if direct
        observed=LW.home_distance_state()
        LW.observe_home_distance!(observed,flame)
        measured=location_origin(observed)
        width=observed["uncertainty"]
    else
        measured=pose.best.origin
        width=pose.width
    end
    evidence=prior ? location_evidence!(active,measured,width) : nothing
    other=previous===nothing ? nothing : location_evidence!(previous,measured,width)
    old_width=active.motion["uncertainty"]
    # Use the same resolution as home_pose for identifying a distinct origin.
    distinct=prior && evidence.gap>PLACE_OPTICS.spread
    recalled=distinct && other!==nothing && other.gap<=PLACE_OPTICS.spread
    other_H=recalled ? location_H(previous) : 0.
    relative=0.
    candidate_R=0.
    if use_binding
        if !prior || (!distinct && (direct || evidence.gap<=evidence.joint))
            location_binding!(active,anchors,pose,direct,width)
        end
        if recalled && (direct || other.gap<=other.joint)
            location_binding!(previous,anchors,pose,direct,width)
        end
        if distinct
            candidate_R=recalled ? location_R(previous) : location_binding!(nothing,anchors,pose,direct,width)
            relative,advantage=binding_comparison(location_R(active),location_H(active),
                candidate_R,other_H,old_width,width,evidence)
        else
            advantage=0.
        end
    else
        # Preserve the original log-precision comparison for the two controls.
        relative=distinct ? log(old_width/width)-log(hypot(1.,evidence.gap/evidence.joint)) : 0.
        advantage=relative+(distinct && beliefs.penalize ? location_H(active)-other_H : 0.)
    end
    changed=distinct && (direct || advantage>0.)
    if changed
        if recalled
            beliefs.active=previous
        else
            beliefs.active=LocationBelief(beliefs.next_id,LW.home_distance_state(),length(active.links))
            use_binding && location_binding!(beliefs.active,anchors,pose,direct,width)
            beliefs.next_id+=1
        end
        beliefs.previous=active
    end
    chosen=beliefs.active
    motion=chosen.motion
    refresh=direct || !prior || changed || (!distinct && width<=old_width)
    if direct
        LW.observe_home_distance!(motion,flame)
    elseif refresh
        motion["known"]=true
        motion["right"]=real(measured)
        motion["forward"]=imag(measured)
        motion["uncertainty"]=width
    end
    event=direct ? "hearth" : !prior ? "first" : changed ? "switch" : refresh ? "refine" : "keep"
    review=(;event,id=chosen.id,H=location_H(chosen),prior_id=active.id,evidence,
        distinct,recalled,other_H,relative,advantage,changed)
    if use_binding
        review=merge(review,(;prior_R=location_R(active),prior_effective=location_effective(active),
            candidate_R,candidate_effective=location_effective(candidate_R,other_H)))
    end
    beliefs.review=location_review(chosen,review)
end

function hypothesis_estimate!(observer,parts,flame,turn)
    (;anchors,beliefs)=observer
    prior=observer.motion["known"]
    possible=[(i,j) for i in eachindex(parts) for j in eachindex(anchors) if parts[i].rgb==anchors[j].rgb]
    pose=home_pose(anchors,parts,possible)
    reconsider_location!(beliefs,pose,flame,anchors)
    motion=observer.motion=beliefs.active.motion
    origin=location_origin(motion)
    if pose!==nothing && abs(pose.best.origin-origin)<=PLACE_OPTICS.spread
        observer.rotation=pose.best.rotation
    elseif flame!==nothing && beliefs.review.changed
        observer.rotation=nothing
    elseif observer.rotation!==nothing
        observer.rotation*=cispi(turn/180)
    end
    # Do not combine the proximity of one hypothesis with another's matches.
    # Keep propagating a dormant estimate so later evidence can revive it.
    if !isempty(beliefs.active.links) && iszero(location_effective(beliefs.active))
        return (;prior,near=0.,fit=nothing)
    end
    fit=observer.rotation===nothing ? nothing : home_fit(anchors,parts,observer.rotation,origin,possible)
    near=motion["known"] ? 1/(1+(abs2(origin)+motion["uncertainty"]^2)/PLACE_OPTICS.village^2) : 0.
    (;prior,near,fit)
end
