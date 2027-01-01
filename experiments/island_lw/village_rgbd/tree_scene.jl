# Use the neighbourhood MB in the frame of a single RGB-D exposure.
# Estimate the frame from compact background patches, independently of
# the trees whose identity is in question. Never use the learning flame.
function tree_background(photo)
    (;image,down,hfov)=photo
    rows,cols=size(image.depth)
    extent=tand(hfov/2)
    sn,cs=sincosd(down)
    moments=PlaceMoments()
    for pixel in CartesianIndices(image.depth)
        rgb=image.rgb[pixel]
        rgb in (GroveCam.GROUND_COLOR,GroveCam.SKY_COLOR) && continue
        GroveEye.rgbdiff(rgb,GROVE_OPTICS.bark)<GROVE_OPTICS.bark_delta^2 && continue
        GroveEye.rgbdiff(rgb,GroveEye.LEAF_COLOR)<TREE_SIGHT.leaf_delta^2 && continue
        t=image.depth[pixel]
        t>0 && isfinite(t) || continue
        row,col=Tuple(pixel)
        x,y,z=GroveCam.pixel_ray((col-.5)/cols,(row-.5)/rows,extent,sn,cs)
        h=GroveEye.EYE+y*t
        h>PLACE_OPTICS.surface_min && GroveEye.appearance(rgb,h)==0 || continue
        point=complex(x,z)*t
        abs(point)<=PLACE_OPTICS.range || continue
        n,total,up,squares=get(moments,rgb,(0,0.0im,0.,0.))
        moments[rgb]=(n+1,total+point,up+h,squares+abs2(point)+h^2)
    end
    place_patches(moments)
end

function tree_scene(photo)
    tree_scene(grove_landmarks(photo),tree_background(photo))
end

function tree_scene(reading,anchors)
    rows=[(;rgb,right=real(point),forward=imag(point),height,views=1)
          for (rgb,(point,height)) in sort!(collect(anchors);by=first)]
    for tree in reading.trees
        right,forward=tree.distance.*sincosd(tree.bearing)
        push!(rows,(rgb=GroveEye.STEM_COLOR,right=right,forward=forward,height=0.,views=1))
    end
    layout=place_layout(rows)
    groups=[p.group for p in get(layout.pieces,GroveEye.STEM_COLOR,PlacePiece[])]
    (;reading...,layout,anchors,groups)
end

# Only the observed object under the gaze acquires a detailed goal cue.
# Neighbours remain part of its view, not additional goals. The focus
# group is a pointer inside this exposure, never a cross-frame identifier.
function remember_tree_scene!(memory,photo,now)
    reading=tree_scene(photo)
    obs=landmark_frame(reading,memory["actor"],now)
    focused=findall(t->abs(t.bearing)<=t.half_angle,reading.trees)
    if length(focused)==1
        i=only(focused)
        rgbd=reading.trees[i].profile
        if rgbd!==nothing
            scene=(anchors=reading.anchors,layout=reading.layout,focus=reading.groups[i])
            obs["features"][i]["tree_view"]=(;rgbd,scene)
        end
    end
    LW.mb_observe!(memory,obs,now;home=reading.hearth!==nothing)
end

function tree_scene_support(scene,reading)
    pose=place_recall(scene.anchors,reading.anchors)
    pose===nothing && return nothing
    matched=place_pairs(scene.layout,reading.layout,pose)
    links=place_links(scene.layout,reading.layout,matched,pose.rotation)
    k=findfirst(p->p.learned==scene.focus && GroveEye.STEM_COLOR in p.colors,matched)
    missing=(index=nothing,support=0.,links=links.relations)
    isnothing(k) && return missing
    candidates=findall(==(matched[k].observed),reading.groups)
    # A joined clump observed at this resolution cannot single out a tree.
    length(candidates)==1 && links.grounding[k]>0 || return missing
    (;index=only(candidates),support=links.grounding[k],links=links.relations)
end

function scene_comparison(reference,reading;recheck=false)
    measurements=landmark_measurements(reference,reading)
    base=landmark_comparison(reference,reading,measurements)
    scene=get(reference,:scene,nothing)
    context=scene===nothing ? nothing : tree_scene_support(scene,reading)
    result=(;base...,context)
    # Missing background is not a disagreement. Retain the usual
    # requirement for two measurable trees even with a good pose.
    (context===nothing || base.status==:insufficient) && return result
    i=context.index
    uncertain=(;index=nothing,confidence=0.)
    # In the paired test exposure decisions depend only on shape.
    benefit=recheck ? 0. : base.benefit
    i===nothing && return merge(result,uncertain,(;status=:unlocated,benefit))
    profile=reading.trees[i].profile
    profile===nothing && return merge(result,uncertain,(;status=:insufficient,benefit))
    original=reference.profile
    discrepancy=measurements.errors[i]
    pixel=max(profile.pixel,original.pixel)
    rms=discrepancy/sqrt(length(tree_features(profile)))
    # Spacing can disambiguate a tie within edge uncertainty. It cannot
    # make an incompatible silhouette into the remembered individual.
    best=minimum(measurements.errors)
    margin=context.support*TREE_SIGHT.edge_uncertainty_px*pixel
    if rms<=LANDMARK_LOOK.residual_pixels*pixel && discrepancy-best<=margin
        confidence=exp(-rms/pixel)*context.support
        return merge(result,(;status=:distinct,index=i,confidence))
    end
    # A conflict between two possible identifications can pay for another
    # look. The same price and predicted pixel gain apply as for a shape tie.
    gain=max(0.,1-max(original.pixel/profile.pixel,first(GroveEye.WIDTHS)/last(GroveEye.WIDTHS)))
    dispute=recheck && base.status==:distinct ? reference.strength*context.support*gain/2 : 0.
    merge(result,uncertain,(status=:conflict,benefit=max(base.benefit,dispute)))
end
