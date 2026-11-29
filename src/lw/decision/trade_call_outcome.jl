# Numeric owner-local valuation captured when a call starts. No current body,
# taste, peer stock, or negotiation valuation is consulted at settlement.
function trade_call_evaluation_model(state,model,stock;object_weights=nothing)
    model===nothing && return nothing # old pending calls have no frozen scale
    frozen=deepcopy(model)
    frozen["stock"]=stock===nothing ? nothing : copy(stock)
    frozen["object_weights"]=copy(object_weights===nothing ? get(model,"weights",get(model,"meal_values",Float64[])) : object_weights)
    frozen["item_state"]=deepcopy(D("metric"=>state["metric"],"exchange_relations"=>get(state,"exchange_relations",Any[])))
    frozen
end

function trade_call_actual(model,result)
    (model===nothing || result===nothing || get(result,"status",nothing)!="exchanged") && return nothing
    initial=get(result,"own_before",nothing);final=get(result,"own_after",nothing)
    (initial===nothing || final===nothing) && return nothing
    before=get(initial,"food",nothing);after=get(final,"food",nothing)
    (before===nothing || after===nothing || length(before)!=length(RDLBody.FOOD_KIND_IDS) || length(after)!=length(before)) && return nothing
    all(x->x isa Real && isfinite(x) && x>=0,Iterators.flatten((before,after))) || return nothing
    own_before=get(initial,"items",nothing);own_after=get(final,"items",nothing)
    (own_before===nothing || own_after===nothing) && return nothing
    # Newly received objects are now observed possessions. Apply the frozen
    # recognition/value rule to their appearance, never their private kind ID.
    observed=D("own"=>D("held"=>vcat(own_before["held"],own_after["held"]),
        "stored"=>vcat(own_before["stored"],own_after["stored"])),"visible"=>Any[])
    object_values=item_subjective_values(model["item_state"],observed;stock=model["stock"],weights=model["object_weights"])
    use_model=get(model,"use_model",nothing)
    if use_model!==nothing
        for ref in use_model["salt_refs"];object_values[ref]=0.;end
    end
    if model["mode"]=="compound"
        plan=D("values"=>object_values,"weights"=>model["weights"],"valuation"=>model["valuation"])
        use_model===nothing || (plan["use_model"]=use_model)
        return item_social_actual(plan,result)
    elseif model["mode"]=="meal_stock"
        # Held food is fixed at call-time because the exchange receipt describes
        # the personal store. Unrelated eating/processing is not exchange income.
        meal_value(counts)=maximum((model["meal_values"][k] for k in eachindex(counts) if counts[k]>0);init=0.)
        available_before=before.+model["held"];available_after=after.+model["held"]
        actual=meal_value(available_after)-meal_value(available_before)
        stock_model=model["stock_model"]
        stock_model===nothing || (actual+=trade_stock_value(available_after,stock_model).value-trade_stock_value(available_before,stock_model).value)
        zero_weights=zeros(length(before))
        actual+=item_social_utility(own_after,nothing,object_values,zero_weights)-item_social_utility(own_before,nothing,object_values,zero_weights)
        return actual
    end
    nothing
end
