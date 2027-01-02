# Optional night experiment. A location is the current egocentric vector
# to the remembered hearth. Keep the last displaced hypothesis in the same
# moving frame so a later observation can recall it with its own residual.
mutable struct LocationBelief
    id::Int
    motion::LW.D
    balance::LW.D
end
mutable struct HomeHypotheses
    active::LocationBelief
    previous::Union{Nothing,LocationBelief}
    next_id::Int
    review::Union{Nothing,NamedTuple}
    penalize::Bool # matched control logs residuals but omits their effect on ranking
end
HomeHypotheses(motion,penalize)=HomeHypotheses(LocationBelief(1,motion,LW.forecast_difference_state()),nothing,2,nothing,penalize)

location_origin(motion)=complex(motion["right"],motion["forward"])
location_H(belief)=belief.balance["H"]::Float64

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

# Only an independently supported position may contradict the motion forecast.
# No range, absence of a lamp or missing surface is itself an error.
function reconsider_location!(beliefs,pose,flame)
    active=beliefs.active
    prior=active.motion["known"]
    previous=beliefs.previous
    if flame===nothing && pose===nothing
        beliefs.review=(;event="unknown",id=active.id,H=location_H(active))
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
    # Compare precision in log units, accounting for motion continuity.
    # Even a large jump can win as the old forecast repeatedly misses.
    relative=distinct ? log(old_width/width)-log(hypot(1.,evidence.gap/evidence.joint)) : 0.
    advantage=relative+(distinct && beliefs.penalize ? location_H(active)-other_H : 0.)
    changed=distinct && (direct || advantage>0.)
    if changed
        if recalled
            beliefs.active=previous
        else
            beliefs.active=LocationBelief(beliefs.next_id,LW.home_distance_state(),LW.forecast_difference_state())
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
    beliefs.review=(;event,id=chosen.id,H=location_H(chosen),prior_id=active.id,evidence,
        distinct,recalled,other_H,relative,advantage,changed)
end

function hypothesis_estimate!(observer,parts,flame,turn)
    (;anchors,beliefs)=observer
    prior=observer.motion["known"]
    possible=[(i,j) for i in eachindex(parts) for j in eachindex(anchors) if parts[i].rgb==anchors[j].rgb]
    pose=home_pose(anchors,parts,possible)
    reconsider_location!(beliefs,pose,flame)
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
    fit=observer.rotation===nothing ? nothing : home_fit(anchors,parts,observer.rotation,origin,possible)
    near=motion["known"] ? 1/(1+(abs2(origin)+motion["uncertainty"]^2)/PLACE_OPTICS.village^2) : 0.
    (;prior,near,fit)
end
