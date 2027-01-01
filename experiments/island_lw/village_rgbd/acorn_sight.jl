# Local extension to the four-house eye. Fragments stay in the viewer's
# horizontal (right,forward) plane. This file receives no world references.
const GroveEye = VillageEyes
const GroveCam = RGBDCamera
# Provisional daylight calibration in LW and degrees. Count connected
# pixels on ONE fruit, not the summed pixels of several distant specks.
const GROVE_OPTICS = (down=52., min_pixels=6, bark=0x754632, bark_delta=38.,
    trunk_band=(.22,.79), stem_span=.65, hand=0xf2ad76, hand_height=.3)
grove_norm(p)=hypot(p...)
grove_angle(p)=atand(p...)
grove_axis(yaw)=sincosd(yaw)

# Width in pixels for the downward exposure in the demonstration/practice.
const GROVE_LESSON_WIDTH=Ref(last(GroveEye.WIDTHS))
# Opt-in calibration. At an illustrative 1.50 m eye level, .0087 LW is
# 20 mm. At 110 degrees, 1536 px gives ~5 pixels across at 1 LW depth.
const NUT_TRIAL=(scale=1/20,standard=last(GroveEye.WIDTHS),detail=1536)

# The middle half along each axis has the same focal length in pixels as
# the full detail exposure. Narrow the actual projection before tracing rays.
const GROVE_FOVEA=(width=NUT_TRIAL.detail÷2,
    hfov=2atand(tand(GroveEye.PANEL.hfov/2)/2),surround=NUT_TRIAL.standard)

# Price of another visual sample in goal-relation units. Shared with
# landmark disambiguation; a provisional local calibration, not seconds.
const GROVE_LOOK_COST=.05

function grove_foveated_photo(expose,down)
    (;width,hfov,surround)=GROVE_FOVEA
    image=expose(width,hfov)
    outer=expose(surround,GroveEye.PANEL.hfov)
    # Both are fresh images in the same camera frame. Exclude the overlap
    # before finding components, so a pixel cannot vote in both readings.
    rows,cols=size(outer.depth)
    @views fill!(outer.depth[rows÷4+1:3rows÷4,cols÷4+1:3cols÷4],0)
    (;image,down,hfov,periphery=(;image=outer,down,hfov=GroveEye.PANEL.hfov))
end

function grove_photo(mesh,balls,position,yaw;focus=false,foveated=false)
    panel=GroveEye.PANEL
    width=focus ? GROVE_LESSON_WIDTH[] : first(GroveEye.WIDTHS)
    hfov=panel.hfov
    down=focus ? GROVE_OPTICS.down : panel.down
    if focus && foveated
        return grove_foveated_photo(down) do width,hfov
            GroveCam.capture(mesh,position,yaw,balls;width,hfov,down,eye=GroveEye.EYE,far=panel.far)
        end
    end
    image=GroveCam.capture(mesh,position,yaw,balls;width,hfov,
        down,eye=GroveEye.EYE,far=panel.far)
    (;image,down,hfov)
end

# A connected component is a possible grasp. No patch radius correction.
function grove_fruits!(mask,points)
    fruits=NamedTuple[]
    for pixel in CartesianIndices(mask)
        mask[pixel] || continue
        stack=[pixel]
        mask[pixel]=false
        total=(0.,0.)
        pixels=0
        while !isempty(stack)
            current=pop!(stack)
            total=total.+points[current]
            pixels+=1
            for offset in (CartesianIndex(1,0),CartesianIndex(-1,0),CartesianIndex(0,1),CartesianIndex(0,-1))
                neighbor=current+offset
                checkbounds(Bool,mask,neighbor) && mask[neighbor] || continue
                mask[neighbor]=false
                push!(stack,neighbor)
            end
        end
        pixels>=GROVE_OPTICS.min_pixels && push!(fruits,(;point=total./pixels,pixels))
    end
    sort!(fruits;by=f->grove_norm(f.point))
end

function grove_read(photo;field=false)
    center=grove_read_panel(photo;field)
    hasproperty(photo,:periphery) || return center
    # Only the elected high-resolution patch can establish that the
    # inspected ground was clear. Keep independent peripheral detections.
    outer=grove_read_panel(photo.periphery;field=true)
    fruits=sort!(vcat(center.fruits,outer.fruits);by=f->grove_norm(f.point))
    (;center...,fruits,outer_fruits=length(outer.fruits))
end

function grove_read_panel(photo;field=false,offset=(0,0),ground_ref=(0.,0.))
    (;image,down,hfov)=photo
    rows,cols=size(image.depth)
    fruit_mask=falses(rows,cols)
    points=Matrix{NTuple{2,Float64}}(undef,rows,cols)
    # Keep the per-pixel samples concrete even when a nearby wall fills the view.
    stem_groups=Vector{@NamedTuple{point::NTuple{2,Float64},color::UInt32,depth::Float32}}[]
    extent=tand(hfov/2)
    tilt_sin,tilt_cos=sincosd(down)
    peer=false
    reaching=false
    raised_pixels=0
    floor_pixels=0
    for col in 1:cols, row in 1:rows
        t=image.depth[row,col]
        t>0 || continue
        color=image.rgb[row,col]
        # Forward village views need only bark and individual nuts here.
        # The full reader still handles floor, gesture and held item evidence.
        if field && GroveEye.rgbdiff(color,GROVE_OPTICS.bark)>=GROVE_OPTICS.bark_delta^2 &&
                GroveEye.appearance(color,0.)!=2
            continue
        end
        x,y,z=GroveCam.pixel_ray(col,row,cols,extent,tilt_sin,tilt_cos,offset)
        height=GroveEye.EYE+y*t
        point=(x*t,z*t)
        if color==GroveCam.GROUND_COLOR
            grove_norm(point.-ground_ref)<=GROVE_REACH && (floor_pixels+=1)
        elseif GROVE_OPTICS.trunk_band[1]<height<GROVE_OPTICS.trunk_band[2] &&
                GroveEye.rgbdiff(color,GROVE_OPTICS.bark)<GROVE_OPTICS.bark_delta^2
            group=findfirst(g->grove_norm(first(g).point.-point)<GROVE_OPTICS.stem_span,stem_groups)
            group===nothing && (push!(stem_groups,eltype(stem_groups)());group=length(stem_groups))
            push!(stem_groups[group],(;point,color,depth=t))
        elseif color==first(GroveEye.SHIRTS)
            peer=true
        elseif color==GROVE_OPTICS.hand && height<GROVE_OPTICS.hand_height
            reaching=true
        elseif GroveEye.appearance(color,height)==2
            fruit_mask[row,col]=true
            points[row,col]=point
        elseif height>=GROVE_OPTICS.hand_height && GroveEye.appearance(color,0.)==2
            raised_pixels+=1
        end
    end
    stems=map(stem_groups) do group
        # Extremes across the stem plus one pixel footprint. The nearest
        # surface + half this observed thickness estimates the trunk centre.
        axis=grove_angle(reduce((a,b)->a.+b,(s.point for s in group)))
        sn,cs=grove_axis(axis)
        lateral=extrema(s.point[1]*cs-s.point[2]*sn for s in group)
        depth=minimum(s.depth for s in group)
        diameter=last(lateral)-first(lateral)+2depth*tand(hfov/2)/cols
        distance=minimum(grove_norm(s.point) for s in group)+diameter/2
        (;point=distance.*(sn,cs),diameter,color=first(group).color)
    end
    (;stems, fruits=grove_fruits!(fruit_mask,points),peer,reaching,floor_pixels,
        held=peer && raised_pixels>=GROVE_OPTICS.min_pixels)
end
