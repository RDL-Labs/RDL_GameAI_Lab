# Opt-in four-house experiment. The direct return is the zero of incremental
# utility. No world site, stock, goal override, actor or replay time in the bid.
const ACORN_DETOUR=Ref(false)

function acorn_return_vector(map,home)
    if home===nothing
        home=map["goal_arrival"]["home"]["estimate"]
        home["known"] || return nothing
    end
    (home["right"],home["forward"])
end

# Path cost already includes distance, load, effort and passage risk. Credit
# only the homeward component. Without a bearing, budget a retrace to here.
function acorn_extra_work(home,stop,path_cost,span,pickup)
    change=home===nothing ? grove_norm(stop) : grove_norm(home.-stop)-grove_norm(home)
    pickup+max(0.,path_cost+change)/span
end

function acorn_detour_forecast(map,now,ref,extra,chance,H;home=nothing)
    parent=get(map["parent_mb"]["active"],"home",nothing)
    # Returning may have just been selected. The usual home navigation
    # action (and thus the first pending operation) has not run yet.
    estimate=parent===nothing ? LW.mb_parent_estimate!(map,LW.D(),"home",home) : parent["estimate"]
    band=estimate["time_forecast"]
    used=parent===nothing ? 0 : parent["actions"]
    delay=LW.time_forecast_residual(band,used+extra)-LW.time_forecast_residual(band,used)
    anxiety=LW.food_anxiety(get(map,"food_security",nothing))
    value=LW.acquisition_value(map,"pickup",ref,extra,0.,anxiety)
    # Separate the acquisition score into conditional reward and unconditional
    # cost. A miss also spends time. Do not charge an already overdue return.
    support=LW.acquisition_value(map,"pickup",ref,0.,0.,anxiety)
    repulsion=value.local_repulsion+value.method_repulsion
    reward=support.score+repulsion
    costs=(;travel=max(0.,support.score-value.score),delay,repulsion,residual=log1p(H))
    args=(map["actor"],now,extra,:acquisition)
    via=LW.OutcomeForecast(args...,(LW.OutcomeBranch(:pickup,chance;gains=(food=reward,)),
        LW.OutcomeBranch(:miss,1-chance));costs)
    direct=LW.OutcomeForecast(args...,(LW.OutcomeBranch(:home,1.),))
    comparison=LW.compare_outcomes(via,direct)
    (;chance,reward,extra,used,upper=band["upper_seconds"],costs,H,gain=comparison.gain_difference,cost=comparison.additional_cost,
        expected=comparison.advantage)
end

function acorn_detour_offer(map,food,move,home,body,load,yaw,now,receipt,obstacles,structures,prior)
    ref=food["ref"]
    relation=grove_relation(map)
    relation===nothing && return
    chance=LW.processing_relation_forecast(relation).probability
    continuing=prior!==nothing && prior.ref==ref && prior.trial["last_us"]==now-GROVE_SECOND
    # Speculation must not advance the parent's or a losing child's route.
    arrival=continuing ? deepcopy(prior.arrival) : LW.goal_arrival_state()
    continuing && LW.goal_arrival_advance!(arrival,receipt)
    LW.goal_arrival_update!(arrival,food,ref,1.,now)
    arrival["mode"]=="approach" || return
    H=max(arrival["H"],continuing ? prior.trial["H"] : 0.)
    work=get(food,"acquisition_seconds",1.)
    # A camera track is not an index into the world's lost cargo table.
    plan=LW.configured_food_contact(food)
    if plan===nothing
        view=get(move,"food_route_view",nothing)
        view===nothing && return
        span=LW.RDLBody.BODY_ACTION.walk_distance*(1-body.damage)*LW.body_mobility(body)
        plan=LW.D("action"=>"walk","method"=>"goal_arrival:food","goal_arrival_target"=>ref,
            "question"=>"target_nearer")
        LW.configured_food_stride!(plan,arrival,food,view,yaw,span,load,now;
            obstacles,structures,damage=body.damage) || return
        stride=plan["food_stride"]
        plan["direction"]=argmin(abs.(LW.ANGLES.-stride.angle))-1
        stop=grove_turn(last(arrival["food_route"]["points"]),-yaw)
        extra=acorn_extra_work(acorn_return_vector(map,home),stop,stride.cost,span,work)
        duration=arrival["food_route"]["trial"]["forecast"]+work
        chance*=stride.chance
        H=max(H,stride.pressure)
    else
        LW.configured_close_food_route!(arrival,"handed_off","pickup_attempt")
        extra=duration=work
    end
    plan["food_detour"]=true
    field=acorn_detour_forecast(map,now,ref,extra,chance,H;home)
    (;ref,plan,arrival,field,continuing,duration)
end

function acorn_detour_close!(a,sec,status,reason)
    child=pop!(ACORN_EYES[a],"detour",nothing)
    child===nothing && return
    pop!(ACORN_EYES[a],"fixation",nothing)
    LW.configured_close_food_route!(child.arrival,"interrupted",reason)
    LW.action_trial_close!(child.trial,status,reason)
    push!(get!(()->NamedTuple[],ACORN_STATS[a],"detour_results"),(;sec,child.ref,child.trial))
end

function acorn_detour_plan!(a,map,move,home,body,load,yaw,now,sec,receipt,obstacles,structures)
    eye=ACORN_EYES[a]
    prior=get(eye,"detour",nothing)
    offers=NamedTuple[]
    for food in move["visible"]
        haskey(food,"reach_seconds") && food["appearance"]==GroveEye.APP[2] || continue
        offer=acorn_detour_offer(map,food,move,home,body,load,yaw,now,receipt,obstacles,structures,prior)
        offer===nothing || push!(offers,offer)
    end
    isempty(offers) && return nothing
    best=LW.relational_best(o->o===nothing ? (expected=0.,) : o.field,(nothing,offers...)).candidate
    for o in offers
        push!(get!(()->NamedTuple[],ACORN_STATS[a],"detour_offers"),
            (;sec,o.ref,load,selected=o===best,o.field...))
    end
    best===nothing && return nothing
    if best.continuing
        trial=prior.trial
    else
        acorn_detour_close!(a,sec,"interrupted","different_observation")
        trial=LW.action_trial(now,best.ref,"pickup",best.duration)
    end
    eye["detour"]=(;best.ref,best.arrival,trial)
    best.plan
end

function acorn_detour_commit!(map,plan,home,now)
    @assert plan["purpose_family"]=="home"
    parent=map["parent_mb"]
    # Just like ordinary navigation, open the selected return before a
    # child spends its first step. Never give the child a food parent.
    if parent["last_goal"]!="home" || !haskey(parent["active"],"home")
        LW.mb_parent_begin!(map,plan,"home",home,now)
    end
end

function acorn_detour_step!(a,map,sec,now,plan,status,energy)
    child=ACORN_EYES[a]["detour"]
    LW.action_trial_step!(child.trial,1.,max(0.,energy);now)
    state=map["parent_mb"]
    parent=state["active"]["home"]
    push!(get!(()->NamedTuple[],ACORN_STATS[a],"detour_steps"),
        (;sec,child.ref,action=plan["action"],status,family=plan["purpose_family"],parent=state["last_goal"],
            started=parent["started_us"],actions=parent["actions"],spent=parent["energy"]))
    if plan["action"]=="pickup"
        acorn_detour_close!(a,sec,status=="picked_up" ? "achieved" : "failed",status)
    end
end
