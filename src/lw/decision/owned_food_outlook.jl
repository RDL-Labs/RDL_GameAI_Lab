# Pure owner-local outlook for already acquired ingredients. This is independent
# of a present request to eat: holding, preparation and a conditional offer can
# still be considered. Initial recipe knowledge is shared with food_use_forecast;
# neither exact expiry ledgers nor another person's stock enters this forecast.
# Capacity is an optimistic shared meal budget, not a committed eating plan.
# Missing equipment here does not establish that later use elsewhere is impossible.
# Shared with the harvest projection. One untried portion provisionally costs
# one missed meal. Never write that estimate into observed nutrition or effort.
const FOOD_UNKNOWN_LOSS_UNITS=1.

function owned_food_loss_allocation(counts,capacity,risks,loss_units)
    remaining_capacity=max(0.,Float64(capacity))
    expected_used=zeros(Float64,length(counts));expected_unused=Float64.(counts)
    expected_waste=zeros(Float64,length(counts));known_loss=0.;unknown_waste=0.
    for kind in sortperm(risks;rev=true)
        edible_or_processable=RDLBody.food_edible(kind) || RDLBody.FOOD_PROCESS_OUTPUT[kind]!=0
        if edible_or_processable
            expected_used[kind]=min(max(0.,counts[kind]),remaining_capacity)
            remaining_capacity-=expected_used[kind]
        end
        expected_unused[kind]=max(0.,counts[kind]-expected_used[kind])
        expected_waste[kind]=risks[kind]*expected_unused[kind]
        if loss_units[kind]===nothing
            unknown_waste+=expected_waste[kind]
        else
            known_loss+=expected_waste[kind]*loss_units[kind]
        end
    end
    D("expected_used_by_kind"=>expected_used,"expected_unused_by_kind"=>expected_unused,
      "expected_waste_by_kind"=>expected_waste,"expected_waste"=>sum(expected_waste),
      "known_expected_loss"=>known_loss,"unknown_expected_waste"=>unknown_waste,
      "expected_loss"=>unknown_waste>0 ? nothing : known_loss)
end

function owned_food_loss_evidence(map,gut,kind)
    # Recall a tasted preparation and the corresponding way of obtaining it.
    # Loss is meal-equivalent value,
    # never another body debit or a penalty on successful acquisition.
    forecast=food_storage_loss_forecast(map,kind)
    if forecast!==nothing
        source=kind in (RDLBody.RAW_SHELLFISH,RDLBody.COOKED_SHELLFISH) ?
            "remembered_shellfish_use_and_acquisition" : "remembered_fish_use_and_acquisition"
        return D("known"=>true,"energy"=>forecast["energy"],"effort"=>forecast["effort"],
            "effort_known"=>forecast["effort_known"],"source"=>source,
            "units"=>(forecast["energy"]+forecast["effort"])/RDLBody.MEAL_ENERGY)
    end
    remembered=food_nutrient_trade_evidence(map,gut,kind)
    remembered.samples>0 || return D("known"=>false,"energy"=>nothing,"effort"=>nothing,
        "effort_known"=>false,"source"=>"unknown","units"=>nothing)
    energy=sum(remembered.composition)*RDLBody.MEAL_ENERGY
    D("known"=>true,"energy"=>energy,"effort"=>nothing,"effort_known"=>false,
      "source"=>"remembered_composition","units"=>energy/RDLBody.MEAL_ENERGY)
end

function owned_food_recipe_options(map,foods,actor,gut,energy,kind,quality,held,facilities,position,
                                   remaining_seconds,day_us,now,salt_id;processing=true)
    options=Any[]
    modes=RDLBody.food_edible(kind) ? [:use] : Symbol[]
    RDLBody.FOOD_PROCESS_OUTPUT[kind]!=0 && push!(modes,:prepare)
    kind==RDLBody.FISH_FOOD && salt_id!==nothing && push!(modes,:salted)
    for mode in modes
        prepared=mode!=:use;salted=mode==:salted
        output=salted ? RDLBody.SALTED_FISH : prepared ? RDLBody.FOOD_PROCESS_OUTPUT[kind] : kind
        unavailable=prepared && !processing ? "processing_disabled" :
            prepared && food_facility_for(facilities,position,kind)===nothing ? "no_facility" : nothing
        if unavailable!==nothing
            push!(options,D("method"=>salted ? "salted" : "prepare","output"=>output,
                "available_here"=>false,"reason"=>unavailable,"expected_use"=>nothing))
            continue
        end
        # held=false avoids the existing freshness accessor's lazy get! write.
        # Remove only the unnecessary retrieval step for an actually held row.
        # Ordinary remembered taste is used; no unseen product freshness is read.
        recipe=food_use_forecast(map,foods,actor,kind,prepared,gut,energy,facilities,position;
            processing,held=false,source_quality=quality,salted)
        recipe===nothing && continue
        process_seconds=prepared ? RDLBody.FOOD_PROCESS_TICKS[kind] : 0
        step_cost=recipe.cost/(process_seconds+2)
        retrieval_seconds=held ? 0 : 1
        use_cost=recipe.cost-(held ? step_cost : 0.)
        preparation_cost=prepared ? use_cost-step_cost : 0.
        completion_seconds=retrieval_seconds+process_seconds+1
        crossings=floor(Int,(mod(now,day_us)+completion_seconds*1e6)/day_us)
        survival=food_storage_survival(map,kind,crossings)
        output_retention=food_storage_survival(map,recipe.output,1)
        input_retention=food_storage_survival(map,kind,1)
        # A remembered food can have value before hunger returns. These are taste
        # units converted by the existing decision adapter, not future nutrition
        # or a forecast that the actor will certainly eat the product.
        taste_value=food_taste_value(recipe.liking,energy,gut)
        common=D("output"=>recipe.output,"quality"=>recipe.quality,"available_here"=>true,
            "reason"=>nothing,"expected_liking"=>recipe.liking,"taste_value"=>taste_value,
            "use_cost"=>use_cost,"preparation_cost"=>preparation_cost,
            "completion_seconds"=>completion_seconds,"within_horizon"=>completion_seconds<=remaining_seconds,
            "survival_to_use"=>survival,"input_retention"=>input_retention,
            "output_retention"=>output_retention,"preservation_gain"=>output_retention-input_retention,
            "salt_required"=>salted,"ingestible_now"=>gut===nothing || can_ingest(gut))
        use=copy(common);use["method"]=prepared ? (salted ? "salted_and_use" : "prepare_and_use") : "use"
        use["expected_use"]=survival*taste_value-use_cost
        push!(options,use)
        if prepared
            hold=copy(common);hold["method"]=salted ? "salted_and_hold" : "prepare_and_hold"
            hold["completion_seconds"]=retrieval_seconds+process_seconds
            hold["within_horizon"]=hold["completion_seconds"]<=remaining_seconds
            hold["cost"]=preparation_cost
            # The ingredient must first survive until preparation completes.
            # Holding has no eating tick; crossing the day only for that extra
            # tick must not discount preparation that already finished before it.
            preparation_crossings=floor(Int,(mod(now,day_us)+hold["completion_seconds"]*1e6)/day_us)
            hold["survival_to_preparation"]=food_storage_survival(map,kind,preparation_crossings)
            hold["survival_to_use"]=hold["survival_to_preparation"]*output_retention
            hold["later_use_value"]=hold["survival_to_use"]*taste_value
            hold["expected_use"]=hold["later_use_value"]-preparation_cost
            # Cooking is not itself eating or evidence of improved preservation.
            # In particular, raw/cooked/salted fish share their current prior.
            push!(options,hold)
        end
    end
    options
end

function owned_food_outlook(map,foods,actor,gut,body,at_home,stores,facilities,position,now;
                            processing=true,items=nothing)
    owner_map=map===nothing ? D() : map
    clock=get(owner_map,"food_clock",(now=now,day_us=17_280_000_000))
    expiry=food_expiry_forecast(owner_map,body,gut;now,day_us=clock.day_us)
    counts=zeros(Int,length(RDLBody.FOOD_KIND_IDS));rows=Any[]
    inventory=foods===nothing ? Int[] : get(foods.inventory,actor,Int[])
    energy=body_energy(body)
    salt_id=owned_cooking_salt(items,owner_map,actor,at_home)
    loss_evidence=[owned_food_loss_evidence(owner_map,gut,kind) for kind in RDLBody.FOOD_KIND_IDS]
    loss_units=Any[evidence["units"] for evidence in loss_evidence]
    for kind in RDLBody.FOOD_KIND_IDS, quality in 1:4
        held=count(eachindex(inventory)) do index
            inventory[index]==kind && (foods!==nothing && hasproperty(foods,:game) ? food_quality(foods,actor,index)==quality : quality==2)
        end
        stored=!at_home || stores===nothing ? 0 :
            food_stored_quality_count(foods,actor,stores,kind,quality)
        quantity=held+stored;quantity>0 || continue
        counts[kind]+=quantity
        options=owned_food_recipe_options(owner_map,foods,actor,gut,energy,kind,quality,held>0,facilities,position,
            expiry["remaining_seconds"],clock.day_us,now,salt_id;processing)
        push!(rows,D("kind"=>kind,"quality"=>quality,"quantity"=>quantity,"held"=>held,"stored"=>stored,
            "loss_evidence"=>deepcopy(loss_evidence[kind]),"options"=>options))
    end
    allocation=owned_food_loss_allocation(counts,expiry["capacity"],expiry["risk"],loss_units)
    outlook=merge(D("us"=>now,"day_us"=>clock.day_us,"capacity"=>expiry["capacity"],
        "remaining_seconds"=>expiry["remaining_seconds"],"counts"=>counts,"risks"=>copy(expiry["risk"]),
        "loss_units"=>loss_units,"rows"=>rows,"allocation"=>"optimistic_shared_meal_capacity",
        "loss_unit"=>"remembered_meal_energy_equivalents","quantity_unit"=>"food_units"),allocation)
    for row in rows
        kind=row["kind"];share=row["quantity"]/counts[kind]
        row["expected_used"]=allocation["expected_used_by_kind"][kind]*share
        row["expected_unused"]=allocation["expected_unused_by_kind"][kind]*share
        row["expected_waste"]=allocation["expected_waste_by_kind"][kind]*share
        push!(row["options"],D("method"=>"hold","available_here"=>true,"cost"=>0.,
            "retention"=>1-expiry["risk"][kind],"expected_waste"=>row["expected_waste"]))
        offer=owned_food_transition_delta(outlook,kind;quantity=1,consumed_capacity=0.)
        push!(row["options"],D("method"=>"offer","conditional"=>true,"available_here"=>nothing,
            "reason"=>"requires_counterparty_and_agreement","payment_observed"=>false,
            "potential_waste_relief"=>offer["waste_relief"],"potential_known_loss_relief"=>offer["known_loss_relief"],
            "total_utility"=>nothing))
    end
    outlook
end

# Consuming food spends the same shared opportunity used by the hold forecast.
# Merely reducing stock while retaining its entire meal budget would count the
# consumed meal twice and manufacture a surplus-loss benefit for every meal.
function owned_food_transition_delta(outlook,kind;quantity=1,consumed_capacity=quantity)
    after_counts=copy(outlook["counts"])
    removed=min(max(0.,Float64(quantity)),Float64(after_counts[kind]))
    after_counts=Float64.(after_counts);after_counts[kind]-=removed
    after_capacity=max(0.,outlook["capacity"]-min(removed,max(0.,Float64(consumed_capacity))))
    after=owned_food_loss_allocation(after_counts,after_capacity,outlook["risks"],outlook["loss_units"])
    before_loss=outlook["expected_loss"];after_loss=after["expected_loss"]
    known_relief=outlook["known_expected_loss"]-after["known_expected_loss"]
    # Count both the untried food saved and any untried food displaced by
    # spending the same meal opportunity. Existing spoiled goods are not meals.
    unknown_relief=kind==RDLBody.SPOILED_FOOD ? 0. :
        (outlook["unknown_expected_waste"]-after["unknown_expected_waste"])*FOOD_UNKNOWN_LOSS_UNITS
    D("quantity"=>removed,"capacity_before"=>outlook["capacity"],"capacity_after"=>after_capacity,
      "waste_before"=>outlook["expected_waste"],"waste_after"=>after["expected_waste"],
      "waste_relief"=>outlook["expected_waste"]-after["expected_waste"],
      "known_loss_relief"=>known_relief,"provisional_loss_relief"=>unknown_relief,
      "estimated_loss_relief"=>known_relief+unknown_relief,
      "unknown_waste_before"=>outlook["unknown_expected_waste"],"unknown_waste_after"=>after["unknown_expected_waste"],
      "loss_relief"=>before_loss===nothing || after_loss===nothing ? nothing : before_loss-after_loss)
end

owned_food_consumption_delta(outlook,kind;quantity=1)=owned_food_transition_delta(outlook,kind;quantity)
