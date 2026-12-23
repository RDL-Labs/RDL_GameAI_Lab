# World-only riparian material field; reference lightweight/base_landscape.py.
river_x(phase,z)=12+5sin((z-6)/22+phase)
river_width(z)=1.2+.4*(1+sin(z/13))
function landscape_material(land,p)
    if is_island_district(land)
        index=district_cell(land,p)
        return index==0 ? "outside" : district_material(land.surface[index])
    end
    x,z=p;d=abs(x-river_x(land.phase,z))
    d<=river_width(z)/2 && return "water"
    d<4 && return "bank"
    (((x+28)/18)^2+((z-28)/24)^2<1 || ((x-37)/17)^2+((z+20)/25)^2<1) && return "forest"
    ((x+23)/13)^2+((z+25)/15)^2<1 && return "rockland"
    "grassland"
end
function landscape_resistance(land,p)
    m=landscape_material(land,p)
    m=="water" ? 3. : m=="bank" ? 1.8 : m=="forest" ? 2. : m=="rockland" ? 2.5 : 1.5
end

const ISLAND_DISTRICT_RULE="lw-island-district-v1"
is_island_district(land)=land!==nothing && get(land,:rule,nothing)==ISLAND_DISTRICT_RULE

# Keep the district's JSON3 array view for repeated ground queries. Reading
# land.surface again would rebuild its index. Never cache wear or cell values.
function prepare_ground_lookup(land)
    is_island_district(land) || return land
    (;land.rule,extent=Tuple(land.extent),land.n,land.cell,land.surface)
end

# x varies fastest. Both LW coordinate frames use +z north. No wrapping at edges.
function district_cell(land,p)
    west,east,south,north=land.extent
    west<=p[1]<east && south<=p[2]<north || return 0
    1+floor(Int,(p[1]-west)/land.cell)+land.n*floor(Int,(p[2]-south)/land.cell)
end
function district_material(code)
    terrain=LWGrazing.H
    # Surface appearance alone does not identify a river, or grant passage.
    code in (terrain.WATER,terrain.OCEAN) && return "water"
    code==terrain.BANK && return "bank"
    code==terrain.FOREST && return "forest"
    code==terrain.GRASSLAND && return "grassland"
    code==terrain.ROCK && return "rockland"
    throw(ArgumentError("unknown island surface code: $code"))
end

# Build once per district load. Inland walks need no cell intersection checks.
function district_coast(land)
    LWGrazing.H.OCEAN in land.surface || return nothing
    (;xmin=land.extent[1],zmin=land.extent[3],cellsize=land.cell,
        nx=land.n,nz=land.n,material=UInt8.(land.surface))
end

# Conservative square footprint, including adjacent water cells on an edge.
function district_dry(land,x,z,margin)
    west,east,south,north=land.extent
    west<=x-margin && x+margin<east && south<=z-margin && z+margin<north || return false
    for j in max(1,ceil(Int,(z-margin-south)/land.cell)):1+floor(Int,(z+margin-south)/land.cell),
        i in max(1,ceil(Int,(x-margin-west)/land.cell)):1+floor(Int,(x+margin-west)/land.cell)
        land.surface[i+(j-1)*land.n] in (LWGrazing.H.WATER,LWGrazing.H.OCEAN) && return false
    end
    true
end
