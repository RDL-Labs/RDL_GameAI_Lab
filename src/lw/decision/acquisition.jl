# Purpose -> method -> observed site. Only own outcomes enter this ledger.
# Forecasts freeze per unresolved episode; need pressure is never learned as failure.
include("../learning/action_trial.jl")
include("../learning/execution_commitment.jl")
include("../parameters.jl")
include("food_goal.jl")
include("food_area.jl")
include("../configured_paths/visible_food_approach.jl")
acquisition_state()=D("sites"=>D(),"methods"=>D(),"choice"=>nothing,"next_us"=>0,"records"=>Any[],"active"=>nothing,"sequence"=>0,"trials"=>Any[])
acquisition_key(method,site)=string(method,":",method=="explore" ? "unknown" : site)
acquisition_episode(seconds)=D("forecast"=>max(1.,Float64(seconds)),"elapsed"=>0.,"H"=>0.,"completed"=>0)
# Distinct observed places and coarse nominal-time scales keep a long search or
# wait from becoming a multiplier on every short approach to another source.
acquisition_time_key(method,site,seconds)=acquisition_key(method,site)*":time:"*string(floor(Int,log2(max(1.,seconds))))
function acquisition_time_forecast(map,method,site,seconds)
 state=get!(acquisition_state,map,"acquisition")
 models=get!(state,"time_models",D())
 time_forecast(seconds;model=get(models,acquisition_time_key(method,site,seconds),nothing))
end
function acquisition_publish!(state,trial;achieved=false)
 elapsed_delta=max(0.,trial["elapsed"]-get(trial,"published_elapsed",0.))
 energy_delta=max(0.,trial["energy"]-get(trial,"published_energy",0.))
 observed_delta=achieved && !get(trial,"published_success",false) ? 1. : 0.
 for (table,key) in ((state["sites"],trial["key"]),(state["methods"],trial["method"]))
  summary=get!(() -> acquisition_episode(trial["forecast"]),table,key)
  # Each scope keeps its own frozen expectation while unresolved, including
  # across site switches. A catch is an observation, not a blanket H reset.
  balance=get!(() -> forecast_difference_state(summary["H"]),summary,"forecast_balance")
  previous_allowance=get(summary,"time_allowance",0.)
  if !haskey(summary,"time_forecast") || (summary["H"]==0 && get(summary,"trial_id",nothing)!=trial["id"])
   # Preserve an existing ledger during upgrade/forecast replacement. The
   # allowance is applied to the accumulated residual, never to each tiny step.
   had_history=summary["elapsed"]>0 || get(summary,"completed",0)>0
   if summary["H"]==0
    summary["forecast"]=trial["forecast"]
    summary["time_forecast"]=copy(get!(() -> time_forecast(trial["forecast"]),trial,"time_forecast"))
   else
    # An unresolved legacy scope keeps its old expected duration as well as H.
    summary["time_forecast"]=time_forecast(summary["forecast"])
   end
   summary["time_allowance"]=summary["time_forecast"]["upper_seconds"]/summary["forecast"]
   had_history && (balance["expected"]+=get(trial,"sensitivity",1.)*(summary["time_allowance"]-previous_allowance))
  end
  sensitivity=get(trial,"sensitivity",1.)
  previous_H=balance["H"]
  forecast_difference!(balance,sensitivity*elapsed_delta/summary["forecast"],sensitivity*observed_delta;
      tolerance=sensitivity*summary["time_allowance"])
  if observed_delta>0
   released=max(0.,previous_H-balance["H"])
   reward=forecast_success_reward(observed_delta,released)
   summary["reward"]=get(summary,"reward",0.)+reward
   forecast_reward_record!(balance,released,reward)
  end
  summary["elapsed"]+=elapsed_delta
  summary["spent_energy"]=get(summary,"spent_energy",0.)+energy_delta
  summary["energy_successes"]=get(summary,"energy_successes",0)+Int(observed_delta)
  summary["H"]=balance["H"];summary["trial_id"]=trial["id"]
  summary["status"]=trial["status"]
  observed_delta>0 && (summary["completed"]+=1)
 end
 trial["H"]=state["sites"][trial["key"]]["H"]
 trial["published_elapsed"]=trial["elapsed"]
 trial["published_energy"]=trial["energy"]
 achieved && (trial["published_success"]=true)
end
function acquisition_finish!(map,status,evidence;clear_choice=true)
 state=get(map,"acquisition",nothing);state===nothing && return false
 if clear_choice;state["choice"]=nothing;state["next_us"]=0;end
 trial=get(state,"active",nothing)
 trial===nothing && return false
 action_trial_close!(trial,status,evidence) || return false
 (trial["elapsed"]>0 || status=="achieved") && acquisition_publish!(state,trial;achieved=status=="achieved")
 if trial["elapsed"]>0 && !get(trial,"time_learned",false)
  forecast=get!(() -> time_forecast(trial["forecast"]),trial,"time_forecast")
  model_key=get(trial,"time_model_key",acquisition_time_key(trial["method"],trial["site"],forecast["nominal_seconds"]))
  model=get!(time_forecast_model,get!(state,"time_models",D()),model_key)
  time_forecast_learn!(model,forecast,trial["elapsed"];completed=status=="achieved")
  trial["time_learned"]=true;trial["time_model_key"]=model_key
 end
 status=="achieved" && trial["method"]=="explore" && (state["handoff_from"]=trial["id"])
 history=get!(() -> Any[],state,"trials");push!(history,deepcopy(trial))
 length(history)>ACQUISITION_TRIAL_RULES.history_limit && popfirst!(history)
 state["active"]=nothing
 true
end
function acquisition_begin!(map,method,site,seconds;observed_keys=String[])
 state=get!(acquisition_state,map,"acquisition");key=acquisition_key(method,site)
 trial=get(state,"active",nothing)
 trial!==nothing && trial["key"]==key && return trial
 trial!==nothing && acquisition_finish!(map,"interrupted","different_candidate";clear_choice=false)
 state["sequence"]=get(state,"sequence",0)+1
 trial=action_trial(state["sequence"],key,method=="explore" ? "observed_new_acquisition_candidate" : "acquired_food",seconds)
 choice=get(state,"choice",nothing)
 if choice!==nothing && acquisition_key(choice["technique"],get(choice,"ref",nothing))==key && haskey(choice,"time_forecast")
  trial["time_forecast"]=copy(choice["time_forecast"])
  trial["forecast"]=trial["time_forecast"]["center_seconds"]
 end
 trial["time_model_key"]=acquisition_time_key(method,site,trial["time_forecast"]["nominal_seconds"])
 trial["method"]=String(method);trial["site"]=site;trial["observed_keys"]=copy(observed_keys)
 trial["predecessor"]=pop!(state,"handoff_from",nothing)
 state["active"]=trial
 trial
end
function acquisition_known_sources!(map,state)
 get!(state,"known_sources") do
  # Compatibility: reconstruct only from this actor's retained observations and
  # experience. Never inspect world sites or another actor's memory.
  known=Dict{Int,Bool}()
  remember_key(key)=begin
   parts=split(string(key),':');ref=tryparse(Int,last(parts))
   ref===nothing || (known[ref]=true)
  end
  for key in keys(state["sites"]);remember_key(key);end
  for row in Iterators.flatten((get(state,"trials",Any[]),get(state,"records",Any[]),
      Any[get(state,"active",nothing),get(state,"choice",nothing)]))
   row===nothing && continue
   for key in get(row,"observed_keys",String[]);remember_key(key);end
   for candidate in get(row,"candidates",Any[])
    ref=get(candidate,"ref",nothing);ref===nothing || (known[Int(ref)]=true)
   end
   evidence=get(row,"evidence",nothing)
   evidence isa AbstractDict && haskey(evidence,"ref") && (known[Int(evidence["ref"])]=true)
  end
  for chunk in values(get(map,"chunks",D()))
   haskey(chunk,"food_ref") && (known[Int(chunk["food_ref"])]=true)
  end
  for ref in keys(get(map,"food_sites",Dict{Int,Any}()));known[Int(ref)]=true;end
  known
 end
end
function acquisition_observe!(map,visible,now=nothing)
 state=get!(acquisition_state,map,"acquisition")
 known=acquisition_known_sources!(map,state)
 discovered=findfirst(v->!haskey(known,Int(v["ref"])),visible)
 # Reappearance and changed condition update other observation models, but do
 # not become another discovery. Identity uses the existing perceived source ref.
 for v in visible;known[Int(v["ref"])]=true;end
 now!==nothing && food_sighting_observe!(map,visible,now)
 trial=get(state,"active",nothing)
 if trial===nothing || trial["method"]!="explore" || trial["elapsed"]==0;return false;end
 discovered===nothing && return false
 acquisition_finish!(map,"achieved",D("kind"=>"observed_candidate","ref"=>visible[discovered]["ref"]))
end
function acquisition_result!(map,method,site,seconds,elapsed,success; sensitivity=1.,now=nothing,energy=0.)
 s=get!(acquisition_state,map,"acquisition")
 if now!==nothing
  prior_us=get(s,"last_result_us",nothing)
  prior_us!==nothing && now<prior_us && error("acquisition time rewind")
  now==prior_us && return
  s["last_result_us"]=now
 end
 choice=get(s,"choice",nothing)
 observed_keys=choice===nothing ? String[] : get(choice,"observed_keys",String[])
 trial=acquisition_begin!(map,method,site,seconds;observed_keys)
 if choice!==nothing && acquisition_key(choice["technique"],get(choice,"ref",nothing))==trial["key"]
  get!(trial,"total_seconds",choice["seconds"]);get!(trial,"uncertainty",choice["uncertainty"])
 end
 action_trial_step!(trial,elapsed,energy;now,sensitivity) || return
 trial["sensitivity"]=sensitivity
 acquisition_publish!(s,trial)
 success && acquisition_finish!(map,"achieved","picked_up")
end
function acquisition_value(map,method,site,seconds,uncertainty,anxiety;yield_units=1.)
 s=get!(acquisition_state,map,"acquisition")
 local_H=get(get(s["sites"],acquisition_key(method,site),D()),"H",0.)
 method_H=get(get(s["methods"],string(method),D()),"H",0.)
 # Log transforms retain alternatives; no hard ban on a place or technique.
 local_repulsion=log1p(local_H)
 method_repulsion=max(0.,log1p(method_H)-local_repulsion)*anxiety/(1+anxiety)
 cost=log1p(max(0.,seconds)/1800.)
 urgency=log1p(max(0.,anxiety))*(cost+max(0.,uncertainty))
 # Same catch informs two scopes; use the stronger support, not their sum.
 learned=log1p(max(get(get(s["sites"],acquisition_key(method,site),D()),"reward",0.),get(get(s["methods"],string(method),D()),"reward",0.)))
 (score=log1p(yield_units)+learned-cost-local_repulsion-method_repulsion-urgency,
  local_H=local_H,method_H=method_H,local_repulsion=local_repulsion,
  method_repulsion=method_repulsion,urgency=urgency)
end
function acquisition_preparation_seconds(kind,home)
 RDLBody.FOOD_PROCESS_OUTPUT[kind]==0 ? 0. : RDLBody.FOOD_PROCESS_TICKS[kind]+(home===nothing ? HARVEST_INTAKE_RULES.unknown_return_seconds : mb_travel_seconds(home["distance"]))
end
function acquisition_visible(visible,ref)
 ref===nothing && return Any[]
 index=findfirst(v->v["ref"]==ref,visible)
 index===nothing ? Any[] : Any[visible[index]]
end

# Tick-local evidence for the parent. A sighting may settle an earlier
# exploration, but a comparison alone must not start a new attempt.
function acquisition_preview!(map,visible,loop,now;home=nothing,anxiety=0.,committed_ref=nothing,body=nothing,gut=nothing,owned=nothing,own_stock=nothing,held=(),fishing_available=true,rho="off",visible_approach=false)
 s=get!(acquisition_state,map,"acquisition")
 acquisition_observe!(map,visible,now)
 choice=s["choice"]
 # The caller supplies observed tool availability, not an unseen world holder.
 # Remember the fishing place, but do not retain an unavailable means of food
 # acquisition or count missing equipment as another unsuccessful fishing trial.
 if !fishing_available && choice!==nothing && choice["technique"]=="fishing"
  acquisition_finish!(map,"interrupted","tool_unavailable")
  choice=nothing
 end
 if committed_ref!==nothing && choice!==nothing && choice["ref"]==committed_ref
  committed=acquisition_visible(visible,committed_ref)
  !isempty(committed) && return (estimate=choice,targets=committed,ballot=nothing)
 end
 approach=visible_approach && configured_visible_food_approach(map,visible,choice,committed_ref)
 review=nothing
 if choice!==nothing
  site=get(get(map,"food_sites",Dict{Int,Any}()),get(choice,"ref",nothing),nothing)
  contradicted=site!==nothing && site["state"]=="empty" && get(choice,"site_state",nothing)!="empty" && site["observed_us"]>get(choice,"selected_us",now)
  commitment=get(choice,"execution",nothing)
  if commitment===nothing
   commitment=execution_commitment(choice["method"],get(choice,"selected_us",now),get(choice,"acquire_seconds",choice["seconds"]))
   choice["execution"]=commitment
  end
  active=get(s,"active",nothing)
  elapsed=active===nothing ? 0. : active["elapsed"]
  pressure=get(get(s["sites"],acquisition_key(choice["technique"],choice["ref"]),D()),"H",0.)
  review=execution_review_reason(commitment,now;contradiction=contradicted,elapsed_seconds=elapsed,pressure,
      pressure_margin=TIME_FORECAST_RULES.review_residual_step)
  contradicted && (review="contradicted")
  if approach && !any(v->configured_food_observation(v) && v["ref"]==choice["ref"],visible)
   review="visible_approach"
  end
  if review===nothing && rho in ("coarse","fine") && food_area_new_alternative(choice,visible)
   review="reachable_alternative"
  end
 end
 if choice!==nothing && review===nothing
  # All selected methods retain their target without inventing visibility.
  return (estimate=choice,targets=acquisition_visible(visible,choice["ref"]),ballot=nothing)
 end
 if owned===nothing && own_stock!==nothing
  owned=copy(own_stock)
  for k in held;owned[k]+=1;end
 end
 rows=Any[]
 for v in visible
  approach && !configured_food_observation(v) && continue
  method=get(v,"acquisition","pickup")
  !fishing_available && method=="fishing" && continue
  # A measured local approach may already price travel up to arm's reach.
  # Do not apply the long-range distance bands to the remaining gap twice.
  travel=get(v,"reach_seconds",nothing)
  travel===nothing && (travel=mb_travel_seconds(v["distance"]))
  work=get(v,"acquisition_seconds",1.)
  time_band=acquisition_time_forecast(map,method,v["ref"],travel+work)
  acquire=time_band["center_seconds"]
  # Public initial recipe knowledge; no hidden stock or world success rates.
  kind=method=="fishing" ? RDLBody.FISH_FOOD : something(findfirst(==(get(v,"appearance","")),RDLBody.FOOD_APPEARANCE),1)
  preparation=acquisition_preparation_seconds(kind,home)
  seconds=acquire+preparation
  uncertainty=get(v,"acquisition_uncertainty",0.)
  value=acquisition_value(map,method,v["ref"],seconds,uncertainty,anxiety)
  waste=0.
  if body!==nothing && owned!==nothing
   forecast=food_expiry_forecast(map,body,gut;now,delay_seconds=seconds)
   forecast["risk"][kind]=1-(1-forecast["risk"][kind])*max(.05,1-.5get(v,"condition",0))
   more=copy(owned);more[kind]+=1
   waste=max(0.,food_expected_waste(more,forecast)-food_expected_waste(owned,forecast))
  end
  push!(rows,D("method"=>string(method,":",v["ref"]),"priority"=>value.score-2waste,"expected_extra_waste"=>waste,"ref"=>v["ref"],"technique"=>method,"seconds"=>seconds,"acquire_seconds"=>acquire,"time_forecast"=>time_band,"travel_seconds"=>travel,"work_seconds"=>work,"preparation_seconds"=>preparation,"uncertainty"=>uncertainty,"gradient"=>value))
 end
 # Recall sources before constructing a path. Multiple paths to one source do
 # not create extra goal votes. The existing parent estimate is a rough prior.
 remembered=approach ? () : food_goal_sources(map,visible)
 if !isempty(remembered)
  prior=mb_parent_estimate!(map,D(),"food",nothing;use_arrival=false)
  grid=food_sighting_grid(map)
  for source in remembered
   ref=source["ref"];seconds=Float64(prior["upper_actions"])
   sighting=get(source,"sighting",nothing)
   technique=sighting===nothing && haskey(s["sites"],acquisition_key("fishing",ref)) ? "fishing" : "pickup"
   !fishing_available && technique=="fishing" && continue
   preparation=0.
   if sighting!==nothing
    offset=food_sighting_offset(grid,sighting)
    offset!==nothing && (seconds=mb_travel_seconds(hypot(offset.right,offset.forward))+1.)
    kind=findfirst(==(sighting["appearance"]),RDLBody.FOOD_APPEARANCE)
    kind!==nothing && (preparation=acquisition_preparation_seconds(kind,home))
   end
   time_band=acquisition_time_forecast(map,technique,ref,seconds);seconds=time_band["center_seconds"]+preparation
   value=acquisition_value(map,technique,ref,seconds,1.,anxiety)
   availability=mb_food_availability(map,D("goal"=>"food","food_ref"=>ref))
   row=D("method"=>technique*":"*string(ref),"priority"=>value.score+log1p(source["strength"])+log(availability),
    "ref"=>ref,"technique"=>technique,"source"=>"memory","seconds"=>seconds,"time_forecast"=>time_band,"uncertainty"=>1.,
    "food_availability"=>availability,"gradient"=>value)
   if sighting!==nothing
    row["evidence"]="sighting";row["observed_us"]=sighting["observed_us"]
    row["acquire_seconds"]=time_band["center_seconds"];row["preparation_seconds"]=preparation
   end
   push!(rows,row)
  end
 end
 if !approach
  search=mb_parent_estimate!(map,D(),"food",nothing;use_arrival=false)
  seconds=Float64(search["upper_actions"])
  time_band=acquisition_time_forecast(map,"explore",nothing,seconds);seconds=time_band["center_seconds"]
  value=acquisition_value(map,"explore","unknown",seconds,1.,anxiety)
  push!(rows,D("method"=>"explore","priority"=>value.score,"ref"=>nothing,"technique"=>"explore","seconds"=>seconds,"time_forecast"=>time_band,"uncertainty"=>1.,"gradient"=>value))
 end
 # 各候補の食事までの糖予算。同じ計算を探索にも適用し、特定手段を禁止しない。
 # 探索の未知の加工時間等は既存見積もりの限界として残す。
 for candidate in rows
  forecast=food_sugar_forecast(body,get(map,"food_security",nothing),candidate["seconds"];uncertainty=candidate["uncertainty"])
  if forecast!==nothing
   candidate["sugar_forecast"]=forecast
   candidate["priority"]-=forecast["penalty"]
  end
 end
 # 暫定の関係同定: 既存techniqueを共有関係キーとする。方法の固定順位はない。
 # 将来は学習したMBのまとまりを渡す。場所数だけで親関係の重みを水増ししない。
 relation_keys=[candidate["technique"] for candidate in rows]
 probabilities=relational_candidate_distribution(loop,rows,relation_keys)
 area=food_area_distribution!(map,rows,probabilities,visible,rho)
 # A concrete, most-supported example keeps the time, type, spoilage
 # and location forecasts consistent. It neither binds the goal nor prunes
 # the distribution used below. No estimate is stored as an executed choice.
 estimate=rows[argmax(probabilities)]
 ballot=(;visible,choice,review,anxiety,rows,probabilities,area,approach,relation_keys)
 (;estimate,targets=acquisition_visible(visible,estimate["ref"]),ballot)
end

function acquisition_commit!(map,preview,loop,now)
 preview.ballot===nothing && return preview.targets
 (;visible,choice,review,anxiety,rows,probabilities,area,approach,relation_keys)=preview.ballot
 s=map["acquisition"]
 u=rand(loop.rng);index=length(rows);acc=0.
 for i in eachindex(rows);acc+=probabilities[i];if u<acc;index=i;break;end;end
 selected=copy(rows[index])
 if area!==nothing
  selected["compared_in_reach"]=Int[v["ref"] for v in visible if food_area_in_reach(v)]
  area_stats=get!(() -> D("comparisons"=>0,"sites"=>0,"groups"=>0,"reviews"=>0,
      "coarse"=>0,"fine"=>0,"reachable_chosen"=>0,"reachable_compared"=>0),s,"area_stats")
  area_stats["comparisons"]+=1
  area_stats[area.rho]+=1
  area_stats["sites"]+=area.sites
  area_stats["groups"]+=area.groups
  area_stats["reviews"]+=review=="reachable_alternative"
  area_stats["reachable_compared"]+=!isempty(selected["compared_in_reach"])
  area_stats["reachable_chosen"]+=selected["ref"] in selected["compared_in_reach"]
 end
 selected["observed_keys"]=[acquisition_key(get(v,"acquisition","pickup"),v["ref"]) for v in visible]
 selected_trial=get(s,"active",nothing)
 if selected_trial!==nothing
  if selected_trial["key"]==acquisition_key(selected["technique"],selected["ref"])
   selected["seconds"]=get!(selected_trial,"total_seconds",selected["seconds"])
   selected["uncertainty"]=get!(selected_trial,"uncertainty",selected["uncertainty"])
   haskey(selected,"acquire_seconds") && (selected["acquire_seconds"]=selected_trial["forecast"])
   selected["time_forecast"]=copy(get!(() -> time_forecast(selected_trial["forecast"]),selected_trial,"time_forecast"))
  else
   acquisition_finish!(map,"interrupted","different_candidate";clear_choice=false)
  end
 end
 # A decision already priced travel, work and uncertainty. Execute
 # within that frozen forecast before comparing methods again. Safety/body
 # interruptions remain upstream; this is not a successful-catch guarantee.
 s["choice"]=selected
 selected["selected_us"]=now
 selected["site_state"]=get(get(get(map,"food_sites",Dict{Int,Any}()),selected["ref"],D()),"state",nothing)
 pressure=get(get(s["sites"],acquisition_key(selected["technique"],selected["ref"]),D()),"H",0.)
 if choice!==nothing && selected["method"]==choice["method"] && haskey(choice,"execution")
  selected["execution"]=choice["execution"]
  selected["time_forecast"]=copy(execution_time_forecast(selected["execution"]))
  execution_reconsidered!(selected["execution"],now;pressure,
      elapsed_seconds=selected_trial===nothing ? 0. : selected_trial["elapsed"])
 else
  selected["execution"]=execution_commitment(selected["method"],now,selected["time_forecast"]["center_seconds"];
      pressure,forecast=selected["time_forecast"])
 end
 s["next_us"]=selected["execution"]["review_us"]
 arrival=get(get(map,"goal_arrival",D()),"food",nothing)
 if arrival!==nothing && get(arrival,"target",nothing)!=selected["ref"]
  arrival["mode"]="search";arrival["target"]=nothing
 end
 push!(s["records"],D("us"=>now,"review_reason"=>choice===nothing ? "unselected" : review,"anxiety"=>anxiety,"choice"=>rows[index]["method"],"candidates"=>rows,"probabilities"=>probabilities,
     "relation_keys"=>relation_keys,"distribution_rule"=>"relation_peak_mass"))
 approach && (last(s["records"])["visible_approach"]=true)
 if area!==nothing
  last(s["records"])["food_area"]=area
  last(s["records"])["distribution_rule"]="relation_peak_mass_then_pickup_area"
 end
 length(s["records"])>64 && popfirst!(s["records"])
 ref=rows[index]["ref"]
 ref===nothing ? Any[] : Any[v for v in visible if v["ref"]==ref]
end

# Callers that have already decided to acquire food can use both phases at once.
function acquisition_targets!(map,visible,loop,now;kwargs...)
 preview=acquisition_preview!(map,visible,loop,now;kwargs...)
 acquisition_commit!(map,preview,loop,now)
end
