include(joinpath(@__DIR__,"mb_return_outlook_checks.jl"))

@testset "return proposals pay the same parent price once" begin
    for action in ("walk","scan"), target in (nothing,D("distance"=>4.))
        s,route=route_fixture()
        now=3_000_000
        s["edges"][first(route["mb_path"])]["action"]=action
        mb_plan_context!(s,now,4_000_000,90.,0.)
        options=[D("method"=>"other","action"=>"scan","priority"=>1.)]
        context=mb_offer_return!(s,options,move,"food",now)
        @test length(options)==2 && last(options)["action"]==action
        mb_parent_candidates!(s,options,"food",target)
        first_estimate=first(options)["mb_parent_estimate"]
        link_estimate=last(options)["mb_parent_estimate"]
        @test first_estimate==link_estimate && first_estimate!==link_estimate
        @test first_estimate["planning"]!==link_estimate["planning"]
        cost=first_estimate["planning"]["penalty"]+.1log1p(first_estimate["upper_actions"])
        @test first_estimate["planning"]["penalty"]>0
        @test all(p->p["priority"]≈1-cost,options)
        mb_project_return!(s,options,context,90.,now)
        @test all(p->p["priority"]≈1-cost-p["mb_return_outlook"]["pressure"],options)
        @test s["return_outlook"]["evaluated"]==1
    end
end

@testset "route base and late choices" begin
    s,p=route_fixture()
    base_priority=p["priority"]
    mb_plan_context!(s,3_000_000,5_000_000,90.,0.)
    mb_parent_candidates!(s,[p],"home",nothing)
    @test p["priority"]<base_priority
    mb_record!(s,p,"performed",.01,3_000_000)
    @test s["routes"]["active"]["priority"]==base_priority
    mb_observe!(s,chunk_view(4_000_000,"mid"),4_000_000)
    mb_plan_context!(s,4_000_000,5_000_000,90.,0.)
    loop=BasicLoop("home";probabilistic=true)
    options=mb_route_candidates!(s,move,"home",90.,0.,4_000_000)
    @test only(options)["priority"]≈base_priority
    options=mb_route_control!(s,options,loop,"home",4_000_000;record=false)
    arrival=goal_arrival_state()
    s["goal_arrival"]=D("home"=>arrival)
    goal_arrival_update!(arrival,D("forward"=>2.,"right"=>0.),"home",1.,4_000_000)
    goal_arrival_project!(arrival,options,move,"home",4_000_000;loop)
    @test length(options)==4 && last(options)["method"]=="goal_arrival:home"
    before=[p["priority"] for p in options]
    mb_parent_candidates!(s,options,"home",nothing)
    mb_route_decision!(s,options,loop,4_000_000)
    for (proposal,priority) in zip(options,before)
        estimate=proposal["mb_parent_estimate"]
        @test proposal["priority"]≈priority-estimate["planning"]["penalty"]-.1log1p(estimate["upper_actions"])
    end
    mass=only(s["routes"]["decisions"])["mass"]
    @test sum(values(mass))≈1.
    @test mass["arrival"]≈last(method_distribution(loop,options))
end

@testset "unfinished parent at a day boundary without daily delivery" begin
    for goal in ("food","home")
        s=mb_map_state("boundary")
        mb_plan_context!(s,9_000_000,10_000_000,90.,0.)
        p=D("method"=>"survey","action"=>"scan","priority"=>1.)
        mb_parent_candidates!(s,[p],goal,nothing)
        mb_parent_begin!(s,p,goal,nothing,9_000_000)
        mb_parent_record!(s,p,.1,9_000_000)
        parent=s["parent_mb"]
        old=parent["active"][goal]
        mb_plan_context!(s,10_000_000,10_000_000,90.,0.)
        @test mb_parent_H_increment!(s,goal,"op:9000000:boundary",false,10_000_000)!==nothing
        q=D("method"=>"step","action"=>"walk","priority"=>2.)
        mb_parent_candidates!(s,[q],goal,nothing)
        @test !haskey(parent["active"],goal)
        @test old["estimate"]["planning"]["deadline_us"]==10_000_000
        @test q["mb_parent_estimate"]["planning"]["available_seconds"]==10.
        model=parent["models"][goal*":search"]
        observation=only(model["observations"])
        @test !observation["completed"] && observation["actions"]==1 && observation["reason"]=="day_ended"
        @test parent["successes"]==0
        mb_parent_begin!(s,q,goal,nothing,10_000_000)
        active=parent["active"][goal]
        @test active["started_us"]==10_000_000 && active["actions"]==0
        mb_plan_context!(s,19_000_000,10_000_000,90.,0.)
        mb_parent_candidates!(s,[D("priority"=>0.)],goal,nothing)
        @test active===parent["active"][goal] && active["estimate"]["planning"]["deadline_us"]==20_000_000
        @test length(model["observations"])==1
    end
end

@testset "day boundary settles suspended and approach trials once" begin
    s=mb_map_state("approach")
    arrival=goal_arrival_state()
    s["goal_arrival"]=D("home"=>arrival)
    loop=BasicLoop("home";probabilistic=true)
    mb_plan_context!(s,0,10_000_000,90.,0.)
    p=D("action"=>"scan")
    mb_parent_begin!(s,p,"home",nothing,0)
    mb_parent_record!(s,p,.1,0)
    goal_arrival_update!(arrival,D("forward"=>2.,"right"=>0.),"home",1.,1_000_000)
    mb_parent_arrival_sync!(s,loop,"home",1_000_000)
    approach=D("action"=>"walk")
    mb_parent_begin!(s,approach,"home",nothing,1_000_000)
    mb_parent_record!(s,approach,.2,1_000_000)
    mb_plan_context!(s,10_000_000,10_000_000,80.,.1)
    for _ in 1:2
        mb_parent_daily_epoch!(s,"home")
    end
    parent=s["parent_mb"]
    @test parent["modes"]["home"]["suspended"]===nothing
    @test !haskey(parent["active"],"home")
    for (mode,actions,energy) in (("search",2,.3),("approach",1,.2))
        obs=only(parent["models"]["home:"*mode]["observations"])
        @test obs["actions"]==actions && obs["energy"]≈energy && !obs["completed"]
    end
end
