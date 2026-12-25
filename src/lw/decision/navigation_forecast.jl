# Adapter only: predicts progress from current observations and the final selected
# direction. It never reads world positions, hidden targets or obstacle truth.
function navigation_forecast(plan,move,target,family)
    get(plan,"action",nothing) in ("walk","run") || return nothing
    target===nothing && return nothing
    get(target,"distance_estimated",false) && return nothing
    all(k->haskey(target,k),("forward","right","distance")) || return nothing
    rows=plan["action"]=="run" ? move["run_rows"] : move["energy"]["rows"]
    direction=get(plan,"direction",nothing)
    direction===nothing && return nothing
    index=direction+1
    1<=index<=length(rows) || return nothing
    row=rows[index]
    get(row,"status",nothing)=="performed" || return nothing
    distance=min(get(row,"distance",0.),get(plan,"approach_span",Inf))
    distance>0 || return nothing
    angle=get(plan,"approach_angle",ANGLES[index])
    predicted_remaining=hypot(target["forward"]-cosd(angle)*distance,
        target["right"]-sind(angle)*distance)
    D("family"=>family,"ref"=>get(target,"ref",nothing),"action"=>plan["action"],
      "before"=>target["distance"],"scale"=>distance,
      "expected"=>(target["distance"]-predicted_remaining)/distance)
end

function navigation_forecast_result(forecast,home,visible;sensitivity=1.)
    forecast===nothing && return nothing
    target=if forecast["family"]=="home"
        home
    else
        index=findfirst(v->get(v,"ref",nothing)==forecast["ref"],visible)
        index===nothing ? nothing : visible[index]
    end
    (target===nothing || get(target,"distance_estimated",false)) && return nothing
    observed=(forecast["before"]-target["distance"])/forecast["scale"]
    (sensitivity*forecast["expected"],sensitivity*observed)
end

function navigation_forecast_record!(map,forecast,evidence)
    forecast===nothing && return
    stats=get!(() -> D("evaluated"=>0,"unobserved"=>0,"below_forecast"=>0,
        "expected_sum"=>0.,"observed_sum"=>0.),map,"navigation_forecast_stats")
    if evidence===nothing
        stats["unobserved"]+=1
    else
        expected,observed=evidence
        stats["evaluated"]+=1;stats["below_forecast"]+=observed<expected
        stats["expected_sum"]+=expected;stats["observed_sum"]+=observed
    end
end

# Earlier saves charged a food miss to a generic cue (appearance + bearing).
# No place can be inferred from that key. Retain the old evidence for audit
# without seeding a movement penalty or fabricating a food-site observation.
function retire_food_cue_forecasts!(food_loop)
    for (method,balance) in food_loop.forecast_balances
        method!==nothing && startswith(method,"cue:") && haskey(balance,"cue_seen") || continue
        node=get(food_loop.methods,method,nothing)
        node===nothing && continue
        food_loop.forecast_balances[method]=merge(forecast_difference_state(),D("retired_food_cue"=>balance))
        node.H=0.
    end
end

# Only the home loop evaluates whether a cue reveals home. Food discovery
# evidence belongs to the observed search area or identified food source.
function cue_forecast(loop,plan,family,now)
    family=="home" || return nothing
    loop.h_mode==:forecast_difference && haskey(plan,"cue_kind") &&
        get(plan,"question",nothing)=="target_observed" && !get(plan,"gradient_roll",false) || return nothing
    method=plan["method"]
    balance=get(loop.forecast_balances,method,nothing)
    seen=balance===nothing ? 0. : get(balance,"cue_seen",0.)
    found=balance===nothing ? 0. : get(balance,"cue_found",0.)
    expected=(SEARCH_PLACE_RULES.prior+found)/(1+seen)
    (;method,family,action=plan["action"],now,expected)
end

# A missing observation, an interrupted operation or a stale view is unknown.
function cue_observation(map,pending,landmarks,home,rho,now)
    forecast=get(pending,:cue_forecast,nothing)
    forecast===nothing && return nothing
    pending.status=="performed" && pending.family==forecast.family=="home" &&
        now==forecast.now+1_000_000 && map["current_us"]==now &&
        get(landmarks,"source",nothing)=="ob:$now:$(map["actor"])" || return nothing
    found=home!==nothing
    quality=mb_search_quality(nothing,landmarks,rho,forecast.action;food=false)
    scale=quality*map["sensitivity"]["stagnation"]
    (;method=forecast.method,quality,found,evidence=(scale*forecast.expected,found ? scale : 0.))
end

function record_cue_observation!(loop,observation)
    balance=loop.forecast_balances[observation.method]
    balance["cue_seen"]=get(balance,"cue_seen",0.)+observation.quality
    balance["cue_found"]=get(balance,"cue_found",0.)+(observation.found ? observation.quality : 0.)
end
