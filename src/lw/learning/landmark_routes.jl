include("../../perception/load.jl")
isdefined(@__MODULE__, :LocalLightingField) || include("../perception/local_lighting.jl")
isdefined(@__MODULE__, :landmark_shape_candidates) || include("../perception/landmark_shapes.jl")
# Prebuilt scenes can enter through integrated.jl without running world generation.
isdefined(@__MODULE__, :TreeResources) || include("../world/tree_resources.jl")
# Static World geometry prepared once; observations retain the existing bounded output.
prepare_landmark_objects(objects, resources=nothing;tree_season=nothing) = [(x=Float64(o.x),z=Float64(o.z),
    tree_view=tree_appearance(o,resources,tree_season),
    radius=Float64(o.radius),height=Float64(o.height),
    color=hasproperty(o,:color) ? String(o.color) : "ochre",
    light_source=hasproperty(o,:light_source) ? Float64(o.light_source) : 0.) for o in objects]

# Point-light visibility is independent of whether a sparse shape ray hits it.
# Only bearing and coarse apparent brightness reach policy, never emitter IDs/positions.
function light_fan(objects,position,yaw;night=false,light_index=nothing,shapes=nothing)
    lights=Any[]
    for i in landmark_emitters(objects,light_index)
        o=objects[i]
        intensity=hasproperty(o,:light_source) ? Float64(o.light_source) : 0.
        check(isfinite(intensity) && intensity>=0,"light_source_intensity")
        intensity==0 && continue
        dx=o.x-position[1];dz=o.z-position[2];d=hypot(dx,dz)
        0<d<=min(512.,(night ? 144. : 48.)*sqrt(intensity)) || continue
        angle=mod(rad2deg(atan(dx,dz))-yaw+180,360)-180
        abs(angle)<=90 || continue
        landmark_light_blocked(objects,i,position,(dx/d,dz/d),d,o.radius,light_index,shapes) && continue
        brightness=intensity/max(1.,d*d)
        push!(lights,D("azimuth"=>[max(-90.,angle-7.5),min(90.,angle+7.5)],
            "brightness"=>brightness>=1/64 ? "bright" : brightness>=1/2304 ? "dim" : "faint"))
    end
    lights
end

# Port of the finite LW horizontal fan / directional color route roles.
# World geometry is consumed only here; policy receives color/angle/band/source.
function landmark_fan(objects,position,yaw,source;night=false,all_colors=false,illumination=night ? 0. : 1.,lighting=nothing,rho="coarse",shapes=nothing,light_index=nothing)
    features=Any[]
    shape_ambient_range=LANDMARK_SHAPE_RANGE*AmbientVision.range_factor(:human,illumination)
    shape_local_lighting=lighting!==nothing && illumination<1.
    shape_cast_range=shape_local_lighting ? LANDMARK_SHAPE_RANGE : shape_ambient_range
    # The light path may need occluders outside the dark shape cast.
    shapes===nothing && (shapes=landmark_shape_candidates(objects,position,
        light_index===nothing ? shape_cast_range : LANDMARK_SHAPE_RANGE))
    for angle in -90:15:90
        s,c=sincos(deg2rad(yaw+angle))
        idx,best=landmark_shape_hit(shapes,position,(s,c),shape_cast_range)
        hit=idx==0 ? nothing : objects[idx]
        # Occlusion precedes illumination: an unseen foreground surface must
        # not expose a lit object behind it. Illumination belongs to the sampled
        # surface, not to the observer's position.
        surface_light=illumination
        if hit!==nothing && shape_local_lighting
            shape_point=(position[1]+s*best,position[2]+c*best)
            surface_light=local_illumination(lighting,shape_point,illumination)
            best<=LANDMARK_SHAPE_RANGE*AmbientVision.range_factor(:human,surface_light) || (hit=nothing)
        end
        color=hit===nothing ? nothing : hasproperty(hit,:color) ? String(hit.color) : "ochre"
        if color!==nothing && (all_colors || color!="ochre")
            push!(features,D("color"=>color,"azimuth"=>[max(-90.,angle-7.5),min(90.,angle+7.5)],
                "range_band"=>best<=8 ? "near" : best<=24 ? "mid" : "far","distance"=>best))
            if hasproperty(hit,:tree_view) && hit.tree_view !== nothing
                features[end]["tree_view"] = visible_tree_traits(hit.tree_view,best,rho)
                if hasproperty(hit.tree_view,:foliage)
                    features[end]["foliage"]=visible_tree_foliage(hit.tree_view.foliage,best,rho,surface_light)
                end
                if hasproperty(hit.tree_view,:crop)
                    crop=visible_tree_crop(hit.tree_view.crop,best,rho,surface_light)
                    crop===nothing || (features[end]["tree_crop"]=crop)
                end
            end
        end
    end
    D("coverage"=>"complete","features"=>features,"source"=>source,"lights"=>light_fan(objects,position,yaw;night,light_index,shapes))
end

function landmark_patches(observed,color)
    observed["coverage"]=="complete" || return nothing
    fs=sort([f for f in observed["features"] if f["color"]==color],by=f->f["azimuth"][1])
    groups=Any[]
    for f in fs
        lo,hi=f["azimuth"]
        if !isempty(groups) && lo<=groups[end]["hi"]
            groups[end]["hi"]=max(hi,groups[end]["hi"])
            groups[end]["near"]|=f["range_band"]=="near"
            d=get(f,"distance",nothing)
            d!==nothing && (groups[end]["distance"]=min(something(groups[end]["distance"],Inf),d))
        else
            push!(groups,D("lo"=>lo,"hi"=>hi,"near"=>f["range_band"]=="near","distance"=>get(f,"distance",nothing)))
        end
    end
    [D("angle"=>(g["lo"]+g["hi"])/2,"near"=>g["near"],"width"=>g["hi"]-g["lo"],"distance"=>g["distance"]) for g in groups]
end
trail()=D("points"=>Any[],"overflow"=>false)
route_memory()=D("routes"=>D(),"outbound"=>trail(),"trip"=>nothing,"at_home"=>false,
    "cursors"=>Dict{String,Int}(),"day"=>-1,"selections"=>0,"admissions"=>0,"blocked"=>0)

function record_landmark!(t,obs,operation;relational=false)
    if obs["coverage"]!="complete";t["overflow"]=true;return;end
    t["overflow"] && return
    candidates=Any[]
    for color in sort(unique([f["color"] for f in obs["features"]]))
        ps=landmark_patches(obs,color)
        if length(ps)==1 && abs(ps[1]["angle"])<=45
            push!(candidates,(abs(ps[1]["angle"]),color))
        end
    end
    isempty(candidates) && return
    sort!(candidates)
    length(candidates)>1 && candidates[1][1]==candidates[2][1] && return
    color=candidates[1][2]
    !isempty(t["points"]) && t["points"][end]["color"]==color && return
    if length(t["points"])>=8;t["overflow"]=true;return;end
    point=D("color"=>color,"source"=>obs["source"],"result"=>operation)
    relational && (point["scene"]=something(relation_scene(obs),Any[]))
    push!(t["points"],point)
end

function admit_route!(memory,goal,t,receipt;relational=false)
    (t["overflow"] || isempty(t["points"])) && return
    for reverse in (false,true)
        g=reverse ? (goal=="food" ? "home" : "food") : goal
        points=reverse ? Base.reverse(t["points"]) : t["points"]
        key=g*":"*join([p["color"] for p in points],",")
        relational && (key*="/"*bytes2hex(sha256(JSON3.write(relation_signature(points))))[1:16])
        if !haskey(memory["routes"],key)
            length(memory["routes"])>=16 && continue
            memory["routes"][key]=D("goal"=>g,"points"=>deepcopy(points),"support"=>0,"H"=>0,"receipts"=>String[],"proposals"=>String[])
        end
        node=memory["routes"][key];ids=node[reverse ? "proposals" : "receipts"]
        if !(receipt in ids)
            push!(ids,receipt);length(ids)>32 && popfirst!(ids)
            if !reverse;node["support"]=min(8,node["support"]+1);node["H"]=0;memory["admissions"]+=1;end
        end
    end
end

function route_result!(m,obs,operation,action,status,goal,at_home,selected_route=nothing;delivered=String[],relational=false)
    at_home && m["trip"]===nothing && (m["at_home"]=true)
    if action=="walk" && status=="performed"
        if goal=="food" && m["at_home"] && m["trip"]===nothing
            record_landmark!(m["outbound"],obs,operation;relational=relational)
        elseif goal=="home" && m["trip"]!==nothing
            record_landmark!(m["trip"]["inbound"],obs,operation;relational=relational)
        end
    end
    if action=="pickup" && status=="picked_up" && m["trip"]===nothing
        m["trip"]=D("pickup"=>operation,"outbound"=>m["at_home"] ? deepcopy(m["outbound"]) : nothing,"inbound"=>trail())
        m["at_home"]=false
    elseif action=="deposit" && status=="performed"
        if m["trip"]!==nothing && m["trip"]["pickup"] in delivered
            for (g,t) in (("food",m["trip"]["outbound"]),("home",m["trip"]["inbound"]))
                t!==nothing && admit_route!(m,g,t,operation;relational=relational)
            end
        end
        m["trip"]=nothing;m["at_home"]=true;m["outbound"]=trail();empty!(m["cursors"])
    end
    if selected_route!==nothing && status=="blocked"
        node=m["routes"][selected_route];node["H"]=min(32,node["H"]+1);m["blocked"]+=1
    end
end

function landmark_candidates(move,obs,m,goal,source;include_routes=true,include_observed=true)
    obs["coverage"]=="complete" || return Any[]
    targets=Any[]
    # Angular bins are candidate directions, not identities of remembered lamps.
    light_bins=Dict{Int,Float64}()
    for light in get(obs,"lights",Any[])
        light["brightness"]=="bright" && continue # nearby recognition takes over; do not walk into a light
        angle=sum(light["azimuth"])/2
        bin=round(Int,angle/15)
        get!(light_bins,bin,15.0*bin)
    end
    for bin in sort(collect(keys(light_bins)))
        push!(targets,D("name"=>"light:$bin","color"=>nothing,"angle"=>light_bins[bin],"priority"=>SEARCH_ACTION_BASE.walk,"route"=>nothing))
    end
    for color in sort(unique([f["color"] for f in obs["features"]]))
        ps=landmark_patches(obs,color)
        # Near landmarks remain visible goals; stop at a stand-off distance,
        # rather than discarding the entire <=8 band (including entrance posts).
        if length(ps)==1 && ps[1]["width"]<=45 &&
            (!ps[1]["near"] || (ps[1]["distance"]!==nothing && ps[1]["distance"]>2.))
            push!(targets,D("name"=>"landmark:"*color,"color"=>color,"angle"=>ps[1]["angle"],"priority"=>SEARCH_ACTION_BASE.walk,"route"=>nothing))
        end
    end
    include_observed || empty!(targets)
    for key in sort(collect(keys(m["routes"])))
        include_routes || continue
        n=m["routes"][key];n["goal"]==goal || continue
        goal=="food" && !m["at_home"] && continue
        cursor=get(m["cursors"],key,1)
        while cursor<=length(n["points"])
            ps=landmark_patches(obs,n["points"][cursor]["color"])
            if length(ps)==1 && ps[1]["near"]
                cursor+=1
            else
                break
            end
        end
        m["cursors"][key]=cursor
        cursor>length(n["points"]) && continue
        color=n["points"][cursor]["color"];ps=landmark_patches(obs,color)
        length(ps)==1 || continue # Absent/ambiguous is never a remembered direction.
        push!(targets,D("name"=>"route:"*key,"color"=>color,"angle"=>ps[1]["angle"],
            "priority"=>2.5+(1+.25*n["support"])/(1+n["H"]),"route"=>key))
    end
    out=Any[]
    for t in targets
        rows=[r for r in move["energy"]["rows"] if r["cost"]!==nothing]
        isempty(rows) && continue
        sort!(rows,by=r->(abs(ANGLES[parse(Int,r["ref"])+1]-t["angle"]),r["cost"],r["ref"]))
        index=parse(Int,first(rows)["ref"])
        push!(out,D("method"=>t["name"],"action"=>"walk","direction"=>index,"priority"=>t["priority"],
            "question"=>"landmark_progress","steering_angle"=>t["angle"],"landmark_color"=>t["color"],"route"=>t["route"],"observation_source"=>source))
    end
    out
end
