using Test, Random, Serialization
include("../../src/lw/LW.jl")
include("../social_relationships/aid_loss_model.jl")

penalty_candidate(method,priority;kwargs...)=merge(
    LW.D("method"=>method,"priority"=>Float64(priority),"question"=>"forecast_value"),
    LW.D(string(key)=>value for (key,value) in kwargs))

@testset "fixed score conversion, including negative values" begin
    @test isempty(LW.relational_score_distribution(Float64[]))
    @test LW.relational_score_distribution([-10.])==[1.]
    @test LW.relational_score_distribution([0.,0.])==[.5,.5]
    probabilities=LW.relational_score_distribution([-1.,-2.,-4.])
    @test all(>(0.),probabilities) && sum(probabilities)≈1.
    @test probabilities[1]/probabilities[2]≈exp(1.)
    @test LW.relational_score_distribution([999.,998.,996.])≈probabilities
    @test LW.relational_score_distribution([1e300,-1e300])≈[1.,exp(-600.)]
end

@testset "both update modes select by candidate-owned penalties" begin
    for mode in (:forecast_difference,:legacy)
        loop=LW.BasicLoop("penalty:$mode";probabilistic=true,seed=17,h_mode=mode)
        rows=[penalty_candidate("a",3.),penalty_candidate("b",1.),penalty_candidate("c",0.)]
        baseline=LW.method_distribution(loop,rows)
        loop.H=32.
        rows[1]["decision_H"]=64.;rows[2]["goal_arrival"]=true
        @test LW.method_distribution(loop,rows)==baseline
        @test all(LW.method_score_parts(loop,row).temperature==1. for row in rows)

        loop.methods["a"]=LW.MethodNode(6.,2.,0)
        penalized=LW.method_distribution(loop,rows)
        @test penalized[1]<baseline[1]
        @test penalized[2]/penalized[3]≈baseline[2]/baseline[3]
        @test LW.method_score_parts(loop,rows[1]).penalty==3. # no old cap at 2
        loop.methods["a"].H=12.
        @test LW.method_distribution(loop,rows)[1]<penalized[1]
        loop.methods["a"].failure_H_total=100.
        loop.methods["a"].failure_count=8
        single_penalty=LW.method_distribution(loop,rows)
        loop.methods["a"].failure_H_total=0.
        @test LW.method_distribution(loop,rows)==single_penalty
        @test LW.method_score_parts(loop,rows[1]).repulsion==0.

        rows[1]["forecast_H"]=0.
        @test LW.method_distribution(loop,rows)==baseline
        rows[1]["forecast_H"]=4.
        @test LW.method_score_parts(loop,rows[1]).penalty==2.
        loop.methods["a"].reward=3.
        rows[1]["observation_log_prior"]=-.25
        @test LW.method_score_parts(loop,rows[1]).score≈3.0 + log(4.) - 2.0 - .25

        # Read-only scoring neither creates missing nodes nor advances a draw.
        state=LW.loop_snapshot(loop);rng_before=copy(loop.rng)
        LW.method_distribution(loop,rows);LW.method_choice(loop,rows)
        @test LW.loop_snapshot(loop)==state
        @test rand(copy(loop.rng))==rand(rng_before)
    end
end

@testset "ranked and probabilistic paths use the same composed score" begin
    for mode in (:forecast_difference,:legacy)
        loop=LW.BasicLoop("rank:$mode";h_mode=mode)
        rows=[penalty_candidate("a",2.),penalty_candidate("b",1.)]
        loop.methods["a"]=LW.MethodNode(4.,2.,1)
        loop.methods["b"]=LW.MethodNode(4.,2.,20)
        # Both are unresolved: recency cannot replace the better score.
        @test LW.method_choice(loop,rows)["method"]=="a"
        loop.methods["b"].reward=3.
        @test LW.method_choice(loop,rows)["method"]=="b"
        rows[2]["observation_log_prior"]=-2.
        @test LW.method_choice(loop,rows)["method"]=="a"
        # Establish exact score ties without depending on cancellation rounding.
        loop.methods["b"].reward=0.
        rows[2]["priority"]=2.;rows[2]["observation_log_prior"]=0.
        @test LW.method_choice(loop,reverse(rows))["method"]=="a"
        loop.methods["b"].last_selected=1
        @test LW.method_choice(loop,reverse(rows))["method"]=="a"
        chosen=LW.choose_method!(loop,rows,"ranked")
        @test chosen["selection_mode"]=="weighted"
    end
end

@testset "selected record, explanation and restored RNG agree" begin
    for mode in (:forecast_difference,:legacy)
        loop=LW.BasicLoop("trace:$mode";probabilistic=true,seed=52,h_mode=mode)
        loop.H=32.
        loop.methods["give"]=LW.MethodNode(3.,2.,0)
        loop.methods["give"].reward=2.
        rows=[penalty_candidate("hold",-.3),penalty_candidate("give",-.1;decision_H=64.)]
        probabilities=LW.method_distribution(loop,rows)
        io=IOBuffer();serialize(io,loop);seekstart(io);restored=deserialize(io)
        chosen=LW.choose_method!(loop,rows,"choice")
        restored_choice=LW.choose_method!(restored,deepcopy(rows),"choice")
        @test chosen==restored_choice
        @test LW.loop_snapshot(loop)==LW.loop_snapshot(restored)
        @test rand(copy(loop.rng))==rand(copy(restored.rng))
        selected_index=findfirst(row->row["method"]==chosen["method"],rows)
        @test chosen["selection_probability"]==probabilities[selected_index]
        @test chosen["selection_mode"]=="probabilistic_H"
        relation=LW.D()
        LW.gradient_capture!(relation,loop,rows,chosen,"choice",0)
        record=only(relation["gradient_maps"]["records"])
        @test record["selected"]==chosen["method"]
        for (candidate,probability) in zip(rows,probabilities)
            traced=only(filter(row->row["method"]==candidate["method"],record["candidates"]))
            @test traced["probability"]==probability
            @test traced["temperature"]==1. && traced["repulsion"]==0.
            @test traced["log_weight"]==LW.method_score_parts(loop,candidate).score
        end
    end
end

@testset "aid loss prototype: expected loss and residual H remain distinct" begin
    owner,peer=LW.IDS[1:2]
    kind=Int(LW.RDLBody.COOKED_FISH);horizon=17_280.
    map=LW.mb_map_state(owner)
    LW.food_remember_taste!(map,kind,2,.5,0)
    relation=LW.social_relations_state(owner;relational=true)
    relation["social_view"]=LW.D("actor"=>owner,"capture_us"=>0,"peers"=>Any[
        LW.D("ref"=>peer,"contact"=>true,"expression"=>(calm=1.,distress=0.,fear=0.))])
    relation["food_security"]=LW.food_security_state()
    relation["food_security"]["required"]=1.
    relation["food_security"]["estimate"]=LW.D("horizon_seconds"=>horizon)
    probe=aid_loss_forecasts(relation,map,LW.Body(10.,0.,95.,0.),nothing,kind,6;
        now=0,horizon_seconds=horizon,day_seconds=horizon,attempt_cost=.002,
        retention_probability=1.,delivery_probability=.5)
    @test probe!==nothing
    @test probe.comparison.advantage<0.
    for mode in (:forecast_difference,:legacy)
        loop=LW.BasicLoop("aid:$mode";probabilistic=true,h_mode=mode)
        baseline=LW.method_distribution(loop,probe.candidates)
        @test baseline≈probe.probabilities
        @test 0.0 < baseline[2] < .5 # expected loss lowers probability, without inventing H
        loop.H=32.
        @test LW.method_distribution(loop,probe.candidates)==baseline
        @test isempty(loop.methods) # no forecast was resolved during valuation
        aid_method=probe.candidates[2]["method"]
        loop.methods[aid_method]=LW.MethodNode(4.,2.,0)
        penalized=LW.method_distribution(loop,probe.candidates)
        @test penalized[2]<baseline[2]
        @test (penalized[2]/penalized[1])/(baseline[2]/baseline[1])≈exp(-2.)
        @test probe.candidates[2]["priority"]==probe.comparison.action.net
    end
end
