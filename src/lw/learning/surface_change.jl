# A daily reinspection can support a change in appearance. It supplies no
# evidence of a person working, a particular cause, or a usable gesture.
const SURFACE_CHANGE = "surface_change"
surface_change_channel(scene) = "$SURFACE_CHANGE/$(scene.surface)"

function observe_surface_change!(memory,frame)
    frame.actor == memory["actor"] || throw(ArgumentError("surface observer"))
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
    if previous !== nothing && day == previous.last_day+1 &&
       previous.anchor == scene.anchor && previous.surface == scene.surface &&
       previous.place == scene.place
        if previous.input == input
            state["trace"] = merge(previous,(last_day=day,last_cue=scene.moisture))
            return nothing
        end
        key,relation = processing_relation!(state,previous.input,scene.place,input,
                                            surface_change_channel(scene))
        # Timing describes when the observer first SAW the change, with
        # the previous sample as a lower bound. Count one episode per change.
        relation["changes"] = get(relation,"changes",0)+1
        relation["last_same_days"] = get(relation,"last_same_days",0)+previous.last_day-previous.start
        relation["first_changed_days"] = get(relation,"first_changed_days",0)+day-previous.start
        processing_observation_record!(state,D("event"=>"observed_surface_change","relation"=>key,
            "first_day"=>previous.start,"first_cue"=>previous.first_cue,
            "last_same_day"=>previous.last_day,"last_same_cue"=>previous.last_cue,
            "day"=>day,"cue"=>scene.moisture))
    end
    state["trace"] = (;scene.anchor,scene.surface,scene.place,input,start=day,last_day=day,
                      first_cue=scene.moisture,last_cue=scene.moisture)
    key
end

# Recall the observed outcome, without supplying a desired output or a
# recipe. The original target's location is not part of the learned concept.
function surface_change_outlook(memory,frame)
    frame.actor == memory["actor"] || throw(ArgumentError("surface observer"))
    state = get(memory,processing_observation_key(SURFACE_CHANGE),nothing)
    scene = frame.sighting
    (state === nothing || scene === nothing) && return nothing
    input = dry_input(scene.moisture)
    for relation in values(state["relations"])
        relation["action"] == surface_change_channel(scene) && relation["place"] == scene.place &&
            relation["input"] == input || continue
        changes = relation["changes"]
        return (;input, output=relation["output"], changes,
                last_same_days=relation["last_same_days"]/changes,
                first_changed_days=relation["first_changed_days"]/changes)
    end
    nothing
end
