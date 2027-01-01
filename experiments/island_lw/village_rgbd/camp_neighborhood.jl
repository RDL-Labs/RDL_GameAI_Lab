# A personal frame for the neighbourhood explored in the home lesson.
# A point is relative to the first view of the walk, never the hearth.
# Split repeated materials in space at the existing visual spread (LW).
const PlaceCellKey=Tuple{UInt32,Int,Int,Int}
mutable struct PlaceCell
    point::ComplexF64
    height::Float64
    pixels::Int
    views::Int
    last_view::Int
end
const PlaceCells=Dict{PlaceCellKey,PlaceCell}
place_neighborhood()=(cells=PlaceCells(),offset=Ref(0.0im),angle=Ref(0.))

function place_neighborhood!(walk,images,index,right,forward,turn)
    # Translation was felt before the turn, in the previous body frame.
    if index>1
        walk.offset[]+=complex(right,forward)*cispi(-walk.angle[]/180)
        walk.angle[]+=turn
    end
    rotation=cispi(-walk.angle[]/180)
    # Use the rendered field, including weak distant appearances. A person
    # can cross it, so also omit the two common skin and boot materials
    # from visible_parts (the clothing mask already lives in place_pixels!).
    place_pixels!(images;reach=PairEyes.PANEL.far) do rgb,observed,height
        rgb in (0x654635,0xf1c38f) && return
        point=walk.offset[]+observed*rotation
        grid=PLACE_OPTICS.spread
        key=(rgb,round(Int,real(point)/grid),round(Int,imag(point)/grid),round(Int,height/grid))
        cell=get!(walk.cells,key) do
            PlaceCell(0.0im,0.,0,0,0)
        end
        cell.point+=point
        cell.height+=height
        cell.pixels+=1
        if cell.last_view!=index
            cell.views+=1
            cell.last_view=index
        end
    end
end

function place_cell_rows(walk)
    # A wide canopy and two separate trunks of the same colour may all
    # survive. Per-view support counts each patch only once per image pair.
    rows=NamedTuple{(:rgb,:right,:forward,:height,:views),Tuple{UInt32,Float64,Float64,Float64,Int}}[]
    for (key,cell) in sort!(collect(walk.cells);by=first)
        cell.pixels>=PLACE_OPTICS.min_pixels || continue
        point=cell.point/cell.pixels
        push!(rows,(rgb=key[1],right=real(point),forward=imag(point),
                    height=cell.height/cell.pixels,views=cell.views))
    end
    rows
end

# Compact colours propose the relative pose. Dispersed colours (such as
# foliage or a line of rocks) retain their separate pieces for verification.
struct PlacePiece
    point::ComplexF64
    height::Float64
    association::Float64
end

function place_layout(rows)
    pieces=Dict{UInt32,Vector{PlacePiece}}()
    moments=PlaceMoments()
    for row in rows
        rgb=UInt32(row.rgb)
        point=complex(Float64(row.right),Float64(row.forward))
        height=Float64(row.height)
        # One additional view gives diminishing evidence of persistence.
        # The extent of the familiar area sets the scale for distance falloff.
        strength=(row.views/(1+row.views))/(1+abs2(point)/PLACE_OPTICS.village^2)
        push!(get!(Vector{PlacePiece},pieces,rgb),PlacePiece(point,height,strength))
        abs(point)<=PLACE_OPTICS.range || continue
        n,total,up,squares=get(moments,rgb,(0,0.0im,0.,0.))
        moments[rgb]=(n+row.views,total+row.views*point,up+row.views*height,
            squares+row.views*(abs2(point)+height^2))
    end
    # The minimum pixel check was already performed on each piece.
    compact=place_patches(moments;minimum_samples=1)
    # A colour spread over multiple objects has no meaningful global
    # centroid. Retain a local peak as an alternative for orientation.
    peaks=copy(compact)
    for (rgb,fragments) in pieces
        haskey(compact,rgb) && continue
        peak=0.
        for anchor in fragments
            abs(anchor.point)<=PLACE_OPTICS.range || continue
            support=height_sum=0.
            point_sum=0.0im
            for part in fragments
                abs2(anchor.point-part.point)+(anchor.height-part.height)^2<=PLACE_OPTICS.spread^2 || continue
                support+=part.association
                point_sum+=part.association*part.point
                height_sum+=part.association*part.height
            end
            if support>peak
                peak=support
                peaks[rgb]=(point_sum/support,height_sum/support)
            end
        end
    end
    (;pieces,compact,peaks)
end

function place_current_layout(images)
    camera=place_neighborhood()
    place_neighborhood!(camera,images,1,0.,0.,0.)
    place_layout(place_cell_rows(camera))
end

function place_distinctiveness(pieces,point)
    total_mass=local_mass=0.
    for piece in pieces
        total_mass+=piece.association
        if abs(piece.point-point)<=2PLACE_OPTICS.spread
            local_mass+=piece.association
        end
    end
    local_mass/total_mass
end

function place_area(memory,current)
    pose=place_recall(memory.compact,current.compact)
    dispersed=isnothing(pose)
    dispersed && (pose=place_recall(memory.peaks,current.peaks))
    isnothing(pose) && return nothing
    colors=UInt32[]
    matches=NamedTuple{(:point,:weight,:nearness),Tuple{ComplexF64,Float64,Float64}}[]
    # A repeated material contributes at most one vote. Its location and
    # height must agree with the same inferred pose as the other colours.
    for rgb in sort!(collect(intersect(keys(memory.pieces),keys(current.pieces))))
        best=nearness=0.
        best_piece=best_seen=nothing
        for prior in memory.pieces[rgb]
            predicted=pose.rotation*prior.point+pose.estimate
            for seen in current.pieces[rgb]
                discrepancy=abs2(predicted-seen.point)+(prior.height-seen.height)^2
                evidence=prior.association*(1-discrepancy/PLACE_OPTICS.spread^2)
                if evidence>best
                    best=evidence
                    best_piece=prior
                    best_seen=seen
                    nearness=1/(1+abs2(seen.point)/PLACE_OPTICS.village^2)
                end
            end
        end
        best>0 || continue
        # If several trees look alike in either view, the correspondence
        # cannot be more specific than the more ambiguous side.
        best*=min(place_distinctiveness(memory.pieces[rgb],best_piece.point),
                  place_distinctiveness(current.pieces[rgb],best_seen.point))
        push!(colors,rgb)
        push!(matches,(point=best_piece.point,weight=best,nearness=nearness))
    end
    length(colors)>=2 || return nothing
    # Several colours of a single trunk and crown are correlated. Share
    # one unit of support within the same horizontal footprint, using the
    # separation already required for independent points in place_recall.
    strength=proximity=0.
    for cue in matches
        local_support=sum(other.weight for other in matches if abs(cue.point-other.point)<=2PLACE_OPTICS.spread)
        weight=cue.weight/max(1.,local_support)
        strength+=weight
        proximity+=weight*cue.nearness
    end
    # Distinguish a recognisable edge from a poor match. The distance here
    # is to the walk, not the hearth. Weak familiarity alone cannot prove exit.
    walk_distance=abs(pose.estimate)
    familiarity=proximity/strength
    certainty=strength/(1+strength)
    (;walk_distance,familiarity,certainty,colors,dispersed)
end

place_owner(saved)=saved===nothing ? (memory=nothing,motion=LW.home_distance_state()) :
    (;saved...,motion=LW.home_distance_state())

function place_picture!(owner,flame,images)
    area=hasproperty(owner,:neighborhood) ? place_area(owner.neighborhood,place_current_layout(images)) : nothing
    place_observe!(owner,flame,place_patches(images);area)
end
