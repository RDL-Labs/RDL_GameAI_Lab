using Test, Serialization
include("../../src/lw/LW.jl")
@testset "continuous hunger and frozen relief forecast" begin
 @test LW.hunger_pressure(81.)==LW.hunger_pressure(80.)==0.
 @test 0<LW.hunger_pressure(79.9)<LW.hunger_pressure(70.)<LW.hunger_pressure(60.)
 h=LW.hunger_state("a")
 LW.hunger_update!(h,"a",0,70.;continuous=true)
 @test h["intensity"]==.25
 LW.hunger_update!(h,"a",60_000_000,70.;continuous=true)
 @test h["H"]==0
 LW.hunger_expect!(h,"home",60_000_000,70.,100.,2.)
 LW.hunger_update!(h,"a",110_000_000,69.;continuous=true)
 @test h["H"]==0
 LW.hunger_expect!(h,"home",110_000_000,69.,100.,2.)
 @test h["forecast"]["started_us"]==60_000_000
 LW.hunger_update!(h,"a",210_000_000,68.;continuous=true)
 @test h["H"]==.5
 LW.hunger_home_observe!(h,0,210_000_000)
 @test h["H"]==1
 @test LW.hunger_relief_score(h,70.,10.,0.,1.)>LW.hunger_relief_score(h,70.,100.,2.,1.)
 @test LW.hunger_relief_score(h,70.,10.,0.,1.)>LW.hunger_relief_score(h,70.,10.,0.,0.)
 LW.hunger_update!(h,"a",220_000_000,81.;continuous=true)
 @test h["H"]==0 && h["forecast"]===nothing
end
@testset "completed delivery is not reopened by hunger" begin
 s=LW.mb_map_state("a");s["daily_plan"]=LW.mb_daily_plan_state("a",9)
 LW.mb_plan_context!(s,0,600_000_000,70.,0.)
 move=LW.D("visible"=>[LW.D("ref"=>0,"distance"=>1.)])
 LW.mb_daily_request!(s,move,nothing,false,0,70.,0.,0,600_000_000)
 a=s["daily_plan"]["active"];a["closed"]=true
 h=LW.hunger_state("a");LW.hunger_update!(h,"a",1,70.;continuous=true)
 LW.hunger_home_observe!(h,2,1);s["hunger_forecast"]=h
 choice=LW.mb_daily_request!(s,move,LW.D("distance"=>0.),true,0,70.,0.,1,600_000_000;replenishing=true)
 @test a["closed"]
 @test haskey(h,"closed_choice")
 @test 0<last(s["daily_plan"]["decisions"])["return_probability"]<1
 @test LW.mb_daily_request!(s,move,LW.D("distance"=>0.),true,0,70.,0.,2,600_000_000)==choice
end

@testset "meal review follows the change in H, including across resume" begin
 s=LW.mb_map_state("a")
 daily=s["daily_plan"]=LW.mb_daily_plan_state("a",9)
 LW.mb_plan_context!(s,0,600_000_000,70.,0.)
 move=LW.D("visible"=>[LW.D("ref"=>0,"distance"=>1.)])
 home=LW.D("distance"=>0.)
 request=(m,t)->LW.mb_daily_request!(m,move,home,true,0,70.,0.,t,600_000_000)
 request(s,0)
 plan=daily["active"]
 plan["closed"]=true
 h=s["hunger_forecast"]=LW.hunger_state("a")
 LW.hunger_update!(h,"a",1,70.;continuous=true)
 LW.hunger_home_observe!(h,2,1)
 # Repeat the same draw at review to test keeping the original estimate.
 initial_rng=copy(daily["rng"])
 choice=request(s,1)
 @test last(daily["decisions"])["review_reason"]=="unselected"
 @test !haskey(h["closed_choice"],"next_us")
 forecast=copy(h["forecast"])
 n=length(daily["decisions"])
 io=IOBuffer()
 serialize(io,s)
 seekstart(io)
 restored=deserialize(io)
 # A saved decision from the old timer path also keeps a live forecast.
 h["closed_choice"]=LW.D("plan_started_us"=>plan["started_us"],"home"=>choice,"next_us"=>64_000_001)
 for map in (s,restored)
  state=map["daily_plan"]
  meal=map["hunger_forecast"]
  rng=copy(state["rng"])
  @test request(map,65_000_001)==choice
  meal["H"]=prevfloat(LW.TIME_FORECAST_RULES.review_residual_step)
  @test request(map,130_000_001)==choice
  @test length(state["decisions"])==n && rand(copy(state["rng"]))==rand(rng)
  state["rng"]=copy(initial_rng)
  meal["H"]=LW.TIME_FORECAST_RULES.review_residual_step
  @test request(map,130_000_002)==choice
  @test meal["forecast"]==forecast
  review=last(state["decisions"])
  @test review["review_reason"]=="pressure_increased"
  @test review["H_before"]==review["H"]==meal["closed_choice"]["reviewed_H"]
  @test request(map,220_000_002)==choice
  @test length(state["decisions"])==n+1
  LW.hunger_update!(meal,"a",220_000_003,81.;continuous=true)
  request(map,220_000_003)
  @test length(state["decisions"])==n+1
  LW.hunger_update!(meal,"a",220_000_004,70.;continuous=true)
  request(map,220_000_004)
  @test meal["forecast"]["started_us"]==220_000_004 && state["active"]["closed"]
  @test last(state["decisions"])["review_reason"]=="unselected"
 end
end

@testset "observed meal shortfall can trigger an early review" begin
 s=LW.mb_map_state("a")
 daily=s["daily_plan"]=LW.mb_daily_plan_state("a",9)
 LW.mb_plan_context!(s,0,600_000_000,70.,0.)
 move=LW.D("visible"=>[LW.D("ref"=>0,"distance"=>1.)])
 request=t->LW.mb_daily_request!(s,move,nothing,false,0,70.,0.,t,600_000_000)
 request(0)
 daily["active"]["closed"]=true
 h=s["hunger_forecast"]=LW.hunger_state("a")
 LW.hunger_update!(h,"a",0,70.;continuous=true)
 LW.hunger_expect!(h,"home",0,70.,200.,0.)
 h["closed_choice"]=LW.D("plan_started_us"=>0,"home"=>true,"forecast_started_us"=>0,"reviewed_H"=>0.)
 n=length(daily["decisions"])
 LW.hunger_update!(h,"a",65_000_000,70.;continuous=true)
 @test request(65_000_000) && length(daily["decisions"])==n
 LW.hunger_home_observe!(h,0,66_000_000)
 chosen=LW.mb_daily_request!(s,move,nothing,true,0,70.,0.,66_000_000,600_000_000)
 @test last(daily["decisions"])["H_before"]==1.
 @test h["closed_choice"]["reviewed_H"]==h["H"]==(chosen ? 1. : 0.)
 @test request(66_000_000)==chosen && length(daily["decisions"])==n+1
 # Eating ends the forecast even if digestion has not yet reduced demand.
 h["forecast"]=nothing
 h["H"]=0.
 request(67_000_000)
 @test h["forecast"]["started_us"]==67_000_000 && length(daily["decisions"])==n+2
end
