# Four-house experiment. The camera rehearsal is separate from the timed
# outing. Only a resident's own visual fragments survive the reset.
const HOME_VIEW_TURNS=(0.,90.,180.,270.) # degrees, fixture only (overlapping forward fields)
struct HomeFragment
    rgb::UInt32
    point::ComplexF64                    # right + im*forward, LW
    bearing::Float64
end
struct HomeAnchor
    rgb::UInt32
    point::ComplexF64                    # in the learned scene, relative to perceived fire
    binding::Float64
    light_area::Float64                  # learned lit pixels × distance² / panel width²
end
HomeAnchor(rgb,point,binding)=HomeAnchor(rgb,point,binding,0.)

# Use the same horizontal angular samples as the shape cues. An uncoloured
# silhouette, clothing or fire itself must not corroborate its own identity.
const HOME_FAN_ANGLES=-90.:15.:90. # degrees, first elevation in VillageEyes.decode
function home_fragments(obs)
    parts=HomeFragment[]
    for (i,angle) in enumerate(HOME_FAN_ANGLES)
        d=obs.fan[i,1]
        isfinite(d) && d<=PLACE_OPTICS.range || continue
        c=obs.colors[i,1]
        c in (0x654635,0xf1c38f,VillageLight.SHAPE_ONLY) && continue
        (c in VillageLight.FIRE_COLORS || c in VillageEyes.SHIRTS) && continue
        push!(parts,HomeFragment(c,complex(sind(angle),cosd(angle))*d,angle))
    end
    # All similar flames have the SAME appearance. There is no lamp index.
    for b in obs.beacons
        push!(parts,HomeFragment(VillageEyes.TORCH_FLAME,complex(b.r,b.f),atand(b.r,b.f)))
    end
    parts
end

function home_anchors(photos;panel_width=nothing)
    samples=Tuple{UInt32,ComplexF64,Int}[]
    areas=Float64[]
    origins=ComplexF64[]
    for (turn,obs) in photos
        rotation=cispi(-turn/180)
        flame=VillageEyes.camp(obs)
        flame===nothing || push!(origins,complex(flame["right"],flame["forward"])*rotation)
        for part in home_fragments(obs)
            point=rotation*part.point
            area=0.
            if panel_width!==nothing && part.rgb==VillageEyes.TORCH_FLAME
                beacon=findfirst(b->complex(b.r,b.f)==part.point,obs.beacons)
                beacon===nothing || (area=obs.beacons[beacon].n*abs2(point)/panel_width^2)
            end
            i=findfirst(s->s[1]==part.rgb && abs(s[2]-point)<=PLACE_OPTICS.spread,samples)
            if i===nothing
                push!(samples,(part.rgb,point,1))
                push!(areas,area)
            else
                rgb,old,n=samples[i]
                samples[i]=(rgb,(n*old+point)/(n+1),n+1)
                areas[i]=(n*areas[i]+area)/(n+1)
            end
        end
    end
    isempty(origins) && return HomeAnchor[]
    hearth=sum(origins)/length(origins)
    # Same diminishing support and distance scale as place_layout.
    [HomeAnchor(rgb,p-hearth,(n/(n+1))/(1+abs2(p-hearth)/PLACE_OPTICS.village^2),areas[j])
        for (j,(rgb,p,n)) in enumerate(samples)]
end

# Test camera poses only. No training action, prescribed movement, learned
# compass, night starting position or ground-truth bearing enters home_anchors.
function learn_home_views(base,world,backend)
    (;field,torches,home,food,dry)=scene_lights(base,world)
    VillageEyes.reset!(true,backend)
    VillageEyes.PLANTS[]=VillageEyes.plant_parts.(food)
    VillageLight.sync!(backend,base.clock,base.clock.phase_boundaries_us[3]÷2,field,torches,home)
    wear=LW.GroundWear(base.clock.day_us)
    stock=[f.stock for f in food]
    people=Dict(a=>Tuple(p) for (a,p) in zip(LW.IDS,base.scene.positions))
    width=last(VillageEyes.WIDTHS)
    widths=Dict(a=>width for a in LW.IDS)
    photos=Dict(a=>Tuple{Float64,NamedTuple}[] for a in LW.IDS)
    for turn in HOME_VIEW_TURNS
        VillageEyes.prepare!(backend,LW.IDS,people,Dict(a=>turn for a in LW.IDS),widths)
        for (i,a) in enumerate(LW.IDS)
            picture=VillageEyes.render(VillageEyes.MESH[],VillageEyes.PLANTS[],stock,people,a,
                people[a],turn,width,dry,wear,backend,i)
            push!(photos[a],(turn,VillageEyes.decode(picture)))
        end
    end
    Dict(a=>home_anchors(photos[a];panel_width=width) for a in LW.IDS)
end

# Fit present fragments to remembered relations. A lone light cannot set
# the pose. A missing fragment never supplies a replacement location.
struct HomeFit
    origin::ComplexF64
    rotation::ComplexF64
    support::Float64
    pairs::Vector{Tuple{Int,Int,Float64}}
end
function home_fit(anchors,parts,rotation,origin,possible)
    matches=Tuple{Int,Int,Float64}[]
    for (i,j) in possible
        error=abs2(parts[i].point-(rotation*anchors[j].point+origin))
        fit=1-error/PLACE_OPTICS.spread^2
        fit>0 && push!(matches,(i,j,fit))
    end
    sort!(matches;by=p->-p[3])
    pairs=Tuple{Int,Int,Float64}[]
    support=0.
    for (i,j,fit) in matches
        any(p->p[1]==i || p[2]==j,pairs) && continue
        push!(pairs,(i,j,fit))
        support+=fit
    end
    HomeFit(origin,rotation,support,pairs)
end

# Pose proposals use two separated appearances. Competing poses from
# indistinguishable lights lower confidence instead of settling a tie by ID.
function home_pose(anchors,parts,possible)
    scale=PLACE_OPTICS.spread
    best=nothing
    hypotheses=HomeFit[]
    for a in eachindex(possible), b in 1:a-1
        i,j=possible[a]
        k,l=possible[b]
        (i==k || j==l) && continue
        seen=parts[i].point-parts[k].point
        learned=anchors[j].point-anchors[l].point
        min(abs(seen),abs(learned))>2scale || continue
        abs(abs(seen)-abs(learned))<2scale || continue
        rotation=sign(seen/learned)
        origin=(parts[i].point+parts[k].point-rotation*(anchors[j].point+anchors[l].point))/2
        fit=home_fit(anchors,parts,rotation,origin,possible)
        push!(hypotheses,fit)
        (best===nothing || fit.support>best.support) && (best=fit)
    end
    best===nothing && return nothing
    alternative=maximum((f.support for f in hypotheses if abs(f.origin-best.origin)>scale);init=0.)
    margin=best.support-alternative
    # The endpoints of a symmetric pair alone give no unique orientation.
    isapprox(best.support,alternative) && return nothing
    (;best,width=scale/sqrt(margin))
end

include("home_hypotheses.jl")
include("home_visibility.jl")
const HOME_RECALL_MODES=("scene","position","continuity","position_h","binding_h")

mutable struct HomeObserver
    anchors::Vector{HomeAnchor}
    use_position::Bool
    motion::LW.D
    rotation::Union{Nothing,ComplexF64}
    heading::Union{Nothing,Float64}
    view::Union{Nothing,NamedTuple}
    beliefs::Union{Nothing,HomeHypotheses}
end
function HomeObserver(anchors,mode)
    motion=LW.home_distance_state()
    @assert mode in HOME_RECALL_MODES
    HomeObserver(anchors,mode!="scene",motion,nothing,nothing,nothing,
        mode in ("scene","position") ? nothing : HomeHypotheses(motion,mode,anchors))
end
const HOME_OBSERVERS=Dict{String,HomeObserver}()
function reset_home_recall!(lesson,mode)
    empty!(HOME_OBSERVERS)
    mode=="off" && return
    for a in LW.IDS
        HOME_OBSERVERS[a]=HomeObserver(lesson[a],mode)
    end
end

function home_estimate!(observer,parts,flame,turn)
    observer.beliefs===nothing || return hypothesis_estimate!(observer,parts,flame,turn)
    (;motion,anchors)=observer
    prior=motion["known"]
    previous=observer.rotation
    previous===nothing || (observer.rotation=previous*cispi(turn/180))
    possible=[(i,j) for i in eachindex(parts) for j in eachindex(anchors) if parts[i].rgb==anchors[j].rgb]
    pose=home_pose(anchors,parts,possible)
    if flame!==nothing
        LW.observe_home_distance!(motion,flame)
    elseif pose!==nothing && (!prior || pose.width<=motion["uncertainty"])
        # A geometrically independent scene can replace a drifting estimate.
        motion["known"]=true
        motion["right"]=real(pose.best.origin)
        motion["forward"]=imag(pose.best.origin)
        motion["uncertainty"]=pose.width
    end
    origin=complex(motion["right"],motion["forward"])
    if pose!==nothing && abs(pose.best.origin-origin)<=hypot(pose.width,motion["uncertainty"])
        observer.rotation=pose.best.rotation
    end
    fit=observer.rotation===nothing ? nothing : home_fit(anchors,parts,observer.rotation,origin,possible)
    # A retained pose may predict a single fragment but cannot refresh itself.
    # Fall back to an independent new scene when the old prediction misses.
    if pose!==nothing && (fit===nothing || fit.support<pose.best.support)
        fit=pose.best
    end
    near=motion["known"] ? 1/(1+(abs2(origin)+motion["uncertainty"]^2)/PLACE_OPTICS.village^2) : 0.
    (;prior,near,fit)
end

function home_advance!(owner,now,delta,heading)
    before=something(owner.heading,heading)
    owner.heading=heading
    sn,cs=sincosd(before)
    dx,dz=delta
    turn=heading-before
    right,forward=dx*cs-dz*sn,dx*sn+dz*cs
    place_move!(owner,now,right,forward,turn)
    if owner.beliefs!==nothing && owner.beliefs.previous!==nothing
        place_move!(owner.beliefs.previous,now,right,forward,turn)
    end
    turn
end

function home_picture!(actor,now,obs,delta,heading;panel_width=nothing)
    owner=get(HOME_OBSERVERS,actor,nothing)
    owner===nothing && return
    owner.beliefs!==nothing && owner.view!==nothing && owner.view.now==now && return
    turn=home_advance!(owner,now,delta,heading)
    parts=home_fragments(obs)
    (;prior,near,fit)=home_estimate!(owner,parts,VillageEyes.camp(obs),turn)
    if panel_width!==nothing && owner.beliefs!==nothing && !isempty(owner.beliefs.active.links)
        assess_home_visibility!(owner,obs,parts,fit,panel_width)
        if iszero(location_effective(owner.beliefs.active))
            near=0.
            fit=nothing
        end
    end
    matched=fit===nothing ? 0 : length(fit.pairs)
    audit=(;near,prior,matched,checked=false,ranked=0,offered=0,selected=false,reordered=false)
    owner.view=(;now,parts,fit,audit,ranks=Dict{String,Float64}())
end

# Rejoin only an actual cue in the current view. Never synthesize a bearing,
# force a turn, change clearance or promote night coverage to complete.
function matching_cue(part,cues)
    light=part.rgb==VillageEyes.TORCH_FLAME
    label=VillageEyes.hue(part.rgb)
    for cue in cues
        if light
            cue["kind"]=="light" || continue
            # The angular sample at a clipped edge has a shifted midpoint.
            a=part.bearing
            abs(cue["angle"]-(max(-90.,a-7.5)+min(90.,a+7.5))/2)<1e-8 && return cue
        elseif cue["kind"]=="shape" && cue["label"]==label && cue["distance"]!==nothing
            point=complex(sind(cue["angle"]),cosd(cue["angle"]))*cue["distance"]
            abs(point-part.point)<=PLACE_OPTICS.spread && return cue
        end
    end
    nothing
end

function home_recall!(actor,now,goal,pool)
    owner=get(HOME_OBSERVERS,actor,nothing)
    (owner===nothing || goal!="home") && return nothing
    (;view,anchors,use_position)=owner
    @assert view.now==now
    (;audit,ranks,parts,fit)=view
    plain=Dict{String,Float64}()
    if fit!==nothing
        for (i,j,evidence) in fit.pairs
            cue=matching_cue(parts[i],pool.items)
            cue===nothing && continue
            key=cue["key"]
            # Same visual evidence in both arms. Only the order of retrieval
            # changes. Do not add this evidence again to action value.
            boost=use_position && audit.prior ? audit.near*anchors[j].binding : 0.
            plain[key]=max(get(plain,key,0.),evidence)
            ranks[key]=max(get(ranks,key,0.),evidence*(1+boost))
        end
    end
    reordered=!isempty(ranks) && Set(k for k in keys(ranks) if ranks[k]==maximum(values(ranks)))!=
        Set(k for k in keys(plain) if plain[k]==maximum(values(plain)))
    audit=merge(audit,(;checked=true,ranked=length(ranks),reordered))
    owner.view=merge(view,(;audit))
    ranks
end
function recall_offered!(actor,pool,activation)
    owner=get(HOME_OBSERVERS,actor,nothing)
    owner===nothing && return
    view=owner.view
    offered=count(i->haskey(view.ranks,pool.items[i]["key"]),activation.indices)
    owner.view=merge(view,(audit=merge(view.audit,(;offered)),))
end
function recall_chosen!(actor,now,plan)
    owner=get(HOME_OBSERVERS,actor,nothing)
    (owner===nothing || owner.view===nothing || owner.view.now!=now || plan===nothing) && return
    view=owner.view
    selected=haskey(view.ranks,plan["method"])
    owner.view=merge(view,(audit=merge(view.audit,(;selected)),))
end
function recall_log(actor,now)
    owner=get(HOME_OBSERVERS,actor,nothing)
    owner===nothing && return nothing
    @assert owner.view.now==now
    owner.view.audit
end
