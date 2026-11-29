# Recall starts in owner memory. Registry lookup decodes an appearance, not a
# catalog of desires or another actor's inventory.
function trade_request_recall(map)
    map===nothing && return Int[]
    recalled=Int[]
    for group in ("food_taste_experiences","observed_food_eating"), (key,record) in get(map,group,D())
        get(record,"samples",0)>0 || continue
        kind=findfirst(==(first(split(key,":quality:"))),RDLBody.FOOD_APPEARANCE)
        kind===nothing || push!(recalled,kind)
    end
    sort!(unique!(recalled))
end

# Owner-local recipe knowledge and reachable facilities, shared with food desire.
# Output taste must have been experienced/observed; the recipe itself is existing
# initial knowledge, not a recipe learned by this request adapter.
function trade_request_processing(map,body,gut,kitchen,input,output;items=nothing)
    kitchen===nothing && return nothing
    recalled=trade_request_recall(map)
    input in recalled && output in recalled && input!=output || return nothing
    step(body,"process_food",length(kitchen.foods.inventory[kitchen.actor]))[2]=="worked" || return nothing
    salted=output==RDLBody.SALTED_FISH
    salt_id=salted ? owned_cooking_salt(items,map,kitchen.actor,true) : nothing
    salted && salt_id===nothing && return nothing
    forecast=food_use_forecast(map,kitchen.foods,kitchen.actor,input,true,gut,body_energy(body),kitchen.facilities,kitchen.position;
        processing=kitchen.processing,salted)
    forecast===nothing && return nothing
    forecast.output==output || return nothing
    D("input"=>input,"output"=>output,"cost"=>forecast.cost,"quality"=>forecast.quality,
        "ticks"=>RDLBody.FOOD_PROCESS_TICKS[input]+2,"salt_id"=>salt_id)
end
function trade_request_processing_inputs(map,body,gut,kitchen,output;items=nothing)
    inputs=Dict{Int,Any}()
    for input in trade_request_recall(map)
        forecast=trade_request_processing(map,body,gut,kitchen,input,output;items)
        # Publish the claimed transformation, not private salt/item references.
        forecast===nothing || (inputs[input]=D("input"=>input,"output"=>output))
    end
    inputs
end
function trade_request_desire(body,gut,stock;map=nothing,kitchen=nothing,relation=nothing)
    stock===nothing && return nothing
    meal_goal_enabled(map) && return meal_goal_trade_desire(map,body,gut,stock;kitchen,relation)
    security=map===nothing ? food_security(relation) : get(map,"food_security",food_security(relation))
    valuation=trade_valuation_context(body,gut,security,D(),nothing)
    weights=food_trade_weights(body,gut;map,kitchen)
    evaluation_model=D("mode"=>"compound","weights"=>weights,"valuation"=>valuation)
    candidates=Any[]
    for kind in trade_request_recall(map)
        weight=weights[kind]
        weight>0 || continue
        after=copy(stock);after[kind]+=1
        gradient=trade_compound_gradient(stock,after,weight*(log1p(after[kind])-log1p(stock[kind])),valuation)
        gradient["total"]>0 && push!(candidates,(kind=kind,gradient=gradient,evaluation_model=evaluation_model))
    end
    isempty(candidates) ? nothing : candidates[argmax([c.gradient["total"] for c in candidates])]
end

# Compare achievable meal improvement, not an isolated item's attractiveness.
# Existing initial recipe knowledge; no partner inventory query or forced trade.
function meal_goal_trade_desire(map,body,gut,stock;kitchen=nothing,relation=nothing)
    recalled=trade_request_recall(map)
    # Freeze only the numeric, owner-known meal possibilities. Keeping kind and
    # preparation order preserves the existing strict-improvement tie choice.
    meal_values=zeros(Float64,length(RDLBody.FOOD_KIND_IDS))
    meal_outputs=zeros(Int,length(RDLBody.FOOD_KIND_IDS))
    for kind in recalled, prepared in (false,true)
        forecast=food_use_forecast(map,kitchen===nothing ? nothing : kitchen.foods,kitchen===nothing ? nothing : kitchen.actor,
            kind,prepared,gut,body_energy(body),kitchen===nothing ? () : kitchen.facilities,kitchen===nothing ? (0.,0.) : kitchen.position;
            processing=kitchen!==nothing && kitchen.processing)
        forecast===nothing && continue
        forecast.output in recalled || continue
        value=meal_goal_value(map,forecast.output,forecast.quality,gut,body_energy(body);cost=forecast.cost,
            delay_seconds=prepared ? RDLBody.FOOD_PROCESS_TICKS[kind] : 0.)
        if value.expected>meal_values[kind]
            meal_values[kind]=value.expected;meal_outputs[kind]=forecast.output
        end
    end
    function best_meal(counts)
        best=0.;chosen=nothing
        for kind in recalled
            counts[kind]>0 || continue
            if meal_values[kind]>best;best=meal_values[kind];chosen=meal_outputs[kind];end
        end
        (value=best,output=chosen)
    end
    available=copy(stock)
    held=zeros(Int,length(RDLBody.FOOD_KIND_IDS))
    if kitchen!==nothing
        for kind in kitchen.foods.inventory[kitchen.actor];available[kind]+=1;held[kind]+=1;end
    end
    baseline=best_meal(available);candidates=Any[]
    stock_model=get(get(map,"food_security",D()),"stock_outlook",nothing)
    evaluation_model=D("mode"=>"meal_stock","meal_values"=>meal_values,"meal_outputs"=>meal_outputs,
        "held"=>held,"stock_model"=>stock_model)
    stock_baseline=stock_model===nothing ? 0. : trade_stock_value(available,stock_model).value
    for kind in recalled
        after=copy(available);after[kind]+=1
        forecast=best_meal(after);gain=forecast.value-baseline.value
        stock_gain=stock_model===nothing ? 0. : trade_stock_value(after,stock_model).value-stock_baseline
        gain+=stock_gain
        gain>0 || continue
        push!(candidates,(kind=kind,gradient=D("total"=>gain,"material"=>gain,"stock_future"=>stock_gain,"meal_before"=>baseline.value,"meal_after"=>forecast.value,"meal_output"=>forecast.output),
            evaluation_model=evaluation_model))
    end
    isempty(candidates) ? nothing : candidates[argmax([c.gradient["total"] for c in candidates])]
end
