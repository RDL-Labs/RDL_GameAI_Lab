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

# The inferred footprints are local to one walk or picture. The same index
# in another scene has no connection to this one. Store relative positions
# once as a set of nodes, so any pair can be recalled without a dense graph.
struct PlacePiece
    point::ComplexF64
    height::Float64
    association::Float64
    group::Int
end

const PlaceAnchors=Dict{UInt32,Tuple{ComplexF64,Float64}}
struct PlaceSceneMB
    centers::Vector{ComplexF64}
    pieces::Dict{UInt32,Vector{PlacePiece}}
    compact::PlaceAnchors
    peaks::PlaceAnchors
end

# A nearby mix of trunk, leaf or roof colours can be one visual object.
# Group connected horizontal samples at the existing optical spread. A
# spatial hash keeps the search local even for a long walk. No class labels.
function place_footprints(points)
    spread=PLACE_OPTICS.spread
    buckets=Dict{Tuple{Int,Int},Vector{Int}}()
    parent=collect(eachindex(points))
    function root(i)
        while parent[i]!=i
            parent[i]=parent[parent[i]]
            i=parent[i]
        end
        i
    end
    for (i,point) in enumerate(points)
        x,z=floor(Int,real(point)/spread),floor(Int,imag(point)/spread)
        for dx in -1:1,dz in -1:1
            nearby=get(buckets,(x+dx,z+dz),nothing)
            nearby===nothing && continue
            for j in nearby
                abs2(point-points[j])<=spread^2 || continue
                parent[root(j)]=root(i)
            end
        end
        push!(get!(Vector{Int},buckets,(x,z)),i)
    end
    ids=Dict{Int,Int}()
    centers=ComplexF64[]
    sizes=Int[]
    groups=similar(parent)
    for (i,point) in enumerate(points)
        group=get!(ids,root(i)) do
            push!(centers,0.0im)
            push!(sizes,0)
            length(centers)
        end
        centers[group]+=point
        sizes[group]+=1
        groups[i]=group
    end
    centers./=sizes
    (;groups,centers)
end

function place_layout(rows)
    points=ComplexF64[complex(row.right,row.forward) for row in rows]
    (;groups,centers)=place_footprints(points)
    pieces=Dict{UInt32,Vector{PlacePiece}}()
    moments=PlaceMoments()
    for (i,row) in enumerate(rows)
        rgb=UInt32(row.rgb)
        point=points[i]
        height=Float64(row.height)
        # One additional view gives diminishing evidence of persistence.
        # The extent of the familiar area sets the scale for distance falloff.
        strength=(row.views/(1+row.views))/(1+abs2(point)/PLACE_OPTICS.village^2)
        push!(get!(Vector{PlacePiece},pieces,rgb),PlacePiece(point,height,strength,groups[i]))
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
    PlaceSceneMB(centers,pieces,compact,peaks)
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

# A colour can suggest a pose, but only a relation between distinct groups
# supplies place evidence. Keep the best surface per colour and pairing.
mutable struct PlacePair
    learned::Int
    observed::Int
    colors::Vector{UInt32}
    support::Float64
    proximity::Float64
    mass::Float64
    learned_surface::ComplexF64
    seen_surface::ComplexF64
end

function place_pairs(memory,current,pose)
    pairs_by_group=Dict{Tuple{Int,Int},PlacePair}()
    for rgb in sort!(collect(intersect(keys(memory.pieces),keys(current.pieces))))
        known=memory.pieces[rgb]
        visible=current.pieces[rgb]
        candidates=Dict{Tuple{Int,Int},Tuple{Float64,PlacePiece,PlacePiece}}()
        for prior in known
            predicted=pose.rotation*prior.point+pose.estimate
            for seen in visible
                discrepancy=abs2(predicted-seen.point)+(prior.height-seen.height)^2
                evidence=prior.association*(1-discrepancy/PLACE_OPTICS.spread^2)
                evidence>0 || continue
                key=(prior.group,seen.group)
                if !haskey(candidates,key) || evidence>first(candidates[key])
                    candidates[key]=(evidence,prior,seen)
                end
            end
        end
        for (key,(evidence,prior,seen)) in candidates
            support=evidence*min(place_distinctiveness(known,prior.point),
                                 place_distinctiveness(visible,seen.point))
            pair=get!(pairs_by_group,key) do
                PlacePair(key...,UInt32[],0.,0.,0.,0.0im,0.0im)
            end
            push!(pair.colors,rgb)
            # More colours can improve the match, never create another node.
            pair.support+=(1-pair.support)*support
            pair.mass+=support
            pair.proximity+=support/(1+abs2(seen.point)/PLACE_OPTICS.village^2)
            pair.learned_surface+=support*prior.point
            pair.seen_surface+=support*seen.point
        end
    end
    # Partial views can split a tree or merge adjacent objects. Do not use
    # the same learned or observed object for both ends of a relation.
    ordered=sort!(collect(values(pairs_by_group));by=p->(-p.support,p.learned,p.observed))
    matched=PlacePair[]
    known_used=BitSet()
    seen_used=BitSet()
    for pair in ordered
        (pair.learned in known_used || pair.observed in seen_used) && continue
        push!(matched,pair)
        push!(known_used,pair.learned)
        push!(seen_used,pair.observed)
    end
    matched
end

# Test the learned spacing AND direction in one common rotation. Translation
# cancels. Relative displacement contains the uncertainty at both endpoints.
function place_links(memory,current,matched,rotation)
    grounding=zeros(length(matched))
    relations=0
    scale=PLACE_OPTICS.spread
    for i in eachindex(matched),j in 1:i-1
        a,b=matched[i],matched[j]
        baseline=memory.centers[a.learned]-memory.centers[b.learned]
        observed=current.centers[a.observed]-current.centers[b.observed]
        min(abs2(baseline),abs2(observed))>(2scale)^2 || continue
        # The centre of the visible part of a house moves when a wall is
        # hidden. Measure the vector between corresponding surfaces instead.
        learned_span=a.learned_surface/a.mass-b.learned_surface/b.mass
        seen_span=a.seen_surface/a.mass-b.seen_surface/b.mass
        fit=1-abs2(rotation*learned_span-seen_span)/(2scale^2)
        fit>0 || continue
        relations+=1
        # Each node lends support to its neighbours. A missing neighbour
        # gives no support and never cancels the rest of the configuration.
        grounding[i]+=(1-grounding[i])*fit*b.support
        grounding[j]+=(1-grounding[j])*fit*a.support
    end
    (;grounding,relations)
end

function place_area(memory,current)
    pose=place_recall(memory.compact,current.compact)
    dispersed=isnothing(pose)
    dispersed && (pose=place_recall(memory.peaks,current.peaks))
    isnothing(pose) && return nothing
    matched=place_pairs(memory,current,pose)
    (;grounding,relations)=place_links(memory,current,matched,pose.rotation)
    relations>0 || return nothing
    colors=UInt32[]
    groups=Int[]
    strength=proximity=0.
    for (i,pair) in enumerate(matched)
        weight=pair.support*grounding[i]
        weight>0 || continue
        push!(groups,pair.learned)
        append!(colors,pair.colors)
        strength+=weight
        proximity+=weight*pair.proximity/pair.mass
    end
    sort!(unique!(colors))
    # Distinguish a recognisable edge from a poor match. The distance here
    # is to the walk, not the hearth. Weak familiarity alone cannot prove exit.
    walk_distance=abs(pose.estimate)
    familiarity=proximity/strength
    certainty=strength/(1+strength)
    (;walk_distance,familiarity,certainty,colors,dispersed,groups,relations)
end

place_owner(saved)=saved===nothing ? (memory=nothing,motion=LW.home_distance_state()) :
    (;saved...,motion=LW.home_distance_state())

function place_picture!(owner,flame,images)
    area=hasproperty(owner,:neighborhood) ? place_area(owner.neighborhood,place_current_layout(images)) : nothing
    place_observe!(owner,flame,place_patches(images);area)
end
