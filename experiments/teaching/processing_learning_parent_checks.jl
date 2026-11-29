using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Boundary fixtures provide sensory packets and explicit execution receipts.
# They test goal ownership/credit, not the already-covered physical recipe engine.
function learning_parent_fixture(;enabled=true,confirmation_prior=1.)
    map=LW.D("actor"=>"learner","parent_mb"=>LW.D("food"=>7.,"home"=>3.),
        "meal_goal"=>LW.D("H"=>2.,"pending"=>"unrelated-meal"),
        "food_taste_experiences"=>LW.D("sentinel"=>LW.D("samples"=>2)))
    packet(second,appearance,activity)=LW.D("capture_us"=>second*1_000_000,
        "observer"=>"learner","source"=>"ob:$(second*1_000_000):learner",
        "peer"=>"teacher","place"=>"observed-workshop","appearance"=>appearance,"activity"=>activity)
    LW.processing_observe!(map,packet(0,"raw-seen","not_processing"),0)
    for second in 1:119
        LW.processing_observe!(map,packet(second,"raw-seen","processing"),second*1_000_000)
    end
    key=LW.processing_observe!(map,packet(120,"product-seen","not_processing"),120_000_000)
    if enabled
        LW.processing_learning_goal_begin!(map;strength=4.,confirmation_prior)
        LW.processing_learning_goal_enroll!(map,key)
    end
    loop=LW.BasicLoop("learner:observed-processing";probabilistic=true,seed=8)
    (;map,key,loop)
end
learning_parent_candidates(fixture;benefit=2.5)=LW.observed_processing_candidates(fixture.map,
    [(kind=3,appearance="raw-seen")],"observed-workshop","product-seen";benefit)
learning_parent_product(fixture;kwargs...)=only(filter(c->c["action"]=="process_food",learning_parent_candidates(fixture;kwargs...)))
function learning_parent_start!(fixture;source="practice:1",elapsed=120.,duration_observed=true)
    candidate=learning_parent_product(fixture)
    candidate["duration_observed"]=duration_observed
    plan=LW.choose_method!(fixture.loop,[candidate],source)
    trial=LW.observed_processing_begin!(fixture.map,fixture.loop,plan,source,200_000_000)
    elapsed>0 && LW.action_trial_step!(trial,elapsed,1.;now=400_000_000)
    plan
end
function learning_parent_roundtrip(fixture)
    stream=IOBuffer();serialize(stream,fixture);seekstart(stream);deserialize(stream)
end
learning_parent_target(fixture)=fixture.map["processing_learning_goal"]["targets"][fixture.key]
learning_parent_unrelated(map)=deepcopy((map["parent_mb"],map["meal_goal"],map["food_taste_experiences"]))

@testset "explicit owner intent enrolls observed relations only" begin
    unknown=LW.D("actor"=>"learner")
    for strength in (-1.,Inf,NaN,true), prior in (1.,)
        @test_throws ErrorException LW.processing_learning_goal_begin!(unknown;strength,confirmation_prior=prior)
    end
    for prior in (-.1,1.1,Inf,true)
        @test_throws ErrorException LW.processing_learning_goal_begin!(unknown;strength=4.,confirmation_prior=prior)
    end
    @test !haskey(unknown,"processing_learning_goal")
    @test_throws ErrorException LW.processing_learning_goal_enroll!(unknown,"invented")
    state=LW.processing_learning_goal_begin!(unknown;strength=4.,confirmation_prior=1.)
    @test LW.processing_learning_goal_begin!(unknown;strength=4.,confirmation_prior=1.)===state
    @test_throws ErrorException LW.processing_learning_goal_begin!(unknown;strength=5.,confirmation_prior=1.)
    @test_throws ErrorException LW.processing_learning_goal_enroll!(unknown,"invented")
    @test isempty(state["targets"])
    @test only(LW.observed_processing_candidates(unknown,[(kind=3,appearance="raw-seen")],
        "observed-workshop","product-seen"))["action"]=="rest"
    fixture=learning_parent_fixture()
    target=learning_parent_target(fixture)
    @test LW.processing_learning_goal_enroll!(fixture.map,fixture.key)===target
    @test !LW.processing_learning_goal_confirmed(fixture.map,fixture.key)
    @test target["confirmation_samples"]==target["confirmations"]==0
end

@testset "parent contribution is separate from product value and common selection" begin
    plain=learning_parent_fixture(;enabled=false);fixture=learning_parent_fixture()
    original=learning_parent_product(plain);candidate=learning_parent_product(fixture)
    @test candidate["expected_value"]==original["expected_value"]
    @test candidate["benefit"]==original["benefit"]==2.5
    @test candidate["probability"]==original["probability"]==.5
    @test candidate["parent_probability"]==1.
    @test candidate["parent_expected_value"]==candidate["parent_benefit"]==candidate["parent_contribution"]==4.
    @test candidate["priority"]==original["priority"]+4.
    @test candidate["forecast_H"]==original["forecast_H"]==0.
    probabilities=LW.method_distribution(fixture.loop,learning_parent_candidates(fixture))
    @test 0<probabilities[1]<probabilities[2]<1
    @test probabilities[2]≈exp(candidate["priority"])/(1+exp(candidate["priority"]))
    fixture.loop.H=20.
    @test LW.method_distribution(fixture.loop,learning_parent_candidates(fixture))==probabilities
    target=learning_parent_target(fixture)
    LW.forecast_difference!(target["confirmation_balance"],2.,0.)
    penalized=learning_parent_product(fixture)
    @test penalized["parent_contribution"]==2. && penalized["parent_forecast_H"]==2.
    @test penalized["forecast_H"]==0. && penalized["priority"]==original["priority"]+2.
    LW.forecast_difference!(target["confirmation_balance"],8.,0.)
    @test learning_parent_product(fixture)["priority"]==original["priority"]
    prior=learning_parent_fixture(;confirmation_prior=.25)
    @test learning_parent_product(prior)["parent_expected_value"]==1.
end

@testset "personal confirmation differs from manufacturing success" begin
    for output in ("product-seen","unexpected-product")
        fixture=learning_parent_fixture();unrelated=learning_parent_unrelated(fixture.map)
        plan=learning_parent_start!(fixture)
        @test LW.observed_processing_finish!(fixture.map,fixture.loop,"processed",output,400_000_000)
        target=learning_parent_target(fixture);parent=last(fixture.map["processing_learning_goal"]["records"])
        child=last(fixture.map["processing_mb"]["records"]);relation=fixture.map["processing_mb"]["relations"][fixture.key]
        @test target["confirmed"] && target["confirmation_samples"]==target["confirmations"]==1
        @test target["trial"]===nothing && parent["trial"]["status"]=="achieved"
        @test parent["expected_value"]==parent["actual_value"]==4. && parent["H"]==0.
        @test parent["trial"]["elapsed"]==parent["trial"]["energy"]==parent["trial"]["H"]==0.
        @test parent["product_matched"]==(output=="product-seen")
        @test child["expected_value"]==plan["expected_value"]
        @test child["actual_value"]≈(output=="product-seen" ? 2.5 : 0.)-120/1800
        @test relation["self_successes"]==Int(output=="product-seen")
        @test relation["self_failures"]==Int(output!="product-seen")
        @test child["H"]≈max(0.,child["expected_value"]-child["actual_value"])
        @test learning_parent_unrelated(fixture.map)==unrelated
        @test fixture.loop.H==0. && isempty(fixture.loop.forecast_balances)
        @test all(node.reward==node.H==0 for node in values(fixture.loop.methods))
        @test isempty(fixture.loop.credit_path)
        after=deepcopy(fixture.map)
        @test !LW.observed_processing_finish!(fixture.map,fixture.loop,"processed",output,400_000_000)
        @test fixture.map==after
        @test !haskey(learning_parent_product(fixture),"parent_contribution")
    end
end

@testset "unknown, interruption, no work and defer do not complete the parent" begin
    for (status,output,elapsed) in (("processed",nothing,120.),("sleep",nothing,60.),
                                  ("preparation_unavailable","raw-seen",0.))
        fixture=learning_parent_fixture();learning_parent_start!(fixture;elapsed)
        balance=deepcopy(learning_parent_target(fixture)["confirmation_balance"])
        LW.observed_processing_finish!(fixture.map,fixture.loop,status,output,400_000_000)
        target=learning_parent_target(fixture);record=last(fixture.map["processing_learning_goal"]["records"])
        @test !target["confirmed"] && target["confirmation_samples"]==target["confirmations"]==0
        @test target["trial"]===nothing && record["trial"]["status"]=="interrupted"
        @test record["actual_value"]===nothing && target["confirmation_balance"]==balance
        @test learning_parent_product(fixture)["parent_expected_value"]==4.
    end
    fixture=learning_parent_fixture();parent=deepcopy(fixture.map["processing_learning_goal"])
    plan=LW.choose_method!(fixture.loop,[first(learning_parent_candidates(fixture))],"hold:1")
    @test LW.observed_processing_begin!(fixture.map,fixture.loop,plan,"hold:1",200_000_000)===nothing
    LW.resolve_method!(fixture.loop,"hold:1",nothing,nothing;creditable=false,goal_H_increment=0.)
    @test fixture.map["processing_learning_goal"]==parent
    @test !LW.processing_learning_goal_confirmed(fixture.map,fixture.key)
end

@testset "frozen forecasts, result binding and checkpoint preserve goal ownership" begin
    fixture=learning_parent_fixture();plan=learning_parent_start!(fixture)
    restored=learning_parent_roundtrip(fixture)
    @test LW.loop_snapshot(restored.loop)==LW.loop_snapshot(fixture.loop)
    @test restored.map==fixture.map
    for item in (fixture,restored)
        # Mutating the caller's old plan cannot change either frozen trial.
        plan["parent_expected_value"]=999.;plan["benefit"]=999.
        LW.observed_processing_finish!(item.map,item.loop,"processed","product-seen",400_000_000)
    end
    @test fixture.map==restored.map && LW.loop_snapshot(fixture.loop)==LW.loop_snapshot(restored.loop)
    @test last(fixture.map["processing_learning_goal"]["records"])["expected_value"]==4.
    @test last(fixture.map["processing_mb"]["records"])["actual_value"]≈2.5-120/1800
    damaged=learning_parent_fixture();learning_parent_start!(damaged)
    learning_parent_target(damaged)["trial"]["id"]="another-operation"
    before=deepcopy(damaged.map);loop_before=LW.loop_snapshot(damaged.loop)
    @test_throws ErrorException LW.observed_processing_finish!(damaged.map,damaged.loop,"processed","product-seen",400_000_000)
    @test damaged.map==before && LW.loop_snapshot(damaged.loop)==loop_before
end

@testset "partial unbound progress is not a complete duration sample" begin
    fixture=learning_parent_fixture()
    learning_parent_start!(fixture;elapsed=30.,duration_observed=false)
    LW.observed_processing_finish!(fixture.map,fixture.loop,"processed","product-seen",400_000_000)
    relation=fixture.map["processing_mb"]["relations"][fixture.key]
    @test relation["self_successes"]==1 && relation["self_duration_samples"]==0 && relation["self_seconds_sum"]==0.
    @test LW.processing_relation_forecast(relation).seconds==120.
    @test learning_parent_target(fixture)["confirmed"]
    learning_parent_start!(fixture;source="practice:2",elapsed=150.)
    LW.observed_processing_finish!(fixture.map,fixture.loop,"processed","product-seen",500_000_000)
    @test relation["self_successes"]==2 && relation["self_duration_samples"]==1 && relation["self_seconds_sum"]==150.
    @test LW.processing_relation_forecast(relation).seconds==150.
    delete!(relation,"self_duration_samples");relation["self_seconds_sum"]=260.
    @test LW.processing_relation_forecast(relation).seconds==130.
    learning_parent_start!(fixture;source="practice:3",elapsed=20.,duration_observed=false)
    LW.observed_processing_finish!(fixture.map,fixture.loop,"processed","product-seen",600_000_000)
    @test relation["self_successes"]==3 && relation["self_duration_samples"]==2 && relation["self_seconds_sum"]==260.
    @test LW.processing_relation_forecast(relation).seconds==130.
end
