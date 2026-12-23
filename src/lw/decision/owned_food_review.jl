# Coarse owner-local review, not a fixed meal/order or an idle wake-up rule.
# 64 simulated seconds matches the existing food observation cadence; 16 records
# bound diagnostics. Choices always request a fresh forecast. Provisional cost
# controls, not biological measurements, and no extra RNG/learning is performed.
# Known loss is normalized to one remembered meal; gain 1 is a provisional
# conversion to the existing decision-utility scale, not another learned penalty.
const OWNED_FOOD_REVIEW_RULE=(review_us=64_000_000,history_limit=16,loss_gain=1.0)
function owned_food_review!(map,foods,actor,gut,body,at_home,stores,facilities,position,now;
        processing=true,items=nothing,force=false)
    get(map,"owned_food_outlook_enabled",false) && foods!==nothing || return nothing
    held=foods.inventory[actor]
    # Only owned accessible supplies. Private stores outside home are not read
    # into the forecast; an old forecast stays explicitly stamped, not a new sight.
    stock=at_home ? Tuple(stores) : ()
    available=Tuple(processing && (k in held || at_home && get(stores,k,0)>0) &&
        food_facility_for(facilities,position,k)!==nothing for k in RDLBody.FOOD_KIND_IDS)
    signature=(Tuple(held),stock,at_home,processing,available)
    state=get!(() -> D("forecast"=>nothing,"signature"=>nothing,"next_us"=>0,"records"=>Any[]),map,"owned_food_outlook")
    changed=state["signature"]!=signature
    if !force && !changed && now<state["next_us"]
        return state["forecast"]
    end
    forecast=owned_food_outlook(map,foods,actor,gut,body,at_home,stores,facilities,position,now;processing,items)
    state["forecast"]=forecast;state["signature"]=signature
    state["next_us"]=now+OWNED_FOOD_REVIEW_RULE.review_us
    if changed
        push!(state["records"],D("us"=>now,"reason"=>"owned_food_or_access_changed","forecast"=>deepcopy(forecast)))
        length(state["records"])>OWNED_FOOD_REVIEW_RULE.history_limit && popfirst!(state["records"])
    end
    forecast
end
