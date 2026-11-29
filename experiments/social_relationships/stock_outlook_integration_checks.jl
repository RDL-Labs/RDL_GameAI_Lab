include("camp_trade_processing_checks.jl")
@testset "stock outlook enters common valuation and desire" begin
    f=processing_fixture();a,b,c=f.ids
    for k in (1,3,4,5,7);LW.food_remember_taste!(f.maps[a],k,2,.5,0);end
    m=LW.trade_stock_model(f.maps[a],3.,0.)
    empty=zeros(Int,8);acorn=copy(empty);acorn[3]=2;fish=copy(empty);fish[7]=2
    @test LW.trade_stock_value(acorn,m).value>LW.trade_stock_value(empty,m).value
    @test LW.trade_stock_value(acorn,m).value>LW.trade_stock_value(fish,m).value
    ample=copy(empty);ample[4]=100;more=copy(ample);more[4]+=1
    @test LW.trade_stock_value(more,m).value≈LW.trade_stock_value(ample,m).value atol=1e-10
    security=D("required"=>3.,"expiry"=>nothing);security["stock_outlook"]=m
    valuation=LW.trade_valuation_context(f.w.bodies[a],nothing,security,D(),nothing)
    g=LW.trade_compound_gradient(empty,acorn,0.,valuation)
    @test g["security"]≈LW.trade_stock_value(acorn,m).value-LW.trade_stock_value(empty,m).value
    @test g["waste_relief"]==0
    @test LW.trade_compound_gradient(acorn,acorn,0.,valuation)["security"]==0
    f.maps[a]["food_security"]=security
    desire=LW.meal_goal_trade_desire(f.maps[a],f.w.bodies[a],nothing,empty;kitchen=f.kitchen(a))
    @test desire!==nothing
    @test haskey(desire.gradient,"stock_future")
    println(JSON3.write(D("acorn_future"=>g["security"],"desire"=>desire)))
end

