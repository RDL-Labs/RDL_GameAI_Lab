# The target is an address in the actor's odometry grid, not a world location.
# It is the same address whose novelty contributed to the selected movement.
mb_patch_state()=D("active"=>nothing,"started"=>0,"continued"=>0,"achieved"=>0,
    "interrupted"=>0,"handed_off"=>0,"reviews"=>0,"reselected"=>0,"review"=>false)

function mb_patch_close!(state,status,reason)
    trial=state["active"]
    trial===nothing && return
    action_trial_close!(trial,status,reason) || return
    state[status]+=1
    state["last"]=trial
    state["active"]=nothing
    state["review"]=false
end

function mb_patch_vector(grid,trial)
    dx=trial["right"]-grid["right"]
    dz=trial["forward"]-grid["forward"]
    (distance=hypot(dx,dz),angle=wrap_angle(atand(dx,dz)-grid["heading"]))
end

function mb_patch_lookup(memory)
    resistance=get(memory,"food_search_resistance",nothing)
    resistance===nothing ? nothing : get(resistance,"patch_goal",nothing)
end

function mb_patch_pause!(memory)
    state=mb_patch_lookup(memory)
    state===nothing || mb_patch_close!(state,"interrupted","inactive")
end

# Only independent exploration can hold a patch; a food sighting, another
# acquisition method or an already selected task hands control back immediately.
function mb_patch_continue!(memory,move,now,methods)
    state=mb_patch_lookup(memory)
    state===nothing && return nothing
    trial=state["active"]
    trial===nothing && return nothing
    # Ground methods may have been pruned during the new observation.
    if !haskey(methods,trial["method"])
        mb_patch_close!(state,"interrupted","method_expired")
        return nothing
    end
    context=mb_search_frontier_context(memory,"food",nothing,move,now)
    if context===nothing || !isempty(move["visible"]) || trial["last_us"]!=now
        mb_patch_close!(state,"interrupted","observation_or_scope_changed")
        return nothing
    end
    delta=mb_patch_vector(context.grid,trial)
    # Compare predicted completion (including remaining travel) to the frozen
    # time band. A turn to avoid a tree can spend some of the original margin.
    projected=trial["elapsed"]+delta.distance/trial["stride"]
    trial["H"]=time_forecast_residual(trial["time_forecast"],projected)
    reason=execution_review_reason(trial["execution"],now;elapsed_seconds=projected)
    if reason!==nothing
        state["review"]=true
        state["reviews"]+=1
        return nothing
    end
    rows=trial["action"]=="run" ? move["run_rows"] : move["energy"]["rows"]
    # Discrete fallback for steer_structure! must be a currently feasible ray.
    direction=nothing
    best_gap=Inf
    for (i,row) in enumerate(rows)
        row["status"]=="performed" && row["distance"]>0 || continue
        gap=abs(wrap_angle(ANGLES[i]-delta.angle))
        if gap<best_gap
            best_gap=gap
            direction=i-1
        end
    end
    if direction===nothing
        mb_patch_close!(state,"interrupted","no_feasible_step")
        return nothing
    end
    state["continued"]+=1
    D("method"=>trial["method"],"action"=>trial["action"],"question"=>"movement_progress",
      "direction"=>direction,"steering_angle"=>delta.angle,"frontier_goal"=>trial["key"],
      "selection_mode"=>"continued","frontier_continued"=>true)
end

# Bind only the final selection, after other tasks have had a chance to take over.
function mb_patch_bind!(memory,move,plan,now,eligible)
    get(plan,"frontier_continued",false) && return
    resistance=get(memory,"food_search_resistance",nothing)
    resistance===nothing && return
    state=get(resistance,"patch_goal",nothing)
    evidence=get(plan,"mb_search_resistance",nothing)
    key=eligible && evidence!==nothing && get(evidence,"unknown",0.)==1. &&
        plan["action"] in ("walk","run") && get(plan,"direction",nothing) isa Integer ? get(evidence,"cell",nothing) : nothing
    if state!==nothing && state["active"]!==nothing
        trial=state["active"]
        if trial["key"]==key && state["review"]
            # Reselecting the same destination must not erase its cost or H.
            projected=trial["elapsed"]+mb_patch_vector(resistance["frontier"],trial).distance/trial["stride"]
            execution_reconsidered!(trial["execution"],now;elapsed_seconds=projected)
            trial["method"]=plan["method"]
            trial["action"]=plan["action"]
            state["review"]=false
            state["reselected"]+=1
            plan["frontier_goal"]=key
            return
        end
        if !isempty(move["visible"])
            mb_patch_close!(state,"handed_off","food_visible")
        else
            mb_patch_close!(state,"interrupted",state["review"] ? "reconsidered" : "other_task")
        end
    end
    key===nothing && return
    grid=resistance["frontier"]
    mb_search_cell(grid)==key && return
    rows=plan["action"]=="run" ? move["run_rows"] : move["energy"]["rows"]
    row=rows[plan["direction"]+1]
    stride=row["distance"]
    row["status"]=="performed" && stride>0 || return
    ix,iz=parse.(Int,split(key,','))
    right=ix*SEARCH_FRONTIER_RULES.cell_lw
    forward=iz*SEARCH_FRONTIER_RULES.cell_lw
    seconds=hypot(right-grid["right"],forward-grid["forward"])/stride
    state=get!(mb_patch_state,resistance,"patch_goal")
    state["started"]+=1
    trial=action_trial(state["started"],key,"enter_search_patch",seconds)
    trial["execution"]=execution_commitment(key,now,seconds;forecast=trial["time_forecast"])
    trial["stride"]=stride
    trial["right"]=right
    trial["forward"]=forward
    trial["method"]=plan["method"]
    trial["action"]=plan["action"]
    state["active"]=trial
    plan["frontier_goal"]=key
end

# Called after updating odometry. Entering a patch ends only this movement;
# the next observation supplies the food evidence, even on the arrival step.
function mb_patch_receipt!(memory,plan,receipt,energy)
    resistance=memory["food_search_resistance"]
    state=resistance["patch_goal"]
    trial=state["active"]
    (trial===nothing || trial["key"]!=plan["frontier_goal"]) && return
    action_trial_step!(trial,(receipt["after_us"]-receipt["before_us"])/1e6,energy;now=receipt["after_us"]) || return
    if mb_search_cell(resistance["frontier"])==trial["key"]
        mb_patch_close!(state,"achieved","entered")
    elseif receipt["status"]!="performed" || receipt["action"]!=trial["action"]
        mb_patch_close!(state,"interrupted","movement_unavailable")
    end
end
