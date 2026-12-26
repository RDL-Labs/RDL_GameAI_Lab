# Local, one-step backward search. Foods are counts by perceived appearance.
# Portable items are individual observations, NOT food-kind IDs. Nothing means
# the corresponding part of the actor's surroundings has not been checked.
function craft_input_plan(relation, evidence, observed, quantity)
    required_food = relation["input"]
    missing = NamedTuple[]
    unknown = Symbol[]
    if observed.foods === nothing
        push!(unknown, :food)
    else
        deficit = quantity - get(observed.foods, required_food, 0)
        deficit > 0 && push!(missing, (kind=:food, appearance=required_food, count=deficit))
    end

    # Allocate within this alternative only. Even duplicate views of one
    # object cannot satisfy two portions. Different alternatives may reuse it.
    refs = Int[]
    if !isempty(evidence.items)
        if observed.items === nothing
            push!(unknown, :item)
        else
            for feature in unique(evidence.items)
                needed = quantity * count(==(feature), evidence.items)
                for item in observed.items
                    item["ref"] in refs && continue
                    craft_item_appearance(item) == feature || continue
                    push!(refs, item["ref"])
                    needed -= 1
                    needed == 0 && break
                end
                needed > 0 && push!(missing, (kind=:item, appearance=feature, count=needed))
            end
        end
    end
    if observed.places === nothing
        push!(unknown, :facility)
    elseif !(relation["place"] in observed.places)
        push!(missing, (kind=:facility, appearance=relation["place"], count=1))
    end
    (;output=relation["output"], action=relation["action"], food=required_food,
      items=evidence.items, place=relation["place"], quantity, refs, missing, unknown,
      feasible=isempty(missing) && isempty(unknown), evidence)
end

"""
    craft_requirements(map, outputs, observed; quantity=1)

Compare one or more acceptable product appearances against this actor's MB.
No recipe, real facility capability, world inventory or other actor's MB is
available here. A candidate is a predicted way to make the requested quantity,
not an instruction, reservation or claim that the actor can actually do it.
"""
function craft_requirements(map, outputs, observed; quantity=1)
    observed.actor == map["actor"] || throw(ArgumentError("craft observation owner mismatch"))
    quantity isa Integer && !(quantity isa Bool) && quantity > 0 ||
        throw(ArgumentError("positive whole craft quantity required"))
    goals = outputs isa AbstractString ? (outputs,) : unique(outputs)
    state = get(map, "processing_mb", nothing)
    relations = state === nothing ? nothing : state["relations"]
    tastes = get(map, "food_taste_experiences", nothing)
    candidates = NamedTuple[]
    knowledge = NamedTuple[]
    expanded = 0
    for output in goals
        tasted = tastes !== nothing && any(t -> t["samples"] > 0 && t["appearance"] == output,
                                            values(tastes))
        known = false
        start = length(candidates)
        if relations !== nothing
            for relation in values(relations)
                relation["output"] == output && relation["action"] == "process_food" || continue
                known = true
                expanded += 1
                for evidence in get(relation, "craft_inputs", ())
                    push!(candidates, craft_input_plan(relation, evidence, observed, quantity))
                end
            end
        end
        status = length(candidates) > start ? :observed :
                 known ? :inputs_unobserved : :method_unknown
        push!(knowledge, (;output, tasted, status))
    end
    (;knowledge, candidates, expanded)
end
