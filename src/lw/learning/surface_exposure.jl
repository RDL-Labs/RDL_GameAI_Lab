# One daily comparison of visible material states. Here "dry stayed dry"
# counts as evidence. It is not a drying operation or a successful action.
const SURFACE_EXPOSURE="surface_exposure"
exposure_channel(scene,sky)="$SURFACE_EXPOSURE/$(scene.surface)/$sky"

function observe_surface_exposure!(memory,frame;weather=nothing)
    frame.actor==memory["actor"] || throw(ArgumentError("surface observer"))
    sky=surface_sky_cue(frame,weather)
    state=processing_observation_state!(memory,SURFACE_EXPOSURE)
    previous_day=get(state,"last_day",nothing)
    if previous_day!==nothing
        frame.day<previous_day && throw(ArgumentError("exposure observation time rewind"))
        frame.day==previous_day && return 0
    end
    # Do not pair indistinguishable items by array order.
    current=Dict{NamedTuple,Union{Nothing,NamedTuple}}()
    for scene in frame.sightings
        current[scene.anchor]=haskey(current,scene.anchor) ? nothing : scene
    end
    recorded=0
    if sky!==nothing && previous_day!==nothing && frame.day==previous_day+1
        for scene in values(current)
            (scene===nothing || scene.place===nothing) && continue
            before=get(state["trace"],scene.anchor,nothing)
            same_surface_view(before,scene) || continue
            input,output=dry_input(before.moisture),dry_input(scene.moisture)
            (input===nothing || output===nothing) && continue
            key,relation=processing_relation!(state,input,String(scene.place),output,
                                               exposure_channel(scene,sky))
            relation["observations"]=get(relation,"observations",0)+1
            processing_observation_record!(state,D("event"=>"observed_surface_exposure",
                "day"=>frame.day,"relation"=>key,"sky"=>sky,"place"=>scene.place,
                "before"=>before.moisture,"after"=>scene.moisture))
            recorded+=1
        end
    end
    state["trace"]=current
    state["last_day"]=frame.day
    recorded
end

# If the currently seen weather continues, what happened to similar material
# in this setting before? Return frequencies, not a command to move anything.
function surface_exposure_outlook(memory,frame,scene;weather=nothing)
    frame.actor==memory["actor"] || throw(ArgumentError("surface observer"))
    sky=surface_sky_cue(frame,weather)
    (sky===nothing || scene.place===nothing || !(scene in frame.sightings)) && return nothing
    state=get(memory,processing_observation_key(SURFACE_EXPOSURE),nothing)
    state===nothing && return nothing
    input=dry_input(scene.moisture)
    channel=exposure_channel(scene,sky)
    observations=0
    dry=0
    for relation in values(state["relations"])
        relation["action"]==channel && relation["input"]==input &&
            relation["place"]==String(scene.place) || continue
        observations+=relation["observations"]
        relation["output"]=="dry" && (dry+=relation["observations"])
    end
    observations==0 ? nothing : (;observations,dry_fraction=dry/observations)
end
