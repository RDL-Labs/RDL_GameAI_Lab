# Human LW uses a bounded portion of the same +z-north deer island.
# These are trial world parameters, not actor preferences. One LW unit = 10 m.
const ISLAND_DISTRICT = (
    anchor=(888,134), side=128, local_home=(0.,6.), clearing=6.,
    # Pickups next to a trunk, separated from obstacles and other pickups (LW).
    drop_offset=1.4, clearance=.5, site_gap=3., nut_stock=14, fruit_stock=10,
    # Same stock units and overlapping cast radius as the human river trial.
    fish_stock=4, cast_gap=6., cast_radius=7.5, catch_probability=.10,
    # Coastal beds: servings, minimum LW between beds, base days per serving.
    # Spring through winter multipliers in tenths, on the island's calendar.
    shellfish_stock=3, shellfish_gap=10., shellfish_days=4,
    shellfish_rate_tenths=(12,10,8,1),
    # Fraction of capacity produced per day at peak, before local weather.
    fruit_rate=.04, nut_rate=.04, fish_rate=.025,
    # World geometry for the usual open camp, tree heights in LW units.
    trunk_height=(5.,9.), rock_height=2., spawn_radius=.3, tower_height=12.,
    tower_radius=.3, tower_offset=2., fire_height=6., fire_radius=1.2, fire_light=16.,
    equipment_offset=.8, work_radius=2.1, initial_energy=90.)

function district_center(land,k)
    (land.extent[1]+(mod(k-1,land.n)+.5)*land.cell,
     land.extent[3]+(div(k-1,land.n)+.5)*land.cell)
end

function district_borders(land,k,material)
    x,z=district_center(land,k)
    any(((1,0),(-1,0),(0,1),(0,-1))) do (dx,dz)
        neighbor=district_cell(land,(x+dx*land.cell,z+dz*land.cell))
        neighbor>0 && land.surface[neighbor]==material
    end
end

district_river_bank(land,k)=land.surface[k]==LWGrazing.H.BANK && district_borders(land,k,LWGrazing.H.WATER)
district_shore(land,k)=land.surface[k] ∉ (LWGrazing.H.WATER,LWGrazing.H.OCEAN) &&
    district_borders(land,k,LWGrazing.H.OCEAN)

# 69.75 portions per bed per year. Repeat only when the fractional growth
# returns to its initial value, so even a mid-year entry needs no extra state.
function shellfish_cycle_days()
    year=LWGrazing.DeerHerd.ISLAND_YEAR.days
    rates=ISLAND_DISTRICT.shellfish_rate_tenths
    unit=10*ISLAND_DISTRICT.shellfish_days
    annual=sum(rates)*(year÷length(rates))
    year*(unit÷gcd(unit,annual))
end

function shellfish_calendar(global_cell)
    rates=ISLAND_DISTRICT.shellfish_rate_tenths
    quarter=LWGrazing.DeerHerd.ISLAND_YEAR.days÷length(rates)
    unit=10*ISLAND_DISTRICT.shellfish_days
    # A grid row is a power of two cells wide, so a simple cell modulo
    # would synchronise a north/south shoreline.
    carry=rand(Random.Xoshiro(global_cell),0:unit-1)
    schedule=Vector{Int}(undef,shellfish_cycle_days())
    for day in eachindex(schedule)
        season=mod1(cld(day,quarter),length(rates))
        schedule[day],carry=divrem(carry+rates[season],unit)
    end
    schedule
end

# Materialise only world production on the shared 360-day calendar. Keep the
# fractional part between days. A full site cannot bank blocked production.
function district_production(island,global_cell,site,index)
    site_food_kind(site)==RDLBody.RAW_SHELLFISH && return shellfish_calendar(global_cell)
    deer=LWGrazing.DeerHerd
    cfg=ISLAND_DISTRICT
    carry=rand(Random.Xoshiro(index))
    production=Int[]
    for day in 1:deer.ISLAND_YEAR.days
        date=deer.island_date(day)
        weather=deer.island_weather(island,global_cell,date)
        summer=deer.island_mix(Float64(date.i==2),Float64(date.next==2),date.weight)
        rate=fishing_site(site) ? cfg.fish_rate :
            site.food_kind==RDLBody.RAW_ACORN ? cfg.nut_rate*date.autumn*weather.factor :
            cfg.fruit_rate*summer*weather.factor
        carry+=rate*site.stock
        units=floor(Int,carry)
        push!(production,units)
        carry-=units
    end
    production
end

function district_replenish!(stock,food,land,elapsed_days)
    dawn=land.first_day+elapsed_days
    added=0
    for (index,site) in enumerate(food)
        get(site,:renewable,true) || continue
        schedule=land.production[index]
        # The new multi-year beds use the same dawn as island_life_dawn!.
        # Annual tables (including old beds) retain their elapsed-day index.
        day=length(schedule)==LWGrazing.DeerHerd.ISLAND_YEAR.days ? dawn-1 : dawn
        units=min(max(0,site.stock-stock[index]),schedule[mod1(day,length(schedule))])
        stock[index]+=units
        added+=units
    end
    added
end

function validate_district(spec,renewable,interval,capacity)
    land=spec.landscape
    west,east,south,north=land.extent
    land.n isa Integer && land.n>0 && land.cell==LWGrazing.DeerHerd.ISLAND_TERRAIN.cell &&
        east-west==north-south==land.cell*land.n && length(land.surface)==land.n^2 ||
        throw(ArgumentError("district grid mismatch"))
    foreach(district_material,land.surface)
    land.first_day isa Integer && land.first_day>0 || throw(ArgumentError("district first day"))
    get(spec,:food_season,nothing)===nothing && (!renewable || (interval==1 && capacity==0)) ||
        throw(ArgumentError("use district site capacities and daily production only"))
    # Existing input and resume archives retain their original 360-day tables.
    length(land.production)==length(spec.food) && all(eachindex(spec.food)) do j
        schedule=land.production[j]
        (length(schedule)==LWGrazing.DeerHerd.ISLAND_YEAR.days ||
            (site_food_kind(spec.food[j])==RDLBody.RAW_SHELLFISH && length(schedule)==shellfish_cycle_days())) &&
            all(n->n isa Integer && n>=0,schedule)
    end || throw(ArgumentError("district food calendar"))
    for p in (spec.home,spec.positions...)
        district_dry(land,p[1],p[2],.2) || throw(ArgumentError("invalid district spawn"))
    end
    for site in spec.food
        district_dry(land,site.x,site.z,ISLAND_DISTRICT.clearance) ||
            throw(ArgumentError("district food must be on land"))
        fishing_site(site) && !district_river_bank(land,district_cell(land,(site.x,site.z))) &&
            throw(ArgumentError("fishing site without river"))
        if site_food_kind(site)==RDLBody.RAW_SHELLFISH
            district_shore(land,district_cell(land,(site.x,site.z))) && !fishing_site(site) &&
                0<=site.stock<=ISLAND_DISTRICT.shellfish_stock ||
                throw(ArgumentError("shellfish require a finite hand-gathering site beside the sea"))
        end
    end
    nothing
end
