# Shared owner-local meal valuation, opt-in scene.meal_goal (default false).
# Procurement still uses existing requests/negotiation, not hidden peer stock.
const MEAL_GOAL_RULE=(history_limit=64,)
meal_goal_enabled(map)=map!==nothing && get(map,"meal_goal_enabled",false)
function meal_goal_value(map,kind,quality,gut,energy;cost=0.,probability=1.,delay_seconds=0.)
    taste=food_expected_taste(map,kind,gut,energy;quality)
    pressure=5food_eating_demand(gut,energy)
    nutrition=food_nutrient_trade_evidence(map,gut,kind).utility
    clock=get(map,"food_clock",(now=0,day_us=17_280_000_000))
    crossings=floor(Int,(mod(clock.now,clock.day_us)+delay_seconds*1e6)/clock.day_us)
    survival=food_storage_survival(map,kind,crossings)
    fulfillment=max(0.,pressure+food_taste_value(taste,energy,gut)+nutrition)
    field=relational_transition(0.,fulfillment;cost,probability=probability*survival)
    (expected=field.expected,fulfillment,pressure,nutrition,taste,survival,cost)
end
function meal_goal_record!(map,row)
    state=get!(() -> D("records"=>Any[],"pending"=>nothing,"H"=>0.),map,"meal_goal")
    push!(state["records"],row)
    length(state["records"])>MEAL_GOAL_RULE.history_limit && popfirst!(state["records"])
    state
end
function meal_goal_begin!(map,intent,now)
    meal_goal_enabled(map) && haskey(intent,"meal_forecast") || return
    state=get!(() -> D("records"=>Any[],"pending"=>nothing,"H"=>0.),map,"meal_goal")
    state["pending"]===nothing || return
    state["pending"]=D("start_us"=>now,"forecast"=>deepcopy(intent["meal_forecast"]),"method"=>intent["method"],"kind"=>intent["food_kind"])
end
function meal_goal_finish!(map,status,liking,now)
    meal_goal_enabled(map) || return
    state=get(map,"meal_goal",nothing);state===nothing && return
    pending=state["pending"];pending===nothing && return
    if status=="ate"
        f=pending["forecast"]
        # The recorded sensory liking is observed; pressure/fit are frozen
        # subjective estimates, not a claim that absorption already completed.
        actual=max(0.,f.pressure+f.nutrition+liking*f.taste_scale)
        residual=max(0.,f.fulfillment-actual)
        state["H"]=residual
        meal_goal_record!(map,D("us"=>now,"event"=>"meal","expected"=>f.fulfillment,"actual"=>actual,"H"=>residual,"method"=>pending["method"]))
    else
        # Loss of availability is not proof of spoilage. Close without
        # fabricating a failed meal or storage experience.
        meal_goal_record!(map,D("us"=>now,"event"=>"interrupted","reason"=>status,"method"=>pending["method"]))
    end
    state["pending"]=nothing
end
