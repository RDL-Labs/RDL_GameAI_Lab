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
    (;output=relation["output"], action=relation["action"], operation=craft_motion(evidence), food=required_food,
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
    conditions = get(map, "food_conditions", nothing)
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
                    evidence.items === nothing && continue
                    push!(candidates, craft_input_plan(relation, evidence, observed, quantity))
                end
            end
        end
        status = length(candidates) > start ? :observed :
                 known ? :inputs_unobserved : :method_unknown
        # A familiar recipe, an inspection result and personal taste are
        # different evidence. Do not return a world flag or an unknown prior.
        condition = conditions === nothing ? nothing : get(conditions["conditions"], output, nothing)
        edibility = condition === nothing ? nothing :
            (usable=condition["usable"], samples=condition["samples"])
        push!(knowledge, (;output, tasted, edibility, status))
    end
    (;knowledge, candidates, expanded)
end

# The local transfer tries a bare motion. Extra ingredients remain unknown in
# the forecast; the empty tuple here records what this attempt actually uses.
craft_transfer_key(actor, operation, food, place) = (;actor, operation, food, place, items=())

"""
    craft_operations(map, observed; trial_food=nothing)

Group experienced transformations by the gesture the actor actually saw.
Each node links several outcomes to their own requirements. If the actor
is considering a new ingredient in hand, try transferring the motion only.
Hypotheses retain their sources but confer no recipe or product knowledge.
"""
function craft_operations(map, observed; trial_food=nothing)
    observed.actor == map["actor"] || throw(ArgumentError("craft observation owner mismatch"))
    nodes = Dict{Tuple,NamedTuple}()
    state = get(map, "processing_mb", nothing)
    state === nothing && return nodes
    # Derive nodes from the MB on demand; no second persistent recipe table.
    for relation in values(state["relations"])
        relation["action"] == "process_food" || continue
        for evidence in get(relation, "craft_inputs", ())
            operation = craft_motion(evidence)
            operation === nothing && continue
            node = get!(nodes, operation) do
                (examples=NamedTuple[], candidates=NamedTuple[], hypotheses=NamedTuple[])
            end
            push!(node.examples, (food=relation["input"], output=relation["output"],
                                  place=relation["place"], evidence=evidence))
            evidence.items === nothing && continue
            push!(node.candidates, craft_input_plan(relation, evidence, observed, 1))
        end
    end
    (trial_food === nothing || observed.foods === nothing ||
        get(observed.foods, trial_food, 0) <= 0) && return nodes
    for (operation, node) in nodes
        any(e -> e.food == trial_food, node.examples) && continue
        # Different seasonings at the same place support a single motion.
        # They do not imply that a different material needs those seasonings.
        for place in unique(e.place for e in node.examples)
            sources = [e.evidence.motion_source for e in node.examples if e.place == place]
            visible = observed.places === nothing ? nothing : place in observed.places
            target = craft_transfer_key(observed.actor, operation, trial_food, place)
            balances = get(state, "craft_transfer_balances", nothing)
            balance = balances === nothing ? nothing : get(balances, target, nothing)
            push!(node.hypotheses, (;operation, food=trial_food, place, visible, sources,
                                    items=nothing, output=nothing, feasible=nothing,
                                    change_H=balance === nothing ? nothing : balance["H"]))
        end
    end
    nodes
end
