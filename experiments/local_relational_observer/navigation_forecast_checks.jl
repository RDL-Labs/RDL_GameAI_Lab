using Test, Serialization
include("../../src/lw/LW.jl")
const D=LW.D
function test_move()
    D("energy"=>D("rows"=>[D("status"=>"performed","distance"=>.5) for _ in LW.ANGLES]),"run_rows"=>Any[])
end
target(distance;ref=7)=D("forward"=>Float64(distance),"right"=>0.,"distance"=>Float64(distance),"ref"=>ref)
function select_probe!(loop,source)
    LW.choose_method!(loop,[D("method"=>"approach","priority"=>0.,"question"=>"progress")],source)
end
@testset "observed movement uses common forecast difference" begin
    move=test_move();plan=D("action"=>"walk","direction"=>0,"approach_angle"=>0.)
    forecast=LW.navigation_forecast(plan,move,target(10),"food")
    @test forecast["expected"]≈1.
    @test LW.navigation_forecast_result(forecast,nothing,[target(9.5)])==(1.,1.)
    @test LW.navigation_forecast_result(forecast,nothing,[target(10)])==(1.,0.)
    @test LW.navigation_forecast_result(forecast,nothing,[target(9.5;ref=8)])===nothing
    @test LW.navigation_forecast_result(forecast,nothing,Any[])===nothing
    @test LW.navigation_forecast(plan,move,nothing,"food")===nothing
    coarse=target(10);coarse["distance_estimated"]=true
    @test LW.navigation_forecast(plan,move,coarse,"food")===nothing
    @test LW.navigation_forecast_result(forecast,nothing,[coarse])===nothing
    # Deliberate detour: moving farther away as forecast is not a failure.
    detour=merge(plan,D("approach_angle"=>180.))
    detour_forecast=LW.navigation_forecast(detour,move,target(10),"food")
    evidence=LW.navigation_forecast_result(detour_forecast,nothing,[target(10.5)])
    @test evidence==(-1.,-1.)
    loop=LW.BasicLoop("food";probabilistic=true)
    select_probe!(loop,1)
    LW.resolve_method!(loop,1,true,false;method_forecast=evidence)
    @test loop.methods["approach"].H==0. && loop.H==0.
    select_probe!(loop,2)
    LW.resolve_method!(loop,2,false,false;method_forecast=LW.navigation_forecast_result(forecast,nothing,[target(10)]))
    @test loop.methods["approach"].H==1. && loop.H==0.
    select_probe!(loop,3)
    LW.resolve_method!(loop,3,true,false;method_forecast=(1.,1.))
    @test loop.methods["approach"].H==1. # Matching one step does not erase old difference.
    select_probe!(loop,4)
    LW.resolve_method!(loop,4,true,false;method_forecast=(1.,2.))
    @test loop.methods["approach"].H==0.
    @test !LW.resolve_method!(loop,4,true,false;method_forecast=(1.,2.))
    @test LW.navigation_forecast_result(forecast,nothing,[target(10)];sensitivity=.5)==(.5,0.)
    short=LW.navigation_forecast(merge(plan,D("approach_span"=>.2)),move,target(10),"home")
    @test short["scale"]==.2
    @test LW.navigation_forecast_result(short,target(9.8),Any[])[1]≈1.
    stats=D();LW.navigation_forecast_record!(stats,forecast,nothing)
    LW.navigation_forecast_record!(stats,forecast,(1.,0.))
    @test stats["navigation_forecast_stats"]["unobserved"]==1
    @test stats["navigation_forecast_stats"]["evaluated"]==1
end
@testset "exploration discovery uses the same ledger" begin
    map=LW.mb_map_state(first(LW.IDS))
    # Accumulate two forecast units beyond the allowance, then credit one discovery.
    band=LW.time_forecast(100.)
    LW.acquisition_result!(map,"explore",nothing,100.,band["upper_seconds"]+2*band["center_seconds"],false;now=1)
    @test map["acquisition"]["methods"]["explore"]["H"]==2.
    @test LW.acquisition_observe!(map,[D("ref"=>1,"acquisition"=>"pickup")])
    @test map["acquisition"]["methods"]["explore"]["H"]==1.
    @test get(map["acquisition"]["methods"],"pickup",nothing)===nothing
    @test !LW.acquisition_observe!(map,[D("ref"=>1,"acquisition"=>"pickup")])
    io=IOBuffer();serialize(io,map);seekstart(io);restored=deserialize(io)
    @test restored["acquisition"]==map["acquisition"]
end

@testset "absence of food never debits the landmark used to move" begin
    actor=first(LW.IDS)
    map=LW.mb_map_state(actor)
    loop=LW.BasicLoop("food";probabilistic=true)
    method="cue:surface:worn_ground:0"
    cue=D("method"=>method,"priority"=>1.,"cue_kind"=>"surface","question"=>"target_observed","action"=>"walk")
    other=merge(cue,D("method"=>"cue:shape:orange:0"))
    now=1_000_000
    obs=D("source"=>"ob:$now:$actor","coverage"=>"complete")
    map["current_us"]=now
    for action in ("walk","scan")
        plan=LW.choose_method!(loop,[merge(cue,D("action"=>action))],action)
        @test LW.cue_forecast(loop,plan,"food",0)===nothing
        @test LW.resolve_method!(loop,action,false,false;goal_forecast=(0.,0.))
        @test loop.methods[method].H==loop.H==0.
        @test loop.methods[method].failure_count==0
        @test LW.method_distribution(loop,[cue,other])==[.5,.5]
    end
    # Only a specific observed depleted source dims, even for two sources
    # reached through the same landmark. Seeing available food restores it.
    food=D("goal"=>"food","food_ref"=>7)
    LW.mb_observe_food_availability!(map,D("empty_food_sites"=>[7]),now)
    @test LW.mb_food_availability(map,food)<1.
    @test LW.mb_food_availability(map,merge(food,D("food_ref"=>8)))==1.
    @test LW.mb_food_availability(map,merge(food,D("goal"=>"home")))==1.
    @test LW.method_distribution(loop,[cue,other])==[.5,.5]
    LW.mb_observe_food_availability!(map,D("visible"=>[target(3)]),2now)
    @test LW.mb_food_availability(map,food)==1.

    # An old pending food prediction cannot contaminate the next movement.
    old=(cue_forecast=(family="food",),family="food",status="performed")
    @test LW.cue_observation(map,old,obs,nothing,"fine",now)===nothing
    home=LW.BasicLoop("home")
    prediction=LW.cue_forecast(home,cue,"home",0)
    pending=(cue_forecast=prediction,family="home",status="performed")
    @test LW.cue_observation(map,pending,obs,target(3),"fine",now).found
    @test !LW.cue_observation(map,pending,obs,nothing,"fine",now).found
    @test LW.cue_observation(map,merge(pending,(status="blocked",)),obs,nothing,"fine",now)===nothing
    @test LW.cue_observation(map,pending,merge(obs,D("source"=>"old")),nothing,"fine",now)===nothing

    # Previous A18 cue history at the sixth look. A real distance residual,
    # the parent ledger and the audit record must survive restoration.
    LW.loop_forecast_difference!(loop,method,.6125,0.)
    loop.forecast_balances[method]["cue_seen"]=3.
    LW.loop_forecast_difference!(loop,nothing,3.,0.)
    select_probe!(loop,3)
    LW.resolve_method!(loop,3,false,false;method_forecast=(1.,0.))
    @test LW.method_distribution(loop,[cue,other])[1]<.5
    io=IOBuffer();serialize(io,loop);seekstart(io);restored=deserialize(io)
    LW.retire_food_cue_forecasts!(restored)
    @test LW.method_distribution(restored,[cue,other])==[.5,.5]
    @test restored.forecast_balances[method]["retired_food_cue"]==loop.forecast_balances[method]
    @test restored.methods["approach"].H==1. && restored.H==3.
    LW.loop_forecast_difference!(restored,method,1.,0.)
    LW.retire_food_cue_forecasts!(restored)
    @test restored.methods[method].H==1.
    priced=merge(cue,D("mb_search_resistance"=>D("penalty"=>1.)))
    @test LW.method_score_parts(restored,priced).penalty==1/restored.threshold
end

@testset "only current parent forecast excess broadens cue recall" begin
    actor=first(LW.IDS)
    map=LW.mb_map_state(actor)
    loop=LW.BasicLoop("food")
    LW.loop_forecast_difference!(loop,nothing,17.,0.)
    plan=D()
    LW.mb_parent_begin!(map,plan,"food",nothing,0)
    LW.mb_parent_record!(map,plan,0.,0)
    trial=map["parent_mb"]["active"]["food"]
    @test LW.mb_parent_H_increment!(map,"food","op:0:$actor",false,1_000_000)==0
    @test LW.mb_parent_cue_H!(map,loop,"food")==0
    trial["actions"]=ceil(Int,trial["estimate"]["upper_actions"])+4*trial["estimate"]["progress_window"]
    push!(trial["scenes"],"one","two")
    LW.mb_parent_record!(map,plan,0.,1_000_000)
    excess=LW.mb_parent_H_increment!(map,"food","op:1000000:$actor",false,2_000_000)
    @test excess>0
    @test LW.mb_parent_H_increment!(map,"food","op:1000000:$actor",false,2_000_000)==excess
    LW.loop_forecast_difference!(loop,nothing,excess,0.)
    @test LW.mb_parent_cue_H!(map,loop,"food")==excess
    @test LW.mb_retrieval_budget(excess)>LW.mb_retrieval_budget(0.)
    # Include a later step so the lower-bound learner has fresh evidence to log.
    LW.mb_parent_record!(map,plan,0.,2_000_000)
    LW.mb_plan_context!(map,10_000_000,10_000_000,100.,0.)
    @test LW.mb_parent_cue_H!(map,loop,"food")==0
    @test loop.H==17+excess
    @test !haskey(map["parent_mb"]["active"],"food")
    @test only(map["parent_mb"]["models"]["food:search"]["observations"])["reason"]=="day_ended"
end
