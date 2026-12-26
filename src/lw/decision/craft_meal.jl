# A contact is one action even if the material has several remembered uses.
# Compare the best projected use per source and charge access once.
function craft_offer_pickup!(offers, memory, loop, sight, offer)
    ref = sight["ref"]
    seconds = acquisition_time_forecast(memory, "pickup", ref,
                                        mb_travel_seconds(sight["distance"]))["center_seconds"]
    access = acquisition_value(memory, "pickup", ref, seconds, 0., 0.; yield_units=0.)
    method = acquisition_key("pickup", ref)
    pickup = merge(offer, D("method"=>method, "action"=>"pickup", "question"=>"acquired_food",
        "priority"=>offer["priority"] + access.score, "food_ref"=>ref, "pickup_seconds"=>seconds,
        "access"=>access, "ready_on_pickup"=>!haskey(offer,"craft_target")))
    previous = get(offers, method, nothing)
    if previous === nothing || method_score_parts(loop, pickup).score > method_score_parts(loop, previous).score
        offers[method] = pickup
    end
end

"""
    craft_meal_candidates(memory, loop, observed, visible, gut, body)

Local zero- or one-step supply for a remembered meal. The caller passes no
desired product, world inventory, site stock or recipe table. This experiment
covers direct eating or a bare motion with one ingredient. A meal is evaluated
separately by the ordinary food_desire_plan! at the time it becomes available.
"""
function craft_meal_candidates(memory, loop, observed, visible, gut, body)
    observed.actor == memory["actor"] || throw(ArgumentError("craft meal observer mismatch"))
    choices = Any[D("method"=>"meal:defer", "action"=>"defer",
                    "question"=>"obtain_meal", "priority"=>0.)]
    state = get(memory, "processing_mb", nothing)
    can_ingest(gut) && food_meal_requested(gut, body, body_demand(body)>0) || return choices

    # Recall the sight itself as a possible meal, even without any knowledge
    # of processing. Unknown appearances get no world-supplied taste prior.
    reachable = filter(food_area_in_reach, visible)
    outputs = String[s["appearance"] for s in reachable]
    state === nothing || append!(outputs, (r["output"] for r in values(state["relations"])))
    sort!(unique!(outputs))
    plans = craft_requirements(memory, outputs, observed)
    energy = body_energy(body)
    offers = Dict{String,Any}()
    for known in plans.knowledge
        known.tasted && known.edibility !== nothing && known.edibility.usable > 0 || continue
        value = food_experienced_product_value(memory, known.output, gut, energy)
        value === nothing && continue
        benefit = value.benefit * (known.edibility.usable / known.edibility.samples)
        for sight in reachable
            sight["appearance"] == known.output || continue
            direct = D("expected_output"=>known.output, "expected_liking"=>value.expected_liking,
                       "benefit"=>benefit, "priority"=>benefit)
            craft_offer_pickup!(offers, memory, loop, sight, direct)
        end
        for route in plans.candidates
            route.output == known.output && route.operation !== nothing && isempty(route.items) || continue
            isempty(route.unknown) && all(m -> m.kind == :food, route.missing) || continue
            key = processing_relation_key(route.food, route.place, route.output)
            offer = observed_processing_offer(key, state["relations"][key], nothing, benefit)
            offer["craft_target"] = craft_transfer_key(observed.actor, route.operation, route.food, route.place)
            offer["expected_liking"] = value.expected_liking
            if route.feasible
                offers[offer["method"]] = offer
                continue
            end
            for sight in reachable
                sight["appearance"] == route.food || continue
                craft_offer_pickup!(offers, memory, loop, sight, offer)
            end
        end
    end
    append!(choices, (offers[k] for k in sort!(collect(keys(offers)))))
end
