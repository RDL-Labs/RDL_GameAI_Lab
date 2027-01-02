# First-person negative evidence, local to a single retained position.
# The 13 samples are the horizontal colour fan used by home_fragments.
# A torch is self-luminous even against a dark background. Its approximate
# angular area comes from the resident's own rehearsal, not the lamp table.
function expected_home_cue(anchor,predicted,obs,parts,panel_width)
    spread=PLACE_OPTICS.spread
    distance=abs(predicted)
    # Require the whole matching window in front of us, and within
    # the same recognition range used for learning the layout.
    imag(predicted)>spread && distance<=PLACE_OPTICS.range || return (:outside,0.)
    bearing=atand(real(predicted),imag(predicted))
    spacing=step(HOME_FAN_ANGLES)
    col=round(Int,bearing/spacing)+firstindex(HOME_FAN_ANGLES)+length(HOME_FAN_ANGLES)÷2
    foreground=obs.fan[col,1]
    foreground+spread<distance && return (:occluded,0.)
    light=anchor.rgb==VillageEyes.TORCH_FLAME
    if light
        anchor.light_area>0 || return (:unresolved,0.)
        # Even one uncertain beacon in the corresponding sector makes
        # absence inconclusive. Do not identify a light by world ID.
        any(p->p.rgb==anchor.rgb && abs(p.bearing-bearing)<=atand(spread,distance)+spacing/2,parts) &&
            return (:ambiguous,0.)
        # Expected pixel count is continuous. One pixel gives half weight;
        # unresolved subpixel lights are increasingly weak evidence.
        pixels=anchor.light_area*panel_width^2/abs2(predicted)
        return (:light,pixels/(1+pixels))
    end
    # For a non-emitter require positive evidence that we saw past it in
    # colour. Missing depth and colourless silhouettes do not meet that test.
    rgb=obs.colors[col,1]
    isfinite(foreground) && foreground>distance+spread &&
        !(rgb in (0,VillageLight.SHAPE_ONLY)) || return (:unresolved,0.)
    rgb==anchor.rgb && return (:ambiguous,0.)
    (:surface,1.)
end

function assess_home_visibility!(owner,obs,parts,fit,panel_width)
    (;beliefs,rotation,anchors,motion)=owner
    active=beliefs.active
    (!motion["known"] || rotation===nothing) && return
    # Only a new positive correspondence can reopen a charged absence.
    if fit!==nothing
        for (_,j,_) in fit.pairs
            active.missed[j]=0.
        end
    end
    # The geometric residual already accounts for an independent pose.
    # Never charge the same picture a second time or penalize a dormant pose.
    review=beliefs.review
    review.event=="unknown" && location_effective(active)>0 || return
    origin=location_origin(motion)
    width=motion["uncertainty"]::Float64
    precision=PLACE_OPTICS.spread/hypot(PLACE_OPTICS.spread,width)
    checked=0
    blocked=0
    added=0.
    misses=NamedTuple[]
    for (j,anchor) in enumerate(anchors)
        point=origin+rotation*anchor.point
        any(p->p.rgb==anchor.rgb && abs(p.point-point)<=PLACE_OPTICS.spread,parts) && continue
        reason,visibility=expected_home_cue(anchor,point,obs,parts,panel_width)
        blocked+=reason===:occluded
        visibility>0 || continue
        checked+=1
        expected=anchor.binding*precision*visibility
        # Repeated looks may improve evidence, never accumulate the same
        # deficit by counting frames, turns or a second view of the same ray.
        increment=expected-active.missed[j]
        increment>0 || continue
        added+=increment
        active.missed[j]=expected
        push!(misses,(;slot=j,reason,distance=abs(point),visibility,increment))
    end
    before=location_H(active)
    added>0 && LW.forecast_difference!(active.balance,added,0.)
    omission=(;checked,blocked,width,before,added,misses)
    beliefs.review=location_review(active,merge(review,(;H=location_H(active),omission)))
end
