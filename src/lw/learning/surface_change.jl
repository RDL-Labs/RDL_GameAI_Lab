# A daily reinspection can support a change in appearance. It supplies no
# evidence of a person working, a particular cause, or a usable gesture.
const SURFACE_CHANGE = "surface_change"
surface_change_channel(scene) = "$SURFACE_CHANGE/$(scene.surface)"

function surface_sky_cue(frame,weather)
    weather === nothing && return nothing
    weather.actor == frame.actor && weather.day == frame.day ||
        throw(ArgumentError("weather observation owner or day"))
    weather.cue in (nothing,:sunny,:cloudy,:precipitation) ||
        throw(ArgumentError("unrecognized sky cue"))
    weather.cue
end

function same_surface_view(previous,scene)
    previous !== nothing && previous.anchor == scene.anchor &&
        previous.surface == scene.surface && previous.place == scene.place
end

# The interval ending at first sight preceded our baseline. Use the first
# reinspection that still shows the original state. A missing sky then stays
# unknown for this episode. Later weather, especially the outcome day's sky,
# cannot retroactively classify the earlier forecast.
function first_reinspection_sky(previous,day,cue)
    previous.start == previous.last_day && day == previous.start+1 ?
        cue : get(previous,:first_sky,nothing)
end

function record_change_time!(totals,trace,day)
    totals["changes"] = get(totals,"changes",0)+1
    totals["last_same_days"] = get(totals,"last_same_days",0)+(trace.last_day-trace.start)
    totals["first_changed_days"] = get(totals,"first_changed_days",0)+(day-trace.start)
end

function observe_surface_change!(memory,frame;weather=nothing)
    frame.actor == memory["actor"] || throw(ArgumentError("surface observer"))
    sky = surface_sky_cue(frame,weather)
    state = processing_observation_state!(memory,SURFACE_CHANGE)
    day = frame.day
    previous_day = get(state,"last_day",nothing)
    if previous_day !== nothing
        day < previous_day && throw(ArgumentError("surface observation time rewind"))
        day == previous_day && return nothing
    end
    state["last_day"] = day
    previous = state["trace"]
    scene = frame.sighting
    input = scene === nothing ? nothing : dry_input(scene.moisture)
    if input === nothing
        state["trace"] = nothing
        return nothing
    end
    # Continuity here is a hypothesis about the view from the same spot.
    # No inference across a missed daily sample or a changed target.
    key = nothing
    if same_surface_view(previous,scene) && day == previous.last_day+1
        if previous.input == input
            first_sky = first_reinspection_sky(previous,day,sky)
            state["trace"] = merge(previous,(;last_day=day,last_cue=scene.moisture,first_sky))
            return nothing
        end
        key,relation = processing_relation!(state,previous.input,scene.place,input,
                                            surface_change_channel(scene))
        # Timing describes when the observer first SAW the change, with
        # the previous sample as a lower bound. Count one episode per change.
        record_change_time!(relation,previous,day)
        first_sky = get(previous,:first_sky,nothing)
        if first_sky !== nothing
            by_sky = get!(D,relation,"by_first_sky")
            record_change_time!(get!(D,by_sky,String(first_sky)),previous,day)
        end
        processing_observation_record!(state,D("event"=>"observed_surface_change","relation"=>key,
            "first_day"=>previous.start,"first_cue"=>previous.first_cue,
            "first_reinspection_sky"=>first_sky,
            "last_same_day"=>previous.last_day,"last_same_cue"=>previous.last_cue,
            "day"=>day,"cue"=>scene.moisture))
    end
    state["trace"] = (;scene.anchor,scene.surface,scene.place,input,start=day,last_day=day,
                      first_cue=scene.moisture,last_cue=scene.moisture)
    key
end

# Recall the observed outcome, without supplying a desired output or a
# recipe. The original target's location is not part of the learned concept.
function surface_change_outlook(memory,frame;weather=nothing)
    frame.actor == memory["actor"] || throw(ArgumentError("surface observer"))
    sky = surface_sky_cue(frame,weather)
    state = get(memory,processing_observation_key(SURFACE_CHANGE),nothing)
    scene = frame.sighting
    (state === nothing || scene === nothing) && return nothing
    input = dry_input(scene.moisture)
    for relation in values(state["relations"])
        relation["action"] == surface_change_channel(scene) && relation["place"] == scene.place &&
            relation["input"] == input || continue
        # Select one estimate. Its cases are already included in the pooled
        # relation, so never add the two counts or scores together.
        trace = state["trace"]
        continuing = same_surface_view(trace,scene) && trace.input == input &&
                     frame.day in (trace.last_day,trace.last_day+1)
        elapsed = continuing ? frame.day-trace.start : 0
        first_sky = continuing ? first_reinspection_sky(trace,frame.day,sky) : nothing
        totals = relation
        if weather !== nothing && first_sky !== nothing && haskey(relation,"by_first_sky")
            totals = get(relation["by_first_sky"],String(first_sky),relation)
        end
        changes = totals["changes"]
        estimate = (;input, output=relation["output"], changes,
                     last_same_days=totals["last_same_days"]/changes,
                     first_changed_days=totals["first_changed_days"]/changes)
        weather === nothing && return estimate
        return (;estimate...,basis=totals === relation ? :pooled : first_sky,elapsed,
                remaining_days=max(0.,estimate.first_changed_days-elapsed))
    end
    nothing
end
