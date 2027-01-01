# Shift attention within the same 110-degree view, not the body or the
# projection. A half-width, half-height fovea covers 2x2 of the 4x4 tiles.
# The central tiles are already masked in the peripheral RGB-D packet.
const GROVE_CENTER=(2,2)
const GROVE_WINDOWS=(GROVE_CENTER,((x,y) for y in 1:3 for x in 1:3 if (x,y)!=GROVE_CENTER)...)
# Reference depth in LW for the projected area of a small object. This is
# the same 1 LW at which the detail camera is calibrated in acorn_sight.jl.
const GROVE_REFERENCE_DEPTH=1.
grove_tiles(area,window)=@view area[window[1]:window[1]+1,window[2]:window[2]+1]

function grove_unseen_ground(periphery,stem)
    (;image,hfov,down)=periphery
    rows,cols=size(image.depth)
    area=zeros(4,4)
    extent=tand(hfov/2)
    sn,cs=sincosd(down)
    # Estimate ground area in LW² from measured axial depth. A nearby
    # square fills more pixels than the same square beyond the stem.
    unit=(2extent/cols)^2/GroveEye.EYE
    for col in 1:cols,row in 1:rows
        t=Float64(image.depth[row,col])
        t>0 && image.rgb[row,col]==GroveCam.GROUND_COLOR || continue
        right,_,ahead=GroveCam.pixel_ray((col-.5)/cols,(row-.5)/rows,extent,sn,cs)
        point=(right*t,ahead*t)
        grove_norm(point.-stem.point)<=GROVE_REACH || continue
        # The same nut at twice the depth has about one quarter of the
        # pixels. Discount extra strides to reach that part of the ground.
        strides=grove_extra_strides(grove_norm(point))
        area[cld(col,cols÷4),cld(row,rows÷4)]+=unit*t^3*(GROVE_REFERENCE_DEPTH/t)^2/(1+strides)
    end
    area
end

function grove_next_window(area,support;cost=GROVE_LOOK_COST)
    # Keeping the current observation wins a tie. Only the part of the
    # hypothesis that the new high-density rays can test has value.
    gain=support*(1-GROVE_FOVEA.surround/NUT_TRIAL.detail)
    LW.relational_best(GROVE_WINDOWS) do window
        window==GROVE_CENTER && return LW.relational_transition(0.,0.)
        fraction=min(1.,sum(grove_tiles(area,window))/(π*GROVE_REACH^2))
        LW.relational_transition(0.,gain*fraction;cost)
    end
end

# No plant, stock, position or world target is visible to the evaluator.
# The callback obtains just the selected rays. Return a single observation
# in the initial camera frame for the one inspection/H update by the caller.
function grove_look_around(expose,photo,reading,stem,expected,local_H)
    shifts=NamedTuple[]
    support=max(0.,expected-local_H)
    if support<=0 || !isempty(grove_nearby(stem,reading))
        return (;reading,shifts)
    end
    area=grove_unseen_ground(photo.periphery,stem)
    width=GROVE_FOVEA.width
    while true
        plan=grove_next_window(area,support)
        window=plan.candidate
        window==GROVE_CENTER && break
        # A positive increment consumes fresh tiles; no repeated exposure
        # of the same window or extra credit for its overlapping portion.
        fill!(grove_tiles(area,window),0.)
        offset=(window.-GROVE_CENTER).*(width÷2,width÷4)
        patch=(;image=expose(offset),photo.hfov,photo.down)
        detail=grove_read_panel(patch;offset,ground_ref=stem.point)
        nuts=grove_nearby(stem,detail)
        push!(shifts,(;offset,gain=plan.field.expected,nuts=length(nuts),
            ground=detail.floor_pixels))
        reading=merge(reading,(;fruits=vcat(reading.fruits,nuts),
            floor_pixels=max(reading.floor_pixels,detail.floor_pixels)))
        isempty(nuts) || break
    end
    (;reading,shifts)
end
