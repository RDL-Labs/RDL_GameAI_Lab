using Test, JSON3, Serialization
include("../../src/lw/LW.jl")
const SALE_ACTOR=first(LW.IDS)
const SALE_DAY=17_280_000_000
function sale_fixture()
    map=LW.mb_map_state(SALE_ACTOR)
    for kind in (1,7);LW.food_remember_taste!(map,kind,2,.5,0);end
    stock=zeros(Int,8);stock[7]=8
    (;map,stock,body=LW.Body(10.,0.,100.,0.),state=LW.incidental_item_state(SALE_ACTOR,1))
end
sale_row(rows,kind)=only(filter(r->r["kind"]==kind,rows))
const SALE_EVIDENCE=LW.D("scope"=>"local conditional forecasts and real call selector; not long-run exchange frequency")

@testset "sale values conditional proceeds, not only giving goods away" begin
    f=sale_fixture();original=(copy(f.stock),JSON3.write(f.state),JSON3.write(f.map))
    row=sale_row(LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state=f.state),7)
    valuation=LW.trade_valuation_context(f.body,nothing,nothing,LW.D(),nothing)
    after=copy(f.stock);after[7]-=1
    release=LW.trade_compound_gradient(f.stock,after,
        LW.food_trade_weight(f.body,nothing,7;map=f.map)*(log1p(after[7])-log1p(f.stock[7])),valuation)
    @test release["total"]<0<row["gradient"]["total"]
    @test row["terms_source"]=="requested_terms"
    @test row["forecast_stage"]=="conditional_agreement" && !row["payment_observed"]
    @test row["want_food"][1]==1 && row["give_food"][7]==1
    @test (f.stock,JSON3.write(f.state),JSON3.write(f.map))==original
    @test row["gradient"]["total"]≈sum(row["gradient"][k] for k in ("material","security","aid","relationship","waste_relief","investment","cost"))
    @test isempty(LW.configured_surplus_candidates(LW.D(),f.body,nothing,f.stock))
    @test isempty(LW.configured_surplus_candidates(f.map,f.body,nothing,zeros(Int,8)))
    @test all(t->t.give!=t.want,LW.sale_payment_hypotheses(f.map,f.state,7,1,f.stock))
    io=IOBuffer();serialize(io,(f.map,f.state));seekstart(io);map,state=deserialize(io)
    @test LW.configured_surplus_candidates(map,f.body,nothing,f.stock;state)==[row]
    SALE_EVIDENCE["compensated_sale"]=LW.D("unpaid_gradient"=>release,"candidate"=>row)
end

@testset "observed raw material is eligible without inventing unknown desires" begin
    f=sale_fixture();raw=zeros(Int,8);raw[5]=8
    LW.food_condition_observe!(f.map,Int[],raw,true,0,SALE_DAY)
    @test !(5 in LW.trade_request_recall(f.map))
    @test 5 in LW.sale_known_foods(f.map,f.state)
    rows=LW.configured_surplus_candidates(f.map,f.body,nothing,raw;state=f.state)
    row=sale_row(rows,5)
    @test row["gradient"]["total"]>0
    @test all(k->row["want_food"][k]==0 || k in LW.trade_request_recall(f.map),eachindex(raw))
    @test raw[5]==8 # announcement forecast never transfers or cooks food
    # No positive owned observation / taste / past tender: still unknown.
    @test isempty(LW.configured_surplus_candidates(LW.mb_map_state(SALE_ACTOR),f.body,nothing,raw))
    SALE_EVIDENCE["raw_material"]=row
end

@testset "experienced terms retain direction and quantity without hidden stock" begin
    f=sale_fixture();given=zeros(Int,8);given[7]=1;wanted=zeros(Int,8);wanted[1]=2
    bundle(v)=LW.D("items"=>Any[],"food"=>v)
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(f.state),bundle(given),bundle(wanted),"known_peer",0.,1,0,1)
    row=sale_row(LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state=f.state),7)
    @test row["terms_source"]=="experienced_terms"
    @test row["give_food"]==given && row["want_food"]==wanted
    @test row["experience_peer"]=="known_peer" && !row["payment_observed"]
    # Unrelated current-world/private inventory has no input to the forecast.
    f.state["unobserved_peer_stock"]=LW.D("known_peer"=>fill(999,8))
    @test sale_row(LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state=f.state),7)==row
    empty!(f.state["exchange_relations"])
    @test sale_row(LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state=f.state),7)["terms_source"]=="requested_terms"
    # Mixed tenders do not attribute all proceeds to the one sale component.
    mixed=copy(given);mixed[1]=1
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(f.state),bundle(mixed),bundle(wanted),"peer",0.,1,0,1)
    @test all(t->t.source!="experienced_terms",LW.sale_payment_hypotheses(f.map,f.state,7,1,f.stock))
    empty!(f.state["exchange_relations"])
    same=zeros(Int,8);same[7]=2
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(f.state),bundle(given),bundle(same),"peer",0.,1,0,1)
    @test all(t->t.source!="experienced_terms",LW.sale_payment_hypotheses(f.map,f.state,7,1,f.stock))
    empty!(f.state["exchange_relations"])
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(f.state),bundle(same),bundle(given),"peer",0.,1,0,1)
    @test any(t->t.source=="experienced_terms" && t.give[7]==2 && t.want[7]==1,LW.sale_payment_hypotheses(f.map,f.state,7,1,f.stock))
    SALE_EVIDENCE["experienced_terms"]=row
end

@testset "call compares buy sell hold, with one opportunity discount" begin
    counts=Dict("sell"=>0,"buy"=>0,"hold"=>0)
    f=sale_fixture();row=sale_row(LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state=f.state),7)
    for seed in 1:64
        state=LW.incidental_item_state(SALE_ACTOR,seed);LW.configured_trade_opportunity_enable!(state)
        call_loop=LW.BasicLoop(SALE_ACTOR*":camp-intent";probabilistic=true,seed=state["loop"].seed)
        desire=LW.trade_request_desire(f.body,nothing,f.stock;map=f.map)
        choices=Any[LW.D("method"=>"hold","priority"=>0.,"question"=>"communication_opportunity")]
        buy=LW.configured_trade_opportunity_score(state,"buy:$(desire.kind)",desire.gradient["total"])
        sell=LW.configured_trade_opportunity_score(state,"sell:7",row["gradient"]["total"])
        @test sell.priority≈row["gradient"]["total"]*LW.TRADE_OPPORTUNITY_RULES.initial_probability-LW.TRADE_OPPORTUNITY_RULES.effort
        buy.priority>0 && push!(choices,LW.D("method"=>"buy","priority"=>buy.priority,"question"=>"communication_opportunity"))
        sell.priority>0 && push!(choices,LW.D("method"=>"sell:1","priority"=>sell.priority,"question"=>"communication_opportunity"))
        expected=LW.choose_method!(call_loop,choices,"reference")["method"]
        before=copy(f.stock)
        event=LW.configured_camp_trade_call!(state,f.map,f.body,nothing,f.stock,1_000_000,SALE_DAY;surplus_calls=true)
        mode=event===nothing ? "hold" : get(event,"direction","buy");counts[mode]+=1
        @test mode==(startswith(expected,"sell:") ? "sell" : expected)
        @test f.stock==before
        if mode=="sell"
            @test state["trade_opportunity"]["pending"]["expected"]≈sell.expected
            @test event["row"]["want_food"][1]==1 && event["offered"]==Dict(7=>1)
        end
    end
    @test all(>(0),values(counts)) # fixed paired seeds, not a required runtime rate
    SALE_EVIDENCE["calls_64_fixed_seeds"]=counts
end
@testset "opportunity OFF retains conditional comparison and daily limit" begin
    f=sale_fixture()
    for seed in 1:16
        state=LW.incidental_item_state(SALE_ACTOR,seed)
        @test !LW.configured_trade_opportunity_enabled(state)
        desire=LW.trade_request_desire(f.body,nothing,f.stock;map=f.map)
        rows=LW.configured_surplus_candidates(f.map,f.body,nothing,f.stock;state)
        choices=Any[LW.D("method"=>"hold","priority"=>0.,"question"=>"communication_opportunity"),
            LW.D("method"=>"buy","priority"=>desire.gradient["total"],"question"=>"communication_opportunity")]
        append!(choices,[LW.D("method"=>"sell:$i","priority"=>row["gradient"]["total"],"question"=>"communication_opportunity") for (i,row) in enumerate(rows)])
        loop=LW.BasicLoop(SALE_ACTOR*":camp-intent";probabilistic=true,seed=state["loop"].seed)
        expected=LW.choose_method!(loop,choices,"reference")["method"]
        event=LW.configured_camp_trade_call!(state,f.map,f.body,nothing,f.stock,1_000_000,SALE_DAY;surplus_calls=true)
        mode=event===nothing ? "hold" : get(event,"direction","buy")
        @test mode==(startswith(expected,"sell:") ? "sell" : expected)
        @test LW.configured_camp_trade_call!(state,f.map,f.body,nothing,f.stock,2_000_000,SALE_DAY;surplus_calls=true)===nothing
    end
end
@testset "call compares actual compensation with its frozen conditional terms" begin
    # Controlled own-receipt boundary; no market or long-run frequency claim.
    # The same one-fruit payment fulfills one forecast but falls short of two.
    boundary_fixture=sale_fixture()
    requested=sale_row(LW.configured_surplus_candidates(boundary_fixture.map,boundary_fixture.body,nothing,
        boundary_fixture.stock;state=boundary_fixture.state),7)
    boundary_given=zeros(Int,8);boundary_given[7]=1
    boundary_wanted=zeros(Int,8);boundary_wanted[1]=2
    boundary_bundle(food)=LW.D("items"=>Any[],"food"=>food)
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(boundary_fixture.state),
        boundary_bundle(boundary_given),boundary_bundle(boundary_wanted),"remembered_peer",0.,1,0,1)
    experienced=sale_row(LW.configured_surplus_candidates(boundary_fixture.map,boundary_fixture.body,nothing,
        boundary_fixture.stock;state=boundary_fixture.state),7)
    @test requested["want_food"][1]==1 && experienced["want_food"][1]==2
    @test requested["gradient"]["total"]!=experienced["gradient"]["total"]
    boundary_records=Any[]
    for (index,forecast) in enumerate((requested,experienced))
        boundary_state=LW.incidental_item_state(SALE_ACTOR,index)
        opportunity=LW.configured_trade_opportunity_enable!(boundary_state)
        key="sell:7"
        opportunity["evidence"][key]=LW.D("trials"=>1,"successes"=>0,"H"=>1.)
        LW.configured_trade_opportunity_begin!(boundary_state,key,forecast["gradient"]["total"],
            LW.D("id"=>"boundary:$index");evaluation_model=forecast["evaluation_model"],stock=boundary_fixture.stock)
        pending_before=deepcopy(opportunity["pending"])
        actual_after=copy(boundary_fixture.stock);actual_after[7]-=1;actual_after[1]+=1
        own(food)=LW.D("items"=>LW.D("held"=>Any[],"stored"=>Any[]),"food"=>copy(food))
        receipt=LW.D("status"=>"exchanged","own_before"=>own(boundary_fixture.stock),"own_after"=>own(actual_after))
        LW.configured_trade_opportunity_finish!(boundary_state,true,10;reason="exchanged",result=receipt,event_id="boundary:$index")
        recorded=last(boundary_state["camp_trade"]["records"])
        terms=opportunity["evidence"][key]["terms_balance"]
        @test terms["expected"]≈forecast["gradient"]["total"]
        @test terms["observed"]≈requested["gradient"]["total"]
        @test isapprox(terms["H"],max(0.,forecast["gradient"]["total"]-requested["gradient"]["total"]);atol=1e-12)
        @test opportunity["evidence"][key]["H"]==opportunity["evidence"][key]["occurrence_balance"]["H"]+terms["H"]
        @test opportunity["evidence"][key]["trials"]==2 && opportunity["evidence"][key]["successes"]==1
        @test opportunity["pending"]===nothing
        @test recorded["terms_evaluated"] && recorded["actual"]≈requested["gradient"]["total"]
        push!(boundary_records,LW.D("forecast_terms"=>LW.D("give_food"=>forecast["give_food"],"want_food"=>forecast["want_food"]),
            "conditional_benefit"=>forecast["gradient"]["total"],"pending_before"=>pending_before,
            "H_before"=>1.,"evidence_after"=>deepcopy(opportunity["evidence"][key]),
            "recorded_outcome"=>deepcopy(recorded),"actual_compensation"=>receipt))
    end
    @test boundary_records[1]["pending_before"]["expected"]!=boundary_records[2]["pending_before"]["expected"]
    @test isapprox(boundary_records[1]["evidence_after"]["terms_balance"]["H"],0.;atol=1e-12)
    @test boundary_records[2]["evidence_after"]["terms_balance"]["H"]>0.
    SALE_EVIDENCE["call_H_frozen_compensation"]=LW.D(
        "scope"=>"Direct lifecycle boundary with controlled own receipts; no market exchange simulated.",
        "result"=>"One fruit fulfills the one-fruit conditional forecast but leaves the two-fruit forecast short. Occurrence and compensation keep separate local residuals.",
        "cases"=>boundary_records)
end
if !isempty(ARGS)
    ispath(ARGS[1]) && error("refusing to overwrite evidence: $(ARGS[1])")
    mkpath(dirname(abspath(ARGS[1])));write(ARGS[1],JSON3.write(SALE_EVIDENCE))
end
println(JSON3.write(SALE_EVIDENCE))
