# Optional male encounter memory. Relative odometry, not a world waypoint.
# Pool within the daylight detail radius (inclusive). New episode after
# >= one scent recovery period out of detailed sight. One episode gives
# half support. Interest recovers over one LW day after last sight or visit.
# Provisional local scales, not a calendar appointment or field estimates.
const DEER_ENCOUNTER=(radius=SENSE.detail_range,apart=DEER_SCENT.recovery,
    recovery=ISLAND_YEAR.seconds,half_support=1.,slots=DEER_PLACE.slots,
    strength=DEER_PLACE.strength)

include("../../common/relational_expansion.jl")

# Local provisional scales. Require one ordinary decision interval of usable
# observations. One full predicted encounter of shortfall saturates expansion
# at the scale of a remembered feeding area. H itself is not capped here.
const DEER_VISIT_CHECK=(samples=CHOICE.interval,full_H=1.,outer=DEER_PLACE.radius)
mutable struct EncounterCheck
    last_inside::Int
    status::Symbol
    samples::Int
    expected::Float64
    H::Float64
    misses::Int
    missed_at::Int
end
EncounterCheck(tick)=EncounterCheck(tick,:confirmed,0,0.,0.,0,tick)

mutable struct EncounterPlace
    centre::Point
    episodes::Int
    visited::Int
    check::EncounterCheck
end
EncounterPlace(point,n,tick)=EncounterPlace(point,n,tick,EncounterCheck(tick))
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
    search_H::Bool
    fade_expansion::Bool
end

function encounter_expectation(place,search_H)
    support=place.episodes/(place.episodes+DEER_ENCOUNTER.half_support)
    search_H ? support/(1+place.check.H) : support
end

# One trial per separated visit, keyed to the closest remembered site. A
# brief pass, a blocked line of sight or an unidentified deer is inconclusive.
function check_encounter_places!(history,herd,i,obs,light)
    tick=herd.tick
    cfg=DEER_ENCOUNTER
    nearest=nearest_place(history.places,history.displacement,cfg.radius)
    for (index,place) in pairs(history.places)
        trial=place.check
        if index!=nearest
            trial.status==:checking && (trial.status=:interrupted)
            continue
        end
        tick<=trial.last_inside && continue
        away=tick-max(trial.last_inside,history.last_seen)
        trial.last_inside=tick
        if obs.doe_seen
            trial.status=:confirmed
            trial.H=0.
            continue
        elseif away>=cfg.apart
            trial.status=:checking
            trial.samples=0
            trial.expected=encounter_expectation(place,true)
        end
        trial.status==:checking || continue
        (obs.nearby>0 || obs.direct || obs.heard>0 || herd.animals.state[i] in (H.ALERT,H.FLEE)) && continue
        # Project the observer's own relative estimate into its normal visual
        # field. No test against hidden animal positions or the trial roster.
        origin=position(herd.animals,i)
        point=origin.+(place.centre.-history.displacement)
        sight=SENSE.detail_range*AmbientVision.range_factor(:rabbit,light)
        visible(herd.world,origin,herd.gaze[i],point,sight,herd.obstacle_grid) || continue
        trial.samples+=1
        if trial.samples>=DEER_VISIT_CHECK.samples
            # Realised evidence for seeing a doe in this check is zero.
            trial.H+=trial.expected
            trial.misses+=1
            trial.missed_at=tick
            trial.status=:missed
        end
    end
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

function encounter_recall!(history,tick,drive,cool_visits;search_H=false,nearby=false,fade_expansion=true)
    cfg=DEER_ENCOUNTER
    strongest=NO_RUT_CUE
    outward=NO_RUT_CUE
    nearest=Inf
    for place in history.places
        delta=place.centre.-history.displacement
        gap=hypot(delta...)
        # Reaching a remembered area satisfies the local visit, not the
        # search for a doe. Do not reward or erase an unconfirmed sighting.
        if cool_visits && gap<=cfg.radius
            place.visited=tick
        end
        if search_H && !nearby && place.check.H>0 && gap>0
            # Transfer exploratory interest to the surroundings. Only the
            # gradient acts on walking, with no privileged target or new draw.
            fraction=relational_expansion_fraction(place.check.H;full_H=DEER_VISIT_CHECK.full_H)
            radius=cfg.radius+(DEER_VISIT_CHECK.outer-cfg.radius)*fraction
            # A new miss renews exploration. Neither a blind pass nor time
            # alone changes the site's unresolved forecast difference.
            recent=fade_expansion ? clamp(1-(tick-place.check.missed_at)/cfg.recovery,0.,1.) : 1.
            outward_signal=drive*cfg.strength*fraction*recent*max(0.,1-gap/radius)
            if outward_signal>outward.signal
                outward=RutCue(outward_signal,delta./(-gap))
            end
        end
        age=tick-max(place.visited,history.last_seen)
        interest=drive*clamp(age/cfg.recovery,0.,1.)
        interest>0 || continue
        support=encounter_expectation(place,search_H)
        signal=interest*cfg.strength*support*min(1.,gap/cfg.radius)
        if signal>0 && (signal>strongest.signal || (signal==strongest.signal && gap<nearest))
            strongest=RutCue(signal,delta./gap)
            nearest=gap
        end
    end
    combine_rut_cues(strongest,outward)
end

function encounter_cue!(encounters,i,seen,tick,scent;nearby=false)
    drive=encounters.drives[i]
    drive>0 || return scent
    history=encounters.observers[i]
    seen && record_encounter!(history,tick)
    (!encounters.recall || seen) && return scent
    memory=encounter_recall!(history,tick,drive,encounters.cool_visits;
        search_H=encounters.search_H,nearby,fade_expansion=encounters.fade_expansion)
    combine_rut_cues(memory,scent)
end

function combine_rut_cues(memory,scent)
    memory.signal>0 || return scent
    (scent===nothing || scent.signal<=0) && return memory
    # One walk vote. Local scent and recall may disagree on direction.
    direction=(memory.signal.*memory.direction.+scent.signal.*scent.direction)./
              (memory.signal+scent.signal)
    RutCue(max(memory.signal,scent.signal),direction)
end
