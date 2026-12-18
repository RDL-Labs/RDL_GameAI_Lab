# World placement, not a fixed action or a learned home relation. These small
# non-colliding flames are beacons and static sources for local_lighting.jl.
# scene.camp_torches defaults to scene.personal_houses (otherwise false).
# Dimensions are world units; light_source uses the existing point-light scale.
# Provisional layout: four shared-area markers and one beside each house entrance.
# The modest 0.04 intensity gives a 28.8-unit beacon detection range before LOS;
# the separate local-light field falls to zero at 4 units with default settings.
# Future authored lighting can replace this layout without changing the policy.
const CAMP_TORCH_DEFAULTS = (radius=0.08, height=1.4, light_source=0.04,
    common_radius=2.5, entrance_forward=0.35, entrance_side=0.35, clearance=0.15)

function camp_torches(spec,houses)
    get(spec,:camp_torches,get(spec,:personal_houses,false)) || return NamedTuple[]
    settings=get(spec,:camp_torch_settings,(;));defaults=CAMP_TORCH_DEFAULTS
    parameters=NamedTuple{keys(defaults)}(Tuple(Float64(get(settings,k,getproperty(defaults,k))) for k in keys(defaults)))
    all(v->isfinite(v) && v>0,values(parameters)) || error("invalid camp torch parameters")
    camp=Float64.(spec.home)
    length(camp)==2 && all(isfinite,camp) || error("invalid camp torch center")
    obstacles=vcat(collect(spec.obstacles),collect(get(spec,:low_obstacles,Any[])),
        collect(get(spec,:visual_landmarks,Any[])),collect(get(spec,:food_facilities,Any[])))
    land=get(spec,:landscape,nothing)
    torches=NamedTuple[]
    proposals=[(id="camp_torch:common:$i",x=camp[1]+dx*parameters.common_radius,
        z=camp[2]+dz*parameters.common_radius) for (i,(dx,dz)) in enumerate(((1.,0.),(0.,1.),(-1.,0.),(0.,-1.)))]
    for house in houses
        dx,dz=camp[1]-house.x,camp[2]-house.z
        distance=hypot(dx,dz);distance>0 || continue
        ux,uz=dx/distance,dz/distance
        push!(proposals,(id="camp_torch:"*house.owner,
            x=house.entrance[1]+ux*parameters.entrance_forward-uz*parameters.entrance_side,
            z=house.entrance[2]+uz*parameters.entrance_forward+ux*parameters.entrance_side))
    end
    for proposal in proposals
        x,z=proposal.x,proposal.z
        # Do not place flames in solids, equipment, food sites, water or a roof.
        any(o->hypot(x-o.x,z-o.z)<parameters.radius+parameters.clearance+get(o,:radius,0.),obstacles) && continue
        any(h->hypot(x-h.x,z-h.z)<parameters.radius+h.radius,houses) && continue
        any(f->hypot(x-f.x,z-f.z)<parameters.radius+parameters.clearance,spec.food) && continue
        any(t->hypot(x-t.x,z-t.z)<2parameters.radius+parameters.clearance,torches) && continue
        if is_island_district(land)
            district_dry(land,x,z,parameters.radius+parameters.clearance) || continue
        elseif land!==nothing
            extent=get(land,:extent,(-Inf,Inf,-Inf,Inf))
            extent[1]<=x-parameters.radius && x+parameters.radius<=extent[2] &&
                extent[3]<=z-parameters.radius && z+parameters.radius<=extent[4] || continue
            landscape_material(land,(x,z))=="water" && continue
        end
        push!(torches,(id=proposal.id,x=x,z=z,radius=parameters.radius,height=parameters.height,
            color="orange",solid=false,light_source=parameters.light_source))
    end
    torches
end
