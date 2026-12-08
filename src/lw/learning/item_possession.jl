# Observer-local item MB. ref is the item already matched by perception.
# Count distinct evidence, so staring for more ticks does not reinforce title.
function item_relation!(observer_mb, ref)
    relations = get!(() -> Dict{Int,Any}(), observer_mb, "item_relations")
    get!(relations, ref) do
        Dict{String,Any}("last_seen_holder"=>nothing, "seen_holders"=>String[],
                         "shared_contexts"=>String[])
    end
end

function observe_item_possession!(observer_mb, visible_item)
    relation = item_relation!(observer_mb, visible_item["ref"])
    holder = visible_item["holder"]
    relation["last_seen_holder"] = holder
    if !isnothing(holder) && !(holder in relation["seen_holders"])
        push!(relation["seen_holders"], holder)
    end
    relation
end

# Called after the observer understood a shared-use explanation for this item.
function learn_item_shared_use!(observer_mb, ref, context)
    relation = item_relation!(observer_mb, ref)
    context in relation["shared_contexts"] || push!(relation["shared_contexts"], context)
    relation
end

function item_personal_binding(relation, person)
    holders = relation["seen_holders"]
    person in holders || return 0.0
    # Local trial: one competing explanation per distinct holder or shared context.
    inv(Float64(length(holders) + length(relation["shared_contexts"])))
end
