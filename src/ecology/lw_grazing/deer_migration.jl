# Optional individual place memory. Keep Herd and SeasonalHerd snapshots unchanged.
# Distances in LW units, food in grass units. Provisional cue and guide are
# isolated from the evidence. No position or target is copied from the guide.
include("../../lw/configured_paths/deer_migration.jl")
include("../../common/relational_expansion.jl")
const DEER_PLACE=(
    # Pool actual bites within a coarse neighbourhood. Bound scratch memory
    # for a single season. A day of maintenance intake is half support.
    radius=64., slots=16, support_food=ISLAND_YEAR.seconds*BODY.quiet_cost/BODY.yield,
    # A broad pull fades near the feeding area. A well-fed walker still
    # has a weak preference. No changes to activity scores or escape.
    strength=.32, quiet_fraction=.20)

mutable struct FeedingPlace
    centre::Point
    food::Float64
end
struct SeasonalMemory
    # Previous seasons are frozen during recall. A new location can only
    # become a remembered destination after actual feeding there.
    previous::Vector{Union{Nothing,FeedingPlace}}
    current::Vector{FeedingPlace}
end
SeasonalMemory()=SeasonalMemory(fill(nothing,4),FeedingPlace[])

function nearest_place(places,point,radius)
    nearest=0
    gap=radius
    for i in eachindex(places)
        d=distance(places[i].centre,point)
        if d<=gap
            nearest=i
            gap=d
        end
    end
    nearest
end

function record_bite!(memory,where_eaten,amount)
    amount>0 || return
    cfg=DEER_PLACE
    places=memory.current
    nearest=nearest_place(places,where_eaten,cfg.radius)
    if nearest!=0
        place=places[nearest]
        place.food+=amount
        place.centre=place.centre.+(amount/place.food).*(where_eaten.-place.centre)
    elseif length(places)<cfg.slots
        push!(places,FeedingPlace(where_eaten,amount))
    else
        # Keep the strongest areas but always let an unfamiliar area start.
        weakest=findmin(p->p.food,places)[2]
        places[weakest]=FeedingPlace(where_eaten,amount)
    end
end

function finish_season!(memory,season)
    if !isempty(memory.current)
        memory.previous[season]=argmax(p->p.food,memory.current)
        empty!(memory.current)
    end
end
place_bearing(delta)=delta./max(DEER_PLACE.radius,hypot(delta...))
function recall_pull(place,displacement)
    place===nothing && return (0.,0.)
    strength=DEER_PLACE.strength*place.food/(place.food+DEER_PLACE.support_food)
    strength.*place_bearing(place.centre.-displacement)
end

const DeerLesson=NamedTuple{(:target,:scale),Tuple{Point,Float64}}
const DeerGuide=NamedTuple{(:summer,:winter),Tuple{Point,Point}}
mutable struct Migration
    memory::Vector{SeasonalMemory}
    displacement::Vector{Point}
    season::Int
    guide::Union{Nothing,DeerGuide}
    lesson::Union{Nothing,DeerLesson}
    use_memory::Bool
end
struct MigrationRun
    island_run::SeasonalHerd
    migration::Migration
end

"""Start with empty place memories. The optional guide is a training input only."""
function migration_run(run::SeasonalHerd;guide=nothing,use_memory=true)
    run.herd.tick==0 || throw(ArgumentError("start training on a new island run"))
    n=length(run.herd.alive)
    season=configured_deer_season(run.pasture.first_day)
    if guide!==nothing
        guide=convert(DeerGuide,guide)
        all(isfinite,(guide.summer...,guide.winter...)) || throw(ArgumentError("non-finite guide"))
    end
    migration=Migration([SeasonalMemory() for _ in 1:n],fill((0.,0.),n),season,
                        guide,configured_deer_guide(guide,0,season),use_memory)
    MigrationRun(run,migration)
end

# A check belongs to one observer and the remembered site for this season.
# Opt-in sidecar, so old migration snapshots keep their original layout.
# Serialize it together with the trial to preserve the site reference.
const DEER_PLACE_SEARCH=(full_H=1., outer=2 * DEER_PLACE.radius)
Base.@kwdef mutable struct FeedingCheck
    season::Int=0
    place::Union{Nothing,FeedingPlace}=nothing
    H::Float64=0.
end

function feeding_check!(checks,migration,i,reached)
    checks===nothing && return nothing
    check=get(checks,i,nothing)
    (check===nothing || migration===nothing || !migration.use_memory) && return nothing
    place=migration.memory[i].previous[migration.season]
    if check.season!=migration.season || check.place!==place
        check.season=migration.season
        check.place=place
        check.H=0.
    end
    (reached || place===nothing) ? nothing : check
end

# Price only the upcoming foraging action, before seeing its outcome. Use
# the familiar site's support, demand and nominal effort in grass equivalents.
# A walk outside the remembered area is not evidence against this site.
function site_forecast(check,displacement,plan,drive,cost_factor,rut_interest)
    place=check.place
    (place===nothing || rut_interest>0 ||
     distance(place.centre,displacement)>DEER_PLACE.radius) && return nothing
    cost=if plan.state==H.SEARCH
        BODY.walk_cost
    elseif plan.state==H.GRAZE && plan.request>0
        BODY.quiet_cost
    else
        return nothing
    end
    support=place.food/(place.food+DEER_PLACE.support_food)
    cost*cost_factor/BODY.yield*support*clamp(drive,0.,1.)
end

# Actual allocated bites, valued in the same units as record_bite!. Never
# credit delayed digestion at a different location or add the local bite H.
function settle_site!(check,expected,bite_value)
    expected===nothing && return
    check.H=max(0.,check.H+(expected-bite_value)/BODY.gut_limit)
end

function site_response(site_H)
    cfg=DEER_PLACE_SEARCH
    expansion=relational_expansion_fraction(site_H;full_H=cfg.full_H)
    radius=island_mix(DEER_PLACE.radius,cfg.outer,expansion)
    (;retention=1/(1+site_H),expansion,radius)
end

# A wider gradient around a disappointing site, not a larger field of view.
# No preferred bearing at the centre, and no discontinuity at the outer edge.
function site_pull(place,displacement,site_H)
    recalled=recall_pull(place,displacement)
    (place===nothing || iszero(site_H)) && return recalled
    response=site_response(site_H)
    away=displacement.-place.centre
    gap=hypot(away...)
    outward=DEER_PLACE.strength*response.expansion*max(0.,1-gap/response.radius)
    response.retention.*recalled.+(outward/max(gap,SENSE.detail_range)).*away
end

function migration_pull(migration,i,origin,obs,feeding,att,current_cell;food=obs.grass,place_reached=false,site_H=0.)
    lesson=configured_deer_pull(migration.lesson,origin)
    memory=migration.memory[i]
    # End the current trip only. Displacement, feeding history and the
    # next season's experience continue to update in the usual way.
    place=migration.use_memory && !place_reached ? memory.previous[migration.season] : nothing
    recalled=site_pull(place,migration.displacement[i],site_H)
    # Availability, a short bite and the body may all report the same
    # shortage. Use the strongest pressure, never three separate rewards.
    missing=1-min(1.,food/BODY.bite)
    missed=att.empty_patch==current_cell ? att.grazing_H/CHOICE.empty_patch_H : 0.
    pressure=clamp(max(feeding.drive,missing,missed),0.,1.)
    gain=island_mix(DEER_PLACE.quiet_fraction,1.,pressure)*(1-att.risk)
    gain.*(lesson.+recalled)
end

function finish_migration_day!(trial::MigrationRun)
    pasture=trial.island_run.pasture
    migration=trial.migration
    season=configured_deer_season(pasture.first_day+pasture.elapsed_days)
    if season!=migration.season
        for memory in migration.memory
            finish_season!(memory,migration.season)
        end
        migration.season=season
    end
    migration.lesson=configured_deer_guide(migration.guide,pasture.elapsed_days,season)
    # Once training ends, even the coordinates disappear from the run.
    migration.lesson===nothing && (migration.guide=nothing)
    nothing
end

function step!(trial::MigrationRun;kwargs...)
    run=trial.island_run
    observations=step!(run;migration=trial.migration,kwargs...)
    iszero(mod(run.herd.tick,ISLAND_YEAR.seconds)) && finish_migration_day!(trial)
    observations
end
