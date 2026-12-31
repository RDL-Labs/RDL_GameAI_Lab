# Optional static geometry for the four-house district. The 3D eye samples
# are 1.25–1.30 render units high, i.e. about .64 LW. Use a single horizontal
# sight plane for the existing LW rays. Keep actual heights for climbing.
const VILLAGE_EYE_HEIGHT = .64

# Schema 1 has no layout and always uses the original four-house plan.
# Schema 2 carries the same layout that was used to generate its cylinders.
const VILLAGE_HOUSE_KEYS=(:A,:B,:C,:D)
function village_geometry_layout(geometry)
    geometry===nothing && return nothing
    schema=get(geometry,:schema,nothing)
    schema===1 && return nothing
    schema===2 || throw(ArgumentError("unknown village geometry"))
    layout=get(geometry,:layout,nothing)
    hasproperty(layout,:schema) && layout.schema===1 && hasproperty(layout,:houses) ||
        throw(ArgumentError("invalid village layout"))
    function offset(group,key)
        pair=hasproperty(group,key) ? getproperty(group,key) : nothing
        pair isa Union{Tuple,AbstractVector} && length(pair)==2 &&
            all(v->v isa Real && !(v isa Bool) && isfinite(Float64(v)),pair) ||
            throw(ArgumentError("invalid village offset: $key"))
        (Float64(pair[1]),Float64(pair[2]))
    end
    (plots=map(key->offset(layout.houses,key),VILLAGE_HOUSE_KEYS),
        tower=offset(layout,:tower),workshop=offset(layout,:workshop),statue=offset(layout,:statue),
        seats=(offset(layout,:seat1),offset(layout,:seat2)))
end

# export-obstacles.cjs rounds to eight decimal places in LW units. Opposite
# wall samples and the ends of each log retain their object's centre.
const VILLAGE_EXPORT_PRECISION=1e-8
function validate_village_geometry(spec,geometry,plan)
    home=Tuple(spec.home)
    plots=get(get(spec,:personal_house_settings,(;)),:offsets,())
    home==ISLAND_DISTRICT.local_home && Tuple(Tuple.(plots))==plan.plots ||
        throw(ArgumentError("village geometry does not match house plots"))
    parts=Dict(part.id=>part for part in geometry.obstacles)
    function point(id)
        part=get(parts,id,nothing)
        part!==nothing && part.solid && startswith(id,part.kind*":") ||
            throw(ArgumentError("missing village part: $id"))
        (part.x,part.z)
    end
    matches(a,b)=all(abs.(a.-b).<=VILLAGE_EXPORT_PRECISION)
    function check_center(expected,left,right=left)
        matches((point(left).+point(right))./2,expected) ||
            throw(ArgumentError("misplaced village part: $left"))
    end
    check_center(home,"fire:1")
    for (key,plot) in zip(VILLAGE_HOUSE_KEYS,plan.plots)
        check_center(home.+plot,"house:$key:4","house:$key:24")
    end
    for (i,seat) in enumerate(plan.seats)
        check_center(home.+seat,"log:$i:1","log:$i:6")
    end
    # Workshop posts are centred 0.085 LW west of the canopy origin.
    posts=home.+plan.workshop.-(.085,0.)
    check_center(posts,"workshop:1","workshop:4")
    check_center(posts,"workshop:2","workshop:3")
    check_center(home.+plan.statue,"statue:1")
    check_center(home.+plan.tower,"tower:1")
    for site in (plan.workshop,plan.statue)
        any(m->matches((m.x,m.z),home.+site),spec.visual_landmarks) ||
            throw(ArgumentError("misplaced village landmark"))
    end
    # Match the existing tower even when adding the Z origin in LW differs
    # from the rounded export by one floating-point unit.
    tower=findfirst(o->get(o,:world_id,0)==0 && matches((o.x,o.z),home.+plan.tower),spec.obstacles)
    tower===nothing && throw(ArgumentError("misplaced village tower"))
    tower
end

function village_obstacle_layers(spec, geometry)
    plan=village_geometry_layout(geometry)
    allunique(o.id for o in geometry.obstacles) || throw(ArgumentError("duplicate village part"))
    tower=plan===nothing ? nothing : validate_village_geometry(spec,geometry,plan)
    land=plan===nothing ? nothing : prepare_ground_lookup(get(spec,:landscape,nothing))
    high=Any[spec.obstacles...]
    low=Any[spec.low_obstacles...]
    originals=Dict((o.x,o.z)=>i for (i,o) in enumerate(spec.obstacles))
    trunks=Dict{Tuple{Float64,Float64},RDLMigrationProbe.Circle}()
    for part in geometry.obstacles
        part.solid || continue
        x,z,r,h=Float64.((part.x,part.z,part.radius,part.height))
        all(isfinite,(x,z,r,h)) && r>0 && h>0 || throw(ArgumentError("invalid village part"))
        if is_island_district(land) && part.kind ∉ ("tree","rock")
            district_dry(land,x,z,r) || throw(ArgumentError("village part off land: $(part.id)"))
        end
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
        old=tower!==nothing && part.id=="tower:1" ? tower : get(originals,(x,z),nothing)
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
