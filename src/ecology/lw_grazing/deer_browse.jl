# Optional finite supplies for the opening snow trial. LW grass units, not
# measured plant yields. Sasa clumps span several cells, denser under trees.
# One isolated tree provides less than a quiet day's food. Sasa sticks up
# above grass until four grass-cover thresholds (mm water equivalent).
const DEER_BROWSE=(clump_lw=16.,forest_bias=.35,open_bias=-.25,sasa_capacity=1.5,
    buried_mm=4ISLAND_WATER.snow_cover_mm,twigs_per_tree=8.,bark_per_tree=6.)
# Taste is unchanged. The old yield and fermentation are only for replay.
const BROWSE_PROFILE=(
    (taste=1.05,yield=1.00,fermentation=.95), # sasa
    (taste=.85,yield=.90,fermentation=.85),   # twigs
    (taste=.40,yield=.55,fermentation=.55))  # bark

function plant_diet(::Nothing)
    leaves=map(p->(;p.yield,p.fermentation),(GRASS_STAGE...,BROWSE_PROFILE...))
    (leaves=leaves,acorns=(yield=DEER_AUTUMN.relative_energy,fermentation=1.))
end

# Only materialise a ledger when the first grazing request arrives. A thaw
# exposes more of the original stock. A second snowy day cannot respawn it.
Base.@kwdef mutable struct BrowsePatch
    eaten::NTuple{3,Float64}=(0.,0.,0.)
    demand::NTuple{4,Float64}=(0.,0.,0.,0.) # ground mixture, sasa, twigs, bark
    ratio::NTuple{4,Float64}=(0.,0.,0.,0.)
end
struct BrowseForage
    ground::IslandForage
    supply::typeof(DEER_BROWSE)
    digestion::typeof(plant_diet(PlantTraits.FORAGE))
    sasa::Vector{Float32}
    patches::Dict{Int,BrowsePatch}
    intake::Vector{NTuple{3,GrassExperience}}
end
struct BrowseMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
    forage::BrowseForage
end

function browse_metabolism(run;weather_seed=ISLAND_WATER.seed,clump_seed=ISLAND_TERRAIN.seed,
                           supply=DEER_BROWSE,plant_traits=PlantTraits.FORAGE)
    cfg=supply
    cfg.clump_lw>0 && cfg.buried_mm>0 &&
        min(cfg.sasa_capacity,cfg.twigs_per_tree,cfg.bark_per_tree)>=0 ||
        throw(ArgumentError("invalid deer browse supply"))
    digestion=plant_diet(plant_traits)
    base=island_metabolism(run;weather_seed)
    ground=base.forage
    world=ground.world
    span=cfg.clump_lw/ISLAND_TERRAIN.cell
    noise=2 .* rand(Xoshiro(clump_seed),ntuple(_->ceil(Int,world.nx/span)+1,2)) .- 1
    sasa=zeros(Float32,length(world.grass))
    for k in ground.vegetation.land
        world.walkable[k] && world.material[k] in (H.FOREST,H.GRASSLAND) || continue
        bias=world.material[k]==H.FOREST ? cfg.forest_bias : cfg.open_bias
        x=mod(k-1,world.nx)/span
        z=div(k-1,world.nx)/span
        sasa[k]=cfg.sasa_capacity*clamp(island_noise(noise,x,z)+bias,0.,1.)
    end
    forage=BrowseForage(ground,cfg,digestion,sasa,Dict{Int,BrowsePatch}(),
                        [grass_experiences() for _ in base.bodies])
    BrowseMetabolism(base.bodies,base.initial,forage)
end

deer_forage(m::BrowseMetabolism)=m.forage
ground_forage(forage::BrowseForage)=forage.ground
grass_reader(forage::BrowseForage)=grass_reader(forage.ground)
prepare_forage_day!(forage::BrowseForage,day;acorn_decay=nothing)=
    prepare_forage_day!(forage.ground,day;acorn_decay)
finish_pasture_day!(pasture,forage::BrowseForage)=finish_pasture_day!(pasture,forage.ground)
function feeding_condition(m::BrowseMetabolism,i,normal,stag_appetite=nothing)
    feeding_condition(IslandMetabolism(m.bodies,m.initial,m.forage.ground),i,normal,stag_appetite)
end
function add_forager!(forage::BrowseForage)
    add_forager!(forage.ground)
    push!(forage.intake,grass_experiences())
end

function browse_stock(forage,k)
    # Reuse the tree's split across accessible neighbours, independently of
    # acorn falls. Annual shares sum to one tree even at a river or cliff.
    tree=get(forage.ground.acorns.patches,k,nothing)
    trees=tree===nothing ? 0. : tree.annual/DEER_AUTUMN.crop
    (Float64(forage.sasa[k]),trees*forage.supply.twigs_per_tree,trees*forage.supply.bark_per_tree)
end
function exposed_browse(forage,k)
    sasa,twigs,bark=browse_stock(forage,k)
    snow=forage.ground.vegetation.cells[k].snow
    visible=(sasa*(1-island_ramp(0.,forage.supply.buried_mm,snow)),twigs,bark)
    ledger=get(forage.patches,k,nothing)
    ledger===nothing ? visible : max.(0.,visible.-ledger.eaten)
end

function deer_food(grass,forage::BrowseForage,k,i)
    ground=deer_food(grass,forage.ground,k,i)
    exposed=exposed_browse(forage,k)
    # The same locally predicted contribution used in neighbour comparison
    # divides this animal's single bite. No winter switch or prescribed order.
    predicted=ntuple(j->exposed[j]*grass_expectation(forage.intake[i][j]),3)
    weights=(ground.value,predicted...)
    amount=ground.amount+sum(exposed)
    value=sum(weights)
    quality=amount>0 ? value/amount : 1.
    shares=value>0 ? weights./value : weights
    (;amount,value,quality,shares)
end
forage_plan(::BrowseForage,plan,food)=(;plan...,portions=food.shares.*plan.request)
function request_portions!(forage::BrowseForage,k,plan)
    ledger=get!(BrowsePatch,forage.patches,k)
    ledger.demand=ledger.demand.+plan.portions
end
ground_demand(herd,forage::BrowseForage,k)=herd.demand[k]>0 ? forage.patches[k].demand[1] : 0.
function allocate_forage!(herd,forage::BrowseForage,pickups=nothing)
    for k in herd.active
        ledger=forage.patches[k]
        demand=ledger.demand
        ground=allocate_ground_food!(herd.world,forage.ground.acorns,k,demand[1],pickups)
        extras=min.(exposed_browse(forage,k),Base.tail(demand))
        ledger.eaten=ledger.eaten.+extras
        taken=(ground,extras...)
        ledger.ratio=ntuple(j->demand[j]>0 ? taken[j]/demand[j] : 0.,4)
        ledger.demand=(0.,0.,0.,0.)
        herd.ratio[k]=sum(taken)/herd.demand[k]
    end
end
function take_forage!(forage::BrowseForage,i,k,plan,ratio)
    portions=plan.portions.*forage.patches[k].ratio
    bite_value=record_forage_intake!(forage.ground,i,k,portions[1])
    for j in eachindex(BROWSE_PROFILE)
        bite_value+=record_grass_intake!(forage.intake[i][j],j,portions[j+1],true,BROWSE_PROFILE)
    end
    sum(portions),bite_value
end

island_profiles(forage::BrowseForage)=forage.digestion.leaves
acorn_profile(forage::BrowseForage)=forage.digestion.acorns
island_portions(forage::BrowseForage,i)=(forage.ground.intake[i]...,forage.intake[i]...)
function chew_forage_share!(forage::BrowseForage,i,coarse)
    chew_forage_share!(forage.ground,i,coarse)
    chew_grasses!(forage.intake[i],coarse)
end
digest!(animals,i,rumen,m::BrowseMetabolism)=digest_island!(animals,i,rumen,m)
function browse_consumed(animals,forage::BrowseForage)
    @assert length(forage.intake)==length(animals.gut)
    debited=(0.,0.,0.)
    for (k,ledger) in forage.patches
        @assert all(ledger.eaten.>=0) && all(ledger.eaten.<=browse_stock(forage,k))
        debited=debited.+ledger.eaten
    end
    for j in eachindex(BROWSE_PROFILE)
        @assert sum(p->p[j].consumed,forage.intake)≈debited[j]
    end
    sum(debited)
end
function deer_ration_energy(animals,forage::BrowseForage)
    island_ration_energy(animals,forage,browse_consumed(animals,forage))
end
