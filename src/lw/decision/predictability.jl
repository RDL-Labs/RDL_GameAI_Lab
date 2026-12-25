# Owner-observed provision trips. No world lookups, forced night return, new
# choice draw, or child-H transfer. Forecast accounting/learning is shared with
# the local probe; the runtime adapter supplies observed facts and recalled MBs.
include("../learning/predictability_model.jl")
const PREDICTABILITY_RUNTIME_RULES=(unknown_return_seconds=128.,unknown_food_seconds=128.,
    initial_spread=.5,initial_energy_rate=.001,home_contact_radius=1.25,records=128,closed_trials=64,
    coping_limit=.9)

function predictability_state!(map;enabled=true)
    enabled || return nothing
    get!(map,"predictability") do
        D("enabled"=>true,"mind"=>PredictabilityProbe.Mind(map["actor"]),"pending"=>nothing,
          "active"=>nothing,"at_home"=>nothing,"home"=>nothing,"phase"=>nothing,"now"=>0,
          "day_us"=>0,"night_start_us"=>0,"last_result_us"=>nothing,"last_closed_us"=>-1,
          "decisions"=>Any[],"trips"=>Any[],"closed_ids"=>String[],
          "evaluations"=>0,"start_evaluations"=>0,"continuation_evaluations"=>0,
          "departures"=>0,"returns"=>0,"interruptions"=>0,"learning_updates"=>0,
          "last_observed_inside_us"=>nothing)
    end
end
function predictability_log!(rows,row)
    push!(rows,row);length(rows)>PREDICTABILITY_RUNTIME_RULES.records && popfirst!(rows)
end
function predictability_snapshot(map)
    state=get(map,"predictability",nothing);state===nothing && return nothing
    mind=state["mind"]
    D("enabled"=>true,"scope"=>"observed provision trip; elapsed time and active-action effort",
      "evaluations"=>state["evaluations"],"start_evaluations"=>state["start_evaluations"],
      "continuation_evaluations"=>state["continuation_evaluations"],"departures"=>state["departures"],
      "returns"=>state["returns"],"interruptions"=>state["interruptions"],
      "learning_updates"=>state["learning_updates"],"active"=>deepcopy(state["active"]),
      "pending"=>deepcopy(state["pending"]),"decisions"=>deepcopy(state["decisions"]),
      "trips"=>deepcopy(state["trips"]),
      "models"=>D(key=>PredictabilityProbe.context_snapshot(mind,key) for key in sort(collect(keys(mind.contexts)))))
end

function predictability_prune!(state)
    mind=state["mind"]
    while length(state["closed_ids"])>PREDICTABILITY_RUNTIME_RULES.closed_trials
        id=popfirst!(state["closed_ids"]);trial=pop!(mind.trials,id)
        for receipt in keys(trial.receipts);delete!(mind.receipts,receipt);end
    end
    # Closed IDs are never reusable: runtime starts require a later timestamp
    # than last_closed_us, and only the one current active trial can receive data.
end
function predictability_close!(map,now,completed,reason)
    state=get(map,"predictability",nothing);state===nothing && return
    active=state["active"];active===nothing && return
    now<=state["last_closed_us"] && return
    mind=state["mind"];id=active["id"];trial=mind.trials[id]
    elapsed=max(0.,(now-active["started_us"])/1e6)
    # This loss proxy is the owner's measured active-action expenditure only.
    # Lack of a visible hazard never becomes a safe/no-damage observation.
    loss=active["energy"]/active["meal_energy"]
    status=completed ? :achieved : :interrupted
    updated=PredictabilityProbe.observe!(mind,id,id*":terminal";owner=map["actor"],
        context_key=active["context"],status,seconds=elapsed,loss,loss_observed=true)
    state[completed ? "returns" : "interruptions"]+=1
    state["learning_updates"]+=Int(updated)
    predictability_log!(state["trips"],merge(copy(active),D("ended_us"=>now,"status"=>string(status),
        "reason"=>reason,"elapsed_seconds"=>elapsed,"observed_effort"=>loss,
        "frozen"=>trial.frozen,"after"=>PredictabilityProbe.context_snapshot(mind,active["context"]))))
    push!(state["closed_ids"],id);state["last_closed_us"]=now
    state["active"]=nothing;state["pending"]=nothing
    predictability_prune!(state)
end

function predictability_perceive!(map,home,at_home,phase,now,day_us,night_start_us)
    state=get(map,"predictability",nothing);state===nothing && return
    state["home"]=home===nothing ? nothing : D("distance"=>home["distance"])
    state["phase"]=phase;state["now"]=now;state["day_us"]=day_us;state["night_start_us"]=night_start_us
    at_home && (state["last_observed_inside_us"]=now)
    distance_memory=get(map,"home_distance",nothing)
    odometry_outside=distance_memory!==nothing && get(distance_memory,"known",false) &&
        hypot(distance_memory["forward"],distance_memory["right"])-distance_memory["uncertainty"]>
            PREDICTABILITY_RUNTIME_RULES.home_contact_radius
    observed_outside=home!==nothing && home["distance"]>PREDICTABILITY_RUNTIME_RULES.home_contact_radius
    active=state["active"]
    if active!==nothing && at_home
        predictability_close!(map,now,true,"observed_home_contact")
    elseif active===nothing && !at_home && (observed_outside || odometry_outside) && state["pending"]!==nothing &&
            get(state["pending"],"execution",nothing)!==nothing
        # A lost home image is unknown, not evidence of departure. Start only
        # after an actual provisioning operation AND an owned outside observation.
        # A provision candidate can lose to a house/social/rest action later in
        # the same tick; selecting it alone does not establish an outing.
        pending=state["pending"]
        if now>state["last_closed_us"]
            id=string(map["actor"],":provision:",now)
            trial=PredictabilityProbe.start_trial!(state["mind"],id,pending["context"];
                coping=pending["coping"],possible_loss=pending["assessment_loss"],uncertainty=pending["uncertainty"],forecast_seconds=pending["seconds"])
            # Candidate selection and actual departure can be separated by
            # another task. The model has not learned in between; preserve the
            # selected forecast and record the confirmation delay explicitly.
            state["active"]=D("id"=>id,"context"=>pending["context"],"started_us"=>pending["us"],
                "departed_us"=>now,"departure_evidence"=>observed_outside ? "observed_home_distance" : "home_odometry_lower_bound",
                "selected_us"=>pending["us"],"confirmation_delay_seconds"=>(now-pending["us"])/1e6,
                "energy"=>get(pending,"energy",0.),"meal_energy"=>pending["meal_energy"],"forecast"=>deepcopy(pending),
                "departure_execution"=>deepcopy(pending["execution"]),
                "fear"=>trial.frozen.fear,"learning_rate"=>trial.frozen.learning_rate)
            state["departures"]+=1;state["pending"]=nothing
        end
    end
    state["at_home"]=at_home
    nothing
end
function predictability_provision_execution(plan)
    plan!==nothing && get(plan,"purpose_family",nothing)=="food" &&
        get(plan,"action",nothing) in ("walk","run","scan","pickup","recover","fish") &&
        !get(plan,"configured_observation",false) && !get(plan,"safety",false) &&
        !get(plan,"incidental_item",false) && !get(plan,"symbol_meeting",false) &&
        !haskey(plan,"house_target") && !haskey(plan,"camp_trade_target")
end
function predictability_cancel_pending!(state,now,reason;execution=nothing)
    pending=state["pending"];pending===nothing && return
    predictability_log!(state["decisions"],D("scope"=>"pending_cancelled","us"=>now,
        "context"=>pending["context"],"selected_us"=>pending["us"],"reason"=>reason,"execution"=>execution))
    state["pending"]=nothing
end
function predictability_pause!(map,now;home_evidence=nothing,reason="cognition_paused")
    state=get(map,"predictability",nothing);state===nothing && return
    predictability_cancel_pending!(state,now,reason)
    # Sleep/rest outside is not a successful return. The frozen round trip stays
    # open until an owned home result or a genuinely terminal interruption.
    home_evidence!==nothing && predictability_close!(map,now,true,home_evidence)
    nothing
end
function predictability_result!(map,energy,now;collapsed=false,plan=nothing,status=nothing,home_evidence=nothing)
    state=get(map,"predictability",nothing);state===nothing && return
    previous=state["last_result_us"]
    previous!==nothing && now<=previous && return
    state["last_result_us"]=now
    active=state["active"]
    active!==nothing && (active["energy"]+=max(0.,Float64(energy)))
    if active===nothing && state["pending"]!==nothing && plan!==nothing
        execution=D("us"=>now,"action"=>get(plan,"action",nothing),"method"=>get(plan,"method",nothing),
            "purpose_family"=>get(plan,"purpose_family",nothing),"configured_rule"=>get(plan,"configured_rule",nothing),"status"=>status)
        if predictability_provision_execution(plan)
            state["pending"]["execution"]=execution
            state["pending"]["energy"]=get(state["pending"],"energy",0.)+max(0.,Float64(energy))
        else
            predictability_cancel_pending!(state,now,"executed_other_purpose";execution)
        end
    end
    if collapsed
        predictability_cancel_pending!(state,now,"body_incapacitated")
        predictability_close!(map,now,false,"body_incapacitated")
    else
        if home_evidence===nothing && plan!==nothing && status=="performed"
            home_evidence=get(plan,"action",nothing)=="deposit" ? "performed_home_deposit" :
                get(plan,"method",nothing)=="personal_house_rest" ? "known_house_arrival" : nothing
        end
        # Consume the operation cost before closing. A second pause/observation
        # receipt sees no active trial and cannot learn or charge it twice.
        home_evidence!==nothing && predictability_pause!(map,now+1_000_000;home_evidence,reason="home_operation_completed")
    end
    nothing
end

function predictability_baseline(map,security;food_estimate=acquisition_choice(map))
    choice=food_estimate
    estimate=security===nothing ? nothing : get(security,"estimate",nothing)
    technique=choice===nothing ? "explore" : get(choice,"technique","explore")
    ref=choice===nothing ? nothing : get(choice,"ref",nothing)
    # acquire_seconds excludes cooking and its already-priced return. Remembered
    # sources without a split use their existing coarse acquisition prior.
    food_seconds=choice===nothing ? (estimate===nothing ? PREDICTABILITY_RUNTIME_RULES.unknown_food_seconds : estimate["search_seconds"]) :
        get(choice,"acquire_seconds",choice["seconds"])
    daily=get(map,"daily_plan",nothing)
    back=daily===nothing ? D("seconds"=>PREDICTABILITY_RUNTIME_RULES.unknown_return_seconds,"source"=>"bootstrap") :
        mb_daily_estimate(daily,"return",PREDICTABILITY_RUNTIME_RULES.unknown_return_seconds)
    # This is recalled return experience, never current home distance (zero at
    # camp) and never an invented reverse edge from the outward path.
    seconds=max(1.,Float64(food_seconds))+max(1.,Float64(back["seconds"]))
    meal=security===nothing ? RDLBody.MEAL_ENERGY : get(security,"meal_energy",RDLBody.MEAL_ENERGY)
    energy=estimate===nothing ? PREDICTABILITY_RUNTIME_RULES.initial_energy_rate*seconds : max(0.,get(estimate,"search_energy",0.))
    (technique=technique,ref=ref,seconds=seconds,meal_energy=max(eps(),Float64(meal)),
        effort=energy/max(eps(),Float64(meal)),return_source=back["source"])
end
function predictability_until_night(state,now,day_us)
    max(0.,(state["night_start_us"]-mod(now,day_us))/1e6)
end
function predictability_forecast!(map,security,now,day_us;food_estimate=acquisition_choice(map))
    state=get(map,"predictability",nothing);state===nothing && return nothing
    baseline=predictability_baseline(map,security;food_estimate)
    until_night=predictability_until_night(state,now,day_us)
    # First inspect the owned daylight model, then switch at most once to the
    # night context. Learned delays can expose the return to night; do not run
    # an oscillating day/night fixed-point iteration when their estimates differ.
    day_key=string(baseline.technique,":",something(baseline.ref,"unknown"),":daylight")
    mind=state["mind"]
    day_seconds=haskey(mind.contexts,day_key) ? max(baseline.seconds,PredictabilityProbe.context_snapshot(mind,day_key).seconds) : baseline.seconds
    condition=day_seconds>until_night ? :night_exposure : :daylight
    key=string(baseline.technique,":",something(baseline.ref,"unknown"),":",condition)
    if !haskey(mind.contexts,key)
        PredictabilityProbe.add_context!(mind,key;origin="home",destination="home",condition,
            nominal_seconds=condition==:night_exposure ? day_seconds : baseline.seconds,expected_loss=baseline.effort,
            spread_ratio=PREDICTABILITY_RUNTIME_RULES.initial_spread,source=:owned_provision_prior)
    end
    snapshot=PredictabilityProbe.context_snapshot(mind,key)
    # Current observed travel demand still matters; a remembered shorter journey
    # cannot erase new evidence. This changes planning, never the active trial.
    seconds=max(baseline.seconds,snapshot.seconds)
    margin=max(snapshot.nominal_seconds*snapshot.spread_ratio,
        max(0.,snapshot.lower_bound_seconds-snapshot.seconds))
    uncertainty=snapshot.uncertainty
    coping=min(PREDICTABILITY_RUNTIME_RULES.coping_limit,
        snapshot.completed/(1+snapshot.completed)*(1-min(1.,snapshot.spread_ratio)))
    night_loss=mind.rules.deadline_cost*max(0.,seconds+margin-until_night)*(1-coping)
    assessment=PredictabilityProbe.fear_assessment(uncertainty,snapshot.loss+night_loss,coping;rules=mind.rules)
    # Existing provisioning already charges log1p(search energy / meal energy).
    # Replace only that prediction's difference; do not charge both full costs.
    effort_delta=log1p(snapshot.loss)-log1p(baseline.effort)
    forecast=D("us"=>now,"context"=>key,"technique"=>baseline.technique,"site_ref"=>baseline.ref,
        "condition"=>string(condition),"seconds"=>seconds,"model_seconds"=>snapshot.seconds,
        "baseline_seconds"=>baseline.seconds,"margin_seconds"=>margin,"until_night_seconds"=>until_night,
        "night_loss"=>night_loss,"effort_delta"=>effort_delta,"expected_effort"=>snapshot.loss,
        "coping"=>coping,"uncertainty"=>uncertainty,"fear"=>assessment.fear,
        "learning_rate"=>assessment.learning_rate,"assessment_loss"=>snapshot.loss+night_loss,
        "meal_energy"=>baseline.meal_energy,"return_source"=>baseline.return_source)
    state["evaluations"]+=1
    forecast
end
function predictability_start_adjust!(map,security,candidates,now,day_us;food_estimate=acquisition_choice(map))
    forecast=predictability_forecast!(map,security,now,day_us;food_estimate);forecast===nothing && return nothing
    state=map["predictability"];state["start_evaluations"]+=1
    outing=only(filter(row->row["method"]=="provision_outing",candidates))
    outing["priority"]-=forecast["effort_delta"]+forecast["night_loss"]
    outing["predictability"]=forecast
    forecast
end
function predictability_selected!(map,forecast,outing,now;scope="provision_start")
    state=get(map,"predictability",nothing);state===nothing && return
    if state["active"]===nothing
        pending=state["pending"]
        if !outing || forecast===nothing
            predictability_cancel_pending!(state,now,"selected_other_purpose")
        elseif pending===nothing || pending["context"]!=forecast["context"] || get(pending,"execution",nothing)===nothing
            state["pending"]=merge(deepcopy(forecast),D("energy"=>0.,"execution"=>nothing))
        end
    end
    forecast===nothing && return
    predictability_log!(state["decisions"],merge(copy(forecast),D("scope"=>scope,"outing"=>outing,"selected_us"=>now)))
end
# Finish pricing the actual child before its first step. Preserve an already
# executed/active outing's frozen prediction even when the child later changes.
function predictability_bind_acquisition!(map,now,day_us)
    state=map["predictability"]
    pending=state["pending"]
    (state["active"]!==nothing || pending===nothing || get(pending,"execution",nothing)!==nothing) && return
    choice=acquisition_choice(map)
    choice===nothing && return
    pending["technique"]==choice["technique"] && pending["site_ref"]==choice["ref"] && return
    forecast=predictability_forecast!(map,get(map,"food_security",nothing),now,day_us)
    predictability_selected!(map,forecast,true,now;scope="acquisition_commit")
end
function predictability_daily_adjust!(map,food,back,at_home,now,day_us;food_estimate=acquisition_choice(map))
    state=get(map,"predictability",nothing);state===nothing && return nothing
    security=get(map,"food_security",nothing)
    active=state["active"]
    forecast=active===nothing ? predictability_forecast!(map,security,now,day_us;food_estimate) : deepcopy(active["forecast"])
    state["continuation_evaluations"]+=1
    until_night=predictability_until_night(state,now,day_us)
    elapsed=active===nothing ? 0. : (now-active["started_us"])/1e6
    remaining=max(food["seconds"]+back["seconds"],forecast["seconds"]-elapsed)
    # Current-home return alternative uses its own observed/recalled estimate.
    # Its nighttime cost is not the whole outward trip's cost or child H.
    return_coping=state["home"]===nothing ? forecast["coping"] : 1.
    continue_loss=state["mind"].rules.deadline_cost*max(0.,remaining+forecast["margin_seconds"]-until_night)*(1-forecast["coping"])
    return_loss=at_home ? 0. : state["mind"].rules.deadline_cost*max(0.,back["seconds"]-until_night)*(1-return_coping)
    merge(forecast,D("us"=>now,"remaining_seconds"=>remaining,"continue_loss"=>continue_loss,"return_loss"=>return_loss))
end
