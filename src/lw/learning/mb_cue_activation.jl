# Current decision only. Rank observed hypotheses before allocating action
# rows. The rank itself is never a bonus or a learning event.
function mb_cue_activation(map,pool,move,goal,H,threshold,now,stats;food_angle=nothing,ground=false,
        shape_links=nothing,place_recall=nothing)
    cues=pool.items
    directions=Union{Nothing,Int}[cue_walk_direction(c,move) for c in cues]
    shapes=[cues[i] for i in eachindex(cues) if directions[i]!==nothing && cues[i]["kind"]=="shape"]
    links=mb_goal_cue_links(map,shapes,goal,H,now)
    # Optional evidence from this observer's current view. Several same-colour
    # patches can leave no unique scene anchor. Keep the strongest relation
    # per walkable cue before ranking, never create an extra action.
    if shape_links!==nothing && get(map,"navigation_mode",nothing)=="goal_cues" && map["current_us"]==now
        for cue in shapes
            key=cue["key"]
            link=get(shape_links,key,nothing)
            link===nothing && continue
            link["goal"]==goal && link["source"]==cue["source"]=="ob:$now:$(map["actor"])" || continue
            link["label"]==cue["label"] && haskey(map["nodes"],link["node"]) || continue
            haskey(links,key) && links[key]["gain"]>=link["gain"] && continue
            mb_goal_cue_stats!(map)
            links[key]=link
        end
    end
    matches=isempty(shapes) ? nothing : mb_outbound_matches(map,goal,H,now)
    context=ground ? mb_search_frontier_context(map,goal,nothing,move,now) : nothing
    frontier=context===nothing ? nothing : D()
    outbound=zeros(length(cues))
    strengths=zeros(length(cues))
    indices=Int[]
    level=min(2,floor(Int,H/threshold))
    for i in eachindex(cues)
        cue=cues[i];key=cue["key"];walking=directions[i]!==nothing
        link=get(links,key,nothing)
        if walking && cue["kind"]=="shape"
            outbound[i]=mb_outbound_strength(map,matches,cue["label"])
        end
        # A remembered link can recall a partial shape, but never make it
        # certain, observable through an obstacle, or physically walkable.
        # A personal place hypothesis can recall an observed fragment. Its
        # support affects retrieval only, never execution, reward or arrival.
        place=place_recall===nothing || goal!="home" || cue["source"]!="ob:$now:$(map["actor"])" ?
            0. : get(place_recall,key,0.)
        cue["tier"]>level && link===nothing && outbound[i]<=0 && place<=0 && continue
        push!(indices,i)
        if link!==nothing || outbound[i]>0
            strengths[i]=(link===nothing ? 0. : link["gain"])+log1p(outbound[i])
        elseif goal=="food" && food_angle!==nothing && walking
            strengths[i]=food_sighting_gain(food_angle,cue["angle"])
        elseif context!==nothing && cue["kind"]!="food"
            patch=mb_search_frontier_evidence(map,context,!walking,cue["angle"],cue["distance"])
            frontier[key]=patch
            strengths[i]=patch.bonus-patch.penalty
        end
        place>0 && (strengths[i]=max(strengths[i],place))
    end

    # Ties include the whole equally supported group. In particular, no
    # evidence leaves ordinary exploration open instead of picking by ID.
    eligible=length(indices)
    width=mb_retrieval_budget(H)
    if eligible>width || eligible>OBSERVED_CUE_LIMIT
        sort!(indices;by=i->-strengths[i])
        if eligible>width
            cutoff=strengths[indices[width]]
            filter!(i->strengths[i]>=cutoff,indices)
        end
        if length(indices)>OBSERVED_CUE_LIMIT
            stats["capacity_dropped"]+=length(indices)-OBSERVED_CUE_LIMIT
            resize!(indices,OBSERVED_CUE_LIMIT)
        end
        # Only membership changes. Preserve the original order for sampling.
        sort!(indices)
    end
    audit=get!(stats,"activation") do
        D("food"=>D(),"home"=>D())
    end
    counts=audit[goal]
    counts["calls"]=get(counts,"calls",0)+1
    counts["eligible"]=get(counts,"eligible",0)+eligible
    counts["offered"]=get(counts,"offered",0)+length(indices)
    counts["narrowed"]=get(counts,"narrowed",0)+Int(length(indices)<eligible)
    (;map,indices,directions,links,outbound,frontier)
end
