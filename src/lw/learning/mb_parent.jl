# Sensitivity is independent of rho; actor-specific fixed gains, not learned yet.
include("time_forecast.jl")
function mb_sensitivity(values=D())
    out=D(k=>1. for k in ("delay","stagnation","energy","contradiction"))
    for (k,v) in pairs(values)
        check(haskey(out,k) && v isa Real && !(v isa Bool) && isfinite(v) && 0<v<=16,"mb_sensitivity")
        out[k]=Float64(v)
    end
    out
end
mb_response(s,key,residual)=s["sensitivity"][key]*max(0.,Float64(residual))
include("mb_plan_budget.jl")

# Parent MB estimates: bounded learned episodes, bootstrapped only when experience is absent.
mb_parent_state()=D("models"=>D(),"active"=>D(),"records"=>Any[],"evaluated"=>0,"within_estimate"=>0,"H_requested"=>0,"successes"=>0,"last_goal"=>nothing)
function mb_parent_complete!(s,goal,a,reason)
    get(a,"completion_accounted",false) && return
    a["actions"]>0 || return
    mb_parent_learn!(s,goal,a,true,reason)
    model=s["parent_mb"]["models"][a["estimate"]["model"]]
    model["completed"]+=1;model["samples"]+=1
    delta=a["actions"]-model["actions_mean"]
    model["actions_mean"]+=delta/model["samples"]
    model["actions_m2"]+=delta*(a["actions"]-model["actions_mean"])
    s["parent_mb"]["successes"]+=1;a["completion_accounted"]=true
end
# A parent retains its purpose, but changes the question and frozen forecast.
# Save the parent's pressure; the local question returns only a Boolean outcome.
function mb_parent_arrival_sync!(s,loop,goal,now)
    arrival=s["goal_arrival"][goal];parent=s["parent_mb"]
    modes=get!(parent,"modes",D())
    m=get!(modes,goal,D("mode"=>"search","entry"=>0,"completed"=>0,"saved_H"=>0.,"suspended"=>nothing,"events"=>Any[]))
    completed=get(arrival,"completed",0)
    finished=completed>m["completed"]
    m["completed"]=completed
    if m["mode"]=="approach" && (finished || arrival["mode"]!="approach" || arrival["entries"]!=m["entry"])
        active=pop!(parent["active"],goal,nothing)
        if active!==nothing
            finished ? mb_parent_complete!(s,goal,active,"arrival_confirmed") : mb_parent_learn!(s,goal,active,false,"arrival_mode_end")
        end
        before=loop.H
        # Modern H is an explicit ledger. Arrival recognition alone must not
        # overwrite it; bound goal evidence releases the attributable amount.
        loop.h_mode==:legacy && (loop.H=goal_result_H(m["saved_H"],finished))
        if m["suspended"]!==nothing
            m["suspended"]["actions"]+=get(m,"local_actions",0)
            m["suspended"]["energy"]+=get(m,"local_energy",0.)
        end
        if !finished
            m["suspended"]!==nothing && (parent["active"][goal]=m["suspended"])
        elseif m["suspended"]!==nothing
            # Confirmation, not merely seeing a cue, completes the original journey.
            # Include the entire approach cost even if its local trial was already closed.
            mb_parent_complete!(s,goal,m["suspended"],"journey_confirmed")
        end
        push!(m["events"],D("us"=>now,"kind"=>finished ? "arrival_confirmed" : "search_restored",
            "success"=>finished,"local_H"=>before,"saved_parent_H"=>m["saved_H"],"H_after"=>loop.H))
        m["mode"]="search";m["suspended"]=nothing;m["saved_H"]=0.
    end
    if m["mode"]=="search" && arrival["mode"]=="approach"
        active=pop!(parent["active"],goal,nothing)
        before=loop.H
        m["saved_H"]=before
        loop.h_mode==:legacy && (loop.H=0.)
        m["mode"]="approach";m["entry"]=arrival["entries"];m["suspended"]=active
        m["local_actions"]=0;m["local_energy"]=0.
        push!(m["events"],D("us"=>now,"kind"=>"arrival_question","saved_parent_H"=>before,"H_after"=>loop.H))
    end
    while length(m["events"])>64;popfirst!(m["events"]);end
end
function mb_parent_model!(s,goal,mode;route=nothing)
    key=route===nothing ? goal*":"*mode : goal*":"*mode*":"*route
    get!(s["parent_mb"]["models"],key) do
        D("id"=>key,"samples"=>0,"actions_mean"=>mode=="search" ? 128. : 16.,"actions_m2"=>0.,
          "energy_rate"=>.01,"completed"=>0,"observations"=>Any[],"censored_updates"=>0,"forecast"=>nothing)
    end
end
# Planning resolution only; movement still uses the observed geometry.
function mb_travel_seconds(distance)
    distance<=1.25 && return 1.
    distance<=8 && return 11.
    distance<=30 && return 40.
    return 32.0*ceil(distance/16)
end
function mb_parent_estimate!(s,p,goal,target;use_arrival=true)
    arrival=use_arrival && !haskey(p,"mb_path") ? get(get(s,"goal_arrival",D()),goal,nothing) : nothing
    if arrival!==nothing && arrival["mode"]=="approach"
        target=D("distance"=>hypot(arrival["estimate"]["forward"],arrival["estimate"]["right"]))
    end
    mode=haskey(p,"mb_path") ? "route" : target===nothing ? "search" : "approach"
    arrival!==nothing && arrival["mode"]=="approach" && (mode="approach")
    route=mode=="route" ? get(() -> mb_route_id(goal,p["mb_path"]),p,"mb_route") : nothing
    model=mb_parent_model!(s,goal,mode;route);n=model["samples"]
    # Child route and current observed distance are evidence, not hidden world coordinates.
    center=mode=="route" ? Float64(length(p["mb_path"])+(goal=="food" ? 1+food_viewpoint_approach(s,p["mb_path"]) : 0)) :
        mode=="approach" ? mb_travel_seconds(target["distance"]) : 128.
    baseline=center
    survival=mode=="approach" ? nothing : mb_parent_survival!(model,mode)
    prior_weight=1.;tail_mass=0.;evidence_count=0
    if survival===nothing
        spread=max(mode=="search" ? 128. : 4.,center)
        upper=max(2,ceil(Int,center+spread))
    else
        base_cost=mode=="route" ? baseline : 0.
        center=max(1.,base_cost+survival["restricted_mean"])
        prior_weight=survival["prior_weight"];tail_mass=survival["tail_mass"];evidence_count=survival["evidence_count"]
        q=survival["q80"]
        # If the 80% quantile is unidentified, keep the unobserved tail explicit and plan beyond the bound.
        tail=survival["last_observed"]
        horizon=base_cost+(q===nothing ? tail+max(4.,.25tail) : q)
        upper=max(2,ceil(Int,max(center,horizon)))
    end
    time_band=time_forecast(center;upper)
    upper=time_band["upper_seconds"]
    rate=max(.0001,model["energy_rate"])
    D(Pair{String,Any}["model"=>model["id"],"mode"=>mode,"source"=>evidence_count==0 ? "bootstrap" : "experience",
      "samples"=>n,"evidence_count"=>evidence_count,"prior_weight"=>prior_weight,"tail_mass"=>tail_mass,
      "mean_is_lower_bound"=>tail_mass>0,"baseline_actions"=>baseline,
      "expected_result"=>goal=="food" ? "acquired_food" : "confirmed_home",
      "expected_actions"=>center,"upper_actions"=>upper,"active_seconds"=>upper,"time_forecast"=>time_band,
      "expected_energy"=>center*rate,
      "energy"=>upper*rate,"energy_quantum"=>max(.01,upper*rate),
      "progress_window"=>max(8,ceil(Int,upper/4)),"expected_new_scenes"=>mode=="search" ? 1 : 0])
end

# Experimental achievement value plus bounded, signed prediction advantage.
# Evaluate the frozen episode estimate, never the model updated by this outcome.
function mb_completion_reward(e,actions,energy)
    expected_energy=get(e,"expected_energy",e["energy"]*e["expected_actions"]/e["upper_actions"])
    time_scale=max(1.,e["expected_actions"],e["upper_actions"]-e["expected_actions"])
    energy_scale=max(.01,expected_energy,e["energy"]-expected_energy)
    time_delta=(e["expected_actions"]-actions)/time_scale
    energy_delta=(expected_energy-energy)/energy_scale
    response(x)=tanh(sign(x)*max(0.,abs(x)-.1))
    advantage=.5*(response(time_delta)+response(energy_delta))
    D("value"=>1.0 + .75advantage,"achievement"=>1.,"advantage"=>advantage,
      "time_delta"=>time_delta,"energy_delta"=>energy_delta,
      "time_scale"=>time_scale,"energy_scale"=>energy_scale,"tolerance"=>.1)
end

function mb_parent_reward(s,goal,source,now)
    records=s["parent_mb"]["records"]
    isempty(records) && return nothing
    r=last(records)
    get(r,"evaluated_us",nothing)==now && r["source"]==source && r["goal"]==goal && r["resolved"]===true || return nothing
    r["completion_reward"]["value"]
end

# Movement is instrumental: reward only the net cost advantage at a completed
# purpose, using its frozen forecast. H relief is not an efficiency bonus.
function mb_parent_efficiency_reward(s,goal,source,now)
    records=s["parent_mb"]["records"]
    isempty(records) && return nothing
    r=last(records)
    get(r,"evaluated_us",nothing)==now && r["source"]==source && r["goal"]==goal && r["resolved"]===true || return nothing
    max(0.,r["completion_reward"]["advantage"])
end
function mb_parent_daily_epoch!(s,goal)
    daily=get(s,"daily_plan",nothing)
    plan=daily===nothing ? nothing : daily["active"]
    epoch=plan===nothing ? nothing : (plan["started_us"],get(plan,"plan_epoch",0))
    parent=s["parent_mb"]
    resources=get(parent,"resources",nothing)
    day_start_us=resources===nothing ? nothing : get(resources,"day_start_us",nothing)
    epoch===nothing && day_start_us===nothing && return nothing
    # Even without a daily delivery plan, the resource window ends at dawn.
    # Close the old trial at the next decision, after its last operation was evaluated.
    function end_reason(trial)
        trial===nothing && return nothing
        epoch!==nothing && get(trial,"daily_epoch",nothing)!=epoch && return "daily_plan_ended"
        day_start_us!==nothing && trial["started_us"]<day_start_us && return "day_ended"
        nothing
    end
    active=get(parent["active"],goal,nothing)
    active_reason=end_reason(active)
    if active_reason!==nothing
        mb_parent_learn!(s,goal,active,false,active_reason)
        delete!(parent["active"],goal)
    end
    modes=get(parent,"modes",nothing)
    mode=modes===nothing ? nothing : get(modes,goal,nothing)
    suspended=mode===nothing ? nothing : get(mode,"suspended",nothing)
    suspended_reason=end_reason(suspended)
    if suspended_reason!==nothing
        suspended["actions"]+=get(mode,"local_actions",0)
        suspended["energy"]+=get(mode,"local_energy",0.)
        mb_parent_learn!(s,goal,suspended,false,suspended_reason)
        mode["suspended"]=nothing;mode["local_actions"]=0;mode["local_energy"]=0.
    end
    epoch
end
# Landmark recall belongs to the current question. The loop ledger also
# contains unresolved differences of closed trials, which remain recorded.
# Settle the previous operation before calling this at the next decision.
function mb_parent_cue_H!(map,loop,goal)
    loop.h_mode==:forecast_difference || return loop.H
    mb_parent_daily_epoch!(map,goal)
    trial=get(map["parent_mb"]["active"],goal,nothing)
    trial===nothing ? 0. : get(trial,"applied_H",0.)
end
function mb_parent_candidates!(s,candidates,goal,target)
    mb_parent_daily_epoch!(s,goal)
    # Non-route candidates use the same goal/target/model in this call. Learning
    # happens before the loop; route forecasts use separate model keys. Keep the
    # reuse local so new observations/resources are reflected on the next call.
    plain_estimate=nothing;plain_budget=nothing
    for p in candidates
        if haskey(p,"mb_path")
            # A resumed route starts with the unpriced proposal, never yesterday's
            # budget penalty or this tick's return pressure.
            haskey(p,"mb_route") && (p["mb_route_base_priority"]=p["priority"])
            estimate=mb_parent_estimate!(s,p,goal,target)
            budget=mb_plan_budget(s,estimate,goal)
        else
            if plain_estimate===nothing
                plain_estimate=mb_parent_estimate!(s,p,goal,target)
                plain_budget=mb_plan_budget(s,plain_estimate,goal)
            end
            # Time-band snapshots and nested planning/return-home records
            # records belong to each candidate, never to a shared mutable dict.
            estimate=copy(plain_estimate)
            estimate["time_forecast"]=copy(plain_estimate["time_forecast"])
            budget=plain_budget===nothing ? nothing : copy(plain_budget)
        end
        p["mb_parent_estimate"]=estimate
        if budget!==nothing
            estimate["planning"]=budget
            p["priority"]-=budget["penalty"]
        end
        # Only a small estimated effort term; learned rewards and H still govern selection.
        p["priority"]-=.1log1p(estimate["upper_actions"])
    end
    candidates
end
function mb_parent_begin!(s,p,goal,target,now)
    epoch=mb_parent_daily_epoch!(s,goal)
    p["mb_parent_goal"]=goal
    estimate=get(p,"mb_parent_estimate",nothing)
    estimate===nothing && (estimate=mb_parent_estimate!(s,p,goal,target))
    if !haskey(estimate,"planning")
        budget=mb_plan_budget(s,estimate,goal)
        budget!==nothing && (estimate["planning"]=budget)
    end
    state=s["parent_mb"]
    previous=state["last_goal"]
    if previous!==nothing && previous!=goal && haskey(state["active"],previous)
        mb_parent_learn!(s,previous,state["active"][previous],false,"purpose_switch")
    end
    state["last_goal"]=goal
    if !haskey(state["active"],goal)
        frame=s["current"]
        state["active"][goal]=D("estimate"=>deepcopy(estimate),"started_us"=>now,"last_us"=>now,
            "actions"=>0,"energy"=>0.,"scenes"=>frame===nothing ? String[] : [frame.key],
            "learned_actions"=>0,"paused"=>false,"child_debt"=>0,"charged"=>0,"last_source"=>nothing,"last_increment"=>0,"daily_epoch"=>epoch)
    end
end
function mb_parent_local_cost!(s,goal,energy)
    m=get(get(s["parent_mb"],"modes",D()),goal,nothing)
    if m!==nothing && get(m,"mode",nothing)=="approach"
        m["local_actions"]=get(m,"local_actions",0)+1
        m["local_energy"]=get(m,"local_energy",0.)+max(0.,energy)
    end
end
function mb_parent_record!(s,p,energy,now)
    goal=get(p,"mb_parent_goal",nothing)
    if get(p,"incidental_item",false) || get(p,"food_detour",false)
        # Optional collection spends the current purpose's budget without starting
        # a new parent trial or allowing its outcome to stand for goal completion.
        previous=s["parent_mb"]["last_goal"]
        goal=get(p,"purpose_family",nothing)==previous ? previous : nothing
        a=goal===nothing ? nothing : get(s["parent_mb"]["active"],goal,nothing)
        if a!==nothing
            a["paused"]=false
            a["actions"]+=1;a["energy"]+=max(0.,energy)
            mb_parent_local_cost!(s,goal,energy)
            # Keep the last parent operation binding. The next ordinary parent
            # evaluation sees all accumulated costs against the same estimate.
            return
        end
        goal=nothing
    end
    if goal===nothing
        previous=s["parent_mb"]["last_goal"]
        a=previous===nothing ? nothing : get(s["parent_mb"]["active"],previous,nothing)
        if a!==nothing && !a["paused"]
            mb_parent_learn!(s,previous,a,false,"pause");a["paused"]=true
        end
        return
    end
    a=get(s["parent_mb"]["active"],goal,nothing);a===nothing && return
    a["paused"]=false
    a["actions"]+=1;a["energy"]+=max(0.,energy);a["last_us"]=now
    mb_parent_local_cost!(s,goal,energy)
end
function mb_parent_release(s,goal,source,now)
    records=s["parent_mb"]["records"]
    isempty(records) && return nothing
    record=last(records)
    get(record,"evaluated_us",nothing)==now && record["source"]==source && record["goal"]==goal && record["resolved"]===true || return nothing
    get(record,"H_release",0.)
end
function mb_parent_H_increment!(s,goal,source,resolved,now;child_increment=0)
    state=s["parent_mb"];a=get(state["active"],goal,nothing)
    (a===nothing || source!="op:$(a["last_us"]):$(s["actor"])" || now!=a["last_us"]+1_000_000) && return nothing
    a["last_source"]==source && return a["last_increment"]
    a["last_source"]=source;e=a["estimate"];frame=s["current"]
    if frame!==nothing && !(frame.key in a["scenes"]) && length(a["scenes"])<64
        push!(a["scenes"],frame.key)
    end
    window=e["progress_window"]
    time_band=get!(() -> time_forecast(e["expected_actions"];upper=e["upper_actions"]),e,"time_forecast")
    delay=mb_response(s,"delay",time_forecast_residual(time_band,a["actions"])*time_band["center_seconds"]/window)
    stagnation=e["expected_new_scenes"]>0 && length(a["scenes"])<2 ? mb_response(s,"stagnation",a["actions"]/window-1) : 0
    excess=mb_response(s,"energy",(a["energy"]-e["energy"])/e["energy_quantum"])
    a["child_debt"]+=max(0,child_increment)
    planning_pressure=mb_plan_pressure(s,a,now)
    debt=max(delay,stagnation,excess,a["child_debt"],planning_pressure)
    increment=resolved===true ? 0 : max(0,debt-a["charged"])
    a["applied_H"]=get(a,"applied_H",0.)+increment
    a["charged"]=max(a["charged"],debt);a["last_increment"]=increment
    state["evaluated"]+=1;state["within_estimate"]+=Int(debt==0 && resolved!==true);state["H_requested"]+=increment
    record=D("source"=>source,"goal"=>goal,"evaluated_us"=>now,"estimate"=>copy(e),"actions"=>a["actions"],"energy"=>a["energy"],
        "sensitivity"=>copy(s["sensitivity"]),"scenes"=>length(a["scenes"]),"delay"=>delay,"stagnation"=>stagnation,"energy_excess"=>excess,
        "child_debt"=>a["child_debt"],"planning_pressure"=>planning_pressure,"increment"=>increment,"resolved"=>resolved)
    record["completion_reward"]=resolved===true ? mb_completion_reward(e,a["actions"],a["energy"]) : nothing
    record["H_release"]=resolved===true ? get(a,"applied_H",0.) : 0.
    if resolved===true
        mode=get(get(state,"modes",D()),goal,nothing)
        suspended=mode===nothing ? nothing : get(mode,"suspended",nothing)
        if suspended!==nothing && suspended!==a && !get(suspended,"H_release_claimed",false)
            record["H_release"]+=get(suspended,"applied_H",0.)
            suspended["H_release_claimed"]=true
        end
    end
    push!(state["records"],record);length(state["records"])>64 && popfirst!(state["records"])
    if resolved!==true && a["actions"]>=max(32,2a["learned_actions"])
        mb_parent_learn!(s,goal,a,false,"unfinished")
    end
    if resolved===true
        mb_parent_complete!(s,goal,a,"completed")
        delete!(state["active"],goal)
    end
    increment
end
