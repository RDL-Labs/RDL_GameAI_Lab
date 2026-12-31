# Optional static geometry for the four-house district. The 3D eye samples
# are 1.25–1.30 render units high, i.e. about .64 LW. Use a single horizontal
# sight plane for the existing LW rays. Keep actual heights for climbing.
const VILLAGE_EYE_HEIGHT = .64

function village_obstacle_layers(spec, geometry)
    geometry.schema==1 || throw(ArgumentError("unknown village geometry"))
    allunique(o.id for o in geometry.obstacles) || throw(ArgumentError("duplicate village part"))
    high=Any[spec.obstacles...]
    low=Any[spec.low_obstacles...]
    originals=Dict((o.x,o.z)=>i for (i,o) in enumerate(spec.obstacles))
    trunks=Dict{Tuple{Float64,Float64},RDLMigrationProbe.Circle}()
    for part in geometry.obstacles
        part.solid || continue
        x,z,r,h=Float64.((part.x,part.z,part.radius,part.height))
        all(isfinite,(x,z,r,h)) && r>0 && h>0 || throw(ArgumentError("invalid village part"))
        circle=RDLMigrationProbe.Circle(x,z,r)
        any(p->segment_hit(p,p,circle,HUMAN_COLLISION_RADIUS),spec.positions) &&
            throw(ArgumentError("occupied starting position: $(part.id)"))
        if get(part,:forage,false)
            part.kind=="tree" && any(f->f.x==x && f.z==z,spec.food) &&
                !haskey(trunks,(x,z)) || throw(ArgumentError("unmatched harvest trunk"))
            trunks[(x,z)]=circle
        end
        # The open hearth is a physical footprint, not an opaque flame.
        if h<VILLAGE_EYE_HEIGHT || part.kind=="fire"
            push!(low,(;x,z,radius=r,height=h,climbable=part.kind!="fire"))
            continue
        end
        # Lateral/landmark rays have their own unit eye plane. Represent a
        # silhouette reaching the village eye there as well.
        height=max(h,LANDMARK_SHAPE_MIN_HEIGHT,LATERAL_OBSERVATION_RULE.minimum_height)
        old=get(originals,(x,z),nothing)
        if old!==nothing && part.kind in ("tree","tower")
            # Preserve the island tree's world identity and seasonal traits.
            high[old]=merge(NamedTuple(spec.obstacles[old]),(;radius=r,height))
        else
            color=part.kind in ("rock","statue") ? "gray" : "brown"
            push!(high,(;x,z,radius=r,height,color,solid=true))
        end
    end
    (;high,low,trunks)
end

function village_food_sites(sites,trunks)
    # Only the resource on this very trunk can be seen and reached from
    # its near side. The trunk still blocks movement and every ray past it.
    Any[haskey(trunks,(f.x,f.z)) ?
        merge(NamedTuple(f),(target_trunk=trunks[(f.x,f.z)],)) : f for f in sites]
end
