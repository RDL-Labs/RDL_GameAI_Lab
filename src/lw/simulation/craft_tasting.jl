"""
    craft_taste_product!(memory, trial_id, now, world, foods, items, gut)

Local, one-portion follow-up to a witnessed transfer or repeated recipe. The caller chooses
whether to try it. This fixture has typed holdings, digestion and portable
items, but no separate trip cargo. Normal LW schedules its own meals.
"""
function craft_taste_product!(memory, trial_id, now, world, foods, items, gut)
    actor = memory["actor"]
    state = get(memory, "processing_mb", nothing)
    state === nothing && return :unobserved
    slot = findlast(row -> get(row, "event", nothing) in ("craft_transfer", "self_trial") &&
                    row["trial"]["id"] == trial_id,
                    state["records"])
    slot === nothing && return :unobserved
    record = state["records"][slot]
    trial = record["trial"]
    trial["status"] == "achieved" || return :unobserved
    if record["event"] == "craft_transfer"
        trial["key"].actor == actor || throw(ArgumentError("craft meal owner mismatch"))
        trial["evidence"].changed === true || return :unobserved
        appearance = trial["evidence"].appearance
    else
        target = get(trial["plan"], "craft_target", nothing)
        target === nothing && return :unobserved
        target.actor == actor || throw(ArgumentError("craft meal owner mismatch"))
        appearance = trial["evidence"]["output"]
        trial["evidence"]["status"] == "processed" && appearance == trial["goal"] || return :unobserved
    end
    # A replayed eat receipt also says "ate". Guard the entire meal before
    # touching digestion, experience, inventory or the shell byproduct.
    op = "taste:$trial_id"
    (haskey(record, "meal") || haskey(world.receipts, actor * "|" * op)) && return :already_eaten
    now > record["us"] && now >= world.seconds * 1e6 || throw(ArgumentError("craft meal time"))

    # World check for this batch only. Never substitute a different serving,
    # or reveal an expiry date / recipe / edibility flag to the learner.
    hand = foods.inventory[actor]
    world.inventory[actor] == length(hand) || error("craft meal custody mismatch")
    index = findfirst(eachindex(hand)) do i
        RDLBody.FOOD_APPEARANCE[hand[i]] == appearance && food_prepared_us(foods, actor, i) == record["us"]
    end
    index === nothing && return :unavailable
    kind = Int(hand[index])
    RDLBody.food_edible(kind) || return :unavailable
    quality = food_quality(foods, actor, index)
    prepared_us = food_prepared_us(foods, actor, index)
    premeal = world.bodies[actor]
    premeal isa RDLBody.HumanBody && gut.macro_body !== nothing && premeal.nutrients === gut.macro_body.body ||
        throw(ArgumentError("craft meal digestion mismatch"))
    can_ingest(gut) || return :cannot_ingest
    RDLBody.step(premeal, "eat", 0)[2] == "ate" || return :cannot_ingest
    kind == RDLBody.COOKED_SHELLFISH && items === nothing && throw(ArgumentError("missing shell ledger"))

    # Same ownership and digestion sequence as lw_day. The body's experienced
    # taste, including freshness, is written exactly once by food_fresh_ingest!.
    world.seconds = now / 1e6
    receipt = communicate!(world, actor, op, "eat")
    receipt["status"] == "ate" || error("craft meal did not execute")
    world.bodies[actor] = premeal
    liking = food_fresh_ingest!(memory, gut, kind, quality, body_energy(premeal), now; prepared_us)
    food_remove!(foods, actor, index)
    food_record_meal!(foods, actor, kind, liking, now; quality)
    kind == RDLBody.COOKED_SHELLFISH && item_meal_shell!(items, (;), world, foods, actor, op, now)
    world.bodies[actor] = digest!(gut, premeal, 1.; action="eat")
    world.seconds += 1.

    # Link the observed result back to the attempt, without counting the meal
    # as a second processing success or overwriting the unknown prediction.
    condition = food_condition_appearance_result!(memory, appearance, true, now; evidence="self_ingestion")
    condition["trial_id"] = trial_id
    record["meal"] = (us=now, taste_key=food_taste_key(kind, quality))
    :ate
end
