# 暫定固定・局所専用。通常LWにはincludeしない（既定OFF）。
# This adapter is loaded by the local experiment's module, with LW available.
# A scripted lesson supplies joint attention and a demonstration schedule. Item
# and place cues use current sensors; action/episode cues below are provisional
# observations of a demonstration, not another actor's private MB or intent.
# Future replacement: ordinary attention and learned action/episode perception.
# No topic label, food catalog entry or speaker-local target ref reaches learning.
const SYMBOL_MB_LOCAL = (
    rounds=4, initial_energy=90., near_distance=3., far_distance=40.,
    event_interval_us=1_000_000, episode_formation_us=3_000_000,
    episode_fixture_H=2., episode_fixture_threshold=2., illumination=1.,
    sensor_yaw_deg=0., object_kind=65000, object_size=.4,
)

symbol_mb_event(id,speaker,text;us=0) =
    (id=String(id),speaker=String(speaker),text=String(text),us=Int(us))

# Scripted public attention targets, not semantic labels sent with the word.
# The controller knows the topic; the observer below only receives these cues.
function symbol_mb_presentation(f,topic)
    topic in ("object","place","action","episode") || error("symbol fixture topic")
    (look_objects=topic=="object",look_place=topic=="place",
        action=topic=="action" ? (action="scan",outcome="succeeded") : nothing,
        sequence=topic=="episode" ? [(action="scan",outcome="succeeded"),
            (action="walk",outcome="succeeded")] : NamedTuple[])
end

function configured_symbol_mb_item_features(f,observer,now)
    # Self-held properties are legitimate own observations. Other objects must
    # pass the ordinary item sensor. Strip IDs/category/owner before matching.
    item_rows=LW.item_visible(f.items,f.w,(0.,0.),observer,
        SYMBOL_MB_LOCAL.sensor_yaw_deg,now;open_stores=false,
        illumination=SYMBOL_MB_LOCAL.illumination)["visible"]
    own_rows=LW.item_inventory(f.items,observer)["held"]
    features=Any[]
    for row in Iterators.flatten((item_rows,own_rows))
        feature=LW.incidental_item_feature(row)
        feature===nothing || push!(features,feature)
    end
    features
end

function configured_symbol_mb_scene(f,observer,now)
    LW.mb_scene(LW.landmark_fan(f.landmarks,f.w.positions[observer],
        SYMBOL_MB_LOCAL.sensor_yaw_deg,"ob:$now:$observer";
        all_colors=true,illumination=SYMBOL_MB_LOCAL.illumination))
end

# Local perceptual approximation: match publicly witnessed action/outcome
# features to the observer's own experience, never an operation or actor ID.
configured_symbol_mb_action_fit(observed,remembered) =
    observed.action==remembered["action"] && observed.outcome==remembered["outcome"] ? 1. : 0.
function configured_symbol_mb_episode_fit(observed,remembered)
    isempty(observed) && return 0.
    sources=remembered["sources"]
    isempty(sources) && return 0.
    overlap=min(length(observed),length(sources))
    sum(configured_symbol_mb_action_fit(observed[i],sources[i]) for i in 1:overlap)/
        max(length(observed),length(sources))
end

function configured_symbol_mb_observe(f,observer,event,presentation;attending=true)
    empty_observation=(heard=false,text="",activations=Dict{String,Float64}())
    attending || return empty_observation
    observer in keys(f.minds) || error("symbol fixture observer")
    haskey(f.w.positions,event.speaker) || return empty_observation
    source_position=f.w.positions[event.speaker]
    observer_position=f.w.positions[observer]
    distance=hypot(source_position[1]-observer_position[1],source_position[2]-observer_position[2])
    acoustic=LW.ALPHABET_LANGUAGE_RULES
    strength=LW.received_sound_strength(acoustic.volume,distance;
        reference_distance=acoustic.reference_distance)
    heard=f.w.hearing[observer] && strength>=acoustic.word_strength
    # Word-only recall remains possible without seeing the speaker. Visibility
    # only controls the provisional demonstration/joint-attention evidence.
    peers=LW.social_sight(f.w,observer,SYMBOL_MB_LOCAL.sensor_yaw_deg,event.us;
        illumination=SYMBOL_MB_LOCAL.illumination)["peers"]
    visible=event.speaker==observer || any(row->row["ref"]==event.speaker,peers)
    activations=Dict{String,Float64}()
    if presentation!==nothing && visible
        object_features=presentation.look_objects ? configured_symbol_mb_item_features(f,observer,event.us) : Any[]
        scene=presentation.look_place ? configured_symbol_mb_scene(f,observer,event.us) : nothing
        # Payloads are actual owner-local records. The shape dispatch here is a
        # provisional observation adapter, not the generic symbol learner.
        for (ref,payload) in f.payloads[observer]
            support=0.
            if haskey(payload,"feature")
                item_state=f.owner_memories[observer].items
                for feature in object_features
                    support=max(support,LW.incidental_item_fit(item_state,feature,payload["feature"]))
                end
            elseif haskey(payload,"signature") && scene!==nothing
                correspondence=LW.mb_similarity(scene,payload)
                correspondence===nothing || (support=correspondence.confidence)
            elseif haskey(payload,"action") && presentation.action!==nothing
                support=configured_symbol_mb_action_fit(presentation.action,payload)
            elseif haskey(payload,"sources")
                support=configured_symbol_mb_episode_fit(presentation.sequence,payload)
            end
            support>0 && (activations[ref]=support)
        end
    end
    (heard=heard,text=heard ? event.text : "",activations=activations)
end
