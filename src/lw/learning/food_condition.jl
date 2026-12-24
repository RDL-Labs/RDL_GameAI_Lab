# Observer-local hypotheses from visible owned supplies. No expiry ledger or
# hidden store is read. A changed pile is evidence, not an item-identity proof.
food_condition_state()=D("views"=>D(),"pending"=>Any[],"conditions"=>D(),"storage"=>D(),"records"=>Any[],"next_us"=>0,"day"=>-1)
# Initial sensory prior, isolated game assumption, not forced refusal or toxicity.
const FOOD_APPEARANCE_AVERSION=Dict("grey_flesh"=>8.0)
# Dimensionless importance of one meal-equivalent of unexpected loss. Provisional
# game learning gain; no body debit and no penalty on successful acquisition.
const FOOD_STORAGE_LOSS_GAIN=1.0
function food_storage_loss_forecast(map,kind)
    fish_kinds=(RDLBody.FISH_FOOD,RDLBody.COOKED_FISH,RDLBody.SALTED_FISH)
    shellfish_kinds=(RDLBody.RAW_SHELLFISH,RDLBody.COOKED_SHELLFISH)
    kind in fish_kinds || kind in shellfish_kinds || return nothing
    related_kinds=kind in fish_kinds ? fish_kinds : shellfish_kinds
    experiences=get(map,"food_taste_experiences",D())
    energy_sum=0.;samples=0.
    # Recall only personally tasted preparations of the same ingredient.
    for related_kind in related_kinds, quality in 1:4
        experience=get(experiences,food_taste_key(related_kind,quality),nothing)
        experience===nothing && continue
        haskey(experience,"composition") || continue
        n=get(experience,"samples",0)
        energy_sum+=n*sum(experience["composition"])*RDLBody.MEAL_ENERGY;samples+=n
    end
    samples>0 || return nothing
    technique=kind in fish_kinds ? "fishing" : "pickup"
    method=get(get(get(map,"acquisition",D()),"methods",D()),technique,nothing)
    successes=method===nothing ? 0 : get(method,"energy_successes",0)
    effort=successes>0 ? get(method,"spent_energy",0.)/successes : 0.
    D("energy"=>energy_sum/samples,"effort"=>effort,"effort_known"=>successes>0 && haskey(method,"spent_energy"),
      "survival"=>food_storage_survival(map,kind,1))
end
function food_condition_aversion(map,kind)
    appearance=RDLBody.FOOD_APPEARANCE[kind]
    prior=get(FOOD_APPEARANCE_AVERSION,appearance,0.)
    s=map===nothing ? nothing : get(map,"food_conditions",nothing)
    e=s===nothing ? nothing : get(s["conditions"],appearance,nothing)
    e===nothing && return prior
    # Confirmed rejection adds evidence; successful inspections weaken the prior.
    n=e["samples"];bad=n-e["usable"]
    (prior+max(4.,2prior)*bad)/(1+n)
end
function food_condition_observe!(map,inventory,stores,at_home,now,day_us;foods=nothing,actor=nothing,shared_stores=false,force=false,evidence="observation",reschedule=true)
    map["food_clock"]=(now=now,day_us=day_us)
    s=get!(food_condition_state,map,"food_conditions");day=div(now,day_us)
    !force && now<s["next_us"] && day==s["day"] && return
    if reschedule
        s["next_us"]=now+64_000_000;s["day"]=day
    end
    held=[count(==(k),inventory) for k in RDLBody.FOOD_KIND_IDS]
    for (scope,counts) in (("held",held),("stored",at_home ? stores : nothing))
        counts===nothing && continue
        # A pre-shellfish observation has no columns for the new foods.
        decreased_kinds=count(eachindex(counts)) do observed_kind
            previous=get(s["views"],scope*":"*string(observed_kind),nothing)
            observed_kind!=RDLBody.SPOILED_FOOD && previous!==nothing && previous["fresh"]>counts[observed_kind]
        end
        for kind in eachindex(counts)
        kind==RDLBody.SPOILED_FOOD && continue
        key=scope*":"*string(kind)
        old=get(s["views"],key,nothing)
        fresh=counts[kind];bad=counts[RDLBody.SPOILED_FOOD]
        since=old!==nothing && old["fresh"]>0 ? old["since_day"] : day
        if old!==nothing && day>old["day"] && old["fresh"]>fresh && bad>old["changed"]
            push!(s["pending"],D("source_kind"=>kind,"appearance"=>RDLBody.FOOD_APPEARANCE[RDLBody.SPOILED_FOOD],
                "scope"=>scope,"evidence"=>evidence,"observed_condition"=>get(get(get(s,"visual_conditions",D()),string(kind),D()),"condition",nothing),"observed_after_days"=>day-since,"us"=>now,"confirmed"=>false))
            # Quantity remains a visible-change hypothesis, not a hidden lot ID.
            pending=last(s["pending"])
            pending["observed_quantity"]=min(old["fresh"]-fresh,bad-old["changed"])
            loss_forecast=get(old,"loss_forecast",nothing)
            if loss_forecast!==nothing && decreased_kinds==1
                pending["loss_forecast"]=copy(loss_forecast)
                pending["gross_loss"]=pending["observed_quantity"]*(loss_forecast["energy"]+loss_forecast["effort"])
                elapsed_days=day-old["day"]
                pending["unexpected_loss"]=pending["gross_loss"]*loss_forecast["survival"]^elapsed_days
            end
            # Visible change is evidence for loss of the former state, even if
            # the actor disposes of the result instead of testing edibility.
            food_storage_failure!(s,last(s["pending"]))
            length(s["pending"])>16 && popfirst!(s["pending"])
        end
        s["views"][key]=D("fresh"=>fresh,"changed"=>bad,"day"=>day,"since_day"=>since)
        fresh>0 && (s["views"][key]["loss_forecast"]=food_storage_loss_forecast(map,kind))
        end
    end
    if foods!==nothing && foods.game.age.enabled
        rows=food_condition_visuals(foods,actor,at_home;shared_stores)
        senses=get!(()->D(),s,"visual_conditions")
        for kind in RDLBody.FOOD_KIND_IDS
            seen=filter(v->v["kind"]==kind,rows)
            isempty(seen) && continue
            n=sum(v["count"] for v in seen)
            senses[string(kind)]=D("condition"=>sum(v["condition"]*v["count"] for v in seen)/n,"samples"=>n,"us"=>now)
        end
        s["visible_batches"]=rows
    end
end
# Called only for a legal unload. Check the old pile before mixing in the
# cargo, then remember both sides of the transfer at this tick. Neither
# contact postpones a scheduled observation, including the first of a day.
function food_deposit_observed!(map,foods,actor,shared_stores,now,day_us)
    inventory=foods.inventory[actor]
    isempty(inventory) && return food_deposit!(foods,actor,shared_stores)
    destination=shared_stores ? foods.shared : foods.personal[actor]
    deposited=zeros(Int,length(destination))
    for kind in inventory
        deposited[kind]+=1
    end
    food_condition_observe!(map,inventory,destination,true,now,day_us;
        foods,actor,shared_stores,force=true,reschedule=false,evidence="deposit_inspection")
    food_deposit!(foods,actor,shared_stores)
    food_condition_observe!(map,foods.inventory[actor],destination,true,now,day_us;
        foods,actor,shared_stores,force=true,reschedule=false,evidence="after_deposit")
    map["food_conditions"]["last_deposit"]=D("us"=>now,"shared"=>shared_stores,"by_kind"=>deposited)
    nothing
end
# Handling a selected disposal is an observation opportunity, even between the
# periodic polls. Inspect BEFORE removal so the visible fresh-to-spoiled change
# still exists. Use the same observer-local forecast/learning as ordinary sight;
# unknown provenance remains unknown (no expiry ledger or expired_by_kind lookup).
# Refresh the visible baseline after removal, so later inspections/disposals do
# not charge the same loss again. This does not force disposal or debit the body.
function food_discard_observed!(map,foods,world,cargo,stores,facilities,actor,kind,quality,at_home,shared_stores,op,now,day_us)
    observed_stock=shared_stores ? foods.shared : foods.personal[actor]
    food_condition_observe!(map,foods.inventory[actor],observed_stock,at_home,now,day_us;
        foods,actor,shared_stores,force=true,evidence="discard_inspection")
    disposal_status=food_discard!(foods,world,cargo,stores,facilities,actor,kind,quality,at_home,shared_stores,op,now)
    if disposal_status=="discarded"
        food_condition_observe!(map,foods.inventory[actor],observed_stock,at_home,now,day_us;
            foods,actor,shared_stores,force=true,evidence="after_discard")
    end
    disposal_status
end
function food_storage_failure!(s,p)
    get(p,"storage_learned",false) && return
    model=get!(() -> D("unusable_episodes"=>0,"shortest_observed_days"=>typemax(Int)),s["storage"],string(p["source_kind"]))
    model["unusable_episodes"]+=1
    model["unexpected_loss"]=get(model,"unexpected_loss",0.)+get(p,"unexpected_loss",0.)
    model["loss_weight"]=get(model,"loss_weight",0.)+FOOD_STORAGE_LOSS_GAIN*get(p,"unexpected_loss",0.)/RDLBody.MEAL_ENERGY
    model["shortest_observed_days"]=min(model["shortest_observed_days"],max(1,p["observed_after_days"]))
    cue=get(p,"observed_condition",nothing)
    if cue!==nothing
        cues=get!(()->D(),model,"cue_failures");key=string(round(Int,cue))
        cues[key]=get(cues,key,0)+1
    end
    p["storage_learned"]=true
end
function food_condition_appearance_result!(map,appearance,usable,now;evidence=nothing)
    # Public inspection/rejection evidence can teach an appearance without
    # proving the observer lost an owned item or saw its storage lifetime.
    # The caller must supply an observed result, not infer it from sight alone.
    s=get!(food_condition_state,map,"food_conditions")
    e=get!(() -> D("samples"=>0,"usable"=>0),s["conditions"],appearance)
    e["samples"]+=1;e["usable"]+=Int(usable)
    record=D("us"=>now,"appearance"=>appearance,"usable"=>usable,"samples"=>e["samples"])
    evidence===nothing || (record["evidence"]=evidence)
    push!(s["records"],record)
    length(s["records"])>64 && popfirst!(s["records"])
    record
end
function food_condition_result!(map,kind,usable,now)
    s=get!(food_condition_state,map,"food_conditions");appearance=RDLBody.FOOD_APPEARANCE[kind]
    # Preserve the ordinary result's previous bounded-history return value.
    history_result=length(s["records"])>=64 ? first(s["records"]) : false
    food_condition_appearance_result!(map,appearance,usable,now)
    # At most one storage episode per observed scope/day, not one failure per fish.
    if !usable
        for p in s["pending"]
            p["confirmed"] || p["appearance"]!=appearance || begin
                p["confirmed"]=true
                food_storage_failure!(s,p)
            end
        end
    end
    history_result
end
function food_condition_usable(map,kind)
    s=get(map,"food_conditions",nothing);s===nothing && return .5
    e=get(s["conditions"],RDLBody.FOOD_APPEARANCE[kind],nothing)
    e===nothing ? .5 : e["usable"]/e["samples"]
end
function food_storage_survival(map,kind,days_ahead)
    days_ahead<=0 && return 1.
    # Subjective bootstrap by recognizable appearance, not the world's expiry ledger.
    prior=get(FOOD_RETENTION_PRIOR,RDLBody.FOOD_APPEARANCE[kind],1.)^days_ahead
    s=map===nothing ? nothing : get(map,"food_conditions",nothing)
    cue=s===nothing ? nothing : get(get(s,"visual_conditions",D()),string(kind),nothing)
    cue!==nothing && (prior*=max(.05,1-.5cue["condition"]))
    e=s===nothing ? nothing : get(s["storage"],string(kind),nothing)
    failures=e===nothing ? 0 : e["unusable_episodes"]
    if e!==nothing && cue!==nothing
        specific=get(get(e,"cue_failures",D()),string(round(Int,cue["condition"])),0)
        # Specific visual experience refines the general retention hypothesis.
        failures=.5failures+.5specific
    end
    e===nothing || days_ahead<e["shortest_observed_days"] ? prior : prior/(1+failures+get(e,"loss_weight",0.))
end
# Subjective per-day prior for dried raw acorns; provisional, refined by experience.
# Not a preview of exact world deadlines (0.999^360 is about 0.70).
const FOOD_RETENTION_PRIOR=Dict("red_round_fruit"=>.9,"red_flesh"=>.7,"brown_capped_ovoid"=>.999,"brown_meal"=>.97,"silver_fish"=>.5,"roasted_fish"=>.5,"salt_grilled_fish"=>.5,
    "ridged_shell"=>.5,"roasted_shellfish"=>.5)

# One shared meal budget for all foods, rather than one whole budget per kind.
function food_expiry_forecast(map,body,gut;now=nothing,day_us=nothing,delay_seconds=0.,fallback_rate=nothing)
    clock=map===nothing ? (now=0,day_us=17_280_000_000) : get(map,"food_clock",(now=0,day_us=17_280_000_000))
    now=now===nothing ? clock.now : now;day_us=day_us===nothing ? clock.day_us : day_us
    remaining=max(0.,(day_us-mod(now,day_us))/1e6-delay_seconds)
    security=map===nothing ? nothing : get(map,"food_security",nothing)
    rate=security===nothing ? nothing : get(security,"rate",nothing)
    meal_energy=RDLBody.meal_energy(gut)
    rate=rate===nothing ? something(fallback_rate,meal_energy/(day_us/1e6)) : rate
    capacity=max(0.,(body_food_gap(body)+remaining*rate)/meal_energy-(gut===nothing ? 0. : gut.gut))
    D("capacity"=>capacity,"risk"=>[1-food_storage_survival(map,k,1) for k in RDLBody.FOOD_KIND_IDS],
      "remaining_seconds"=>remaining,"urgency"=>1-remaining/(day_us/1e6),"us"=>now)
end
function food_expected_waste(counts,forecast;units=nothing)
    counts===nothing && return 0.
    risk=forecast["risk"];budget=forecast["capacity"];loss=0.
    # Optimistic allocation: spend the shared budget on the least durable foods.
    for k in sortperm(risk;rev=true)
        k>length(counts) && continue
        risk[k]>0 || continue
        n=max(0.,counts[k]);used=min(n,budget);budget-=used
        loss+=risk[k]*(n-used)*(units===nothing ? 1. : units[k])
    end
    loss
end

