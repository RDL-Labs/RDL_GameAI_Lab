# Included in VillageEyes. Convert local measurements into the same input
# contracts used by LW. The calibration below is provisional, never a policy.
function lateral(obs,source;fine=false)
    angles=fine ? (-90.:2.5:90.) : (-90.:30.:90.)
    samples=Any[];items=Any[]
    for (i,a) in enumerate(angles)
        centre=round(Int,a/2.5)+37
        d=obs.rays[centre]
        if d<=12
            push!(items,D("ref"=>"$source:ray:$(i-1)","forward"=>d*cosd(a),"right"=>d*sind(a)))
        end
        status=d<=12 ? "hit" : !obs.sampled[centre] ? "unknown" : "clear"
        push!(samples,D("angle"=>a,"distance"=>min(d,12.),"status"=>status))
    end
    D("source"=>source,"coverage"=>"complete","output_limited"=>false,"items"=>items,
        "samples"=>samples,"sampled_range"=>12.,"outside_observation"=>"unknown")
end

function ground(obs,a,now)
    cells=Any[]
    for (j,angle) in enumerate(-90:45:90),(k,distance) in enumerate((1,2,4))
        c=obs.soil[j,k]
        name=c==GRASS ? "grass" : c==WORN ? "trampled_grass" : c==BARE ? "bare_ground" :
            c==WATER ? "water" : nothing
        push!(cells,D("angle"=>angle,"distance"=>distance,"status"=>isnothing(name) ? "occluded" : "sampled","appearance"=>name))
    end
    D("source"=>D("actor"=>a,"observation"=>"ob:$now:$a","capture_us"=>now),
        "coverage"=>any(iszero,obs.soil) ? "partial" : "complete","cells"=>cells)
end

function features(obs,source,sky)
    fs=Any[]
    for k in 1:(sky ? 3 : 1),(j,a) in enumerate(-90:15:90)
        d=obs.fan[j,k]
        isfinite(d) || continue
        band=d<=8 ? "near" : d<=24 ? "mid" : "far"
        f=D("azimuth"=>[max(-90.,a-7.5),min(90.,a+7.5)],"color"=>hue(obs.colors[j,k]),
            "range_band"=>band,"distance"=>d)
        if sky
            el=15*(k-1)
            merge!(f,D("ref"=>"ray:$el:$a","elevation"=>el,"distance_estimated"=>true,
                "distance"=>d<=8 ? 4. : d<=24 ? 16. : 36.))
        end
        push!(fs,f)
    end
    out=D("features"=>fs,"source"=>source,"coverage"=>get(obs,:dark,false) ? "partial" : "complete")
    if sky
        out["model"]="finite-elevated-fan-v1"
    else
        lights=Any[]
        for b in Iterators.flatten((obs.clusters,get(obs,:beacons,())))
            b.kind==5 || continue
            a=atand(b.r,b.f)
            push!(lights,D("azimuth"=>[max(-90.,a-7.5),min(90.,a+7.5)],
                "brightness"=>hypot(b.r,b.f)<=8 ? "bright" : "dim"))
        end
        out["lights"]=lights
    end
    out
end

function camp(obs)
    # Flame hypothesis. No correction to the location of the real hearth.
    best=nothing
    for b in obs.clusters
        b.kind==5 || continue
        d=hypot(b.r,b.f)
        d<=6 && (best===nothing || d<best["distance"]) || continue
        best=D("forward"=>b.f,"right"=>b.r,"distance"=>d)
    end
    best
end

function social(obs,a,now)
    peers=Any[]
    for b in sort(obs.clusters;by=b->hypot(b.r,b.f))
        b.kind>5 || continue
        # Match a familiar shirt. The building trim can give a false match.
        ref=Main.LW.IDS[b.kind-5]
        ref==a && continue
        any(p->p["ref"]==ref,peers) && continue
        d=hypot(b.r,b.f)+.16
        d<=12 || continue
        lo,hi=d<=1.25 ? (0.,1.25) : d<=2 ? (1.25,2.) : d<=4 ? (2.,4.) : d<=8 ? (4.,8.) : (8.,12.)
        push!(peers,D("ref"=>ref,"angle"=>15round(atand(b.r,b.f)/15),
            "distance"=>(lo+hi)/2,"range_lower"=>lo,"range_upper"=>hi,"contact"=>d<=1.25,
            "expression"=>nothing,"activity"=>nothing,"work_stage"=>nothing,
            "sleeping"=>nothing,"body_appearance"=>nothing))
    end
    D("actor"=>a,"source"=>"ob:$now:$a","capture_us"=>Int(now),"coverage"=>get(obs,:dark,false) ? "partial" : "complete",
        "capacity_dropped"=>0,"range_limit"=>12.,"half_fov"=>90.,"peers"=>peers)
end

# Local track numbers are assigned on first sight. Dead reckoning translates
# old measurements between egocentric frames. No site table or crop count.
mutable struct Tracks
    points::Vector{Tuple{Int,Float64,Float64}}
    seen::Dict{Int,Tuple{Float64,Float64}}
end
Tracks()=Tracks(Tuple{Int,Float64,Float64}[],Dict{Int,Tuple{Float64,Float64}}())
function edibles!(tracks,obs,delta,yaw)
    empty!(tracks.seen)
    visible=Any[]
    sn,cs=sincosd(yaw)
    for i in eachindex(tracks.points)
        k,x,z=tracks.points[i]
        tracks.points[i]=(k,x-delta[1],z-delta[2])
    end
    for b in sort(obs.clusters;by=b->hypot(b.r,b.f))
        b.kind<=4 || continue
        d=hypot(b.r,b.f)
        0<d<=12 || continue
        x,z=b.r*cs+b.f*sn,b.f*cs-b.r*sn
        nearest=0;best=1.0
        for (i,(kind,u,v)) in enumerate(tracks.points)
            b.kind==kind || continue
            gap=hypot(x-u,z-v)
            if gap<best
                nearest=i;best=gap
            end
        end
        if nearest==0
            push!(tracks.points,(b.kind,x,z))
            nearest=length(tracks.points)
        end
        id=nearest-1
        haskey(tracks.seen,id) && continue
        tracks.points[nearest]=(b.kind,x,z)
        tracks.seen[id]=(x,z)
        push!(visible,D("ref"=>id,"appearance"=>APP[b.kind],"forward"=>b.f,
            "right"=>b.r,"distance"=>d,"condition"=>0))
    end
    coverage=length(visible)>5 || get(obs,:dark,false) ? "partial" : "complete"
    resize!(visible,min(length(visible),5))
    (;visible,coverage)
end

# Body, load and the drag of each contemplated step are the normal motor
# inputs. Only predicted clearance uses the reconstructed surface cloud.
function movement(frame,w,a,yaw,drag,base,running)
    (;obs,visible,coverage)=frame
    p=w.positions[a];body=w.bodies[a]
    walks=NamedTuple[];runs=NamedTuple[];surface=Any[]
    for (j,angle) in enumerate(Main.LW.ANGLES)
        clear=obs.clearance[j]>1
        push!(surface,D("direction_deg"=>angle,"status"=>clear ? "sampled" : "blocked",
            "height_delta"=>clear ? 0. : nothing))
        dir=sincos(deg2rad(yaw+angle))
        midpoint=p .+ (.25*(1-body.damage)) .* dir
        push!(walks,(ref=string(j-1),angle=angle,clear=clear,resistance=drag(midpoint)))
        if running
            dist=1.5*(1-body.damage)
            push!(runs,(ref=string(j-1),clear=obs.clearance[j]>dist,resistance=base(p .+ (dist/2) .* dir)))
        end
    end
    # A missing crop in one image is not confirmation of depletion.
    move=Main.LW.evaluate_movement(Main.LW.EnergyMovementPolicy(),(;body,load=w.inventory[a],
        visible,empty_sites=Int[],coverage,surface,walks,runs))
    if FOOD_ROUTES[] && !isempty(visible) && frame.surface!==nothing
        move["food_route_view"]=(;range=SURFACE_RANGE,surface=frame.surface)
    end
    move
end

function climb(obs,w,a,yaw,index,base)
    b=w.bodies[a];p=w.positions[a];load=w.inventory[a]
    height=obs.low[index+1]
    capacity=.6*(1-b.damage)/(1+.1load)
    landing=obs.soil[index+1,1] ∉ (0,WATER)
    path=obs.rays[18index+1]>1
    clear=0<height<=capacity && landing && path
    drag=base(p .+ ((1-b.damage)/2) .* sincosd(yaw+Main.LW.ANGLES[index+1]))
    _,status,d,delta=Main.LW.step(b,"climb",load,drag,clear)
    D("direction"=>index,"action"=>"climb","height"=>height,"capacity"=>capacity,
        "path_clear"=>path,"landing_clear"=>landing,"clear"=>clear,"load"=>load,"resistance"=>drag,
        "status"=>status,"cost"=>status=="performed" ? -Main.LW.body_energy_delta(delta) : nothing,
        "distance"=>d,"expected_delta"=>delta)
end
