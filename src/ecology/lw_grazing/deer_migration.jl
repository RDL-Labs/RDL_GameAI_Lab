# Optional individual place memory. Keep Herd and SeasonalHerd snapshots unchanged.
# Distances in LW units, food in grass units. Provisional cue and guide are
# isolated from the evidence. No position or target is copied from the guide.
include("../../lw/configured_paths/deer_migration.jl")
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

function migration_pull(migration,i,origin,obs,feeding,att,current_cell;food=obs.grass,place_reached=false)
    lesson=configured_deer_pull(migration.lesson,origin)
    memory=migration.memory[i]
    # End the current trip only. Displacement, feeding history and the
    # next season's experience continue to update in the usual way.
    place=migration.use_memory && !place_reached ? memory.previous[migration.season] : nothing
    recalled=recall_pull(place,migration.displacement[i])
    # Availability, a short bite and the body may all report the same
    # shortage. Use the strongest pressure, never three separate rewards.
    missing=1-min(1.,food/BODY.bite)
    missed=att.empty_patch==current_cell ? att.grazing_H/CHOICE.empty_patch_H : 0.
    pressure=clamp(max(feeding.drive,missing,missed),0.,1.)
    gain=island_mix(DEER_PLACE.quiet_fraction,1.,pressure)*(1-att.risk)
    gain.*(lesson.+recalled)
end

function step!(trial::MigrationRun;kwargs...)
    run=trial.island_run
    migration=trial.migration
    observations=step!(run;migration,kwargs...)
    if iszero(mod(run.herd.tick,ISLAND_YEAR.seconds))
        pasture=run.pasture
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
    end
    observations
end
