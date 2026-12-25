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

@testset "a cue predicts its own next observation, separate from the parent" begin
    actor=first(LW.IDS)
    map=LW.mb_map_state(actor)
    loop=LW.BasicLoop("food";probabilistic=true)
    map["acquisition"]=D("choice"=>D("technique"=>"pickup","ref"=>7),"known_sources"=>Dict(8=>true))
    cue=D("method"=>"cue:shape:brown:0","priority"=>1.,"cue_kind"=>"shape","question"=>"target_observed","action"=>"scan")
    other=merge(cue,D("method"=>"cue:shape:orange:0"))
    now=1_000_000
    source="op:0:$actor"
    selected=LW.choose_method!(loop,[cue],source)
    prediction=LW.cue_forecast(loop,map,selected,"food",0)
    receipt=(cue_forecast=prediction,family="food",status="performed")
    map["current_us"]=now
    obs=D("source"=>"ob:$now:$actor","coverage"=>"complete")
    move=D("visible"=>Any[target(3;ref=8)],"food_coverage"=>"complete")
    # Same goal but another target selected meanwhile. Settle against ref 7.
    map["acquisition"]["choice"]["ref"]=8
    observe(r=receipt,m=move,o=obs,t=now)=LW.cue_observation(map,r,m,o,nothing,"fine",t)
    @test observe(merge(receipt,(status="blocked",)))===nothing
    @test observe(receipt,move,obs,now+1)===nothing
    @test observe(receipt,move,merge(obs,D("source"=>"old")))===nothing
    @test observe(receipt,merge(move,D("food_coverage"=>"partial")))===nothing
    @test observe(receipt,D())===nothing
    @test observe(receipt,merge(move,D("visible"=>[target(3)]))).found
    miss=observe()
    @test !miss.found && miss.evidence==(LW.SEARCH_PLACE_RULES.prior,0.)
    @test LW.method_distribution(loop,[cue,other])==[.5,.5]
    function settle()
        accepted=LW.resolve_method!(loop,source,nothing,false;method_forecast=miss.evidence,goal_forecast=(0.,0.))
        accepted && LW.record_cue_observation!(loop,miss)
        accepted
    end
    @test settle() && !settle()
    @test loop.forecast_balances[cue["method"]]["cue_seen"]==1
    @test loop.methods[cue["method"]].H>0 && loop.H==0
    @test LW.method_distribution(loop,[cue,other])[1]<.5
    @test LW.cue_forecast(loop,map,cue,"food",now).expected<prediction.expected
    priced=merge(cue,D("priority"=>0.,"mb_search_resistance"=>D("penalty"=>1.)))
    @test LW.method_score_parts(loop,priced).penalty==0
    @test LW.cue_forecast(loop,map,merge(cue,D("gradient_roll"=>true)),"food",now)===nothing
    map["acquisition"]["choice"]=nothing
    search=LW.cue_forecast(loop,map,merge(cue,D("action"=>"walk")),"food",0)
    looking=merge(receipt,(cue_forecast=search,))
    @test !observe(looking).found
    @test observe(looking).quality<miss.quality
    @test !observe(looking,merge(move,D("visible"=>[D("ref"=>9,"acquisition"=>"fishing")]))).found
    @test observe(looking,merge(move,D("visible"=>[target(3;ref=9)]))).found
    home_loop=LW.BasicLoop("home")
    home=LW.cue_forecast(home_loop,map,cue,"home",0)
    @test home.expected==LW.SEARCH_PLACE_RULES.prior
    @test LW.cue_observation(map,merge(receipt,(cue_forecast=home,family="home")),D(),obs,target(3),"fine",now).found
    io=IOBuffer();serialize(io,loop);seekstart(io)
    @test LW.cue_forecast(deserialize(io),map,cue,"food",now).expected==search.expected
    # A better-than-expected look can release the child's H without a pickup.
    LW.loop_forecast_difference!(loop,nothing,3.,0.)
    LW.choose_method!(loop,[cue],"op:$now:$actor")
    attempt=LW.cue_forecast(loop,map,cue,"food",now)
    map["current_us"]=2now
    success=observe(merge(receipt,(cue_forecast=attempt,)),
        merge(move,D("visible"=>[target(2;ref=9)])),merge(obs,D("source"=>"ob:$(2now):$actor")),2now)
    @test success.found
    @test LW.resolve_method!(loop,"op:$now:$actor",true,false;method_forecast=success.evidence,goal_forecast=(0.,0.))
    LW.record_cue_observation!(loop,success)
    @test loop.methods[cue["method"]].H==0. && loop.H==3.
    @test LW.cue_forecast(loop,map,cue,"food",2now).expected>attempt.expected
    @test LW.cue_forecast(LW.BasicLoop("food";h_mode=:legacy),map,cue,"food",2now)===nothing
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
