# Local comparison of a single tree in an attended RGB-D view. Use the
# existing bark band and eye calibration. No world pose, seed, or crop.
const TREE_SIGHT=(leaf_delta=28., edge_uncertainty_px=.5)

function tree_signature(photo; samples=CartesianIndices(photo.image.depth), bearing=0.)
    (;image,down,hfov)=photo
    rows,cols=size(image.depth)
    extent=tand(hfov/2)
    sn,cs=sincosd(down)
    right,forward=sincosd(bearing)
    trunk_low,trunk_high=GROVE_OPTICS.trunk_band
    # Edge coordinates in eye space (LW), including the pixel footprint.
    stem_lo=fork_lo=leaf_lo=Inf
    stem_hi=fork_hi=leaf_hi=-Inf
    stem_depth=stem_front=fork_front=leaf_front=Inf
    leaves=Tuple{Float64,Float64}[]
    for pixel_index in samples
        row,col=Tuple(pixel_index)
        t=image.depth[row,col]
        isfinite(t) && t>0 || continue
        color=image.rgb[row,col]
        bark=GroveEye.rgbdiff(color,GROVE_OPTICS.bark)<GROVE_OPTICS.bark_delta^2
        leaf=GroveEye.rgbdiff(color,GroveEye.LEAF_COLOR)<TREE_SIGHT.leaf_delta^2
        bark || leaf || continue
        x,y,z=GroveCam.pixel_ray((col-.5)/cols,(row-.5)/rows,extent,sn,cs)
        # Compare a lateral observation in the observed stem's own axes.
        x,z=x*forward-z*right,x*right+z*forward
        h=GroveEye.EYE+y*t
        h>trunk_low || continue
        half_pixel=t*extent/cols
        lo,hi=x*t-half_pixel,x*t+half_pixel
        if bark && h<trunk_high
            stem_lo=min(stem_lo,lo)
            stem_hi=max(stem_hi,hi)
            stem_depth=min(stem_depth,t)
            stem_front=min(stem_front,z*t)
        elseif bark
            fork_lo=min(fork_lo,lo)
            fork_hi=max(fork_hi,hi)
            fork_front=min(fork_front,z*t)
        elseif h>=trunk_high
            leaf_lo=min(leaf_lo,lo)
            leaf_hi=max(leaf_hi,hi)
            leaf_front=min(leaf_front,z*t)
            push!(leaves,(x*t,h+half_pixel*cs))
        end
    end
    # A missing part is not a zero-width part. Defer the comparison until
    # all three silhouettes have support in this isolated view.
    isfinite(stem_lo) && isfinite(fork_lo) && isfinite(leaf_lo) || return nothing
    axis=(stem_lo+stem_hi)/2
    left=right=-Inf
    for (x,h) in leaves
        if x<axis
            left=max(left,h)
        else
            right=max(right,h)
        end
    end
    isfinite(left) && isfinite(right) || return nothing
    diameter=stem_hi-stem_lo
    lean=(fork_lo+fork_hi)/2-axis
    fork_span=fork_hi-fork_lo
    crown=(leaf_lo-axis,leaf_hi-axis,left,right)
    # Projected depth of the nearest visible surfaces, relative to bark.
    # Do not store absolute distance to the tree as a recognition cue.
    relief=(stem_front-fork_front,stem_front-leaf_front)
    pixel=2stem_depth*extent/cols
    (;diameter,lean,fork_span,crown,relief,pixel)
end

tree_features(s)=(s.diameter,s.lean,s.fork_span,s.crown...,s.relief...)
tree_difference(a,b)=sqrt(sum(abs2,tree_features(a).-tree_features(b)))

# Closed gallery, all samples in LW. Report the nearest measured profile
# separately, even if the margin is smaller than one edge's uncertainty.
function tree_match(observed,memories;distances=nothing)
    best=second=(Inf,0)
    if observed!==nothing
        for (i,known) in enumerate(memories)
            known===nothing && continue
            score=distances===nothing ? tree_difference(observed,known) : distances[i]
            if score<best[1]
                second=best
                best=(score,i)
            elseif score<second[1]
                second=(score,i)
            end
        end
    end
    isfinite(second[1]) || return (status=:insufficient,nearest=nothing,margin=nothing)
    margin=second[1]-best[1]
    edge=TREE_SIGHT.edge_uncertainty_px*max(observed.pixel,memories[best[2]].pixel,memories[second[2]].pixel)
    (;status=margin<=edge ? :ambiguous : :distinct, nearest=iszero(margin) ? nothing : best[2],margin)
end
