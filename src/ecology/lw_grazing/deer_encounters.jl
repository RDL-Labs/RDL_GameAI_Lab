# Optional male encounter memory. Relative odometry, not a world waypoint.
# Pool within the daylight detail radius (inclusive). New episode after
# >= one scent recovery period out of detailed sight. One episode gives
# half support. Interest recovers over one LW day after last sight or visit.
# Provisional local scales, not a calendar appointment or field estimates.
const DEER_ENCOUNTER=(radius=SENSE.detail_range,apart=DEER_SCENT.recovery,
    recovery=ISLAND_YEAR.seconds,half_support=1.,slots=DEER_PLACE.slots,
    strength=DEER_PLACE.strength)

mutable struct EncounterPlace
    centre::Point
    episodes::Int
    visited::Int
end
mutable struct EncounterHistory
    displacement::Point
    places::Vector{EncounterPlace}
    last_seen::Union{Nothing,Int}
end
EncounterHistory()=EncounterHistory((0.,0.),EncounterPlace[],nothing)

mutable struct DeerEncounters
    does::BitVector
    drives::Vector{Float64}
    observers::Vector{EncounterHistory}
    recall::Bool
    cool_visits::Bool
end

function record_encounter!(history,tick)
    cfg=DEER_ENCOUNTER
    previous=history.last_seen
    history.last_seen=tick
    previous!==nothing && tick-previous<cfg.apart && return
    places=history.places
    point=history.displacement
    nearest=nearest_place(places,point,cfg.radius)
    if nearest!=0
        place=places[nearest]
        place.episodes+=1
        place.visited=tick
        place.centre=place.centre.+(point.-place.centre)./place.episodes
    elseif length(places)<cfg.slots
        push!(places,EncounterPlace(point,1,tick))
    else
        weakest=findmin(p->p.episodes,places)[2]
        places[weakest]=EncounterPlace(point,1,tick)
    end
end

function encounter_recall!(history,tick,drive,cool_visits)
    cfg=DEER_ENCOUNTER
    strongest=NO_RUT_CUE
    nearest=Inf
    for place in history.places
        delta=place.centre.-history.displacement
        gap=hypot(delta...)
        # Reaching a remembered area satisfies the local visit, not the
        # search for a doe. Do not reward or erase an unconfirmed sighting.
        if cool_visits && gap<=cfg.radius
            place.visited=tick
        end
        age=tick-max(place.visited,history.last_seen)
        interest=drive*clamp(age/cfg.recovery,0.,1.)
        interest>0 || continue
        support=place.episodes/(place.episodes+cfg.half_support)
        signal=interest*cfg.strength*support*min(1.,gap/cfg.radius)
        if signal>0 && (signal>strongest.signal || (signal==strongest.signal && gap<nearest))
            strongest=RutCue(signal,delta./gap)
            nearest=gap
        end
    end
    strongest
end

function encounter_cue!(encounters,i,seen,tick,scent)
    drive=encounters.drives[i]
    drive>0 || return scent
    history=encounters.observers[i]
    seen && record_encounter!(history,tick)
    (!encounters.recall || seen) && return scent
    memory=encounter_recall!(history,tick,drive,encounters.cool_visits)
    memory.signal>0 || return scent
    (scent===nothing || scent.signal<=0) && return memory
    # One walk vote. Local scent and recall may disagree on direction.
    direction=(memory.signal.*memory.direction.+scent.signal.*scent.direction)./
              (memory.signal+scent.signal)
    RutCue(max(memory.signal,scent.signal),direction)
end
