using Test, Random, Serialization, JSON3
include("../../src/lw/LW.jl")

# Controlled call-boundary observations, not a simulated market or a claim
# about long-run exchange frequency. Selection forecasts and H use real LW.
const TCF_ACTOR=first(LW.IDS)
const TCF_KEY="sell:7"
const TCF_EVIDENCE=LW.D("scope"=>"Controlled call-boundary receipts with real LW forecasts and residual updates; not market-frequency evidence.","price_cases"=>Any[])
function tcf_fixture(;payment=2,seed=11)
    map=LW.mb_map_state(TCF_ACTOR)
    for kind in (1,7);LW.food_remember_taste!(map,kind,2,.5,0);end
    stock=zeros(Int,8);stock[7]=8
    body=LW.Body(10.,0.,100.,0.)
    state=LW.incidental_item_state(TCF_ACTOR,seed)
    if payment!=1
        given=zeros(Int,8);given[7]=1
        wanted=zeros(Int,8);wanted[1]=payment
        bundle(food)=LW.D("items"=>Any[],"food"=>food)
        LW.item_exchange_accumulate!(LW.item_exchange_memory!(state),bundle(given),bundle(wanted),"known_peer",0.,1,0,1)
    end
    row=only(filter(r->r["kind"]==7,LW.configured_surplus_candidates(map,body,nothing,stock;state)))
    opportunity=LW.configured_trade_opportunity_enable!(state)
    (;map,stock,body,state,row,opportunity,benefit=row["gradient"]["total"])
end
function tcf_receipt(before,after;status="exchanged")
    owned(food)=LW.D("items"=>LW.D("held"=>Any[],"stored"=>Any[]),"food"=>copy(food))
    LW.D("status"=>status,"own_before"=>owned(before),"own_after"=>owned(after))
end
function tcf_sale_receipt(stock;payment=2,delivery=1)
    after=copy(stock);after[7]-=delivery;after[1]+=payment
    tcf_receipt(stock,after)
end
function tcf_expected_actual(model,result)
    before=result["own_before"]["food"];after=result["own_after"]["food"]
    material=sum(model["weights"][k]*(log1p(after[k])-log1p(before[k])) for k in eachindex(before))
    LW.trade_compound_gradient(before,after,material,model["valuation"];realized=true)["total"]
end
function tcf_begin!(f,id;benefit=f.benefit,model=f.row["evaluation_model"])
    LW.configured_trade_opportunity_begin!(f.state,TCF_KEY,benefit,LW.D("id"=>id,"created_us"=>1);
        evaluation_model=model,stock=f.stock)
end
tcf_evidence(f)=f.opportunity["evidence"][TCF_KEY]

@testset "conditional compensation survives an unexpectedly successful call" begin
    term_H=Dict{String,Float64}()
    for (label,payment,delivery) in (("full",2,1),("short",1,1),("free",0,1),("loss",0,4),("better",3,1))
        f=tcf_fixture();stock_before=copy(f.stock)
        other=LW.D("trials"=>2,"successes"=>0,"H"=>4.)
        f.opportunity["evidence"]["buy:1"]=deepcopy(other)
        loop_before=LW.loop_snapshot(f.state["loop"]);rng_before=deepcopy(f.state["loop"].rng)
        receipt=tcf_sale_receipt(f.stock;payment,delivery)
        actual=tcf_expected_actual(f.row["evaluation_model"],receipt)
        score_before=LW.configured_trade_opportunity_score(f.state,TCF_KEY,f.benefit)
        @test tcf_begin!(f,label)
        @test f.opportunity["pending"]["expected"]≈f.benefit/2
        LW.configured_trade_opportunity_finish!(f.state,true,2;reason="exchanged",result=receipt,event_id=label)
        evidence=tcf_evidence(f);occurrence=evidence["occurrence_balance"];terms=evidence["terms_balance"]
        @test occurrence["expected"]≈f.benefit/2
        @test occurrence["observed"]≈f.benefit
        @test occurrence["H"]==0
        @test terms["expected"]≈f.benefit
        @test terms["observed"]≈actual
        @test isapprox(terms["H"],max(0.,f.benefit-actual);atol=1e-12)
        @test evidence["H"]==terms["H"]
        @test f.opportunity["evidence"]["buy:1"]==other
        @test LW.loop_snapshot(f.state["loop"])==loop_before
        @test rand(deepcopy(f.state["loop"].rng))==rand(rng_before)
        @test f.stock==stock_before
        @test f.opportunity["pending"]===nothing
        term_H[label]=terms["H"]
        push!(TCF_EVIDENCE["price_cases"],LW.D("case"=>label,"payment_fruit"=>payment,"delivered_fish"=>delivery,
            "conditional_benefit"=>f.benefit,"actual"=>terms["observed"],"occurrence_H"=>occurrence["H"],"terms_H"=>terms["H"],
            "H"=>evidence["H"],"score_before"=>score_before,"score_after"=>LW.configured_trade_opportunity_score(f.state,TCF_KEY,f.benefit)))
    end
    @test isapprox(term_H["full"],0.;atol=1e-12) && term_H["better"]==0
    @test 0<term_H["short"]<term_H["free"]<term_H["loss"]
end

@testset "later full compensation does not erase previous terms shortfall" begin
    f=tcf_fixture()
    @test tcf_begin!(f,"partial")
    LW.configured_trade_opportunity_finish!(f.state,true,2;reason="exchanged",result=tcf_sale_receipt(f.stock;payment=1),event_id="partial")
    shortfall=tcf_evidence(f)["terms_balance"]["H"]
    @test shortfall>0
    @test tcf_begin!(f,"full")
    LW.configured_trade_opportunity_finish!(f.state,true,3;reason="exchanged",result=tcf_sale_receipt(f.stock),event_id="full")
    @test tcf_evidence(f)["terms_balance"]["H"]≈shortfall
    @test tcf_evidence(f)["occurrence_balance"]["H"]==0
    @test tcf_evidence(f)["H"]≈shortfall
    better=tcf_sale_receipt(f.stock;payment=3)
    improvement=tcf_expected_actual(f.row["evaluation_model"],better)-f.benefit
    @test improvement>0
    @test tcf_begin!(f,"better")
    LW.configured_trade_opportunity_finish!(f.state,true,4;reason="exchanged",result=better,event_id="better")
    @test tcf_evidence(f)["terms_balance"]["H"]≈max(0.,shortfall-improvement)
end

@testset "ordinary buy freezes the same owner value as its request" begin
    f=tcf_fixture()
    desire=LW.trade_request_desire(f.body,nothing,f.stock;map=f.map)
    @test desire!==nothing && desire.evaluation_model["mode"]=="compound"
    after=copy(f.stock);after[desire.kind]+=1
    key="buy:$(desire.kind)"
    LW.configured_trade_opportunity_begin!(f.state,key,desire.gradient["total"],LW.D("id"=>"buy:full");
        evaluation_model=desire.evaluation_model,stock=f.stock)
    LW.configured_trade_opportunity_finish!(f.state,true,2;reason="exchanged",result=tcf_receipt(f.stock,after),event_id="buy:full")
    terms=f.opportunity["evidence"][key]["terms_balance"]
    @test terms["observed"]≈desire.gradient["total"]
    @test isapprox(terms["H"],0.;atol=1e-12)
end

@testset "missing compensation differs from observed zero in the meal scale" begin
    map=LW.D("meal_goal_enabled"=>true,"food_clock"=>(now=0,day_us=17_280_000_000))
    for (kind,taste) in ((4,.4),(5,-1.),(7,2.));LW.food_remember_taste!(map,kind,2,taste,0);end
    stock=zeros(Int,8);stock[4]=1
    desire=LW.trade_request_desire(LW.Body(10.,0.,80.,0.),nothing,stock;map)
    @test desire.kind==7 && desire.evaluation_model["mode"]=="meal_stock"
    benefit=desire.gradient["total"]
    @test benefit>0
    for outcome in ("missing","partial_snapshot","missing_items","zero","full")
        state=LW.incidental_item_state(TCF_ACTOR,2)
        opportunity=LW.configured_trade_opportunity_enable!(state)
        model=deepcopy(desire.evaluation_model)
        LW.configured_trade_opportunity_begin!(state,"buy:7",benefit,LW.D("id"=>outcome);evaluation_model=model,stock)
        # All mutable inputs may change after the call; its scale stays frozen.
        fill!(model["meal_values"],0.);fill!(model["held"],100)
        after=copy(stock);outcome=="full" && (after[7]+=1)
        receipt=outcome=="missing" ? LW.D("status"=>"exchanged") : tcf_receipt(stock,after)
        outcome=="partial_snapshot" && delete!(receipt,"own_after")
        outcome=="missing_items" && delete!(receipt["own_after"],"items")
        LW.configured_trade_opportunity_finish!(state,true,2;reason="exchanged",result=receipt,event_id=outcome)
        evidence=opportunity["evidence"]["buy:7"]
        @test evidence["occurrence_balance"]["observed"]≈benefit
        if outcome in ("missing","partial_snapshot","missing_items")
            @test evidence["terms_balance"]==LW.forecast_difference_state()
            @test last(state["camp_trade"]["records"])["actual"]===nothing
        elseif outcome=="zero"
            @test evidence["terms_balance"]["observed"]==0
            @test evidence["terms_balance"]["H"]≈benefit
            @test last(state["camp_trade"]["records"])["actual"]==0
        else
            @test evidence["terms_balance"]["observed"]≈benefit
            @test evidence["terms_balance"]["H"]==0
        end
    end
end

@testset "frozen inputs, stale event binding, duplicate result and resume" begin
    f=tcf_fixture();receipt=tcf_sale_receipt(f.stock;payment=1)
    original_model=deepcopy(f.row["evaluation_model"])
    actual=tcf_expected_actual(original_model,receipt)
    @test tcf_begin!(f,"call:1")
    pending=deepcopy(f.opportunity["pending"])
    @test !tcf_begin!(f,"overlapping")
    @test f.opportunity["pending"]==pending
    f.row["evaluation_model"]["weights"].=0.
    f.row["evaluation_model"]["valuation"]["required"]=1_000.
    fill!(f.stock,0);empty!(f.state["exchange_relations"])
    LW.food_remember_taste!(f.map,1,2,-10.,3)
    @test f.opportunity["pending"]==pending
    io=IOBuffer();serialize(io,f.state);seekstart(io);restored=deserialize(io)
    untouched=deepcopy(f.opportunity)
    LW.configured_trade_opportunity_finish!(f.state,true,4;reason="stale",result=receipt,event_id="previous-call")
    @test f.opportunity==untouched
    for state in (f.state,restored)
        LW.configured_trade_opportunity_finish!(state,true,5;reason="exchanged",result=receipt,event_id="call:1")
    end
    @test restored["trade_opportunity"]==f.opportunity
    @test restored["camp_trade"]["records"]==f.state["camp_trade"]["records"]
    @test tcf_evidence(f)["terms_balance"]["observed"]≈actual
    settled=deepcopy(f.opportunity)
    LW.configured_trade_opportunity_finish!(f.state,true,6;reason="duplicate",result=receipt,event_id="call:1")
    @test f.opportunity==settled
    LW.configured_trade_opportunity_begin!(f.state,TCF_KEY,f.benefit,LW.D("id"=>"call:2");evaluation_model=original_model,stock=receipt["own_before"]["food"])
    next_pending=deepcopy(f.opportunity)
    LW.configured_trade_opportunity_finish!(f.state,true,7;reason="delayed_duplicate",result=receipt,event_id="call:1")
    @test f.opportunity==next_pending
    LW.configured_trade_opportunity_cancel!(f.state,8)
    interrupted=deepcopy(f.opportunity)
    LW.configured_trade_opportunity_finish!(f.state,true,9;reason="after_interrupt",result=receipt,event_id="call:2")
    @test f.opportunity==interrupted
end

@testset "occurrence keeps its own signed balance and legacy H migrates once" begin
    f=tcf_fixture();benefit=f.benefit
    f.opportunity["evidence"][TCF_KEY]=LW.D("trials"=>2,"successes"=>1,"H"=>3benefit)
    @test tcf_begin!(f,"legacy:1";model=nothing)
    LW.configured_trade_opportunity_finish!(f.state,true,2;reason="old_snapshot",result=tcf_sale_receipt(f.stock),event_id="legacy:1")
    evidence=tcf_evidence(f)
    @test evidence["occurrence_balance"]["expected"]≈3.5benefit
    @test evidence["occurrence_balance"]["observed"]≈benefit
    @test evidence["H"]≈2.5benefit
    @test evidence["terms_balance"]==LW.forecast_difference_state()
    prior=deepcopy(evidence)
    @test tcf_begin!(f,"legacy:2";model=nothing)
    frozen_expected=f.opportunity["pending"]["expected"]
    LW.configured_trade_opportunity_finish!(f.state,false,3;reason="expired",event_id="legacy:2")
    @test evidence["occurrence_balance"]["expected"]≈prior["occurrence_balance"]["expected"]+frozen_expected
    @test evidence["occurrence_balance"]["observed"]==prior["occurrence_balance"]["observed"]
    @test evidence["H"]≈prior["H"]+frozen_expected
    # Previously serialized pending dictionaries have no frozen model. A real
    # receipt cannot authorize inventing a new valuation at completion time.
    f.opportunity["pending"]=LW.D("key"=>TCF_KEY,"event"=>"old-pending","expected"=>benefit/2,"benefit"=>benefit)
    LW.configured_trade_opportunity_finish!(f.state,true,4;reason="old_pending",result=tcf_sale_receipt(f.stock),event_id="old-pending")
    @test evidence["terms_balance"]==LW.forecast_difference_state()
    @test evidence["H"]≈prior["H"]+frozen_expected-benefit/2

    # A fixed pair of forecast-time observations tests calibration directly.
    # The second pending is a saved pre-outcome forecast, not a new adaptive p.
    calibrated=tcf_fixture();@test tcf_begin!(calibrated,"pair:1";model=nothing)
    second_pending=deepcopy(calibrated.opportunity["pending"]);second_pending["event"]="pair:2"
    LW.configured_trade_opportunity_finish!(calibrated.state,false,2;reason="expired",event_id="pair:1")
    @test tcf_evidence(calibrated)["occurrence_balance"]["H"]≈calibrated.benefit/2
    calibrated.opportunity["pending"]=second_pending
    LW.configured_trade_opportunity_finish!(calibrated.state,true,3;reason="exchanged",event_id="pair:2")
    @test tcf_evidence(calibrated)["occurrence_balance"]["expected"]≈calibrated.benefit
    @test tcf_evidence(calibrated)["occurrence_balance"]["observed"]≈calibrated.benefit
    @test tcf_evidence(calibrated)["occurrence_balance"]["H"]==0
end

if !isempty(ARGS)
    ispath(ARGS[1]) && error("refusing to overwrite evidence: $(ARGS[1])")
    mkpath(dirname(abspath(ARGS[1])));write(ARGS[1],JSON3.write(TCF_EVIDENCE))
end
println(JSON3.write(TCF_EVIDENCE))
