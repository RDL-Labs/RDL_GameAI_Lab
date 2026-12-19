# Opt-in local meadow. The world supplies a visible growth stage on a sampled
# patch. Only actual intake reveals flavour and only digested mass yields E.
const YOUNG_GRASS, MATURE_GRASS, DRY_GRASS = UInt8.(1:3)
# Provisional game contrasts relative to the ordinary mature grass. No increase
# in bite size, rumen volume or available mass. Only fermentation varies in speed.
const GRASS_STAGE = (
    (taste=1.50, yield=1.25, fermentation=1.25),
    (taste=1.00, yield=1.00, fermentation=1.00),
    (taste=0.65, yield=0.75, fermentation=0.75))
# A neutral prior weighing one full bite for taste, 1/16 of a rumen for
# delayed feedback. Blend the two estimates once, not two extra rewards.
const GRASS_LEARNING=(taste_share=.60,taste_prior=BODY.bite,yield_prior=BODY.gut_limit/16)

# Three portions WITHIN one shared rumen. They keep the stage at ingestion,
# even across a change of cell or day. Quantities are in grass units except E.
Base.@kwdef mutable struct GrassExperience
    consumed::Float64=0.
    tasted::Float64=0.
    gut::Float64=0.
    rumen::Rumen=Rumen()
    digested::Float64=0.
    yield_difference::Float64=0. # grass-equivalent gain/loss vs ordinary digestion
end
grass_experiences()=ntuple(_->GrassExperience(),length(GRASS_STAGE))

struct GreenForage
    stage::Vector{UInt8}
    intake::Vector{NTuple{3,GrassExperience}}
    taste::Bool
    nutrition::Bool
end
struct GreenMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
    forage::GreenForage
end

function green_metabolism(herd; taste=true,nutrition=true)
    base=initial_deer_metabolism(herd)
    forage=GreenForage(fill(MATURE_GRASS,length(herd.world.grass)),
        [grass_experiences() for _ in base.bodies],taste,nutrition)
    GreenMetabolism(base.bodies,base.initial,forage)
end
deer_forage(m::GreenMetabolism)=m.forage
feeding_condition(::GreenMetabolism,i,normal,::Nothing=nothing)=normal
add_forager!(forage::GreenForage)=push!(forage.intake,grass_experiences())
prepare_forage_day!(::GreenForage,day)=nothing # stages are supplied by the meadow
allocate_forage!(herd,::GreenForage)=allocate_forage!(herd,nothing)

function grass_expectation(memory)
    cfg=GRASS_LEARNING
    taste=(cfg.taste_prior+memory.tasted)/(cfg.taste_prior+memory.consumed)
    recovery=1+memory.yield_difference/(cfg.yield_prior+memory.digested)
    island_mix(recovery,taste,cfg.taste_share)
end
function deer_food(grass,forage::GreenForage,k,i)
    # Called only underfoot and for visible neighbours. Untried cues all
    # predict ordinary grass, including in the taste-only and nutrition arms.
    memory=forage.intake[i][forage.stage[k]]
    quality=grass_expectation(memory)
    (amount=grass,value=grass*quality,quality=quality)
end
function record_forage_intake!(forage::GreenForage,i,k,taken)
    taken>0 || return 0.
    stage=forage.stage[k]
    record_grass_intake!(forage.intake[i][stage],stage,taken,forage.taste)
end
function record_grass_intake!(memory,stage,taken,taste,profiles=GRASS_STAGE)
    memory.gut+=taken
    memory.consumed+=taken
    memory.tasted+=taken*(taste ? profiles[stage].taste : 1.)
    # Place memory receives this bite once. Later digestion updates the cue,
    # never the place the animal happens to occupy while ruminating.
    taken*grass_expectation(memory)
end

function chew_forage_share!(forage::GreenForage,i,coarse)
    chew_grasses!(forage.intake[i],coarse)
end
function chew_grasses!(portions,coarse)
    coarse>0 || return
    fraction=min(1.,RUMEN.chew/coarse)
    for memory in portions
        memory.rumen.fine+=fraction*max(0.,memory.gut-memory.rumen.fine)
    end
end

function digest!(animals,i,rumen,model::GreenMetabolism)
    forage=model.forage
    grass=digest_grasses!(forage.intake[i],forage.nutrition)
    animals.gut[i]=grass.gut
    animals.digested[i]+=grass.digested
    rumen.fine=grass.fine
    rumen.downstream=grass.downstream
    feed_deer_body!(model.bodies[i],grass.equivalent)
end
function digest_grasses!(portions,nutrition,profiles=GRASS_STAGE)
    gut=fine=downstream=digested=equivalent=0.
    for (stage,memory) in pairs(portions)
        profile=profiles[nutrition ? stage : MATURE_GRASS]
        memory.gut,portion=digest_rumen!(memory.gut,memory.rumen,profile.fermentation)
        memory.digested+=portion
        recovered=portion*profile.yield
        memory.yield_difference+=recovered-portion
        equivalent+=recovered
        digested+=portion
        gut+=memory.gut
        fine+=memory.rumen.fine
        downstream+=memory.rumen.downstream
    end
    (;gut,fine,downstream,digested,equivalent)
end

function deer_ration_energy(animals,forage::GreenForage)
    total_E=0.
    for (i,portions) in pairs(forage.intake)
        @assert animals.consumed[i]≈sum(p->p.consumed,portions)
        @assert animals.digested[i]≈sum(p->p.digested,portions)
        @assert animals.gut[i]≈sum(p->p.gut,portions)
        for (stage,memory) in pairs(portions)
            @assert memory.consumed≈memory.gut+memory.rumen.downstream+memory.digested
            factor=forage.nutrition ? GRASS_STAGE[stage].yield : 1.
            @assert memory.yield_difference≈memory.digested*(factor-1)
            total_E+=memory.digested*factor*BODY.yield*DEER_NUTRITION.yield_multiplier
        end
    end
    total_E
end
