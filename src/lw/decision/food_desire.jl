# Food alternatives use the common transition field and H-dependent distribution.
# Recipe availability is initial knowledge; taste is updated from experienced meals.
include("food_aroma.jl")
include("store_odor.jl")
include("meal_goal.jl")
include("../game_rules/fresh_food.jl")
include("owned_food_outlook.jl")
include("owned_food_review.jl")
food_desire_state()=D("intent"=>nothing,"next_us"=>0,"records"=>Any[])
function food_desire_record!(state,row)
 # Only the current field deferral may be reconsidered. A later result
 # (including inspection, failure or interruption) owns its own wait.
 pop!(state,"deferred_field_meals",nothing)
 push!(state["records"],row);length(state["records"])>64 && popfirst!(state["records"])
end
function food_remember_taste!(map,kind,quality,liking,now;fresh_context=nothing,fresh_liking=0.)
 experiences=get!(map,"food_taste_experiences",D())
 entry=get!(() -> D("samples"=>0,"liking_sum"=>0.),experiences,food_taste_key(kind,quality))
 entry["samples"]+=1
 # Keep transient warmth/freshness separate from ordinary expected taste.
 # This decomposition is an explicit local-model approximation, not a claim
 # that the actor can measure a real food's hidden sensory components exactly.
 entry["liking_sum"]+=liking-fresh_liking
 entry["mean_liking"]=entry["liking_sum"]/entry["samples"]
 # Bind only this actually tasted item to its observed appearance/quality.
 # Consumers can recall a known product without reverse-mapping all food IDs.
 entry["kind"]=Int(kind);entry["quality"]=Int(quality)
 entry["appearance"]=RDLBody.FOOD_APPEARANCE[kind]
 entry["composition"]=RDLBody.FOOD_COMPOSITION[kind]
 entry["last_us"]=now
 if fresh_context!==nothing
  contextual=get!(() -> D("records"=>Any[]),entry,"fresh_experience")
  push!(contextual["records"],D("us"=>now,"liking"=>liking,
   "ordinary_liking"=>liking-fresh_liking,"fresh_liking"=>fresh_liking,
   "age_us"=>fresh_context.age_us,"strength"=>fresh_context.strength))
  length(contextual["records"])>32 && popfirst!(contextual["records"])
 end
end
function food_expected_taste(map,kind,gut,reserve;quality=2,fresh_strength=0.)
 experiences=map===nothing ? nothing : get(map,"food_taste_experiences",nothing)
 experience=experiences===nothing ? nothing : get(experiences,food_taste_key(kind,quality),nothing)
 # Expected pleasure is remembered experience, not a preview of the body's
 # current sensory result. Nutrient demand/fullness act when eating instead.
 if experience!==nothing && haskey(experience,"mean_liking")
  records=get(get(experience,"fresh_experience",D()),"records",Any[])
  observed=filter(r->r["strength"]>0,records)
  bonus=isempty(observed) ? 0. : sum(r["fresh_liking"]/r["strength"] for r in observed)/length(observed)
  return experience["mean_liking"]+clamp(fresh_strength,0.,1.)*bonus
 end
 base=RDLBody.food_base_taste(gut,kind)+game_food_bonus(kind,quality)
 # Older fixtures can supply a baseline without any observed meal.
 if experience!==nothing && !haskey(experience,"mean_liking")
  base=get(experience,"base_liking",base)
 end
 # Unexperienced foods retain a scenario prior. It is replaced by tasting,
 # and does not expose current nutrient stores or satiety to prediction.
 return base
end
# Decision weight only. The sensory experience stored after eating stays in taste units.
food_physical_demand(gut,energy)=gut===nothing || gut.macro_body===nothing ? clamp((80-energy)/80,0.,1.) : RDLBody.Macronutrients.body_signals(gut.macro_body.body,RDLBody.MACRO_PARAMETERS).body_demand
food_eating_demand(gut,energy)=gut===nothing || gut.macro_body===nothing ? food_physical_demand(gut,energy) : RDLBody.Macronutrients.body_signals(gut.macro_body.body,RDLBody.MACRO_PARAMETERS;pending_nutrition=true).body_demand
food_taste_value(liking,energy,gut=nothing)=liking*(1+2(1-food_physical_demand(gut,energy)))

# A provisional conversion from remembered nutrient fit to trade utility, not
# a mandatory food choice. Unknown foods acquire no composition from the world
# catalogue here. Existing taste priors remain separate from this learned term.
const FOOD_NUTRIENT_TRADE_GAIN = 1.0
function food_nutrient_trade_evidence(map,gut,kind)
    demand=gut===nothing || gut.macro_body===nothing ? (0.,0.,0.) : RDLBody.nutrient_need(gut)
    experiences=map===nothing ? nothing : get(map,"food_taste_experiences",nothing)
    composition=(0.,0.,0.);samples=0.
    if experiences!==nothing
        for quality in 1:4
            experience=get(experiences,food_taste_key(kind,quality),nothing)
            experience===nothing && continue
            haskey(experience,"composition") || continue
            n=max(0.,Float64(get(experience,"samples",0)))
            remembered=experience["composition"]
            composition=ntuple(i->composition[i]+n*remembered[i],3)
            samples+=n
        end
    end
    samples>0 && (composition=ntuple(i->composition[i]/samples,3))
    fullness=gut===nothing || gut.macro_body===nothing ? 0. :
        RDLBody.Macronutrients.body_signals(gut.macro_body.body,RDLBody.MACRO_PARAMETERS).fullness
    relief=(1-fullness)*sum(demand[i]*composition[i] for i in 1:3)
    (;demand,composition,samples,fullness,relief,utility=FOOD_NUTRIENT_TRADE_GAIN*relief)
end

# Recalled product value uses actual taste records only. An observed processing
# relation currently distinguishes appearance, not predicted product quality;
# average its experienced quality variants by sample count, without assuming
# the learner can reproduce the teacher's skill. Missing/legacy unbound records
# remain unknown here instead of acquiring the global catalogue's taste prior.
function food_experienced_product_value(map,appearance,gut,energy)
    experiences=map===nothing ? D() : get(map,"food_taste_experiences",D())
    matched_keys=String[];matched_kinds=Int[];matched_qualities=Int[];sample_counts=Float64[]
    for key in sort!(collect(keys(experiences)))
        experience=experiences[key]
        get(experience,"appearance",nothing)==appearance || continue
        kind=get(experience,"kind",nothing);quality=get(experience,"quality",nothing)
        kind isa Integer && !(kind isa Bool) && kind in RDLBody.FOOD_KIND_IDS || continue
        quality isa Integer && !(quality isa Bool) && 1<=quality<=4 || continue
        key==food_taste_key(kind,quality) || continue
        samples=get(experience,"samples",0);liking=get(experience,"mean_liking",nothing)
        samples isa Real && !(samples isa Bool) && isfinite(samples) && samples>0 || continue
        liking isa Real && !(liking isa Bool) && isfinite(liking) || continue
        push!(matched_keys,key);push!(matched_kinds,Int(kind));push!(matched_qualities,Int(quality))
        push!(sample_counts,Float64(samples))
    end
    isempty(matched_keys) && return nothing
    samples=sum(sample_counts);weights=sample_counts./samples
    expected_liking=0.;pressure=0.;nutrition=0.;aroma_bonus=0.;benefit=0.
    for index in eachindex(matched_keys)
        kind=matched_kinds[index];quality=matched_qualities[index];weight=weights[index]
        # The validated mean_liking makes the ordinary taste-prior fallback
        # unreachable. This recalls ordinary taste, not unobserved freshness.
        meal=meal_goal_enabled(map) ? meal_goal_value(map,kind,quality,gut,energy;cost=0.,delay_seconds=0.) : nothing
        liking=meal===nothing ? food_expected_taste(map,kind,gut,energy;quality) : meal.taste
        current_pressure=meal===nothing ? 5food_eating_demand(gut,energy) : meal.pressure
        current_nutrition=meal===nothing ? 0. : meal.nutrition
        current_aroma=food_aroma_bonus(map,kind,quality,liking)
        expected_liking+=weight*liking;pressure+=weight*current_pressure
        nutrition+=weight*current_nutrition;aroma_bonus+=weight*current_aroma
        # Keep aversion negative, as ordinary food_desire does. Reuse meal-goal
        # components without its nonnegative fulfillment clamp, and add aroma
        # once. Product availability is not meal completion or nutrient uptake.
        benefit+=weight*(current_pressure+food_taste_value(liking,energy,gut)+current_nutrition+current_aroma)
    end
    (;keys=matched_keys,kinds=matched_kinds,qualities=matched_qualities,weights,samples,
        expected_liking,pressure,nutrition,aroma_bonus,benefit)
end

# Same local recipe forecast for an owned ingredient and a proposed ingredient.
function recognized_salt(map,row)
 map===nothing && return false
 key="$(row["color"]):$(row["size"]):$(row["light_source"])"
 get(get(map,"salt_appearance_samples",D()),key,false) && return true
 sample=get(get(map,"item_taste_experiences",D()),key,nothing)
 sample!==nothing && sample["salinity"]>0
end
function owned_cooking_salt(items,map,actor,at_home)
 items===nothing && return nothing
 for id in items["initial_ids"]
  item=items["items"][id]
  if item["owner"]==actor && (item["location"]==ITEM_HELD || at_home && item["location"]==ITEM_STORED) && recognized_salt(map,item)
   return id
  end
 end
 nothing
end
function food_use_forecast(map,foods,actor,kind,prepared,gut,reserve,facilities,position;
                           processing=true,held=false,source_quality=2,salted=false)
 output=prepared ? RDLBody.FOOD_PROCESS_OUTPUT[kind] : kind
 if salted
  prepared && kind==RDLBody.FISH_FOOD || return nothing
  output=RDLBody.SALTED_FISH
 end
 output!=0 && RDLBody.food_edible(output) || return nothing
 prepared && (!processing || food_facility_for(facilities,position,kind)===nothing) && return nothing
 ticks=(held ? 0 : 1)+(prepared ? RDLBody.FOOD_PROCESS_TICKS[kind] : 0)+1
 cost=ticks/1800.0*(1+5food_physical_demand(gut,reserve))
 skill=prepared && hasproperty(foods,:game) ? food_skill_forecast(foods,actor,kind) : nothing
 quality=prepared ? (skill===nothing ? 2 : skill.quality) : source_quality
 # A planned freshly prepared meal can recall its experienced context. Ordinary
 # stored products remain conservatively context-free until inspected/held.
 fresh_strength=prepared ? 1. : 0.
 if !prepared && held && foods!==nothing && actor!==nothing && hasproperty(foods,:game)
  index=findfirst(i->foods.inventory[actor][i]==kind && food_quality(foods,actor,i)==source_quality,eachindex(foods.inventory[actor]))
  if index!==nothing
   clock=get(map===nothing ? D() : map,"food_clock",(now=0,))
   stamp=food_prepared_us(foods,actor,index)
   context=stamp===nothing || stamp>clock.now ? nothing : food_fresh_context(kind,stamp,clock.now)
   fresh_strength=context===nothing ? 0. : context.strength
  end
 end
 liking=food_expected_taste(map,output,gut,reserve;quality,fresh_strength)
 (;output,cost,skill,quality,liking)
end
function food_desire_candidates(map,foods,a,gut,reserve,at_home,stores,facilities,position;processing=true,items=nothing,owned_outlook=nothing)
 candidates=Any[];pressure=5food_eating_demand(gut,reserve)
 for kind in RDLBody.FOOD_KIND_IDS, source_quality in 1:4
  held=food_held_quality(foods,a,kind,source_quality)
  held || (at_home && food_stored_quality_count(foods,a,stores,kind,source_quality)>0) || continue
  aversion=food_condition_aversion(map,kind)
  if aversion>0 && food_disposal_for(facilities,position)!==nothing
   field=relational_transition(0.,aversion;cost=1/1800.)
   push!(candidates,D("method"=>"discard:$kind:q$source_quality","priority"=>field.expected,
    "raw_kind"=>kind,"food_kind"=>kind,"source_quality"=>source_quality,"quality"=>source_quality,
    "prepare"=>false,"discard"=>true,"expected_relief"=>aversion))
  end
  if !RDLBody.food_edible(kind) && RDLBody.FOOD_PROCESS_OUTPUT[kind]==0
   # Unfamiliar material can be checked; the rejection is learned, not hidden
   # by the world's edibility gate before the observer has tried it.
   usable=food_condition_usable(map,kind)
   field=relational_transition(0.,4usable - 3.0 - food_condition_aversion(map,kind);cost=(held ? 1 : 2)/1800.)
   push!(candidates,D("method"=>"inspect:$kind","priority"=>field.expected,
    "raw_kind"=>kind,"food_kind"=>kind,"prepare"=>false,"inspect"=>true,
    "source_quality"=>source_quality,"quality"=>source_quality,"expected_usable"=>usable))
   continue
  end
  salt_id=kind==RDLBody.FISH_FOOD ? owned_cooking_salt(items,map,a,at_home) : nothing
  for recipe in 0:(salt_id===nothing ? 1 : 2)
   prepared=recipe>0; salted=recipe==2
   forecast=food_use_forecast(map,foods,a,kind,prepared,gut,reserve,facilities,position;processing,held,source_quality,salted)
   forecast===nothing && continue
   (;output,cost,skill,quality,liking)=forecast
   aroma_bonus=food_aroma_bonus(map,output,quality,liking)
   field=relational_transition(0.,pressure+food_taste_value(liking,reserve,gut)+aroma_bonus;cost)
   clock=get(map,"food_clock",(now=0,day_us=17_280_000_000))
   urgency=mod(clock.now,clock.day_us)/clock.day_us
   # Choosing this meal uses a limited eating opportunity before its expected loss.
   loss_risk=1-food_storage_survival(map,kind,1)
   usable_before_deadline=(!prepared || RDLBody.FOOD_PROCESS_TICKS[kind]<(clock.day_us-mod(clock.now,clock.day_us))/1e6)
   loss_relief=usable_before_deadline ? loss_risk*(.5+1.5urgency)*(1+max(0.,liking)) : 0.
   # Compare the stock left after this meal with holding it. The eating budget
   # is shared by all owned food; consuming fruit also uses an opportunity that
   # could have been used for fish. Replace, never add to, the legacy urgency.
   owned_change=owned_outlook===nothing ? nothing : owned_food_consumption_delta(owned_outlook,kind)
   if owned_change!==nothing
    loss_relief=usable_before_deadline ? OWNED_FOOD_REVIEW_RULE.loss_gain*owned_change["estimated_loss_relief"] : 0.
   end
   method="meal:$(kind):$(prepared)"*(source_quality==2 ? "" : ":q$source_quality")
   salted && (method*=":salt")
   push!(candidates,D("salt_id"=>salted ? salt_id : nothing,"method"=>method,"priority"=>field.expected+loss_relief,"expiry_relief"=>loss_relief,"loss_risk"=>loss_risk,
    "raw_kind"=>kind,"food_kind"=>output,"prepare"=>prepared,"expected_liking"=>liking,"aroma_bonus"=>aroma_bonus,"cost"=>cost,
    "source_quality"=>source_quality,"quality"=>quality,"skill_forecast"=>skill))
   owned_change!==nothing && (candidates[end]["owned_food_change"]=owned_change)
   if meal_goal_enabled(map)
    goal=meal_goal_value(map,output,quality,gut,reserve;cost,delay_seconds=prepared ? RDLBody.FOOD_PROCESS_TICKS[kind] : 0.)
    candidates[end]["priority"]=goal.expected+loss_relief+aroma_bonus
    candidates[end]["meal_forecast"]=merge(goal,(taste_scale=1+2(1-food_physical_demand(gut,reserve)),))
   end
  end
 end
 # Compare only meals the actor can actually obtain here. The existing scores
 # already include waiting/work cost. More reserve allows greater selectivity.
 meals=filter(c->haskey(c,"expected_liking"),candidates)
 if !isempty(meals)
  best=maximum(c["priority"] for c in meals)
  for meal in meals
   disadvantage=max(0.,best-meal["priority"])
   aversion=max(0.,-meal["expected_liking"])
   penalty=4.0*(1-food_physical_demand(gut,reserve))*aversion*disadvantage
   meal["alternative_penalty"]=penalty
   meal["priority"]-=penalty
  end
 end
 push!(candidates,D("method"=>"meal:defer","priority"=>0.,"defer"=>true))
 candidates
end
# Absorption is delayed, but queued nutrients already reduce additional eating.
# This does not change physical ability, hunger history or trade admission.
food_meal_requested(gut,body,requested) = gut===nothing || gut.macro_body===nothing ?
    requested : requested && food_eating_demand(gut,body_energy(body))>0
function food_desire_plan!(map,loop,foods,a,gut,body,at_home,stores,facilities,position,now;requested=false,processing=true,items=nothing)
 requested=food_meal_requested(gut,body,requested)
 state=get!(food_desire_state,map,"food_desire")
 # Future owned-food use remains visible even after pending digestion satisfies
 # the immediate request. It is a forecast, not a new eating/processing order.
 owned_outlook=owned_food_review!(map,foods,a,gut,body,at_home,stores,facilities,position,now;processing,items)
 intent=state["intent"]
 if intent===nothing
  # One review on returning to storage, only while an actual meal is wanted
  # and possible. Older saves without the field menu keep their original wait.
  field_meals=nothing
  if now<state["next_us"]
   at_home && requested && (gut===nothing || can_ingest(gut)) || return nothing
   field_meals=pop!(state,"deferred_field_meals",nothing)
   field_meals===nothing && return nothing
  end
  if !requested && !(food_disposal_for(facilities,position)!==nothing &&
      any(k->food_condition_aversion(map,k)>0 && (k in foods.inventory[a] || at_home && stores[k]>0),RDLBody.FOOD_KIND_IDS))
   return nothing
  end
  # Refresh once for an available meal choice, not twice on stock changes or
  # every hungry tick where no meal can be executed. Disposal has its own evidence.
  if owned_outlook!==nothing && owned_outlook["us"]!=now &&
      (gut===nothing || can_ingest(gut)) && any(row->any(option->
          get(option,"available_here",false)===true &&
          option["method"] in ("use","prepare_and_use","salted_and_use"),row["options"]),owned_outlook["rows"])
   owned_outlook=owned_food_review!(map,foods,a,gut,body,at_home,stores,facilities,position,now;processing,items,force=true)
  end
  candidates=food_desire_candidates(map,foods,a,gut,body_energy(body),at_home,stores,facilities,position;processing,items,owned_outlook)
  if !requested || gut!==nothing && !can_ingest(gut)
   filter!(c->get(c,"discard",false) || get(c,"defer",false),candidates)
  end
  length(candidates)>1 || return nothing
  # The method includes ingredient, recipe and quality. More units of an
  # existing meal, a new disposal option or time passing do not warrant a draw.
  if field_meals!==nothing
   any(c->haskey(c,"expected_liking") && !(c["method"] in field_meals),candidates) || return nothing
  end
  probabilities=method_distribution(loop,candidates);u=rand(loop.rng);index=length(candidates);acc=0.
  for i in eachindex(candidates);acc+=probabilities[i];if u<acc;index=i;break;end;end
  selected=candidates[index]
  choice=D("us"=>now,"kind"=>"choice","selected"=>selected["method"],"candidates"=>deepcopy(candidates),"probabilities"=>probabilities)
  field_meals!==nothing && (choice["review_reason"]="new_meal_on_return")
  food_desire_record!(state,choice)
  if get(selected,"defer",false)
   if !at_home
    meals=String[c["method"] for c in candidates if haskey(c,"expected_liking")]
    isempty(meals) || (state["deferred_field_meals"]=meals)
   end
   state["next_us"]=now+64_000_000
   return nothing
  end
  intent=copy(selected);state["intent"]=intent
  meal_goal_begin!(map,intent,now)
 end
 raw=intent["raw_kind"];output=intent["food_kind"]
 quality=get(intent,"quality",2);source_quality=get(intent,"source_quality",2)
 if get(intent,"discard",false)
  return D("action"=>"discard_food","food_kind"=>raw,"food_quality"=>source_quality,"method"=>intent["method"],"food_desire"=>true)
 end
 if food_held_quality(foods,a,output,quality)
  action=get(intent,"inspect",false) ? "inspect_food" : gut===nothing || can_ingest(gut) ? "eat" : "rest"
  return D("action"=>action,"food_kind"=>output,"food_quality"=>quality,"method"=>intent["method"],"food_desire"=>true)
 end
 salt_id=get(intent,"salt_id",nothing)
 salt_ready=salt_id===nothing || owned_cooking_salt(items,map,a,at_home)==salt_id
 if raw in foods.inventory[a] && salt_ready && intent["prepare"] && processing && food_facility_for(facilities,position,raw)!==nothing
  action=step(body,"process_food",length(foods.inventory[a]))[2]=="worked" ? "process_food" : "rest"
  return D("action"=>action,"food_kind"=>raw,"salt_id"=>salt_id,"method"=>intent["method"],"food_desire"=>true)
 end
 if !food_held_quality(foods,a,raw,source_quality) && at_home && food_stored_quality_count(foods,a,stores,raw,source_quality)>0
  return D("action"=>"retrieve","food_kind"=>raw,"food_quality"=>source_quality,"method"=>intent["method"],"food_desire"=>true)
 end
 food_desire_record!(state,D("us"=>now,"kind"=>"unavailable","selected"=>intent["method"]))
 meal_goal_finish!(map,"unavailable",0.,now)
 state["intent"]=nothing;state["next_us"]=now+1_000_000
 nothing
end
function food_desire_result!(map,plan,status,kind,liking,now)
 state=get(map,"food_desire",nothing)
 state===nothing && return
 if status=="ate" || get(plan,"food_desire",false) && status in ("food_rejected","unavailable","preparation_unavailable","no_ingredient","no_edible_food")
  meal_goal_finish!(map,status,liking,now)
 end
 if get(plan,"action",nothing)=="discard_food"
  food_desire_record!(state,D("us"=>now,"kind"=>"disposal","status"=>status,"intent"=>state["intent"]))
  state["intent"]=nothing;state["next_us"]=now+(status=="discarded" ? 1_000_000 : 64_000_000)
 elseif status in ("food_rejected","food_usable")
  food_desire_record!(state,D("us"=>now,"kind"=>"condition_checked","status"=>status,"intent"=>state["intent"]))
  state["intent"]=nothing;state["next_us"]=now+64_000_000
 elseif status=="ate"
  if haskey(map,"hunger_forecast")
   h=map["hunger_forecast"];h["forecast"]=nothing;h["H"]=0.
   # Ingestion resolves the meal attempt; digestion/body recovery remains gradual.
  end
  food_desire_record!(state,D("us"=>now,"kind"=>"meal","food_kind"=>kind,"liking"=>liking,"intent"=>state["intent"]))
  state["intent"]=nothing;state["next_us"]=now+1_000_000
 elseif get(plan,"food_desire",false) && status in ("unavailable","preparation_unavailable","no_ingredient","no_edible_food")
  food_desire_record!(state,D("us"=>now,"kind"=>"failed","status"=>status))
  state["intent"]=nothing;state["next_us"]=now+1_000_000
 end
end
