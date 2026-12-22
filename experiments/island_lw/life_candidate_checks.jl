# CPU-only contracts for the normal LW decision path. No checkpoint required.
using Test
include("four_actors.jl")

@testset "Owned tick proposals and standalone projections" begin
    D=LW.D
    rows=[D("ref"=>string(i-1),"cost"=>1.,"resistance"=>2.5) for i in eachindex(LW.ANGLES)]
    move=D("energy"=>D("rows"=>rows),"visible"=>[D("appearance"=>"fruit","forward"=>2.,"right"=>0.)])
    options=Any[D("action"=>"walk","method"=>"toward","direction"=>2,"priority"=>1.,"mb_path"=>["a"]),
                D("action"=>"scan","method"=>"survey","priority"=>1.)]
    independent=LW.ground_candidates(options,move,2)
    fresh=deepcopy(options)
    @test LW.ground_candidates!(fresh,move,2)===fresh
    @test fresh==independent && fresh[1]["priority"]==.7
    push!(independent[1]["mb_path"],"b")
    @test options[1]["mb_path"]==["a"] && options[1]["priority"]==1.
    h=D("actor"=>"a","model"=>nothing,"admission"=>D("status"=>"LOCAL_ADOPTED"))
    for status in ("no_model","model_invalidated","not_comparable","no_matching_feasible_candidate","shadow","applied")
        if status!="no_model"
            h["model"]=D("model_ref"=>"m","formed_us"=>1,"appearance"=>status=="no_matching_feasible_candidate" ? "other" : "fruit")
        end
        h["invalidated"]=status=="model_invalidated"
        args=(enabled=status!="shadow",complete=status!="not_comparable")
        separate,t=LW.harvest_field(fresh,move,h,"a",1;args...)
        projected,u=LW.harvest_field(fresh,move,h,"a",1;owned=true,args...)
        @test separate==projected && t==u && u["status"]==status
        @test all(separate[i]!==fresh[i] for i in eachindex(fresh))
        if status=="applied"
            @test projected!==fresh && projected[1]!==fresh[1] && projected[2]===fresh[2]
            loop=LW.BasicLoop("food";probabilistic=true)
            @test LW.method_choice(loop,fresh)["method"]=="survey"
            @test LW.method_choice(loop,projected)["method"]=="toward"
            @test isempty(loop.methods) && fresh[1]["priority"]==.7
        else
            @test projected===fresh
        end
    end
    rows[3]["cost"]=nothing
    @test_throws ErrorException LW.ground_candidates!(fresh,move,2)
end

@testset "Route mass, order and random stream" begin
    D=LW.D
    for probabilistic in (true,false), size in (0,1,3)
        loop=LW.BasicLoop("home";probabilistic,seed=501)
        route=D("id"=>"r","effort"=>D("charged"=>1.),"uncertain"=>false)
        state=D("routes"=>D("active"=>route,"decisions"=>Any[]))
        options=Any[D("method"=>"m$i","priority"=>i/2,"question"=>"target_observed",
            "mb_control"=>i==3 ? "repair" : "continue","forecast_H"=>i/4) for i in 1:size]
        old,old_state=deepcopy((loop,state))
        LW.mb_route_decision!(old_state,options,old,42)
        expected=LW.choose_method!(old,options,"test")
        actual=LW.choose_method!(loop,options,"test";observe_distribution=LW.mb_route_observer(state,42))
        @test isequal(actual,expected) && isequal(state,old_state)
        @test isequal(LW.loop_snapshot(loop),LW.loop_snapshot(old)) && loop.trial==old.trial
        @test loop.rng==old.rng && collect(keys(loop.methods))==collect(keys(old.methods))
        state["routes"]["active"]=nothing
        @test LW.mb_route_observer(state,43)===nothing
    end
end
