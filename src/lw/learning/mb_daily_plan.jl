# A scenario-supplied daily objective, with learned stages and probabilistic policy.
# 局所観測用の固定設定: food/home, daily deadline, stage labels and bootstrap/cadence
# values are experimental scaffolding, not universal MB rules. Generic extraction
# is incomplete; see docs/design/LW_Daily_Provision_Plan.md.
# Uses observed food / remembered routes only; no hidden food coordinates or stocks.
include("execution_commitment.jl")
mb_daily_plan_state(actor,seed)=D("active"=>nothing,"models"=>D(),"records"=>Any[],"local_returns"=>Any[],
    "known_sites"=>Set{Int}(),"empty_sites"=>Set{Int}(),"plan_records"=>Any[],
    "decisions"=>Any[],"rng"=>BasicLoop("$actor:daily-provisions";probabilistic=true,seed=seed).rng)
function mb_daily_log!(rows,row)
    push!(rows,row);length(rows)>128 && popfirst!(rows);nothing
end
function mb_daily_learn!(state,key,seconds,energy,success,reason)
    model=get!(() -> Any[],state["models"],key)
    mb_daily_log!(model,D("seconds"=>max(0.,seconds),"energy"=>max(0.,energy),"completed"=>success,"reason"=>reason))
end
function mb_daily_estimate(state,key,baseline)
    rows=filter(x->x["completed"],get(state["models"],key,Any[]))
    # Unknown attempts remain evidence of uncertainty, not fictitious completion times.
    isempty(rows) && return D("seconds"=>max(1.,baseline),"energy"=>.001max(1.,baseline),"source"=>"bootstrap")
    D("seconds"=>max(1.,sum(x["seconds"] for x in rows)/length(rows)),
      "energy"=>sum(x["energy"] for x in rows)/length(rows),"source"=>"completed_stage")
end
function mb_daily_stage!(state,stage,now;completed=false,reason="replan")
    a=state["active"];a["stage"]==stage && return
    mb_daily_learn!(state,a["stage"]=="return" ? "return" : a["stage"]*":"*get(a,"stage_technique","legacy"),(now-a["stage_us"])/1e6,a["energy"]-a["stage_energy"],completed,reason)
    a["stage"]=stage;a["stage_us"]=now;a["stage_energy"]=a["energy"]
    pop!(a,"stage_technique",nothing)
end
# Only bind the site and publish a switch when the child actually runs.
# Comparing a hypothetical catch while returning is not a fishing attempt.
function mb_daily_acquisition!(s,choice,now)
    state=s["daily_plan"];a=state["active"]
    (a===nothing || a["closed"] || a["stage"]=="return") && return
    technique=choice["technique"]
    if get(a,"stage_technique",technique)!=technique
        mb_daily_learn!(state,a["stage"]*":"*a["stage_technique"],(now-a["stage_us"])/1e6,a["energy"]-a["stage_energy"],false,"method_switch")
        a["stage_us"]=now;a["stage_energy"]=a["energy"]
    end
    a["stage_technique"]=technique
    a["target_ref"]=choice["ref"]
end
function mb_daily_local_return!(state,now,reason)
    a=state["active"]
    # Arrival closes only this return stage, never the enclosing provision goal.
    mb_daily_log!(get!(() -> Any[],state,"local_returns"),D("us"=>now,"parent_started_us"=>a["started_us"],
        "scope"=>"return","returned"=>true,"food_success"=>false,"reason"=>reason,
        "parent_operations"=>a["operations"],"parent_energy"=>a["energy"]))
    mb_daily_stage!(state,"unknown_food",now;completed=a["stage"]=="return",reason=reason)
    a["departed"]=false
    a["next_us"]=now # Reconsider existing candidates; do not force another outing.
    nothing
end
function mb_daily_close!(state,now,returned,reason)
    a=state["active"];a["closed"] && return
    returned && a["delivered"]==0 && return mb_daily_local_return!(state,now,reason)
    mb_daily_finish_plan!(state,now,returned && a["delivered"]>0,reason)
    mb_daily_learn!(state,a["stage"]=="return" ? "return" : a["stage"]*":"*get(a,"stage_technique","legacy"),(now-a["stage_us"])/1e6,a["energy"]-a["stage_energy"],returned && a["stage"]=="return",reason)
    # Acquisition and return outcomes are separate; an empty return is not a delivery.
    mb_daily_learn!(state,"roundtrip:"*a["initial_mode"],(now-a["started_us"])/1e6,a["energy"],returned && a["delivered"]>0,reason)
    a["closed"]=true
    goal_deadline=get(a,"goal_deadline_us",a["deadline_us"])
    mb_daily_log!(state["records"],D("started_us"=>a["started_us"],"ended_us"=>now,"deadline_us"=>goal_deadline,
        "initial_mode"=>a["initial_mode"],"acquired"=>a["acquired"],"delivered"=>a["delivered"],
        "returned"=>returned,"food_success"=>returned && a["delivered"]>0,"on_time"=>now<=goal_deadline,
        "plan_deadline_us"=>a["deadline_us"],"plan_on_time"=>now<=a["deadline_us"],
        "operations"=>a["operations"],"energy"=>a["energy"],"reason"=>reason))
end
function mb_daily_finish_plan!(state,now,success,reason)
    a=state["active"];haskey(a,"plan_started_us") || return
    seconds=(now-a["plan_started_us"])/1e6;energy=a["energy"]-a["plan_energy"]
    mb_daily_learn!(state,"plan:"*a["strategy"],seconds,energy,success,reason)
    mb_daily_log!(state["plan_records"],D("strategy"=>a["strategy"],"started_us"=>a["plan_started_us"],
        "ended_us"=>now,"deadline_us"=>a["deadline_us"],"completed"=>success,"reason"=>reason,
        "operations"=>a["operations"]-a["plan_operations"],"energy"=>energy,"parent_started_us"=>a["started_us"]))
end
function mb_daily_replan!(s,now,strategy,reason;completed=false)
    state=s["daily_plan"];a=state["active"]
    mb_daily_finish_plan!(state,now,completed,reason)
    mb_daily_stage!(state,strategy=="explore" ? "unknown_food" : "known_food",now;completed=completed && a["stage"]=="unknown_food",reason)
    a["strategy"]=strategy;a["plan_started_us"]=now;a["plan_epoch"]=get(a,"plan_epoch",0)+1
    a["plan_operations"]=a["operations"];a["plan_energy"]=a["energy"]
    a["forecast"]=nothing;a["next_us"]=now
    # A new strategy receives only the time actually left in the current scenario day.
    a["deadline_us"]=(fld(now,a["day_us"])+1)*a["day_us"]
end
function mb_daily_food_absent!(s,now,ref,reason)
    state=s["daily_plan"];a=state["active"]
    ref!==nothing && push!(state["empty_sites"],Int(ref))
    (a===nothing || a["closed"] || a["strategy"]!="acquire") && return
    candidate=get(a["evidence"],"candidate",nothing)
    if candidate!==nothing && haskey(candidate,"mb_chunk") && get(a["evidence"],"site_ref",ref)==ref
        chunk=get(s["chunks"],candidate["mb_chunk"],nothing)
        chunk!==nothing && ref!==nothing && (chunk["food_ref"]=Int(ref))
    end
    arrival=get(get(s,"goal_arrival",D()),"food",nothing)
    if arrival!==nothing && arrival["mode"]=="approach" && (ref===nothing || arrival["target"]==ref)
        goal_arrival_event!(arrival,"food_not_available",now)
        arrival["mode"]="search";arrival["rejections"]+=1
    end
    mb_daily_replan!(s,now,"explore",reason)
end
# An actor's last contact observation, never a live view of global stock.
# Quantity is deliberately coarse; a later unseen competitor cannot update it.
function mb_food_site_observe!(s,ref,remaining,now,source;operation=nothing)
    ref===nothing && return
    sites=get!(() -> Dict{Int,Any}(),s,"food_sites")
    previous=get(sites,Int(ref),nothing)
    changed=previous===nothing || previous["state"]!=(remaining>0 ? "remaining" : "empty")
    sites[Int(ref)]=D("ref"=>Int(ref),"state"=>remaining>0 ? "remaining" : "empty",
        "observed_us"=>now,"source"=>source,"knowledge"=>"last_observed")
    changed && haskey(s,"goal_cues") && delete!(s["goal_cues"]["cache"],"food")
    mb_search_site_observe!(s,ref,remaining,now)
    operation!==nothing && (s["last_food_contact"]=D("operation"=>operation,"ref"=>Int(ref),
        "state"=>sites[Int(ref)]["state"],"observed_us"=>now))
    state=get(s,"daily_plan",nothing)
    state===nothing && return
    push!(state["known_sites"],Int(ref))
    remaining>0 ? delete!(state["empty_sites"],Int(ref)) : push!(state["empty_sites"],Int(ref))
end
function mb_food_site_empty(s,ref)
    ref===nothing && return false
    row=get(get(s,"food_sites",Dict{Int,Any}()),Int(ref),nothing)
    row!==nothing && row["state"]=="empty"
end
function mb_food_contact!(s,plan,status,remaining,now,operation)
    remaining===nothing && return # Failure out of reach/behind a barrier says nothing about stock.
    ref=get(plan,"food_ref",nothing);ref===nothing && return
    mb_food_site_observe!(s,ref,remaining,now,"harvest_contact";operation)
    state=get(s,"daily_plan",nothing);state===nothing && return
    a=state["active"]
    (a===nothing || a["closed"]) && return
    a["target_ref"]=ref
    remaining>0 && return
    # Successful acquisition remains a success. Only the expectation of further
    # acquisition here is exhausted; inventory, delivery credit and geometry survive.
    successful=status in ("picked_up","recovered")
    if a["strategy"]=="acquire"
        mb_daily_replan!(s,now,"explore",successful ? "harvest_exhausted" : "food_not_found")
    end
    a["evidence"]=D("mode"=>"unknown_food","candidate"=>nothing)
    a["target_ref"]=nothing
    arrival=get(get(s,"goal_arrival",D()),"food",nothing)
    if arrival!==nothing && arrival["mode"]=="approach"
        goal_arrival_event!(arrival,"food_not_available",now)
        arrival["mode"]="search";arrival["rejections"]+=1
    end
    successful && mb_daily_stage!(state,"return",now;reason="acquired")
    a["next_us"]=now
end
function mb_daily_evidence(s,move,reserve,strain,now;estimate=acquisition_choice(s))
    visible=get(move,"visible",Any[])
    selected=estimate
    if selected!==nothing
        if selected["ref"]===nothing
            return D("mode"=>"unknown_food","source"=>"explore","confidence"=>0.,
                "seconds"=>selected["seconds"],"candidate"=>nothing)
        end
        visible=filter(v->v["ref"]==selected["ref"],visible)
    end
    !isempty(visible) && return D("mode"=>"known_food","source"=>get(first(visible),"acquisition","pickup")=="fishing" ? "fishing_spot" : "visible","confidence"=>1.,
        "seconds"=>max(1.,selected===nothing ? mb_travel_seconds(first(visible)["distance"])+get(first(visible),"acquisition_seconds",1.) : get(selected,"acquire_seconds",selected["seconds"])),"candidate"=>nothing,"site_ref"=>get(first(visible),"ref",nothing))
    arrival=get(get(s,"goal_arrival",D()),"food",nothing)
    if selected===nothing && arrival!==nothing && arrival["mode"]=="approach"
        e=arrival["estimate"]
        return D("mode"=>"known_food","source"=>"provisional_location","confidence"=>arrival["confidence"],
            "seconds"=>max(1.,mb_travel_seconds(hypot(e["forward"],e["right"]))+1),"candidate"=>nothing)
    end
    # Reuse the same uncertain chunk correspondence as ordinary navigation.
    options=filter(p->!mb_food_site_empty(s,get(p,"food_ref",nothing)) && food_goal_matches(s,p,estimate),mb_chunk_candidates!(s,move,"food",reserve,strain,now;H=0,food_estimate=estimate))
    if isempty(options) && selected_food_sighting(s,estimate)!==nothing && !mb_food_site_empty(s,selected["ref"])
        return D("mode"=>"known_food","source"=>"sighting","confidence"=>FOOD_SIGHTING_RULES.confidence,
            "seconds"=>get(selected,"acquire_seconds",selected["seconds"]),"candidate"=>nothing,"site_ref"=>selected["ref"])
    end
    isempty(options) && return D("mode"=>"unknown_food","source"=>"no_usable_memory","confidence"=>0.,"seconds"=>128.,"candidate"=>nothing)
    p=first(options)
    D("mode"=>"known_food","source"=>"remembered_route","confidence"=>get(p,"mb_recognition_confidence",.5),
      "seconds"=>Float64(get(p,"mb_depth",128)),"candidate"=>p,"site_ref"=>get(p,"food_ref",nothing))
end
# Hunger H already includes delay, energy shortfall and observed contradictions.
# A second clock here would charge elapsed time twice. Only compare within a
# live attempt: eating can clear the forecast before bodily demand subsides.
function mb_meal_review_reason(hunger,decision,plan_started_us)
    decision===nothing && return "unselected"
    decision["plan_started_us"]==plan_started_us || return "unselected"
    forecast=get(hunger,"forecast",nothing)
    forecast===nothing && return "unselected"
    forecast["family"]==(decision["home"] ? "home" : "food") || return "unselected"
    # Legacy saves have next_us only. Keep the choice and start tracking H
    # from the observed value at resume, without drawing a replacement.
    get!(decision,"forecast_started_us",forecast["started_us"])==forecast["started_us"] || return "unselected"
    previous_H=get!(decision,"reviewed_H",hunger["H"])
    execution_pressure_increased(previous_H,hunger["H"],TIME_FORECAST_RULES.review_residual_step) && return "pressure_increased"
    nothing
end
function mb_daily_request!(s,move,home,at_home,inventory,reserve,strain,now,day_us;replenishing=false,return_hint=false,intake_context=nothing,approach_ref=nothing,estimate=acquisition_choice(s))
    state=s["daily_plan"];a=state["active"]
    discovered_source=false
    first_sighting=approach_ref!==nothing && !(approach_ref in state["known_sites"])
    for row in get(move,"visible",Any[])
        ref=get(row,"ref",nothing);ref===nothing && continue
        get(row,"acquisition","pickup")=="fishing" && continue # opportunity, not visible fish stock
        discovered_source |= !(Int(ref) in state["known_sites"]) || Int(ref) in state["empty_sites"]
        push!(state["known_sites"],Int(ref));delete!(state["empty_sites"],Int(ref))
        mb_food_site_observe!(s,ref,1,now,"visible")
    end
    if a===nothing || (a["closed"] && now>=a["deadline_us"])
        evidence=mb_daily_evidence(s,move,reserve,strain,now;estimate)
        a=D("started_us"=>now,"deadline_us"=>(fld(now,day_us)+1)*day_us,"initial_mode"=>evidence["mode"],
            "stage"=>evidence["mode"],"stage_us"=>now,"stage_energy"=>0.,"energy"=>0.,"operations"=>0,
            "acquired"=>0,"acquired_sources"=>Set{String}(),"delivered"=>0,"departed"=>!at_home,"closed"=>false,"choice"=>"food","forecast"=>nothing,
            "evidence"=>evidence,"next_us"=>now,"last_visible"=>!isempty(get(move,"visible",Any[])))
        state["active"]=a
        a["goal_deadline_us"]=a["deadline_us"]
        a["strategy"]=evidence["mode"]=="known_food" ? "acquire" : "explore"
        a["plan_started_us"]=now;a["plan_epoch"]=0;a["plan_operations"]=0;a["plan_energy"]=0.;a["day_us"]=day_us
        a["target_ref"]=estimate===acquisition_choice(s) ? get(evidence,"site_ref",nothing) : nothing
    end
    hunger=get(s,"hunger_forecast",nothing)
    if a["closed"]
        hunger===nothing && return configured_daily_plan_stay(replenishing)
        hunger["intensity"]<=0 && return configured_daily_plan_stay(false)
        # Completed provision work stays complete. Evaluate how to eat, rather
        # than reopening its success record because a body latch is still on.
        decision=get(hunger,"closed_choice",nothing)
        meal_review=mb_meal_review_reason(hunger,decision,a["started_us"])
        meal_review===nothing && return decision["home"]
        meal_H_before=hunger["H"]
        evidence=mb_daily_evidence(s,move,reserve,strain,now;estimate)
        food=mb_daily_estimate(state,evidence["mode"]*":legacy",evidence["seconds"])
        back=mb_daily_estimate(state,"return",home===nothing ? 128. : mb_travel_seconds(home["distance"]))
        at_home && (back=D("seconds"=>1.,"energy"=>0.))
        stock=get(hunger,"home_stock",0)
        known=max(stock,inventory)>0 ? 1. : 0.
        rate=get(get(s["parent_mb"],"resources",D()),"metabolic_rate",0.)
        food_score=hunger_relief_score(hunger,reserve,food["seconds"],food["energy"]+rate*food["seconds"],evidence["confidence"])
        home_score=hunger_relief_score(hunger,reserve,back["seconds"],back["energy"]+rate*back["seconds"],known)+log1p(max(0,stock))
        intake=intake_context===nothing ? nothing : harvest_daily_intake!(s,intake_context,now,day_us,back["seconds"],food["seconds"])
        intake!==nothing && (food_score-=intake["continue_penalty"])
        candidates=[D("method"=>"eat_via_food","priority"=>food_score),D("method"=>"eat_via_home","priority"=>home_score)]
        loop=BasicLoop("hunger-relief";probabilistic=true);loop.H=hunger["H"]
        probabilities=method_distribution(loop,candidates)
        selected_home=rand(state["rng"])>=probabilities[1]
        chosen=selected_home ? back : food
        hunger_expect!(hunger,selected_home ? "home" : "food",now,reserve,chosen["seconds"],chosen["energy"]+rate*chosen["seconds"])
        hunger["closed_choice"]=D("plan_started_us"=>a["started_us"],"home"=>selected_home,
            "forecast_started_us"=>hunger["forecast"]["started_us"],"reviewed_H"=>hunger["H"])
        mb_daily_log!(state["decisions"],D("us"=>now,"scope"=>"hunger_after_delivery","review_reason"=>meal_review,
            "return_probability"=>probabilities[2],"home"=>selected_home,"H_before"=>meal_H_before,
            "H"=>hunger["H"],"candidates"=>candidates,"observed_home_stock"=>stock))
        intake!==nothing && (last(state["decisions"])["intake"]=intake)
        return selected_home
    end
    for ref in get(move,"empty_food_sites",Int[])
        ref in state["known_sites"] || continue
        push!(state["empty_sites"],ref)
        mb_food_site_observe!(s,ref,0,now,"visible_empty")
        ref==get(a,"target_ref",nothing) && inventory==0 && mb_daily_food_absent!(s,now,ref,"observed_empty_site")
    end
    if now>=a["deadline_us"]
        mb_daily_replan!(s,now,inventory>0 ? a["strategy"] : "explore","deadline_unmet")
    end
    a["departed"] |= !at_home
    if at_home && a["departed"] && a["choice"]=="home" && inventory==0
        mb_daily_local_return!(state,now,"empty_return")
    end
    visible=!isempty(get(move,"visible",Any[]))
    # A known source can end a search without becoming a fresh discovery.
    # Only a change of target or strategy bypasses the ordinary review interval.
    approach_changed=approach_ref!==nothing && a["choice"]=="food" &&
        (a["strategy"]=="explore" || get(a,"target_ref",nothing)!=approach_ref)
    if now<a["next_us"] && !discovered_source && !approach_changed
        return a["choice"]=="home"
    end
    a["next_us"]=now+64_000_000;a["last_visible"]=visible
    execution_context=(inventory,get(a,"plan_epoch",0),a["strategy"],a["stage"],replenishing)
    execution_pressure=hunger===nothing ? 0. : hunger["H"]
    execution_reason=execution_review_reason(get(a,"execution",nothing),now;
        key=a["choice"],context=execution_context,pressure=execution_pressure,
        contradiction=approach_changed || (discovered_source && a["strategy"]=="explore"))
    execution_reason===nothing && return a["choice"]=="home"
    evidence=mb_daily_evidence(s,move,reserve,strain,now;estimate);a["evidence"]=evidence
    ref=get(evidence,"site_ref",nothing)
    if ref!==nothing
        a["strategy"]=="explore" && evidence["source"]=="visible" &&
            mb_daily_replan!(s,now,"acquire","food_observed";completed=approach_ref===nothing || first_sighting)
        estimate===acquisition_choice(s) && (a["target_ref"]=ref)
    end
    mode=a["strategy"]=="explore" ? "unknown_food" : evidence["mode"]
    technique=estimate===nothing ? "legacy" : get(estimate,"technique","legacy")
    food=mb_daily_estimate(state,mode*":"*technique,evidence["seconds"] )
    mode=="known_food" && (food["seconds"]=max(food["seconds"],evidence["seconds"]))
    # Recognized home distance or an observed directed return chain; unknown is explicit.
    frame=s["current"];chain=frame===nothing ? nothing : mb_return_estimate(s,mb_return_outlook!(s,now),frame.key)
    base=home!==nothing ? mb_travel_seconds(home["distance"]) : chain===nothing ? 128. : Float64(length(chain["path"]))
    back=mb_daily_estimate(state,"return",max(1.,base))
    (home!==nothing || chain!==nothing) && (back["seconds"]=max(back["seconds"],base))
    resources=get(s["parent_mb"],"resources",D("metabolic_rate"=>0.))
    remaining=max(1.,(a["deadline_us"]-now)/1e6);rate=resources["metabolic_rate"]
    budget_penalty(t,e)=2log1p(max(0.,t/remaining-1))+2log1p(max(0.,(e+t*rate)/max(.01,reserve)-1))
    # Reserving the whole return is part of evaluating further acquisition.
    t=food["seconds"]+back["seconds"];e=food["energy"]+back["energy"]
    predictability_forecast=haskey(s,"predictability") ? predictability_daily_adjust!(s,food,back,at_home,now,day_us;food_estimate=estimate) : nothing
    predictability_forecast!==nothing && (t=max(t,predictability_forecast["remaining_seconds"]))
    if a["forecast"]===nothing
        a["forecast"]=mb_daily_estimate(state,"plan:"*a["strategy"],a["strategy"]=="explore" ? food["seconds"] : t)
        if a["strategy"]=="explore"
            failures=filter(x->!x["completed"],get(state["models"],"plan:explore",Any[]))
            !isempty(failures) && (a["forecast"]["seconds"]=max(a["forecast"]["seconds"],maximum(x["seconds"] for x in failures)))
        end
    end
    forecast=a["forecast"];elapsed=(now-a["plan_started_us"])/1e6
    t=max(t,forecast["seconds"]-elapsed);e=max(e,forecast["energy"]-(a["energy"]-a["plan_energy"]))
    continue_score,return_score=configured_daily_plan_scores(evidence["confidence"],inventory,reserve,
        replenishing,budget_penalty(t,e),budget_penalty(back["seconds"],back["energy"]),return_hint;
        body_demand=hunger!==nothing && get(hunger,"demand_source",nothing)=="macronutrients" ? hunger["intensity"] : nothing)
    if predictability_forecast!==nothing
        continue_score-=predictability_forecast["continue_loss"]
        return_score-=predictability_forecast["return_loss"]
    end
    if hunger!==nothing
        continue_score+=hunger_relief_score(hunger,reserve,food["seconds"],food["energy"]+rate*food["seconds"],evidence["confidence"])
        return_score+=hunger_relief_score(hunger,reserve,back["seconds"],back["energy"]+rate*back["seconds"],max(inventory,get(hunger,"home_stock",0))>0 ? 1. : 0.)
    end
    intake=intake_context===nothing ? nothing : harvest_daily_intake!(s,intake_context,now,day_us,back["seconds"],food["seconds"])
    intake!==nothing && (continue_score-=intake["continue_penalty"])
    loop=BasicLoop("daily-provisions";probabilistic=true)
    loop.rng=state["rng"]
    time_band=get!(() -> time_forecast(forecast["seconds"]),forecast,"time_forecast")
    delay=mb_response(s,"delay",time_forecast_residual(time_band,elapsed))
    loop.H=min(32.,max(delay,budget_penalty(t,e)))
    hunger!==nothing && (loop.H=max(loop.H,hunger["H"]))
    candidates=[D("method"=>"continue_food","priority"=>continue_score),D("method"=>"return_home","priority"=>return_score)]
    probabilities=method_distribution(loop,candidates)
    choice=rand(loop.rng)<probabilities[1] ? "food" : "home"
    predictability_forecast!==nothing && predictability_selected!(s,predictability_forecast,choice=="food",now;scope="daily_plan")
    if hunger!==nothing
        chosen=choice=="home" ? back : food
        hunger_expect!(hunger,choice,now,reserve,chosen["seconds"],chosen["energy"]+rate*chosen["seconds"])
    end
    # Rest/processing at camp must not fabricate completion of an outing.
    stage=choice=="home" ? "return" : mode
    prior=a["stage"]
    mb_daily_stage!(state,stage,now;completed=prior=="unknown_food" && mode=="known_food",reason="plan_revision")
    a["choice"]=choice
    next_context=(inventory,get(a,"plan_epoch",0),a["strategy"],a["stage"],replenishing)
    previous_execution=get(a,"execution",nothing)
    if previous_execution!==nothing && previous_execution["key"]==choice && previous_execution["context"]==next_context
        # Reconsidering and retaining the same scope does not restart its clock.
        execution_reconsidered!(previous_execution,now;pressure=execution_pressure)
    else
        a["execution"]=execution_commitment(choice,now,choice=="home" ? back["seconds"] : food["seconds"];
            context=next_context,pressure=execution_pressure)
    end
    a["remaining_estimate"]=D("food_seconds"=>food["seconds"],"return_seconds"=>back["seconds"],
        "available_seconds"=>remaining,"food_source"=>evidence["source"],"return_known"=>home!==nothing || chain!==nothing)
    mb_daily_log!(state["decisions"],D("us"=>now,"review_reason"=>execution_reason,"stage"=>stage,"strategy"=>a["strategy"],"plan_started_us"=>a["plan_started_us"],"plan_epoch"=>a["plan_epoch"],"confidence"=>evidence["confidence"],
        "return_probability"=>probabilities[2],"H"=>loop.H,"forecast_seconds"=>forecast["seconds"],"estimate"=>copy(a["remaining_estimate"])))
    intake!==nothing && (last(state["decisions"])["intake"]=intake)
    choice=="home"
end
function mb_daily_result!(s,plan,status,now,energy,amount;acquired_source=nothing,delivered_sources=String[])
    state=s["daily_plan"];a=state["active"]
    (a===nothing || a["closed"]) && return
    a["operations"]+=1;a["energy"]+=max(0.,energy)
    if status in ("picked_up","recovered")
        source=acquired_source===nothing ? "op:$now:$(s["actor"])" : acquired_source
        if !(source in a["acquired_sources"])
            a["acquired"]+=1;push!(a["acquired_sources"],source)
        end
        mb_daily_stage!(state,"return",now+1_000_000;completed=a["stage"] in ("unknown_food","known_food"),reason="acquired")
        a["next_us"]=now+1_000_000
    elseif plan["action"]=="deposit" && status=="performed"
        a["delivered"]+=min(amount,count(id->id in a["acquired_sources"],unique(delivered_sources)))
        if a["departed"] || a["delivered"]>0
            mb_daily_close!(state,now+1_000_000,true,a["delivered"]>0 ? "delivered" : "initial_cargo_return")
        end
        a["next_us"]=now+1_000_000
    end
end
