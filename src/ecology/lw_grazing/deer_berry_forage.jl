# The island owns the shared berries and their daily
# ripening. Only actual bites expose taste, and fermentation releases energy.
const DEER_BERRY=(taste=1.4,fast=.85,amino=.10,fat=.05,
    material=PlantTraits.matter(cellulose=.08,woodiness=.01,nitrogen=.40,resistance=.05))
const DEER_BERRY_PROFILE=merge((taste=DEER_BERRY.taste,),plant_digestion(DEER_BERRY.material))

struct BerryForage
    base::BrowseForage
    patches::Dict{Int,BerryPatch}
    intake::Vector{GrassExperience}
    demand::Dict{Int,Float64}
    ratio::Dict{Int,Float64}
    prior_eaten::Float64
end
struct BerryMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
    forage::BerryForage
end

function berry_metabolism(base::BrowseMetabolism,patches::Dict{Int,BerryPatch})
    forage=BerryForage(base.forage,patches,[GrassExperience() for _ in base.bodies],
        Dict{Int,Float64}(),Dict{Int,Float64}(),sum(p->p.eaten,values(patches);init=0.))
    BerryMetabolism(base.bodies,base.initial,forage)
end

"""Attach berries once to an existing island. Keep bodies, pasture, acorns
and their RNG streams. Before the first ripening there is no stock. For a
mid-season entry replay only this season's growth without prior harvests.
Resume a joined run with its stored BerryMetabolism, never regenerate it."""
function berry_metabolism(base::BrowseMetabolism;edge_fraction::Real=BERRY_CROP.edge_fraction)
    ground=ground_forage(base.forage)
    day=ground.vegetation.day
    day==ground.acorns.day || throw(ArgumentError("unsynchronised island plants"))
    patches=berry_patches(ground.world;edge_fraction)
    doy=mod1(day,ISLAND_YEAR.days)
    start=BERRY_CROP.first_day<=doy<=BERRY_CROP.last_day ?
        day-doy+BERRY_CROP.first_day-1 : day
    for patch in values(patches)
        patch.day=start
    end
    for dawn in start+1:day
        berry_dawn!(patches,dawn)
    end
    berry_metabolism(base,patches)
end
berry_base(m::BerryMetabolism)=BrowseMetabolism(m.bodies,m.initial,m.forage.base)
deer_forage(m::BerryMetabolism)=m.forage
ground_forage(forage::BerryForage)=ground_forage(forage.base)
grass_reader(forage::BerryForage)=grass_reader(forage.base)
function prepare_forage_day!(forage::BerryForage,day;acorn_decay=nothing)
    prepare_forage_day!(forage.base,day;acorn_decay)
    berry_dawn!(forage.patches,day)
end
finish_pasture_day!(pasture,forage::BerryForage)=finish_pasture_day!(pasture,forage.base)
function feeding_condition(m::BerryMetabolism,i,normal,stag_appetite=nothing)
    feeding_condition(berry_base(m),i,normal,stag_appetite)
end
function add_forager!(forage::BerryForage)
    add_forager!(forage.base)
    push!(forage.intake,GrassExperience())
end

# The standard observer supplies a cell underfoot or in sight. Divide one
# bite in the same proportions as the local comparison, without another draw.
function deer_food(grass,forage::BerryForage,k,i)
    base=deer_food(grass,forage.base,k,i)
    patch=get(forage.patches,k,nothing)
    (patch===nothing || patch.remaining<=0) && return (;base...,berry_share=0.)
    predicted=patch.remaining*grass_expectation(forage.intake[i])
    amount=base.amount+patch.remaining
    value=base.value+predicted
    (;amount,value,quality=value/amount,shares=base.shares.*(base.value/value),
      berry_share=predicted/value)
end
function forage_plan(forage::BerryForage,plan,food)
    planned=forage_plan(forage.base,plan,food)
    (;planned...,berry_request=plan.request*food.berry_share)
end
berry_demand(forage::BerryForage,k)=get(forage.demand,k,0.)
ground_demand(herd,forage::BerryForage,k)=ground_demand(herd,forage.base,k)
function request_portions!(forage::BerryForage,k,plan)
    request_portions!(forage.base,k,plan)
    plan.berry_request>0 && (forage.demand[k]=berry_demand(forage,k)+plan.berry_request)
end
function allocate_forage!(herd,forage::BerryForage,pickups=nothing)
    allocate_forage!(herd,forage.base,pickups)
    empty!(forage.ratio)
    # The joint allocator has already removed awarded human portions. Share
    # the remaining ripe mass among all deer grazing here in the same tick.
    for (k,demand) in forage.demand
        patch=forage.patches[k]
        taken=min(demand,patch.remaining)
        patch.remaining-=taken
        patch.eaten+=taken
        forage.ratio[k]=taken/demand
        herd.ratio[k]+=taken/herd.demand[k]
    end
    empty!(forage.demand)
end
function take_forage!(forage::BerryForage,i,k,plan,ratio)
    taken,bite_value=take_forage!(forage.base,i,k,plan,ratio)
    berries=plan.berry_request*get(forage.ratio,k,0.)
    berries>0 || return taken,bite_value
    benefit=record_grass_intake!(forage.intake[i],1,berries,true,(DEER_BERRY_PROFILE,))
    taken+berries,bite_value+benefit
end

# Track berry matter separately within the same rumen. The browse path
# rebuilds the aggregate gut and rumen each tick, then add the berry share.
function chew_forage_share!(forage::BerryForage,i,coarse)
    chew_forage_share!(forage.base,i,coarse)
    chew_grasses!((forage.intake[i],),coarse)
end
function digest!(animals,i,rumen,m::BerryMetabolism)
    digest!(animals,i,rumen,berry_base(m))
    berries=digest_grasses!((m.forage.intake[i],),true,(DEER_BERRY_PROFILE,))
    animals.gut[i]+=berries.gut
    animals.digested[i]+=berries.digested
    rumen.fine+=berries.fine
    rumen.downstream+=berries.downstream
    if berries.equivalent>0
        energy=berries.equivalent*BODY.yield*DEER_NUTRITION.yield_multiplier
        Macronutrients.feed!(m.bodies[i],(energy*DEER_BERRY.fast,
            energy*DEER_BERRY.amino,energy*DEER_BERRY.fat),DEER_MACRO)
    end
end

island_profiles(forage::BerryForage)=(island_profiles(forage.base)...,DEER_BERRY_PROFILE)
acorn_profile(forage::BerryForage)=acorn_profile(forage.base)
island_portions(forage::BerryForage,i)=(island_portions(forage.base,i)...,forage.intake[i])
function deer_ration_energy(animals,forage::BerryForage)
    @assert length(forage.intake)==length(forage.base.intake)==length(animals.gut)
    berry_mass=sum(p->p.consumed,forage.intake;init=0.)
    @assert forage.prior_eaten+berry_mass≈sum(p->p.eaten,values(forage.patches);init=0.)
    island_ration_energy(animals,forage,browse_consumed(animals,forage.base)+berry_mass)
end
