# A region is a hypothesis at this comparison only. Trial identity, reward and
# H stay with the source that will actually be tried. No world lookup.
function food_area_position(candidate,visible,grid,sightings)
    ref=candidate["ref"]
    if get(candidate,"source",nothing)!="memory"
        for observed in visible
            observed["ref"]==ref || continue
            haskey(observed,"right") && haskey(observed,"forward") || return nothing
            return (right=Float64(observed["right"]),forward=Float64(observed["forward"]))
        end
        return nothing
    end
    # A successful route may supply the score even when a separate sighting
    # supplies the position. A scene key alone has no usable spatial offset.
    sightings===nothing && return nothing
    sighting=get(sightings,ref,nothing)
    sighting===nothing ? nothing : food_sighting_offset(grid,sighting)
end

# Within pickup, distribute the existing probability mass over regions, then
# over sources in each region. Preserve order and use the original single draw.
function food_area_distribution!(map,rows,probabilities,visible,rho)
    rho in ("coarse","fine") || return nothing
    rules=FOOD_AREA_RULES
    fraction=rho=="fine" ? rules.fine_fraction : rules.coarse_fraction
    grid=food_sighting_grid(map)
    sightings=food_sightings(map)
    pickup=findall(c->c["technique"]=="pickup",rows)
    isempty(pickup) && return nothing
    # Strongest first, stable ties. Membership is relative to a single anchor,
    # so a chain of weak neighbours cannot connect two distant places.
    sort!(pickup,by=i->-probabilities[i])
    centers=Tuple{Float64,Float64,Float64,Int}[]
    anchor=zeros(Int,length(rows))
    members=zeros(Int,length(rows))
    totals=zeros(length(rows))
    weights=zeros(length(rows))
    groups=0
    for i in pickup
        pos=food_area_position(rows[i],visible,grid,sightings)
        owner=i
        if pos!==nothing
            distance=hypot(pos.right,pos.forward)
            if distance>rules.reach_lw
                radius=distance*fraction
                for (x,y,r,j) in centers
                    if (pos.right-x)^2+(pos.forward-y)^2<=min(radius,r)^2
                        owner=j
                        break
                    end
                end
                owner==i && push!(centers,(pos.right,pos.forward,radius,i))
            end
        end
        anchor[i]=owner
        members[owner]+=1
        if owner==i
            groups+=1
            weights[i]=probabilities[i]
        elseif members[owner]==2
            weights[owner]+=rules.backup_weight*probabilities[i]
        end
        totals[owner]+=probabilities[i]
    end
    if groups<length(pickup) && sum(weights)>0
        scale=sum(totals)/sum(weights)
        for i in pickup
            j=anchor[i]
            totals[j]>0 && (probabilities[i]=scale*weights[j]*(probabilities[i]/totals[j]))
        end
    end
    (;rho,anchor,groups,sites=length(pickup))
end

food_area_in_reach(observed)=get(observed,"acquisition","pickup")=="pickup" &&
    observed["distance"]<=FOOD_AREA_RULES.reach_lw

# A newly resolved alternative can change the choice, without forcing pickup
# or retrying the same comparison every second it remains visible.
function food_area_new_alternative(choice,visible)
    choice["technique"] in ("pickup","explore") || return false
    considered=get(choice,"compared_in_reach",())
    any(observed->food_area_in_reach(observed) && observed["ref"]==choice["ref"],visible) && return false
    any(observed->food_area_in_reach(observed) && !(observed["ref"] in considered),visible)
end
