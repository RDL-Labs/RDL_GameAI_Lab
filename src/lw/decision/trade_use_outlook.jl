include("trade_stock_outlook.jl")
# Frozen, owner-local one-meal reachability. Recipes use the existing initial
# cooking knowledge and current reachable facilities; no peer inventory access.
# Opt-in scene.trade_use_outlook, default false. Multi-acquisition plans deferred.
# Existing food trade calibration, abstract utility units (not nutrient energy).
const TRADE_USE_RULE=(base_value=.2,body_gain=.6)
function trade_use_model(map,kitchen,body,gut,salts)
 recipes=Any[]
 for kind in RDLBody.FOOD_KIND_IDS, mode in (:eat,:cook,:salted)
  forecast=food_use_forecast(map,kitchen===nothing ? nothing : kitchen.foods,
   kitchen===nothing ? nothing : kitchen.actor,kind,mode!=:eat,gut,body_energy(body),
   kitchen===nothing ? () : kitchen.facilities,kitchen===nothing ? (0.,0.) : kitchen.position;
   processing=kitchen!==nothing && kitchen.processing,salted=mode==:salted)
  forecast===nothing && continue
  nutrition=food_nutrient_trade_evidence(map,gut,forecast.output)
  value=TRADE_USE_RULE.base_value+TRADE_USE_RULE.body_gain*body_demand(body)+food_taste_value(forecast.liking,body_energy(body),gut)+nutrition.utility-forecast.cost-food_condition_aversion(map,kind)
  push!(recipes,D("input"=>kind,"salt"=>Int(mode==:salted),"output"=>forecast.output,"value"=>value))
 end
 D("recipes"=>recipes,"salt_refs"=>copy(salts))
end
function trade_use_outlook(stock,salt_count,model)
 best=0.;goal=0
 for recipe in model["recipes"]
  stock[recipe["input"]]>0 && salt_count>=recipe["salt"] || continue
  if recipe["value"]>best;best=recipe["value"];goal=recipe["output"];end
 end
 (value=best,goal=goal)
end
trade_use_salts(items,model)=count(r->r["ref"] in model["salt_refs"],Iterators.flatten((items["held"],items["stored"])))
function trade_use_delta(before,after,before_salt,after_salt,weights,model)
 initial=trade_use_outlook(before,before_salt,model);final=trade_use_outlook(after,after_salt,model)
 old_food=sum(weights[k]*(log1p(after[k])-log1p(before[k])) for k in eachindex(weights))
 (correction=final.value-initial.value-old_food,before=initial,after=final)
end
# Equivalent perceived possessions and food quantities predict no changed outcome.
# This compares feature bundles, not item IDs or a ban on same-kind quantities.
function trade_use_equivalent(prepared,give,want,gf,wf,salts=Int[])
 gf==wf || return false
 net_give,net_want=trade_net_items(prepared,give,want,salts)
 isempty(net_give) && isempty(net_want)
end

# Simplify proposed transfers before valuation/recall, using owner-observed
# features and values, never hidden kind IDs. Exact features deliberately avoid
# cancelling different sizes inside the same coarse memory key. Food lots are
# not fungible here: equal kind/count does not establish equal age or quality.
function trade_net_items(prepared,give,want,salts)
 remaining_want=Int[want...];remaining_give=Int[]
 for give_ref in give
  feature=get(prepared.by_ref,give_ref,nothing)
  match=feature===nothing ? nothing : findfirst(remaining_want) do want_ref
   other=get(prepared.by_ref,want_ref,nothing)
   other!==nothing && feature==other &&
    haskey(prepared.values,give_ref) && haskey(prepared.values,want_ref) &&
    prepared.values[give_ref]==prepared.values[want_ref] &&
    (give_ref in salts)==(want_ref in salts)
  end
  if match===nothing
   push!(remaining_give,give_ref)
  else
   deleteat!(remaining_want,match)
  end
 end
 (remaining_give,remaining_want)
end
