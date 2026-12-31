# Sensory approximation, opt-in scene.store_odor (default false).
# No kind, count, owner, or expiry timestamp crosses the smell boundary.
# Stores at the same location share one source. Wind/occlusion are not modelled.
const STORE_ODOR_RULE=(distance_scale=4.,threshold=.02,inspection_reach=1.25,
    review_us=64_000_000,inspection_us=300_000_000,inspection_cost=.05,history_limit=64)
function store_odor_signal(foods,position,home;house_stores=())
    foods===nothing && return 0.
    spoiled=RDLBody.SPOILED_FOOD
    amount=foods.shared[spoiled]
    strength=0.
    function signal(n,origin)
        distance=hypot(position[1]-origin[1],position[2]-origin[2])
        (n/(1+n))/(1+(distance/STORE_ODOR_RULE.distance_scale)^2)
    end
    for (owner,counts) in pairs(foods.personal)
        counts[spoiled]>0 || continue
        if !isempty(house_stores) && haskey(house_stores,owner)
            strength+=signal(counts[spoiled],house_stores[owner].rest_position)
        else
            amount+=counts[spoiled]
        end
    end
    amount>0 && (strength+=signal(amount,home))
    strength=min(1.,strength)
    strength>=STORE_ODOR_RULE.threshold ? strength : 0.
end
function store_odor_observe!(map,strength,now)
    state=get!(() -> D("strength"=>0.,"next_us"=>0,"checks"=>0,"records"=>Any[]),map,"store_odor")
    state["strength"]=strength;state["us"]=now
    state
end
function store_odor_plan!(map,actor,position,home,now)
    state=get(map,"store_odor",nothing);state===nothing && return nothing
    state["strength"]>0 && now>=state["next_us"] || return nothing
    hypot(position[1]-home[1],position[2]-home[2])<=STORE_ODOR_RULE.inspection_reach || return nothing
    state["next_us"]=now+STORE_ODOR_RULE.review_us
    loop=get!(() -> BasicLoop("$actor:store-odor";probabilistic=true,seed=0),state,"loop")
    source="store-odor:$actor:$now"
    field=relational_transition(0.,state["strength"];cost=STORE_ODOR_RULE.inspection_cost)
    choice=choose_method!(loop,[D("method"=>"inspect_store","action"=>"scan","direction"=>0,"question"=>"check_store_odor","priority"=>field.expected),
        D("method"=>"continue","action"=>"continue","question"=>"check_store_odor","priority"=>0.)],source)
    # Selection is not successful inspection or evidence of spoiled fish.
    resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
    choice["method"]=="inspect_store" ? choice : nothing
end
function store_odor_inspect!(map,foods,actor,now,day_us;shared_stores=false)
    food_condition_observe!(map,foods.inventory[actor],shared_stores ? foods.shared : foods.personal[actor],true,now,day_us;foods,actor,shared_stores,force=true)
    state=map["store_odor"];state["checks"]+=1
    state["next_us"]=now+STORE_ODOR_RULE.inspection_us
    push!(state["records"],D("us"=>now,"event"=>"store_checked","strength"=>state["strength"]))
    length(state["records"])>STORE_ODOR_RULE.history_limit && popfirst!(state["records"])
end
