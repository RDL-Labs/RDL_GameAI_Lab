# Opt-in coupling for a new breeding run. MeadowCell owns the daily biomass.
# World.grass is the remaining EXPOSED mass. A mixed bite removes every
# stage in proportion, so the morning composition stays valid until dusk.
mutable struct IslandForage
    vegetation::IslandVegetation{SeasonalClouds}
    world::H.World
    acorns::AutumnForage
    intake::Vector{NTuple{3,GrassExperience}}
    grown::Float64
    decayed::Float64
    remaining::Float64
    exposed::NTuple{3,Float64}
end

struct IslandMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
    forage::IslandForage
end

function island_metabolism(run;weather_seed=ISLAND_WATER.seed)
    island=run.trial.island_run
    pasture=island.pasture
    world=pasture.world
    iszero(island.herd.tick) && iszero(run.elapsed) && pasture.first_day==1 ||
        throw(ArgumentError("initialize climate before the first deer tick"))
    base=autumn_metabolism(run)
    # Undo the old calendar's day-one cap. The climate uses the original
    # terrain capacity, including the same obstacles and spatial variation.
    world.capacity[pasture.productive].=pasture.baseline
    warmup=ISLAND_YEAR.days÷2
    vegetation=island_vegetation(pasture.map,world;weather_seed,first_day=1-warmup,seasonal_weather=true)
    for _ in 1:warmup
        advance_vegetation!(vegetation)
    end
    world.initial=sum(k->biomass(vegetation.cells[k]),vegetation.land)
    fill!(world.grass,0.)
    forage=IslandForage(vegetation,world,base.forage,[grass_experiences() for _ in base.bodies],
                        0.,0.,world.initial,(0.,0.,0.))
    IslandMetabolism(base.bodies,base.initial,forage)
end

deer_forage(m::IslandMetabolism)=m.forage
exposed_stock(world,k,tick)=world.grass[k]
grass_reader(::IslandForage)=exposed_stock

function prepare_forage_day!(forage::IslandForage,day;acorn_decay=nothing)
    vegetation=forage.vegetation
    day==vegetation.day && return
    day==vegetation.day+1 || throw(ArgumentError("skipped a climate day"))
    acorn_decay===nothing && prepare_forage_day!(forage.acorns,day)
    sky=advance_island_meadow!(forage,forage.world.grass,day)
    acorn_decay===nothing || age_acorns!(forage.acorns,acorn_decay,vegetation,sky)
    forage.world.grown=forage.grown
end

# The no-deer lookahead experiment supplies private vegetation, grass and
# running totals. Keep the same draw order and per-cell accumulation here.
function advance_island_meadow!(forage,grass,day)
    vegetation=forage.vegetation
    day==vegetation.day+1 || throw(ArgumentError("skipped a meadow day"))
    forage.exposed=(0.,0.,0.)
    # Draw the same sky once for grass, soil and any ageing acorns.
    sky=vegetation_sky!(vegetation.clouds,vegetation.map,day,vegetation.rng)
    apply_sky!(vegetation,sky,vegetation.clouds,function(k,weather,update)
        stock=available_grass(update.cell)
        grass[k]=sum(stock)
        forage.exposed=forage.exposed.+Tuple(stock)
        forage.grown+=update.growth
        forage.decayed+=update.decayed
    end)
    sky
end

function remaining_meadow(cell,remaining_exposed)
    removed=sum(available_grass(cell))-remaining_exposed
    iszero(removed) && return cell
    @assert remaining_exposed>=0 && removed>0
    retained=1-removed/biomass(cell)
    MeadowCell(cell.snow,cell.soil,cell.young*retained,cell.mature*retained,cell.dry*retained)
end

function finish_pasture_day!(pasture,forage::IslandForage)
    vegetation=forage.vegetation
    world=pasture.world
    @assert world===forage.world && vegetation.day==pasture.elapsed_days+1
    remaining=0.
    for k in vegetation.land
        cell=remaining_meadow(vegetation.cells[k],world.grass[k])
        vegetation.cells[k]=cell
        remaining+=biomass(cell)
    end
    forage.remaining=remaining
    pasture.elapsed_days=vegetation.day
    @assert world.initial+forage.grown≈remaining+forage.decayed+world.eaten
end

function add_forager!(forage::IslandForage)
    push!(forage.intake,grass_experiences())
    add_forager!(forage.acorns)
end

function feeding_condition(m::IslandMetabolism,i,normal,stag_appetite=nothing)
    feeding_condition(AutumnMetabolism(m.bodies,m.initial,m.forage.acorns),i,normal,stag_appetite)
end

function grass_shares(cell)
    total=biomass(cell)
    total>0 ? (cell.young,cell.mature,cell.dry)./total : (0.,0.,0.)
end

function deer_food(grass,forage::IslandForage,k,i)
    food=deer_food(grass,forage.acorns,k)
    grass>0 || return food
    shares=grass_shares(forage.vegetation.cells[k])
    prediction=sum(j->shares[j]*grass_expectation(forage.intake[i][j]),eachindex(shares))
    food_value=grass*prediction+(food.value-grass)
    (amount=food.amount,value=food_value,quality=food_value/food.amount)
end

allocate_forage!(herd,forage::IslandForage,pickups=nothing)=allocate_forage!(herd,forage.acorns,pickups)
function record_forage_intake!(forage::IslandForage,i,k,taken)
    taken>0 || return 0.
    patch=get(forage.acorns.patches,k,nothing)
    nuts=patch===nothing ? 0. : taken*patch.fraction
    record_forage_intake!(forage.acorns,i,k,taken)
    shares=grass_shares(forage.vegetation.cells[k])
    bite_value=nuts*DEER_AUTUMN.relative_energy
    for j in eachindex(shares)
        amount=(taken-nuts)*shares[j]
        bite_value+=record_grass_intake!(forage.intake[i][j],j,amount,true)
    end
    bite_value
end

function chew_forage_share!(forage::IslandForage,i,coarse)
    chew_grasses!(forage.intake[i],coarse)
    chew_forage_share!(forage.acorns,i,coarse)
end

island_portions(forage::IslandForage,i)=forage.intake[i]
island_profiles(::IslandForage)=GRASS_STAGE
acorn_profile(::IslandForage)=(yield=DEER_AUTUMN.relative_energy,fermentation=1.)
ground_forage(forage::IslandForage)=forage
function digest!(animals,i,rumen,m::IslandMetabolism)
    digest_island!(animals,i,rumen,m)
end
function digest_island!(animals,i,rumen,m)
    grass=digest_grasses!(island_portions(m.forage,i),true,island_profiles(m.forage))
    nuts=ground_forage(m.forage).acorns.intake[i]
    nut_profile=acorn_profile(m.forage)
    nuts.gut,portion=digest_rumen!(nuts.gut,nuts.rumen,nut_profile.fermentation)
    nuts.digested+=portion
    animals.gut[i]=grass.gut+nuts.gut
    animals.digested[i]+=grass.digested+portion
    rumen.fine=grass.fine+nuts.rumen.fine
    rumen.downstream=grass.downstream+nuts.rumen.downstream
    feed_mixed_ration!(m.bodies[i],grass.equivalent,portion,nut_profile.yield)
end

function deer_ration_energy(animals,forage::IslandForage)
    island_ration_energy(animals,forage,0.)
end
function island_ration_energy(animals,forage,extra_eaten)
    ground=ground_forage(forage)
    profiles=island_profiles(forage)
    @assert length(animals.gut)==length(ground.intake)==length(ground.acorns.intake)
    total=0.
    for i in eachindex(ground.intake)
        portions=island_portions(forage,i)
        nuts=ground.acorns.intake[i]
        @assert animals.consumed[i]≈sum(p->p.consumed,portions)+nuts.consumed
        @assert animals.digested[i]≈sum(p->p.digested,portions)+nuts.digested
        @assert animals.gut[i]≈sum(p->p.gut,portions)+nuts.gut
        for p in (portions...,nuts)
            @assert p.consumed≈p.gut+p.rumen.downstream+p.digested
        end
        total+=sum(j->portions[j].digested*profiles[j].yield,eachindex(portions))
        total+=nuts.digested*acorn_profile(forage).yield
    end
    @assert sum(p->p.consumed,ground.acorns.intake)≈ground.acorns.eaten
    @assert sum(animals.consumed)≈ground.world.eaten+ground.acorns.eaten+extra_eaten
    total*BODY.yield*DEER_NUTRITION.yield_multiplier
end
