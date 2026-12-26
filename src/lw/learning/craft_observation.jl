# Stage A, local only. A displayed use is an extra observation in a processing
# frame. Neither seeing somebody hold an item nor tasting the output supplies it.
# Same appearance key as recognized_salt; do not retain the teacher's item ID.
craft_item_appearance(row) = "$(row["color"]):$(row["size"]):$(row["light_source"])"

function craft_observe!(map, packet, now; used_items=nothing)
    state = processing_observation_state!(map)
    previous = state["trace"]
    repeated = state["last_us"] == now
    # A single display shows the whole set of additional items used for one
    # unit. () means confirmed empty. nothing leaves this part unobserved.
    if used_items !== nothing
        packet !== nothing && packet["activity"] == "processing" ||
            throw(ArgumentError("craft inputs require a visible work frame"))
        all(row -> row["holder"] == packet["peer"], used_items) ||
            throw(ArgumentError("craft inputs belong to a different demonstrator"))
        length(unique(row["ref"] for row in used_items)) == length(used_items) ||
            throw(ArgumentError("one demonstrated item cannot be consumed twice"))
    end
    key = processing_observe!(map, packet, now)
    repeated && return nothing
    if used_items !== nothing && state["trace"] !== nothing
        # Only processing_observe! can establish continuity with the onset.
        features = Tuple(sort!(String[craft_item_appearance(row) for row in used_items]))
        state["trace"]["craft_display"] = (;features, source=packet["source"])
    end
    key === nothing && return nothing
    display = get(previous, "craft_display", nothing)
    display === nothing && return key
    relation = state["relations"][key]
    # Same main input/place/output may have several observed combinations.
    # Store the latest witness per combination, not a new route every tick.
    variants = get!(() -> Any[], relation, "craft_inputs")
    index = findfirst(v -> v.items == display.features, variants)
    evidence = (items=display.features, peer=previous["peer"], before=previous["before_source"],
                work=display.source, after=packet["source"])
    if index === nothing
        push!(variants, evidence)
    else
        variants[index] = evidence
    end
    key
end
