# Goal-linked cue hypotheses, not object identities or a new join subgoal.
function mb_goal_cue_stats!(s)
    get!(s,"goal_cues") do
        D("offered"=>0,"selected"=>0,"by_goal"=>D(),"records"=>Any[],"cache"=>D())
    end
end

function mb_goal_cue_links(s,walk_shapes,goal,H,now)
    links=D()
    get(s,"navigation_mode","explicit_join")=="goal_cues" || return links
    (isempty(walk_shapes) || s["current"]===nothing || s["current_us"]!=now) && return links
    stats=mb_goal_cue_stats!(s)
    cache=get(stats["cache"],goal,nothing)
    goal_ref=goal=="food" ? get(get(get(s,"acquisition",D()),"choice",nothing)===nothing ? D() : s["acquisition"]["choice"],"ref",nothing) : nothing
    # Derived index only: 64-second refresh does not expire memories or forbid recall.
    if cache===nothing || get(cache,"goal_ref",nothing)!=goal_ref || cache["credits"]!=s["chunk_goal_credits"] || now>=cache["refresh_us"]
        cache=D("terminals"=>mb_channel_terminals(s,goal),"goal_ref"=>goal_ref,"credits"=>s["chunk_goal_credits"],"refresh_us"=>now+64_000_000)
        stats["cache"][goal]=cache
    end
    terminals=cache["terminals"];isempty(terminals) && return links
    if goal=="food"
        terminals=filter(pair->food_goal_matches(s,D("mb_chunk"=>last(pair).chunk)),terminals)
        isempty(terminals) && return links
    end
    # Derived purpose index is reused until the existing refresh/credit boundary.
    # Do not inspect every node's features merely to choose which node to inspect.
    ordered=get!(cache,"ordered_terminals") do
        all_terminals=cache["terminals"]
        sort(collect(keys(all_terminals)),by=k->(-all_terminals[k].depth/(1+all_terminals[k].cost),k))
    end
    function usable(match)
        c=terminals[match["key"]]
        all(k->haskey(s["edges"],k),c.path) || return false
        haskey(s["chunks"],c.chunk) || return false
        s["edges"][first(c.path)]["action"]=="walk" || return false
        features=s["nodes"][match["key"]]["features"]
        any(cue->haskey(features,cue["label"]),walk_shapes)
    end
    matches=mb_correspondences(s,keys(terminals),now;scope="goal_cue",H=H,
        ordered_targets=filter(k->haskey(terminals,k),ordered),usable=usable)
    for cue in walk_shapes
        best=0.;evidence=nothing
        for match in matches
            c=terminals[match["key"]]
            # Sleep can remove edges between index refreshes; never use stale links.
            all(k->haskey(s["edges"],k),c.path) || continue
            chunk=get(s["chunks"],c.chunk,nothing);chunk===nothing && continue
            edge=s["edges"][first(c.path)];edge["action"]=="walk" || continue
            features=s["nodes"][match["key"]]["features"]
            f=get(features,cue["label"],nothing);f===nothing && continue
            # A co-visible object behind the successful movement is weak evidence.
            historical=exp(-abs(wrap_angle(f.angle-edge["offset"]))/45)
            aligned=exp(-abs(wrap_angle(cue["angle"]-(match["anchor"]+edge["offset"])))/45)
            strength=2match["weight"]*mb_chunk_depth(chunk)*mb_food_availability(s,chunk)/(1+c.cost)*historical*aligned
            if strength>best
                best=strength;evidence=(node=match["key"],chunk=c.chunk,confidence=match["confidence"])
            end
        end
        best>0 || continue
        links[cue["key"]]=D("goal"=>goal,"label"=>cue["label"],"strength"=>best,"gain"=>log1p(best),
            "node"=>evidence.node,"chunk"=>evidence.chunk,"confidence"=>evidence.confidence)
    end
    links
end
function mb_goal_cue_apply!(s,p,link)
    p["priority"]+=link["gain"]
    p["mb_goal_cue"]=link
    s["goal_cues"]["offered"]+=1
end
function mb_goal_cue_project!(s,candidates,pool,goal,H,now)
    walking=Set(p["method"] for p in candidates if p["action"]=="walk")
    shapes=[c for c in pool.items if c["kind"]=="shape" && c["key"] in walking]
    links=mb_goal_cue_links(s,shapes,goal,H,now)
    for p in candidates
        p["action"]=="walk" || continue
        link=get(links,p["method"],nothing)
        link===nothing || mb_goal_cue_apply!(s,p,copy(link))
    end
    candidates
end
function mb_goal_cue_selected!(s,p,now)
    evidence=get(p,"mb_goal_cue",nothing);evidence===nothing && return
    stats=s["goal_cues"];stats["selected"]+=1
    goal=evidence["goal"];stats["by_goal"][goal]=get(stats["by_goal"],goal,0)+1
    push!(stats["records"],merge(D("us"=>now,"method"=>p["method"]),evidence))
    length(stats["records"])>64 && popfirst!(stats["records"])
end
