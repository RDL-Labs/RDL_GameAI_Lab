# Shared, actor-relative grouping of sampled ground and obstacle surfaces.
# Edges are hypotheses between samples, never surveyed continuous geometry.
structure_kind(appearance)=appearance in ("bare_ground","trampled_grass") ? "worn_ground" : appearance
structure_memory(actor)=D("actor"=>actor,"source"=>nothing,"capture_us"=>-1,"sequence"=>0,
    "models"=>Any[],"events"=>Any[],"observation"=>nothing)

# Preserve the original order (smallest sample first). A continuity join
# always has two sampled endpoints of the same kind, including clear rays.
function structure_components(sampled,kinds,joins)
    owner=zeros(Int,length(joins))
    components=Vector{Int}[]
    todo=Int[]
    for seed in eachindex(joins)
        sampled[seed] && kinds[seed]!="clear_ray" && iszero(owner[seed]) || continue
        component=Int[]
        push!(components,component)
        owner[seed]=length(components)
        push!(todo,seed)
        while !isempty(todo)
            i=pop!(todo)
            push!(component,i)
            for j in joins[i]
                iszero(owner[j]) || continue
                owner[j]=owner[seed]
                push!(todo,j)
            end
        end
        sort!(component)
    end
    components,owner
end

# The original filtered comprehensions returned Any[] for empty selections
# and Vector{D} otherwise. Keep both the types and the record aliases.
structure_records(records)=isempty(records) ? Any[] : records

function local_structures(ground,obstacles;max_link=2.5,compact=false)
    nodes=Any[];edges=Tuple{Int,Int}[]
    for (i,c) in enumerate(ground["cells"])
        push!(nodes,D("sample"=>i,"layer"=>"ground","kind"=>structure_kind(c["appearance"]),
            "status"=>c["status"],"point"=>(c["distance"]*sind(c["angle"]),c["distance"]*cosd(c["angle"]))))
        for j in ground_neighbors(i);i<j && push!(edges,(i,j));end
    end
    # The ray sensor's explicit sample indices preserve missing/clear intervals.
    offset=length(nodes)
    for (i,c) in enumerate(obstacles["samples"])
        push!(nodes,D("sample"=>offset+i,"layer"=>"obstacle","kind"=>c["status"]=="hit" ? "obstacle" : "clear_ray",
            "status"=>c["status"] in ("hit","clear") ? "sampled" : "occluded",
            "point"=>(c["distance"]*sind(c["angle"]),c["distance"]*cosd(c["angle"]))))
        i>1 && push!(edges,(offset+i-1,offset+i))
    end
    n=length(nodes);neighbors=[Int[] for _ in 1:n];joins=[Int[] for _ in 1:n]
    sampled=Bool[node["status"]=="sampled" for node in nodes]
    kinds=Any[node["kind"] for node in nodes]
    boundaries=Any[];links=D[]
    for (i,j) in edges
        push!(neighbors[i],j);push!(neighbors[j],i)
        reason=if !sampled[i] || !sampled[j]
            "unobserved"
        elseif kinds[i]!=kinds[j]
            "observed_transition"
        else
            p,q=nodes[i]["point"],nodes[j]["point"]
            hypot(p[1]-q[1],p[2]-q[2])>max_link ? "unresolved_interval" : "sampled_continuity"
        end
        if reason=="sampled_continuity"
            push!(joins[i],j);push!(joins[j],i)
            compact || kinds[i]=="clear_ray" || push!(links,D("samples"=>[i,j],"status"=>reason))
        else
            push!(boundaries,D("samples"=>[i,j],"status"=>reason))
        end
    end
    components,owner=structure_components(sampled,kinds,joins)
    if !compact
        group_links=[D[] for _ in components]
        group_boundaries=[D[] for _ in components]
        # Route each record in sensor order. A long interval can have both
        # ends in the same component via another path. Attach it only once.
        for link in links
            i=first(link["samples"]::Vector{Int})
            push!(group_links[owner[i]],link)
        end
        for boundary in boundaries
            i,j=boundary["samples"]::Vector{Int}
            left,right=owner[i],owner[j]
            left!=0 && push!(group_boundaries[left],boundary)
            right!=0 && right!=left && push!(group_boundaries[right],boundary)
        end
    end
    groups=Any[]
    for (id,component) in enumerate(components)
        seed=first(component)
        push!(groups,D("kind"=>kinds[seed],"layer"=>nodes[seed]["layer"],"samples"=>component,
            "points"=>[nodes[i]["point"] for i in component],
            "links"=>compact ? nothing : structure_records(group_links[id]),
            "boundaries"=>compact ? nothing : structure_records(group_boundaries[id]),
            "outside_observation"=>"unknown","continuity"=>"between_samples_unverified"))
    end
    breaks=Any[]
    for middle in 1:n
        sampled[middle] || continue
        ns=neighbors[middle]
        for i in ns, j in ns
            i<j || continue
            sampled[i] && sampled[j] || continue
            kinds[i]==kinds[j] && kinds[i]!=kinds[middle] && kinds[i]!="clear_ray" || continue
            push!(breaks,D("samples"=>[i,middle,j],"kind"=>kinds[i],"status"=>"sampled_break","passability"=>"unverified"))
        end
    end
    D("source"=>ground["source"],"nodes"=>nodes,"groups"=>groups,"breaks"=>breaks,
        "boundaries"=>boundaries,"max_link"=>max_link,"authority"=>"local sampled structure hypotheses")
end

function update_structures!(state,ob,result)
    source=ob["source"];source["actor"]==state["actor"] || error("structure_actor")
    same_observation=source["observation"]==state["source"]
    previous=state["observation"]
    same_observation && previous!==nothing && get(previous,"rho",nothing)==get(ob,"rho",nothing) &&
        get(previous,"boundary_representation",nothing)==get(ob,"boundary_representation",nothing) && return state
    linked=same_observation || (result!==nothing && result["actor"]==state["actor"] && result["source"]==state["source"] &&
        result["before_us"]==state["capture_us"] && result["after_us"]==source["capture_us"])
    empty!(state["events"])
    if state["source"]!==nothing && !linked
        empty!(state["models"]);push!(state["events"],"body_correspondence_unavailable")
    end
    if linked && !same_observation
        sn,cs=sincosd(result["yaw"])
        for m in state["models"]
            m["points"]=[(cs*(x-result["right"])-sn*(z-result["forward"]),sn*(x-result["right"])+cs*(z-result["forward"])) for (x,z) in m["points"]]
            m["status"]="not_currently_supported"
            # Old topology cannot be presented as current evidence.
            m["current"]=nothing
        end
    end
    filter!(m->source["capture_us"]-m["last_seen_us"]<=8_000_000,state["models"])
    groups=[g for g in ob["groups"] if g["kind"] in ("worn_ground","water","obstacle")]
    choices=[[i for (i,m) in enumerate(state["models"]) if m["kind"]==g["kind"] &&
        count(p->any(q->hypot(p[1]-q[1],p[2]-q[2])<=.6,m["points"]),g["points"])>=2] for g in groups]
    old=copy(state["models"])
    for (g,options) in zip(groups,choices)
        unique_match=length(options)==1 && count(cs->first(options) in cs,choices)==1
        if unique_match
            model=old[first(options)]
        else
            # Split/merge evidence starts new hypotheses rather than retaining a false union.
            for i in options;old[i]["status"]="restructured";end
            !isempty(options) && push!(state["events"],"split_or_merge")
            filter!(m->m["status"]!="restructured",state["models"])
            if count(m->m["kind"]==g["kind"],state["models"])>=8
                push!(state["events"],"capacity");continue
            end
            state["sequence"]+=1
            model=D("model_ref"=>"structure_$(state["sequence"])","kind"=>g["kind"])
            push!(state["models"],model)
        end
        model["points"]=copy(g["points"]);model["current"]=g;model["status"]="observed"
        model["last_seen_us"]=source["capture_us"];model["source"]=source["observation"]
    end
    state["source"]=source["observation"];state["capture_us"]=source["capture_us"];state["observation"]=ob
    state
end
