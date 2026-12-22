# Native same-process port of runtime/ground_continuity.py.
function ground_sample_point(cell)
    distance,angle=cell["distance"],cell["angle"]
    (distance*sind(angle),distance*cosd(angle))
end
function ground_points(v,g)
    cells=v["cells"]
    [ground_sample_point(cells[i+1]) for i in g["sample_indices"]]
end
point_near(p,q,r)=hypot(p[1]-q[1],p[2]-q[2])<=r

# The same pair answers two questions: is this observation new, and is
# the old point still needed? Check support even after the retained list
# fills up. A later old point can still explain a current observation.
function merge_ground_points(observed,remembered)
    supported=fill(false,length(observed))
    merged=collect(promote_type(eltype(observed),eltype(remembered)),observed)
    length(merged)>32 && resize!(merged,32)
    for q in remembered
        covered=false
        for i in eachindex(observed)
            if point_near(observed[i],q,.25)
                supported[i]=true
                covered=true
            end
        end
        !covered && length(merged)<32 && push!(merged,q)
    end
    merged,!all(supported)
end

function ground_correspondences(observed,models)
    choices=Vector{Int}[]
    uses=zeros(Int,length(models))
    for points in observed
        options=Int[]
        for (i,model) in enumerate(models)
            structure_points_match(points,model["points"]) || continue
            push!(options,i)
            uses[i]+=1
        end
        push!(choices,options)
    end
    choices,uses
end

function ground_memory(actor)
 D("actor"=>actor,"sequence"=>0,"models"=>Any[],"source"=>nothing,"capture_us"=>-1,
   "events"=>Any[],"selections"=>0,"linked_updates"=>0,"structures"=>structure_memory(actor))
end
function update_ground!(s,v,result,patterns=nothing)
 source=v["source"];source["actor"]==s["actor"] || error("ground_model_binding")
 source["observation"]==s["source"] && return s
 linked=result!==nothing && result["actor"]==s["actor"] && result["source"]==s["source"] &&
    result["before_us"]==s["capture_us"] && result["after_us"]==source["capture_us"]
 empty!(s["events"])
 if s["source"]!==nothing && !linked
    empty!(s["models"]);push!(s["events"],"body_correspondence_unavailable")
 end
 models=s["models"]
 if linked
    s["linked_updates"]+=1
    if !isempty(models)
        sn,cs=sincosd(result["yaw"])
        right,forward=result["right"],result["forward"]
        for m in models
            pending=m["pending_transforms"]
            push!(pending,copy(result));length(pending)>32 && popfirst!(pending)
            m["points"]=structure_body_points(m["points"],sn,cs,right,forward)
            m["status"]="not_currently_supported";m["current_points"]=Any[]
        end
    end
 end
 capture_us=source["capture_us"]
 filter!(m->capture_us-m["last_seen_us"]<=8_000_000,models)
 patterns===nothing && (patterns=ground_patterns(v))
 groups=[g for g in patterns["groups"] if g["appearance"] in ("trampled_grass","bare_ground") && g["shape"]=="sampled_band_candidate"]
 observed=[ground_points(v,g) for g in groups]
 choices,uses=ground_correspondences(observed,models)
 # Existing indices stay stable. Newly appended bands are already observed.
 matched=fill(false,length(models))
 for (g,ps,options) in zip(groups,observed,choices)
    unique_match=length(options)==1 && uses[first(options)]==1
    if unique_match
        matched[first(options)]=true
        m=models[first(options)]
        m["points"],m["extended"]=merge_ground_points(ps,m["points"])
        push!(m["links"],D("from"=>last(m["sources"]),"to"=>source["observation"],"transforms"=>copy(m["pending_transforms"])))
        length(m["links"])>16 && popfirst!(m["links"]);empty!(m["pending_transforms"])
    else
        if !isempty(options);push!(s["events"],"ambiguous_correspondence");continue;end
        if length(models)>=8;push!(s["events"],"active_model_capacity");continue;end
        s["sequence"]+=1
        m=D("model_ref"=>"ground_$(s["sequence"])","points"=>ps,"sources"=>Any[],"links"=>Any[],"pending_transforms"=>Any[],"extended"=>false)
        push!(models,m)
    end
    m["status"]="observed";m["current_points"]=ps
    m["last_seen_us"]=capture_us;m["pattern_ref"]=g["pattern_ref"]
    push!(m["sources"],source["observation"]);length(m["sources"])>16 && popfirst!(m["sources"])
 end
 if !all(matched)
    # Count remembered samples here, even across different grass groups.
    grass=Iterators.flatten([ground_points(v,g) for g in patterns["groups"] if g["appearance"]=="grass"])
    for i in eachindex(matched)
        matched[i] && continue
        m=models[i]
        structure_points_match(m["points"],grass) && (m["status"]="observed_context_changed")
    end
 end
 s["source"]=source["observation"];s["capture_us"]=capture_us;s
end
# Per-actor scratch, outside ground memory and the checkpoint graph.
mutable struct GroundMethodIndex
    sequence::Int
    refs::Vector{String}
end
GroundMethodIndex()=GroundMethodIndex(-1,String[])

function prune_ground_methods!(index::GroundMethodIndex,ground,loops)
    models=ground["models"]
    sequence=ground["sequence"]
    # Every insertion increments sequence, even when replacing an expired
    # band. At fixed sequence only removals can change the live ID set.
    index.sequence==sequence && length(index.refs)==length(models) && return
    if index.sequence<0
        # Inherited or restored methods can predate this actor's observations.
        active=Set(m["model_ref"] for m in models)
        for loop in values(loops)
            filter!(kv->!startswith(first(kv),"ground_") || first(kv) in active,loop.methods)
        end
    else
        # Only live ground proposals can register new ground methods. A band
        # with no current visual support is still live until the model expires.
        for ref in index.refs
            any(m->m["model_ref"]==ref,models) && continue
            for loop in values(loops)
                delete!(loop.methods,ref)
            end
        end
    end
    empty!(index.refs)
    for m in models
        push!(index.refs,m["model_ref"])
    end
    index.sequence=sequence
    nothing
end

function ground_proposals(s,move)
 out=Any[]
 for m in s["models"]
    m["status"]=="observed" || continue
    points=m["current_points"]
    structures=s["structures"]
    if structures["source"]!==nothing
        structures["source"]==s["source"] || continue
        groups=[g for g in structures["observation"]["groups"] if g["kind"]=="worn_ground" &&
            any(p->any(q->point_near(p,q,1e-8),g["points"]),points)]
        # No single path proposal spanning multiple disconnected sampled components.
        length(groups)==1 || continue
        points=[p for p in points if any(q->point_near(p,q,1e-8),only(groups)["points"])]
        length(points)>=2 || continue
    end
    x,z=last(sort(points,by=q->(hypot(q...),q[2],q[1])))
    angle=rad2deg(atan(x,z))
    safe=[i for i in 1:5 if move["energy"]["rows"][i]["cost"]!==nothing && abs(ANGLES[i]-angle)<=22.5]
    isempty(safe) && continue
    i=first(sort(safe,by=i->abs(ANGLES[i]-angle)))
    push!(out,D("method"=>m["model_ref"],"action"=>"walk","direction"=>i-1,"steering_angle"=>angle,"priority"=>2.25,"question"=>"ground_extension"))
 end
 out
end

# Lack of current support is not evidence that following the band failed.
# Mirrors continuous_selection.review ground_extension's three-valued result.
function ground_extension_result(state,method,status,moved)
    state===nothing && return nothing
    index=findfirst(m->m["model_ref"]==method,state["models"])
    index===nothing && return nothing
    model=state["models"][index]
    model["status"]=="observed" || return nothing
    status=="performed" && moved && model["extended"]
end
