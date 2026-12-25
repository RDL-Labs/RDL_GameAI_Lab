# One more portion vs returning with this load. No world deadlines, remote
# stocks or assumed buyers. Acquisition success and storage failure stay separate.
# Cold start: use a complete preceding day of personal meals if still in
# digestion memory. No meals in a missing/truncated window is not evidence.
function harvest_prior_meals(gut,now,day_us)
    (gut===nothing || now<day_us || isempty(gut.records)) && return nothing
    dawn=now-mod(now,day_us)
    gut.eaten>length(gut.records) && first(gut.records).time>=dawn-day_us && return nothing
    previous=count(meal->dawn-day_us<=meal.time<dawn,gut.records)
    previous>0 ? previous : nothing
end

function harvest_intake_pickup!(map,actor,seed,now;gut=nothing,day_us=nothing)
    state=get!(map,"harvest_intake") do
        D("rng"=>BasicLoop("$actor:harvest-intake";seed).rng,"decisions"=>Any[],
          "prior_meals"=>day_us===nothing ? nothing : harvest_prior_meals(gut,now,day_us),
          "correction"=>0.,"reviews"=>Any[],"returning"=>false,"compared"=>Set{Int}())
    end
    state["pickup_us"]=now
    state["returning"]=false
    empty!(state["compared"])
    state
end

# The parent may price a possible extra portion before committing to a site.
# An unknown search result is not another unit of the previous food.
function harvest_next_kind(map,targets,selected=acquisition_choice(map))
    selected===nothing && return nothing
    selected["technique"]=="fishing" && return RDLBody.FISH_FOOD
    selected["technique"]=="pickup" || return nothing
    ref=selected["ref"]
    sighting=isempty(targets) ? selected_food_sighting(map,selected) : first(targets)
    sighting===nothing && return nothing
    get(sighting,"ref",ref)==ref || return nothing
    appearance=get(sighting,"appearance",nothing)
    # The island's visible berry cluster is collected as ordinary fruit.
    if isdefined(@__MODULE__,:ISLAND_BERRY_PICKUP) && appearance==ISLAND_BERRY_PICKUP.appearance
        return RDLBody.FRUIT_FOOD
    end
    findfirst(==(appearance),RDLBody.FOOD_APPEARANCE)
end

function harvest_cargo(map,held,now,day_us)
    observations=get(get(map,"food_conditions",D()),"views",D())
    stock=zeros(Float64,length(RDLBody.FOOD_KIND_IDS))
    for k in eachindex(stock)
        k==RDLBody.SPOILED_FOOD && continue
        remembered=get(observations,"stored:$k",nothing)
        remembered===nothing && continue
        age=max(0,fld(now,day_us)-remembered["day"])
        stock[k]=remembered["fresh"]*food_storage_survival(map,k,age)
    end
    for k in held
        k==RDLBody.SPOILED_FOOD || (stock[k]+=1)
    end
    stock
end

# Allocate a single budget across competing foods. A portion can be eaten
# at most once. Cooking and eating share the available work time.
function harvest_meal_plan(stock,budget,seconds,preferences,work,risk,units)
    used=zeros(length(stock))
    available=findall(k->stock[k]>0 && work[k]<=seconds,eachindex(stock))
    while budget>0 && !isempty(available)
        shares=relational_score_distribution([preferences[k]+log(stock[k]-used[k]) for k in available])
        requested=[min(stock[k]-used[k],budget*p,floor(seconds/work[k])) for (k,p) in zip(available,shares)]
        duration=sum(q*work[k] for (k,q) in zip(available,requested))
        duration>0 || break
        scale=min(1.,seconds/duration)
        for (k,q) in zip(available,requested)
            used[k]+=q*scale
        end
        scale<1 && break
        seconds-=duration
        budget-=sum(requested)
        # Continue only to redistribute shares left by exhausted ingredients.
        before=length(available)
        filter!(k->stock[k]>used[k] && work[k]<=seconds,available)
        length(available)<before || break
    end
    waste=max.(0.,stock.-used).*risk
    D("eaten"=>sum(used),"by_kind"=>used,"waste"=>sum(waste),"loss"=>sum(waste.*units))
end

function harvest_intake_forecast(map,body,gut,held,kind,now,day_us,back,extra;processing=true)
    state=map["harvest_intake"]
    stock=harvest_cargo(map,held,now,day_us)
    more=copy(stock);more[kind]+=1
    resources=get(get(map,"parent_mb",D()),"resources",D())
    rate=get(resources,"metabolic_rate",nothing)
    expiry=food_expiry_forecast(map,body,gut;now,day_us,fallback_rate=rate)
    risk=expiry["risk"]
    preferences=zeros(length(stock));work=fill(Inf,length(stock));units=ones(length(stock))
    for k in eachindex(more)
        more[k]>0 || continue
        # A raw ingredient requiring preparation competes as its edible product.
        output=RDLBody.food_edible(k) ? k : processing ? RDLBody.FOOD_PROCESS_OUTPUT[k] : 0
        output==0 && continue
        work[k]=1. + (output==k ? 0 : RDLBody.FOOD_PROCESS_TICKS[k])
        preferences[k]=food_expected_taste(map,output,gut,body_energy(body))+
            food_nutrient_trade_evidence(map,gut,output).utility+risk[k]
        evidence=owned_food_loss_evidence(map,gut,k)
        # Without a tasting, a lost portion is still one missing opportunity.
        units[k]=something(evidence["units"],FOOD_UNKNOWN_LOSS_UNITS)
    end
    fraction=expiry["remaining_seconds"]*1e6/day_us
    prior=get(state,"prior_meals",nothing)
    # Two estimates in portions: nutritional gap and actual eating pace.
    # Keep the initial prior fixed. Later days update only the residual.
    capacity=prior===nothing ? expiry["capacity"] :
        (expiry["capacity"]+prior*fraction)/2
    correction=state["correction"]*fraction
    function projection(counts,delay)
        remaining=max(0.,expiry["remaining_seconds"]-delay)
        budget=max(0.,capacity+correction)*remaining/expiry["remaining_seconds"]
        harvest_meal_plan(counts,budget,remaining,preferences,work,risk,units)
    end
    home=projection(stock,back);more_food=projection(more,back+extra)
    # A delayed return can also cost a portion already held. Count each
    # lost opportunity once. Only remembered value/effort scales its weight.
    waste=max(0.,more_food["waste"]-home["waste"])
    loss=max(0.,more_food["loss"]-home["loss"])
    useful=max(0.,1-waste)
    D("kind"=>kind,"stock"=>stock,"risk"=>risk[kind],"capacity"=>capacity,
      "physical_capacity"=>expiry["capacity"],"prior_meals"=>prior,
      "correction"=>correction,"return_seconds"=>back,"additional_seconds"=>extra,
      "home"=>home,"continue"=>more_food,"extra_waste"=>waste,"extra_loss"=>loss,
      "useful"=>useful)
end

# One frozen forecast per day. Later choices cannot move the baseline.
# Learn actual meal volume, including competing foods, never infer that
# acquiring a food failed because another was eaten. No hidden expiry signal.
function harvest_intake_expect!(state,intake,gut,now)
    (gut===nothing || haskey(state,"pending")) && return
    state["pending"]=D("us"=>now,"eaten"=>gut.eaten,"available"=>sum(intake["stock"]),
        "expected"=>max(0.,intake["capacity"]+intake["correction"]))
end
function harvest_intake_unloaded!(map)
    state=get(map,"harvest_intake",nothing)
    state===nothing && return
    state["returning"]=false
    pop!(state,"pickup_us",nothing)
    nothing
end
function harvest_intake_close!(map,gut,now)
    state=get(map,"harvest_intake",nothing)
    state===nothing && return
    trial=pop!(state,"pending",nothing)
    (trial===nothing || gut===nothing) && return
    observed=gut.eaten-trial["eaten"]
    # If the initial supply was exhausted, it only bounds appetite from
    # below. An unmet need is not evidence that fewer meals were wanted.
    residual=observed-min(trial["expected"],max(observed,trial["available"]))
    state["correction"]+=HARVEST_INTAKE_RULES.learning_rate*residual
    push!(state["reviews"],D("us"=>now,"from_us"=>trial["us"],"expected"=>trial["expected"],
        "available"=>trial["available"],"observed"=>observed,"residual"=>residual,"correction"=>state["correction"]))
    length(state["reviews"])>HARVEST_INTAKE_RULES.history_limit && popfirst!(state["reviews"])
end

# The optional daily parent already compares both choices. Contribute the
# expected loss relative to useful yield there, without a second lottery.
function harvest_daily_intake!(map,context,now,day_us,back,extra)
    context===nothing && return nothing
    state=get(map,"harvest_intake",nothing)
    (state===nothing || !haskey(state,"pickup_us") || isempty(context.held)) && return nothing
    kind=harvest_next_kind(map,context.targets,get(context,:estimate,acquisition_choice(map)))
    kind===nothing && return nothing
    intake=harvest_intake_forecast(map,context.body,context.gut,context.held,kind,now,day_us,
        back,extra;processing=context.processing)
    harvest_intake_expect!(state,intake,context.gut,now)
    intake["continue_penalty"]=log1p(intake["extra_loss"]/max(eps(),intake["useful"]))
    intake
end

# A new food type changes the comparison. Moving past more sites of the
# same type does not repeatedly draw until a return wins.
function harvest_intake_request!(map,held,targets,body,gut,home,now,day_us;processing=true,
        estimate=acquisition_choice(map))
    state=get(map,"harvest_intake",nothing)
    state===nothing && return false
    if isempty(held)
        harvest_intake_unloaded!(map)
        return false
    end
    state["returning"] && return true
    haskey(state,"pickup_us") || return false
    kind=harvest_next_kind(map,targets,estimate)
    (kind===nothing || kind in state["compared"]) && return false
    push!(state["compared"],kind)
    choice=estimate
    back=home===nothing ? HARVEST_INTAKE_RULES.unknown_return_seconds : mb_travel_seconds(home["distance"])
    extra=get(choice,"acquire_seconds",choice["seconds"])
    intake=harvest_intake_forecast(map,body,gut,held,kind,now,day_us,back,extra;processing)
    harvest_intake_expect!(state,intake,gut,now)
    # Relative support from expected usable vs lost portions. The child's
    # site ranking is not added to these scores a second time.
    scores=log.(max.(eps(),[intake["useful"],intake["extra_loss"]]))
    probability=relational_score_distribution(scores)[2]
    draw=rand(state["rng"])
    state["returning"]=draw<probability
    push!(state["decisions"],D("us"=>now,"pickup_us"=>state["pickup_us"],"ref"=>choice["ref"],
        "intake"=>intake,"return_probability"=>probability,"draw"=>draw,
        "choice"=>state["returning"] ? "return_home" : "continue_food"))
    length(state["decisions"])>HARVEST_INTAKE_RULES.history_limit && popfirst!(state["decisions"])
    state["returning"]
end
