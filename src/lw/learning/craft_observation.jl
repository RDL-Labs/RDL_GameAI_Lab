# Local only. A displayed use is an extra observation in a processing
# frame. Neither seeing somebody hold an item nor tasting the output supplies it.
# Same appearance key as recognized_salt; do not retain the teacher's item ID.
craft_item_appearance(row) = "$(row["color"]):$(row["size"]):$(row["light_source"])"

# A motion is an observed sequence of gestures, not a product name or a
# recipe ID. Earlier stage-A observations did not distinguish motions.
craft_motion(example) = get(example, :motion, nothing)

function craft_observe!(map, packet, now; used_items=nothing, motion=nothing, action="process_food")
    state = processing_observation_state!(map, action)
    previous = state["trace"]
    repeated = state["last_us"] == now
    # A single display shows the whole set of additional items used for one
    # unit. () means confirmed empty. nothing leaves this part unobserved.
    if used_items !== nothing || motion !== nothing
        packet !== nothing && packet["activity"] == "processing" ||
            throw(ArgumentError("craft inputs require a visible work frame"))
        motion === nothing || (motion isa Tuple{Vararg{Symbol}} && !isempty(motion)) ||
            throw(ArgumentError("expected a visible motion sequence"))
    end
    if used_items !== nothing
        all(row -> row["holder"] == packet["peer"], used_items) ||
            throw(ArgumentError("craft inputs belong to a different demonstrator"))
        length(unique(row["ref"] for row in used_items)) == length(used_items) ||
            throw(ArgumentError("one demonstrated item cannot be consumed twice"))
    end
    key = processing_observe!(map, packet, now; action)
    repeated && return nothing
    if state["trace"] !== nothing
        # Only processing_observe! can establish continuity with the onset.
        if used_items !== nothing
            features = Tuple(sort!(String[craft_item_appearance(row) for row in used_items]))
            state["trace"]["craft_display"] = (;features, source=packet["source"])
        end
        if motion !== nothing
            state["trace"]["craft_motion"] = (;motion, source=packet["source"])
        end
    end
    key === nothing && return nothing
    display = get(previous, "craft_display", nothing)
    gesture = get(previous, "craft_motion", nothing)
    display === nothing && gesture === nothing && return key
    relation = state["relations"][key]
    evidence = (items=display === nothing ? nothing : display.features,
                motion=gesture === nothing ? nothing : gesture.motion,
                motion_source=gesture === nothing ? nothing : gesture.source,
                peer=previous["peer"], before=previous["before_source"],
                work=display === nothing ? previous["work_source"] : display.source,
                after=packet["source"])
    craft_witness!(relation, evidence)
    key
end

# A self trial and a demonstration of the same operation share one route.
function craft_witness!(relation, evidence)
    variants = get!(() -> Any[], relation, "craft_inputs")
    # Never combine two partial episodes into a fictitious full one. A later
    # partial view also must not erase a more informative earlier witness.
    covers(a, b) = (b.items === nothing || a.items == b.items) &&
                   (craft_motion(b) === nothing || craft_motion(a) == craft_motion(b))
    any(v -> covers(v, evidence) && (!covers(evidence, v) || get(v, :self_trial, false)), variants) && return
    filter!(v -> !covers(evidence, v), variants)
    push!(variants, evidence)
    nothing
end
