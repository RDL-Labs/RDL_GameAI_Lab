# Waking recall only. The seed must already be a legal end of mb_search.
# A remembered success can strengthen a connection, never certify arrival.
function mb_observed_goal(s,node_key,goal)
    node=get(s["nodes"],node_key,nothing)
    node!==nothing && node[goal] && (goal!="food" || food_goal_node_matches(s,node_key))
end

function mb_goal_seeds(s,goal,terminals)
    seeds=Dict{String,Float64}()
    for key in keys(s["nodes"])
        mb_observed_goal(s,key,goal) && (seeds[key]=1.)
    end
    # A remembered viewpoint can guide a search without marking a node as food.
    viewpoint=goal=="food" ? food_sighting_viewpoint(s) : nothing
    if viewpoint!==nothing && haskey(s["nodes"],viewpoint)
        get!(seeds,viewpoint,FOOD_SIGHTING_RULES.confidence)
    end
    if !isempty(seeds) && s["chunks_enabled"]
        for (id,chunk) in s["chunks"]
            chunk["goal"]==goal && chunk["successes"]>0 && haskey(seeds,chunk["to"]) || continue
            goal=="food" && !food_goal_matches(s,D("mb_chunk"=>id)) && continue
            strength=(1+mb_chunk_depth(chunk))*mb_food_availability(s,chunk)
            seeds[chunk["to"]]=max(seeds[chunk["to"]],strength)
        end
    end
    for (key,channel) in terminals
        seeds[key]=max(get(seeds,key,0.),(1+channel.depth)/(1+channel.cost))
    end
    seeds
end

# Propagate along *recorded forward* links, working back from destinations.
# The strongest chain wins, so parallel variants cannot manufacture support.
# The same smoothed support as scene matching treats execution failure as
# evidence against the step. This affects recall only, never path cost or H.
function mb_goal_activation(s,goal,terminals,H,max_depth)
    seeds=mb_goal_seeds(s,goal,terminals)
    isempty(seeds) && return nothing
    incoming=Dict{String,Vector{Tuple{String,String,Float64}}}()
    for (key,edge) in s["edges"]
        edge["action"] in ("walk","scan") || continue
        positive=edge["samples"]+edge["matches"]
        negative=edge["misses"]+get(edge,"execution_failures",0)
        support=(1+positive)/(2+positive+negative)
        links=get!(() -> Tuple{String,String,Float64}[],incoming,edge["to"])
        push!(links,(edge["from"],key,support))
    end
    # Each layer admits only links that could still reach an endpoint in
    # the remaining steps. Repeated nodes are checked on the actual path.
    layers=Dict{String,Vector{Tuple{Float64,String}}}[]
    destinations=seeds
    origins=Dict{String,Float64}()
    for remaining in 1:max_depth
        layer=Dict{String,Vector{Tuple{Float64,String}}}()
        empty!(origins)
        for (destination,strength) in destinations
            links=get(incoming,destination,nothing)
            links===nothing && continue
            for (origin,key,support) in links
                relation=strength*support
                push!(get!(() -> Tuple{Float64,String}[],layer,origin),(-relation,key))
                origins[origin]=max(get(origins,origin,0.),relation)
            end
        end
        isempty(origins) && return nothing
        push!(layers,layer)
        remaining<max_depth && (destinations=merge(max,seeds,origins))
    end
    (;origins,layers,width=min(MB_SEARCH_BRANCH_LIMIT,mb_retrieval_budget(H)))
end
