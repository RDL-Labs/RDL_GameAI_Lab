using Test, Serialization
include("../../src/lw/LW.jl")
@testset "meal valuation connected to trade requests" begin
 m=LW.D("meal_goal_enabled"=>true,"food_clock"=>(now=0,day_us=17_280_000_000))
 for (k,t) in ((4,.4),(5,-1.),(7,2.));LW.food_remember_taste!(m,k,2,t,0);end
 b=LW.Body(10.,0.,80.,0.);stock=zeros(Int,8);stock[4]=1
 desire=LW.trade_request_desire(b,nothing,stock;map=m)
 @test desire.kind==7
 @test desire.gradient["meal_after"]>desire.gradient["meal_before"]
 stock[7]=1
 @test LW.trade_request_desire(b,nothing,stock;map=m)===nothing
 stock[7]=0
 kitchen=(foods=(inventory=Dict("a"=>[7]),),actor="a",facilities=(),position=(0.,0.),processing=false)
 @test LW.trade_request_desire(b,nothing,stock;map=m,kitchen)===nothing
 @test LW.trade_request_desire(b,nothing,stock;map=LW.D("meal_goal_enabled"=>true))===nothing
 f=LW.meal_goal_value(m,7,2,nothing,80.;cost=.1)
 intent=LW.D("method"=>"meal:7:false","food_kind"=>7,"meal_forecast"=>merge(f,(taste_scale=3.,)))
 LW.meal_goal_begin!(m,intent,0)
 @test m["meal_goal"]["pending"]!==nothing
 LW.food_desire_result!(m,LW.D("action"=>"item_accept"),"exchanged",0,0.,1)
 @test m["meal_goal"]["pending"]!==nothing
 LW.meal_goal_finish!(m,"ate",1.,2)
 @test m["meal_goal"]["H"]≈3.
 @test m["meal_goal"]["pending"]===nothing
 n=length(m["meal_goal"]["records"]);LW.meal_goal_finish!(m,"ate",1.,2)
 @test length(m["meal_goal"]["records"])==n
 io=IOBuffer();serialize(io,m);seekstart(io);restored=deserialize(io)
 @test restored["meal_goal"]==m["meal_goal"]
end
