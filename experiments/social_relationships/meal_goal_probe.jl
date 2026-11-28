using Test, JSON3
include("../../src/lw/LW.jl")
include("../local_relational_observer/forecast_difference.jl")
using .ForecastDifferenceProbe

# 局所専用。候補の入手経路・成功見込み・費用・身体要求の改善量は
# 明示的な合成入力。世界の在庫移転、身体変化、自律交渉は実行しない。
# 同じ食事の到達見込みを比較し、味記憶・保存学習・関係勾配は既存関数を使う。
function meal_goal_rows(map,options;pressure=0.,meal_followthrough=1.)
 rows=Any[]
 for o in options
  haskey(get(map,"food_taste_experiences",LW.D()),LW.food_taste_key(o.output,2)) || continue
  o.feasible || continue
  taste=LW.food_expected_taste(map,o.output,nothing,80.)
  survival=LW.food_storage_survival(map,o.input,o.overnights)
  fulfillment=taste+pressure*o.relief
  probability=o.success*survival*(o.deferred ? meal_followthrough : 1.)
  field=LW.relational_transition(0.,fulfillment;probability,cost=o.cost)
  push!(rows,(method=o.method,expected=field.expected,probability,
      fulfillment,cost=o.cost,survival))
 end
 rows
end

function run_meal_goal_probe()
 map=LW.D()
 LW.food_remember_taste!(map,4,2,.4,0)
 LW.food_remember_taste!(map,7,2,2.,0)
 option(method,input,output;success=1.,cost=.1,overnights=0.,deferred=false,relief=1.,feasible=true)=
  (;method,input,output,success,cost,overnights,deferred,relief,feasible)
 options=[option("eat_acorn",4,4),
  option("cook_owned_fish",5,7;cost=.5,relief=.6),
  option("trade_cooked_fish",7,7;success=.7,cost=.2,relief=.6),
  option("trade_raw_then_cook",5,7;success=.8,cost=.6,relief=.6),
  option("keep_fish_until_tomorrow",5,7;cost=.1,overnights=1.,deferred=true,relief=.6)]
 score(rows,key)=only(filter(x->x.method==key,rows)).expected
 best(rows)=rows[argmax([x.expected for x in rows])].method
 report=Dict{String,Any}()
 @testset "meal goal with procurement and observed failure" begin
  ordinary=meal_goal_rows(map,options);report["ordinary"]=ordinary
  @test best(ordinary)=="cook_owned_fish"
  # Cooking unavailable here: the same meal goal can use a trade route.
  no_kitchen=[merge(o,(feasible=o.method!="cook_owned_fish" && o.method!="trade_raw_then_cook",)) for o in options]
  traded=meal_goal_rows(map,no_kitchen);report["no_kitchen"]=traded
  @test best(traded)=="trade_cooked_fish"
  urgent=meal_goal_rows(map,options;pressure=5.)
  report["high_body_request"]=urgent
  @test best(urgent)=="eat_acorn"
  # Storage knowledge changes only after an observed change, no hidden deadline.
  inventory=UInt8[];fresh=zeros(Int,8);fresh[5]=1
  LW.food_condition_observe!(map,inventory,fresh,true,0,1000)
  spoiled=zeros(Int,8);spoiled[6]=1
  LW.food_condition_observe!(map,inventory,spoiled,true,1000,1000)
  learned=meal_goal_rows(map,options);report["after_observed_spoilage"]=learned
  @test LW.food_storage_survival(map,5,1.)≈.25
  @test score(learned,"keep_fish_until_tomorrow")<score(ordinary,"keep_fish_until_tomorrow")
  @test score(learned,"cook_owned_fish")==score(ordinary,"cook_owned_fish")
  # Separate experimental estimate: observed plan execution, not metabolism.
  # One explicit optimistic prior; one observed missed meal lowers the estimate.
  followthrough=(completed=1.,observed=1.)
  followthrough=(completed=followthrough.completed,observed=followthrough.observed+1)
  revised=meal_goal_rows(map,options;meal_followthrough=followthrough.completed/followthrough.observed)
  report["after_unfulfilled_meal_plan"]=revised
  @test score(revised,"keep_fish_until_tomorrow")<score(learned,"keep_fish_until_tomorrow")
  parent=ForecastDifference();trade=ForecastDifference()
  observe_difference!(trade,1,1.,1.) # possession transferred, not eaten
  @test residual_h(trade)==0.
  @test !observe_difference!(parent,1,2.,nothing)
  @test isempty(parent.receipts)
  observe_difference!(parent,1,2.,0.) # tried to eat; observed spoiled
  @test residual_h(parent)==2.
  @test !observe_difference!(parent,1,2.,0.)
  report["parent_H_after_spoiled_meal"]=residual_h(parent)
  report["trade_H_after_transfer"]=residual_h(trade)
 end
 output=isempty(ARGS) ? joinpath(@__DIR__,"meal_goal_probe_result.json") : ARGS[1]
 write(output,JSON3.write(report))
 println("report: ",output)
end
run_meal_goal_probe()
