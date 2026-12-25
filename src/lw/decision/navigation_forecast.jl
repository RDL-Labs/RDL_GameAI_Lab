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

# A landmark is chosen before the destination is visible. Its local question
# is whether the next look will reveal the goal, not whether we have arrived.
# The method key is already scoped to the actor and food/home loop.
function cue_forecast(loop,map,plan,family,now)
    loop.h_mode==:forecast_difference && haskey(plan,"cue_kind") &&
        get(plan,"question",nothing)=="target_observed" && !get(plan,"gradient_roll",false) || return nothing
    choice=family=="food" ? acquisition_choice(map) : nothing
    ref=choice===nothing ? nothing : get(choice,"ref",nothing)
    method=plan["method"]
    balance=get(loop.forecast_balances,method,nothing)
    seen=balance===nothing ? 0. : get(balance,"cue_seen",0.)
    found=balance===nothing ? 0. : get(balance,"cue_found",0.)
    expected=(SEARCH_PLACE_RULES.prior+found)/(1+seen)
    (;method,family,ref,action=plan["action"],now,expected)
end

# Read before acquisition_preview! adds this observation to known_sources.
# A missing observation, an interrupted operation or a stale view is unknown.
function cue_observation(map,pending,move,landmarks,home,rho,now)
    forecast=get(pending,:cue_forecast,nothing)
    forecast===nothing && return nothing
    pending.status=="performed" && pending.family==forecast.family &&
        now==forecast.now+1_000_000 && map["current_us"]==now &&
        get(landmarks,"source",nothing)=="ob:$now:$(map["actor"])" || return nothing
    forecast.family=="food" && !haskey(move,"food_coverage") && return nothing
    found=if forecast.family=="home"
        home!==nothing
    elseif forecast.ref!==nothing
        any(v->v["ref"]==forecast.ref,move["visible"])
    else
        acquisition=get(map,"acquisition",nothing)
        known=acquisition===nothing ? nothing : get(acquisition,"known_sources",nothing)
        any(v->get(v,"acquisition","pickup")=="pickup" &&
            (known===nothing || !haskey(known,v["ref"])),move["visible"])
    end
    # A truncated food list cannot rule out the sought source.
    forecast.family=="food" && !found && move["food_coverage"]!="complete" && return nothing
    quality=mb_search_quality(move,landmarks,rho,forecast.action;food=forecast.family=="food")
    scale=quality*map["sensitivity"]["stagnation"]
    (;method=forecast.method,quality,found,evidence=(scale*forecast.expected,found ? scale : 0.))
end

function record_cue_observation!(loop,observation)
    balance=loop.forecast_balances[observation.method]
    balance["cue_seen"]=get(balance,"cue_seen",0.)+observation.quality
    balance["cue_found"]=get(balance,"cue_found",0.)+(observation.found ? observation.quality : 0.)
end
