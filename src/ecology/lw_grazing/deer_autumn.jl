# Optional island forage. Calendar, amounts and post-rumen energy are game
# assumptions. Do not give the herd a map of trees or change the movement RNG.
const DEER_AUTUMN=(
    # E reference for appetite only. Peak at mid-autumn, back to normal by
    # midwinter. Neither the 400 E capacity nor conception condition changes.
    fat_reference=300.,
    # Three equal falls in the autumn quarter. Total per tree is just under
    # one quiet day's grass volume. Half the uneaten crop survives into winter.
    fall_days=(181,211,241),winter_day=271,crop=24.,winter_keep=.5,
    # Same volume and chewing kinetics as grass, higher E per unit digested.
    relative_energy=1.5,fast=.50,amino=.10,fat=.40)

Base.@kwdef mutable struct AcornPatch
    annual::Float64=0.
    remaining::Float64=0.
    fraction::Float64=0. # acorn share of this cell's simultaneous allocation
end

# A tracer within the existing mixed rumen. No extra stomach capacity.
Base.@kwdef mutable struct AcornIntake
    consumed::Float64=0.
    digested::Float64=0.
    gut::Float64=0.
    rumen::Rumen=Rumen()
end
Base.@kwdef mutable struct AutumnForage
    patches::Dict{Int,AcornPatch}=Dict{Int,AcornPatch}()
    intake::Vector{AcornIntake}=AcornIntake[]
    day::Int=0
    appetite::Macronutrients.MacroParameters=DEER_MACRO
    fallen::Float64=0.
    lost::Float64=0.
    eaten::Float64=0.
end

# Keep the old checkpoint types and control experiment intact.
struct AutumnMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
    forage::AutumnForage
end
deer_forage(::Union{Nothing,DeerMetabolism})=nothing
deer_forage(m::AutumnMetabolism)=m.forage
add_forager!(::Nothing)=nothing
add_forager!(forage)=push!(forage.intake,AcornIntake())

function autumn_metabolism(run)
    base=deer_metabolism(run)
    world=run.trial.island_run.herd.world
    forage=AutumnForage(intake=[AcornIntake() for _ in base.bodies])
    # This island has anonymous tree circles, including isolated trees in
    # grassland. Treat these as mast trees until species are available here.
    # The trunk's cell is blocked. Split one tree's crop across usable edges.
    edges=Int[]
    for tree in world.obstacles
        k=H.cell(world,tree.x,tree.z)
        world.material[k] in (H.GRASSLAND,H.BANK,H.FOREST) || continue
        ix=mod1(k,world.nx)
        iz=cld(k,world.nx)
        empty!(edges)
        for (dx,dz) in H.OFFSETS
            1<=ix+dx<=world.nx && 1<=iz+dz<=world.nz || continue
            j=k+dx+dz*world.nx
            world.walkable[j] && world.material[j] in (H.GRASSLAND,H.BANK,H.FOREST) && push!(edges,j)
        end
        for j in edges
            patch=get!(AcornPatch,forage.patches,j)
            patch.annual+=DEER_AUTUMN.crop/length(edges)
        end
    end
    AutumnMetabolism(base.bodies,base.initial,forage)
end

prepare_forage_day!(::Nothing,day)=nothing
# Trial assumption for mature males only. Advance the rising limb by half
# a season (45 LW days), hold the peak, then keep the original winter decline.
const STAG_FAT_LEAD_DAYS=ISLAND_YEAR.days÷8
function autumn_appetite(day)
    target=island_mix(DEER_MACRO.fat_reference,DEER_AUTUMN.fat_reference,island_date(day).autumn)
    Macronutrients.MacroParameters(fat_reference=target)
end

# Derived at day start, including after resume. Maturity is independent of
# whether a stag is following a breeding cue. No new checkpoint fields.
function early_stag_appetite(run,alive=run.trial.island_run.herd.alive)
    doy=mod1(run.elapsed+1,ISLAND_YEAR.days)
    peak=ISLAND_YEAR.midpoints[3]
    appetite_day=doy<peak ? min(doy+STAG_FAT_LEAD_DAYS,peak) : doy
    # Birth dates persist after death. Match the herd's live roster at day start.
    mature_stags=map(run.life,alive) do animal,living
        living && !animal.female && deer_mature(animal,run.elapsed)
    end
    (;mature_stags,params=autumn_appetite(appetite_day))
end

function prepare_forage_day!(forage,day)
    day==forage.day && return
    day==forage.day+1 || throw(ArgumentError("forage calendar skipped a day"))
    forage.day=day
    cfg=DEER_AUTUMN
    doy=mod1(day,ISLAND_YEAR.days)
    forage.appetite=autumn_appetite(day)
    if doy in cfg.fall_days
        for patch in values(forage.patches)
            drop=patch.annual/length(cfg.fall_days)
            patch.remaining+=drop
            forage.fallen+=drop
        end
    elseif doy==cfg.winter_day || (doy==1 && day>1)
        keep=doy==1 ? 0. : cfg.winter_keep
        for patch in values(forage.patches)
            forage.lost+=patch.remaining*(1-keep)
            patch.remaining*=keep
        end
    end
end

feeding_condition(::Union{Nothing,DeerMetabolism},i,normal,::Nothing=nothing)=normal
function feeding_condition(m::AutumnMetabolism,i,normal,stag_appetite=nothing)
    params=stag_appetite!==nothing && stag_appetite.mature_stags[i] ? stag_appetite.params : m.forage.appetite
    params.fat_reference==DEER_MACRO.fat_reference ? normal : deer_condition(m.bodies[i],params)
end

deer_food(grass,forage,k,i)=deer_food(grass,forage,k)
deer_food(grass,::Nothing,k)=(amount=grass,value=grass,quality=1.)
function deer_food(grass,forage,k)
    patch=get(forage.patches,k,nothing)
    (patch===nothing || patch.remaining<=0) && return deer_food(grass,nothing,k)
    amount=grass+patch.remaining
    food_value=grass+patch.remaining*DEER_AUTUMN.relative_energy
    (;amount,value=food_value,quality=food_value/amount)
end

allocate_forage!(herd,::Nothing)=H.allocate_grass!(herd.world,herd.demand,herd.ratio,herd.active)
function allocate_forage!(herd,forage,pickups=nothing)
    # Allocate a mixed bite in proportion to visible mass. All animals here
    # get the same composition. Stop at their combined single-bite demand.
    for k in herd.active
        taken=allocate_ground_food!(herd.world,forage,k,herd.demand[k],pickups)
        herd.ratio[k]=taken/herd.demand[k]
    end
end

ground_demand(herd,forage,k)=herd.demand[k]
acorn_fraction(grass,nuts)=grass+nuts>0 ? nuts/(grass+nuts) : 0.

function allocate_ground_food!(w,forage,k,demand,pickups=nothing)
    patch=get(forage.patches,k,nothing)
    available=patch===nothing ? 0. : patch.remaining
    supply=w.grass[k]+available
    taken=min(demand,supply)
    fraction=acorn_fraction(w.grass[k],available)
    nuts=min(available,taken*fraction)
    grass=min(w.grass[k],taken-nuts)
    if pickups!==nothing && haskey(pickups,k)
        # The human share is debited separately. Keep the planned grass
        # component, and trace only the nuts that actually entered a bite.
        nuts=min(nuts,available-pickups[k])
        taken=grass+nuts
        fraction=acorn_fraction(grass,nuts)
    end
    if patch!==nothing
        patch.fraction=fraction
        patch.remaining-=nuts
        forage.eaten+=nuts
    end
    w.grass[k]-=grass
    w.eaten+=grass
    taken
end

record_forage_intake!(::Nothing,i,k,taken)=taken
function record_forage_intake!(forage::AutumnForage,i,k,taken)
    patch=get(forage.patches,k,nothing)
    patch===nothing && return taken
    intake=forage.intake[i]
    nuts=taken*patch.fraction
    intake.consumed+=nuts
    intake.gut+=nuts
    # Same seasonal place memory, measured in grass-equivalent actual bites.
    taken+nuts*(DEER_AUTUMN.relative_energy-1)
end

chew_forage_share!(::Nothing,i,coarse)=nothing
function chew_forage_share!(forage::AutumnForage,i,coarse)
    coarse>0 || return
    intake=forage.intake[i]
    nut_coarse=max(0.,intake.gut-intake.rumen.fine)
    intake.rumen.fine+=nut_coarse*min(1.,RUMEN.chew/coarse)
end

feed_deer_ration!(m::DeerMetabolism,i,digested)=feed_deer_body!(m.bodies[i],digested)
function feed_deer_ration!(m::AutumnMetabolism,i,digested)
    intake=m.forage.intake[i]
    intake.gut,nuts=digest_rumen!(intake.gut,intake.rumen)
    intake.digested+=nuts
    feed_mixed_ration!(m.bodies[i],max(0.,digested-nuts),nuts)
end
function feed_mixed_ration!(body,digested,nuts,nut_yield=DEER_AUTUMN.relative_energy)
    iszero(nuts) && return feed_deer_body!(body,digested)
    cfg=DEER_AUTUMN
    grass=DEER_NUTRITION
    yield_E=BODY.yield*grass.yield_multiplier
    grass_E=digested*yield_E
    nut_E=nuts*yield_E*nut_yield
    Macronutrients.feed!(body,(grass_E*grass.fast+nut_E*cfg.fast,
        grass_E*grass.amino+nut_E*cfg.amino,grass_E*grass.fat+nut_E*cfg.fat),DEER_MACRO)
end

deer_ration_energy(a,::Nothing)=sum(a.digested)*BODY.yield*DEER_NUTRITION.yield_multiplier
function deer_ration_energy(a,forage)
    @assert length(forage.intake)==length(a.gut)
    @assert sum(t->t.consumed,forage.intake)≈forage.eaten
    for (i,t) in pairs(forage.intake)
        @assert t.consumed≈t.gut+t.digested+t.rumen.downstream
        @assert t.gut<=a.gut[i]+1e-9 && t.digested<=a.digested[i]+1e-9
    end
    nuts=sum(t->t.digested,forage.intake)
    (sum(a.digested)+nuts*(DEER_AUTUMN.relative_energy-1))*BODY.yield*DEER_NUTRITION.yield_multiplier
end

function acorn_balance(forage;picked=0.)
    remaining=sum(p->p.remaining,values(forage.patches);init=0.)
    @assert picked>=0 && forage.fallen≈forage.lost+forage.eaten+remaining+picked
    (;fallen=forage.fallen,lost=forage.lost,eaten=forage.eaten,remaining)
end
