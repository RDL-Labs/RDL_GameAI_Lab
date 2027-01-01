# Positional evidence for a hand already here or at a prospective stop.
function food_reach_fit(distance,reach,uncertainty)
    margin=reach-distance
    uncertainty>0 ? (1+margin/hypot(margin,uncertainty))/2 : 1.
end

# A local refinement of an already selected approach. Every alternative
# predicts cost up to an observed interaction position, not just step one.
function food_approach_field(surface,target,path,reach,radius,uncertainty,confidence)
    hand=target.-path.point
    distance=approach_length(hand)
    distance<=reach || return nothing
    # Soft reach margin at the observer's current positional uncertainty.
    # A low sample along the hand segment is evidence of occlusion, not a
    # world test. Samples in the uncertain target itself may be its support.
    fit=food_reach_fit(distance,reach,uncertainty)
    exposed=if distance>uncertainty
        v=hand.*(1-uncertainty/distance)
        min(1.,approach_gap(surface.low,path.point,v,approach_dot(v,v))/radius)
    else
        1.
    end
    chance=confidence*fit*exposed
    # Value one reachable interaction in units of reach. The entire walk,
    # including estimated work and passage risk, is paid even on a miss.
    merge(relational_transition(0.,reach*chance;cost=path.cost),(;distance,chance))
end

function food_local_bearing(target,obstacles,structures,clearance,span)
    obstacles===nothing && return nothing
    angle=atand(target...)
    map=structures!==nothing && structures["source"]==get(obstacles,"source",nothing) ? structures["observation"] : nothing
    step=map!==nothing && haskey(map,"rho") ? rho_descent(angle,map;clearance,span) :
        structure_descent(angle,obstacles,structures;clearance)
    step===nothing ? nothing : step.angle
end

# Project an ordinary stride, a locally steered stride or the remainder
# of the current chain through the SAME observed space as new corridors.
function food_projected_path(surface,points,radius,span,effort,rules)
    from=(0.,0.)
    cost,risk,ticks=0.,0.,0
    for point in points
        edge=approach_edge(surface,from,point,radius,span,effort,rules)
        edge===nothing && return nothing
        cost+=edge.cost
        risk+=edge.risk
        ticks+=edge.ticks
        from=point
    end
    (;point=from,cost,ticks,risk,points)
end

function food_approach_choice(surface,target,radius,span,effort,pressure,rules,reach,
                              uncertainty,confidence,bearing,remaining;price_reach=false)
    distance=approach_length(target)
    # A common score for each feasible end position. Retaining the current
    # chain on an unchanged score avoids restarting its time forecast.
    candidates=NamedTuple[]
    function offer(kind,path)
        path===nothing && return
        field=food_approach_field(surface,target,path,reach,radius,uncertainty,confidence)
        field===nothing || push!(candidates,(;kind,path,field))
    end
    project(points)=food_projected_path(surface,points,radius,span,effort,rules)
    remaining===nothing || offer(:continue_route,project(remaining))
    # Add the edge of the interaction area and a stop with room for the
    # current measurement error. Both pay the same risk as any other path.
    if price_reach && distance>reach
        for margin in (0.,min(uncertainty,reach))
            stop=target.*((distance-reach+margin)/distance)
            offer(:straight,project([stop]))
            iszero(uncertainty) && break
        end
    end
    # A cheap heading can win even with a complete detour on offer. Price
    # the remaining straight travel, including the first stride's risk.
    direct=atand(target...)
    for (kind,angle) in ((:straight,direct),(:local_step,bearing))
        angle===nothing && continue
        kind===:local_step && angle==direct && continue
        first_step=min(span,distance).*sincosd(angle)
        tail=target.-first_step
        gap=approach_length(tail)
        offer(kind,project([first_step]))
        gap>0 || continue
        # A projection can be sampled at stride intervals without looping
        # through every future stride of a fatigued actor.
        spacing=max(span,2radius)
        for i in max(1,ceil(Int,(gap-reach)/spacing)):ceil(Int,gap/spacing)
            stop=first_step.+min(1.,i*spacing/gap).*tail
            offer(kind,project([first_step,stop]))
        end
    end
    # Share the prefix search across all terminal points in the reach area.
    prefixes=NamedTuple[]
    approach_chain(surface,target,radius,span,effort,pressure,rules;prefixes)
    for prefix in prefixes
        offer(:corridor,prefix)
    end
    winner=relational_best(c->c.field,candidates)
    winner===nothing && return nothing
    scores=map((:continue_route,:straight,:local_step,:corridor)) do kind
        best=relational_best(c->c.kind===kind ? c.field : nothing,candidates)
        best===nothing ? nothing : best.field.expected
    end
    merge(winner.candidate,(;scores,positions=length(candidates)))
end
