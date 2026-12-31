# Generate once outside the simulation loop. Only the district is in the input.
# The deer use global coordinates; people use local coordinates around (0,6).
function district_plot(island,seed,anchor,side,first_day)
    cfg=LWGrazing.DeerHerd.ISLAND_TERRAIN
    cell=cfg.cell
    side isa Integer && side>0 && iszero(side%(2cell)) ||
        throw(ArgumentError("district side must span an even number of cells"))
    n=side÷cell
    x0,z0=anchor
    iszero(x0%cell) && iszero((z0-cfg.centre_z)%cell) ||
        throw(ArgumentError("camp must align to the island grid"))
    i0=(island.n-n)÷2+Int(x0/cell)
    j0=(island.n-n)÷2+Int((z0-cfg.centre_z)/cell)
    0<=i0<=island.n-n && 0<=j0<=island.n-n || throw(ArgumentError("district outside island"))
    surface=vec(island.surface[i0+1:i0+n,j0+1:j0+n])
    x,z=ISLAND_DISTRICT.local_home
    extent=[x-side/2,x+side/2,z-side/2,z+side/2]
    land=(rule=ISLAND_DISTRICT_RULE,seed=seed,extent=extent,cell=cell,n=n,
        origin=[x0-x,z0-z],island_n=island.n,first_day=first_day,surface=surface)
    district_dry(land,x,z,ISLAND_DISTRICT.clearing) ||
        throw(ArgumentError("camp $anchor needs a dry clearing inside the district"))
    land
end

function island_cell_from_district(land,p)
    index=district_cell(land,p)
    index>0 || throw(ArgumentError("point outside district"))
    x,z=district_center(land,index) .+ land.origin
    z-=LWGrazing.DeerHerd.ISLAND_TERRAIN.centre_z
    i=1+land.island_n÷2+floor(Int,x/land.cell)
    j=1+land.island_n÷2+floor(Int,z/land.cell)
    i+(j-1)*land.island_n
end

function district_obstacles(land,source;origin=land.origin)
    cfg=ISLAND_DISTRICT
    rng=Random.Xoshiro(land.seed)
    home_x,home_z=cfg.local_home
    obstacles=[(x=home_x,z=home_z+cfg.tower_offset,radius=cfg.tower_radius,height=cfg.tower_height,
        color="ochre",solid=true,kind=WorldFeatures.OTHER,world_id=0,food_index=0)]
    for circle in source.obstacles
        x,z=circle.x-origin[1],circle.z-origin[2]
        k=district_cell(land,(x,z))
        k==0 && continue
        hypot(x-home_x,z-home_z)>cfg.clearing+circle.radius ||
            throw(ArgumentError("camp intersects an island obstacle"))
        rock=land.surface[k]==LWGrazing.H.ROCK
        height=rock ? cfg.rock_height : LWGrazing.DeerHerd.island_mix(cfg.trunk_height...,rand(rng))
        push!(obstacles,(x=x,z=z,radius=circle.radius,height=height,color=rock ? "gray" : "brown",
            solid=true,kind=rock ? WorldFeatures.ROCK : WorldFeatures.TREE,
            world_id=island_cell_from_district(land,(x,z)),food_index=0))
    end
    obstacles
end

function district_free(land,obstacles,sites,x,z,gap,clearance)
    district_dry(land,x,z,clearance) &&
        all(o->hypot(o.x-x,o.z-z)>=o.radius+clearance,obstacles) &&
        all(f->hypot(f.x-x,f.z-z)>=gap,sites)
end

function district_food!(land,obstacles)
    cfg=ISLAND_DISTRICT
    sites=NamedTuple[]
    for (i,tree) in enumerate(obstacles)
        tree.kind==WorldFeatures.TREE && landscape_material(land,(tree.x,tree.z))=="forest" || continue
        for (dx,dz) in ((1,0),(0,1),(-1,0),(0,-1))
            x,z=tree.x+dx*cfg.drop_offset,tree.z+dz*cfg.drop_offset
            district_free(land,obstacles,sites,x,z,cfg.site_gap,cfg.clearance) || continue
            index=length(sites)+1
            nut=tree_food_profile(land.seed,index)==:nut
            push!(sites,(x=x,z=z,stock=nut ? cfg.nut_stock : cfg.fruit_stock,renewable=true,
                food_kind=nut ? RDLBody.RAW_ACORN : RDLBody.FRUIT_FOOD,
                appearance=nut ? "brown_capped_ovoid" : "red_round_fruit"))
            obstacles[i]=merge(tree,(food_index=index,))
            break
        end
    end
    for k in eachindex(land.surface)
        district_river_bank(land,k) || continue
        x,z=district_center(land,k)
        district_free(land,obstacles,sites,x,z,cfg.cast_gap,cfg.clearance) || continue
        push!(sites,(x=x,z=z,stock=cfg.fish_stock,renewable=true,food_kind=RDLBody.FISH_FOOD,
            appearance="river_water",acquisition="fishing",river_id="district_river",
            fishing_radius=cfg.cast_radius,fishing_base_probability=cfg.catch_probability))
    end
    sites
end

function district_clay_sites(scene)
    land=scene.landscape
    candidates=filter(k->district_river_bank(land,k),collect(eachindex(land.surface)))
    rng=Random.Xoshiro(land.seed)
    sites=ClaySite[]
    for k in Random.shuffle!(rng,candidates)
        x,z=district_center(land,k)
        gap=CLAY_BANK.clearance
        district_free(land,scene.obstacles,scene.food,x,z,gap,ISLAND_DISTRICT.clearance) || continue
        all(site->hypot(site.position[1]-x,site.position[2]-z)>=2gap,sites) || continue
        push!(sites,ClaySite(Symbol("clay_",island_cell_from_district(land,(x,z))),(x,z),rand(rng,CLAY_BANK.stock)))
        length(sites)>=2CLAY_BANK.sections && break
    end
    sites
end

# Add coastal beds after all existing food sites. Keep existing plant IDs,
# drift/stock and reach checks intact. One site per island cell in joint LW.
function district_shellfish!(sites,land,obstacles;cells=nothing,production=nothing)
    LWGrazing.H.OCEAN in land.surface || return false
    cfg=ISLAND_DISTRICT
    first_bed=length(sites)+1
    for k in eachindex(land.surface)
        district_shore(land,k) || continue
        x,z=district_center(land,k)
        hypot(x-cfg.local_home[1],z-cfg.local_home[2])>cfg.clearing || continue
        district_free(land,obstacles,sites,x,z,cfg.site_gap,cfg.clearance) || continue
        all(j->hypot(sites[j].x-x,sites[j].z-z)>=cfg.shellfish_gap,first_bed:length(sites)) || continue
        if cells!==nothing
            world_id=island_cell_from_district(land,(x,z))
            world_id in cells && continue
            push!(cells,world_id)
            push!(production,shellfish_calendar(world_id))
        end
        push!(sites,(;x,z,stock=cfg.shellfish_stock,renewable=cells===nothing,shellfish_bed=true,
            food_kind=RDLBody.RAW_SHELLFISH,appearance=RDLBody.FOOD_APPEARANCE[RDLBody.RAW_SHELLFISH]))
    end
    length(sites)>=first_bed
end

function district_camp_features(;shellfish=false)
    cfg=ISLAND_DISTRICT
    x,z=cfg.local_home
    ingredients=[RDLBody.RAW_ACORN,RDLBody.FISH_FOOD]
    shellfish && push!(ingredients,RDLBody.RAW_SHELLFISH)
    facilities=[(id=1,x=x-cfg.equipment_offset,z=z,radius=.5,height=1.,work_radius=cfg.work_radius,
        color="brown",processing_kinds=ingredients),
        (id=2,x=x+cfg.equipment_offset,z=z,radius=.4,height=.6,work_radius=cfg.work_radius,
        color="grey",processing_kinds=Int[],accepts_waste=true)]
    fire=(x=x,z=z,radius=cfg.fire_radius,height=cfg.fire_height,color="orange",solid=false,
        light_source=cfg.fire_light)
    (;facilities,fire)
end

# Optional coastal plan. Units are LW from the fire (+x east, +z north).
# The canopy marks the west side of the existing processing area. Neither
# marker blocks a path, acts as a destination, or supplies a social reward.
const ISLAND_VILLAGE = (
    plots=((-3.4,2.),(-2.8,-2.8),(3.4,1.8),(2.8,-2.8)),
    canopy=(dx=-2.2,dz=0.,radius=.7,height=.55,color="brown"),
    statue=(dx=-4.2,dz=-.6,radius=.3,height=.65,color="gray"))

# Layout coordinates use the existing LW camp frame. Keep the semantic
# equipment IDs, capacities and reach even when the workshop is translated.
function village_fixtures(scene,plan)
    cfg=ISLAND_DISTRICT
    x,z=cfg.local_home
    Tuple(scene.home)==cfg.local_home || throw(ArgumentError("unexpected village hearth"))
    land=prepare_ground_lookup(get(scene,:landscape,nothing))
    function relocate(site,dx,dz)
        if is_island_district(land) && !district_dry(land,x+dx,z+dz,site.radius)
            throw(ArgumentError("village fixture must be on dry land"))
        end
        (site.x,site.z)==(x+dx,z+dz) && return site
        merge(NamedTuple(site),(x=x+dx,z=z+dz))
    end
    tower=findfirst(o->o.x==x && o.z==z+cfg.tower_offset && get(o,:world_id,0)==0,scene.obstacles)
    tower===nothing && throw(ArgumentError("missing original village tower"))
    obstacles=Any[scene.obstacles...]
    obstacles[tower]=relocate(obstacles[tower],plan.tower...)
    station=findfirst(f->f.id==1,scene.food_facilities)
    station===nothing && throw(ArgumentError("missing village processing facility"))
    facilities=Any[scene.food_facilities...]
    canopy=ISLAND_VILLAGE.canopy
    facilities[station]=relocate(facilities[station],
        -cfg.equipment_offset+(plan.workshop[1]-canopy.dx),plan.workshop[2]-canopy.dz)
    merge(scene,(;obstacles,food_facilities=facilities))
end

function island_village(scene,layout)
    layout=="auto" && return scene
    layout=="four_houses" || throw(ArgumentError("unknown village layout: $layout"))
    scene.personal_houses || throw(ArgumentError("village requires personal houses"))
    scene=NamedTuple(scene)
    village=ISLAND_VILLAGE
    plan=village_geometry_layout(get(scene,:village_geometry,nothing))
    if plan!==nothing
        scene=village_fixtures(scene,plan)
        marker(site,offset)=merge(site,(dx=offset[1],dz=offset[2]))
        village=(plots=plan.plots,canopy=marker(village.canopy,plan.workshop),
            statue=marker(village.statue,plan.statue))
    end
    settings=merge(NamedTuple(get(scene,:personal_house_settings,(;))),(offsets=village.plots,))
    markers=map((village.canopy,village.statue)) do site
        (x=scene.home[1]+site.dx,z=scene.home[2]+site.dz,radius=site.radius,
            height=site.height,color=site.color,solid=false,light_source=0.)
    end
    placed=merge(scene,(personal_house_settings=settings,
        visual_landmarks=[scene.visual_landmarks...,markers...]))
    if plan!==nothing
        land=prepare_ground_lookup(get(scene,:landscape,nothing))
        if is_island_district(land)
            all(m->district_dry(land,m.x,m.z,m.radius),markers) ||
                throw(ArgumentError("village marker must be on dry land"))
        end
        # Check all four plots even if a caller uses a smaller roster.
        personal_houses(placed,VILLAGE_HOUSE_KEYS)
    end
    placed
end

"""Build a JSON-compatible human scene on the seasonal deer island."""
function island_settlement(;seed=LWGrazing.DeerHerd.ISLAND_TERRAIN.seed,
        anchor=ISLAND_DISTRICT.anchor,side=ISLAND_DISTRICT.side,first_day=1,village_layout="auto")
    cfg=ISLAND_DISTRICT
    deer=LWGrazing.DeerHerd
    island=deer.island_map(;seed)
    land=district_plot(island,seed,anchor,side,first_day)
    obstacles=district_obstacles(land,deer.island_scene(island,seed))
    food=district_food!(land,obstacles)
    shellfish=district_shellfish!(food,land,obstacles)
    production=[district_production(island,island_cell_from_district(land,(f.x,f.z)),f,i)
                for (i,f) in enumerate(food)]
    x,z=cfg.local_home
    (;facilities,fire)=district_camp_features(;shellfish)
    positions=[[x+cfg.spawn_radius*cospi(2i/length(IDS)),z+cfg.spawn_radius*sinpi(2i/length(IDS))]
               for i in 0:length(IDS)-1]
    scene=(name="lw_island_settlement",landscape=merge(land,(production=production,)),
        home=[x,z],positions=positions,hearing=true,personal_houses=true,visual_landmarks=[fire],
        obstacles=obstacles,low_obstacles=NamedTuple[],ground_patches=NamedTuple[],hazards=NamedTuple[],
        tree_visual_seed=seed,food=food,typed_food=true,food_processing=true,food_facilities=facilities,
        food_batch_expiry=true,initial_inventory=zeros(Int,length(IDS)),reserve=fill(cfg.initial_energy,length(IDS)))
    validate_district(scene,true,1,0)
    island_village(scene,village_layout)
end
