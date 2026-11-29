include("camp_trade_calls_checks.jl")

# Deliberate agreements exercise execution/result attribution, not spontaneous
# consent or call frequency. Numeric preferences are frozen before execution.
const CALL_OUTCOME_INTEGRATION_EVIDENCE=D()
function start_outcome_trial!(f;caller=f.ids[1],peer=f.ids[2],initiator=caller,now=0,
        given=[0,0,0,0,0,0,1,0],wanted=[1,0,0,0,0,0,0,0],
        weights=[8.,0.,0.,0.,0.,0.,1.,0.],direction="sell")
    stock=f.foods.personal[caller]
    valuation=LW.trade_valuation_context(f.w.bodies[caller],nothing,nothing,D(),nothing)
    valuation["required"]=0. # isolate exchange terms from unrelated hunger
    model=D("mode"=>"compound","weights"=>weights,"valuation"=>valuation,"use_model"=>nothing)
    after=stock.-given.+wanted
    material=sum(weights[k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
    benefit=LW.trade_compound_gradient(stock,after,material,valuation)["total"]
    event=D("id"=>"outcome:$caller:$now","created_us"=>now)
    key="$direction:$(direction=="sell" ? findfirst(>(0),given) : findfirst(>(0),wanted))"
    LW.configured_trade_opportunity_enable!(f.states[caller])
    @test LW.configured_trade_opportunity_begin!(f.states[caller],key,benefit,event;evaluation_model=model,stock)
    for participant in (caller,peer)
        channel=LW.configured_camp_trade_state!(f.states[participant])
        channel["outgoing"]=nothing
        channel["meeting"]=D("peer"=>(participant==caller ? peer : caller),"initiator"=>participant==initiator,
            "kind"=>nothing,"announced"=>Dict{Int,Int}(),"created_us"=>now,"evaluated"=>false,
            "call_event"=>event["id"],"call_owner"=>caller)
    end
    (;caller,peer,key,event,benefit,model=deepcopy(f.states[caller]["trade_opportunity"]["pending"]["evaluation_model"]))
end
function execute_outcome_offer!(f,actor,peer,now;given,wanted,counter_of=nothing)
    action=counter_of===nothing ? "item_offer" : "item_counter"
    receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),actor,"outcome:$actor:$now",action,now;
        target=peer,offer_id=counter_of,give_food=given,want_food=wanted)
    @test receipt["status"]=="offered"
    LW.configured_camp_trade_result!(f.states,actor,receipt,now;items=f.items)
    receipt
end
function execute_outcome_accept!(f,actor,offer_id,now;notify=true)
    receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),actor,"accept:$actor:$now","item_accept",now;offer_id)
    @test receipt["status"]=="exchanged"
    notify && LW.configured_camp_trade_result!(f.states,actor,receipt,now;items=f.items)
    receipt
end
outcome_tick!(f,now)=LW.configured_camp_trade_tick!(f.states,f.maps,f.w,f.foods,nothing,nothing,now,
    a->false,a->false,a->false;items=f.items)
outcome_record(f,caller)=last(filter(r->r["event"]=="opportunity_result",f.states[caller]["camp_trade"]["records"]))
function outcome_audit(f)
    LW.item_audit!(f.items,f.w)
    LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
    @test sum(values(f.stores))==16
end

@testset "actual paid and unpaid settlement uses each caller's own result" begin
    for payment in (1,0), caller_executes in (true,false)
        f=camp_fixture();a,b,c=f.ids
        trial=start_outcome_trial!(f;initiator=caller_executes ? b : a)
        fish=[0,0,0,0,0,0,1,0];fruit=[payment,0,0,0,0,0,0,0]
        proposer=caller_executes ? b : a;recipient=caller_executes ? a : b
        offered=execute_outcome_offer!(f,proposer,recipient,1_000_000;
            given=caller_executes ? fruit : fish,wanted=caller_executes ? fish : fruit)
        @test f.states[a]["trade_opportunity"]["pending"]["root_id"]==offered["offer_id"]
        receipt=execute_outcome_accept!(f,recipient,offered["offer_id"],2_000_000)
        caller_notice=last(f.items["notices"][a]);record=outcome_record(f,a)
        @test record["terms_evaluated"]
        @test record["actual"]≈LW.trade_call_actual(trial.model,caller_notice)
        @test record["food_delta"]==[payment,0,0,0,0,0,-1,0]
        @test record["terms_H"]≈(payment==1 ? 0. : trial.benefit-record["actual"]) atol=1e-10
        @test f.states[a]["trade_opportunity"]["pending"]===nothing
        @test f.states[a]["camp_trade"]["meeting"]===nothing
        @test f.states[b]["camp_trade"]["meeting"]===nothing
        before=deepcopy(f.states[a]["trade_opportunity"]["evidence"])
        LW.configured_camp_trade_result!(f.states,recipient,receipt,2_000_000;items=f.items)
        outcome_tick!(f,3_000_000)
        @test f.states[a]["trade_opportunity"]["evidence"]==before
        if !caller_executes
            @test receipt["own_after"]["food"].-receipt["own_before"]["food"]==-record["food_delta"]
            @test !isapprox(record["actual"],LW.trade_call_actual(trial.model,receipt))
        end
        CALL_OUTCOME_INTEGRATION_EVIDENCE["payment_$(payment)_caller_executes_$(caller_executes)"]=deepcopy(record)
        outcome_audit(f)
    end
end

@testset "countered notices continue the same bound call" begin
    f=camp_fixture();a,b,c=f.ids
    trial=start_outcome_trial!(f;wanted=[2,0,0,0,0,0,0,0])
    offered=execute_outcome_offer!(f,a,b,1_000_000;given=[0,0,0,0,0,0,1,0],wanted=[2,0,0,0,0,0,0,0])
    counter=execute_outcome_offer!(f,b,a,2_000_000;given=[1,0,0,0,0,0,0,0],wanted=[0,0,0,0,0,0,1,0],counter_of=offered["offer_id"])
    old_notice=last(f.items["notices"][a])
    @test old_notice["status"]=="declined" && old_notice["reason"]=="countered"
    LW.configured_camp_trade_result!(f.states,a,old_notice,2_000_000;items=f.items)
    outcome_tick!(f,3_000_000)
    pending=f.states[a]["trade_opportunity"]["pending"]
    @test pending!==nothing
    @test pending["root_id"]==offered["offer_id"]
    @test pending["offer_id"]==counter["offer_id"]
    @test isempty(f.states[a]["trade_opportunity"]["evidence"])
    execute_outcome_accept!(f,a,counter["offer_id"],4_000_000)
    record=outcome_record(f,a)
    @test record["success"] && record["terms_H"]>0
    @test record["actual"]<trial.benefit
    @test record["food_delta"]==[1,0,0,0,0,0,-1,0]
    CALL_OUTCOME_INTEGRATION_EVIDENCE["countered_terms_shortfall"]=deepcopy(record)
    outcome_audit(f)
end

@testset "completed future product settles from delivered owner notice" begin
    f=camp_fixture();supplier,buyer,c=f.ids
    # Start at delivery-ready agreement state: this test does not replay work.
    trial=start_outcome_trial!(f;caller=buyer,peer=supplier,initiator=buyer,direction="buy",
        given=[1,0,0,0,0,0,0,0],wanted=[0,0,0,0,0,0,1,0],weights=[1.,0.,0.,0.,0.,0.,8.,0.])
    future=D("id"=>"completed-future","buyer"=>buyer,"supplier"=>supplier,"output"=>7,"payment"=>1,
        "benefit"=>trial.benefit,"start_us"=>0,"seconds"=>0,"work_start"=>0)
    for participant in (buyer,supplier)
        f.states[participant]["camp_trade"]["meeting"]["future"]=deepcopy(future)
    end
    buyer_meeting=f.states[buyer]["camp_trade"]["meeting"]
    buyer_meeting["announced"]=Dict(7=>1)
    buyer_view=LW.item_visible(f.items,f.w,(0.,0.),buyer,0.,1_000_000;foods=f.foods)
    plan=LW.configured_camp_trade_plan!(f.states[buyer],buyer_view,f.w.bodies[buyer],nothing,f.foods.personal[buyer],1_000_000)
    @test plan["method"]=="agreed_product_offer" && !haskey(plan,"item_social_role")
    offered=execute_outcome_offer!(f,buyer,supplier,1_000_000;given=plan["give_food"],wanted=plan["want_food"])
    supplier_view=LW.item_visible(f.items,f.w,(0.,0.),supplier,0.,2_000_000;foods=f.foods)
    reply=LW.configured_camp_trade_plan!(f.states[supplier],supplier_view,f.w.bodies[supplier],nothing,f.foods.personal[supplier],2_000_000)
    @test reply["method"]=="agreed_product_receive" && !haskey(reply,"item_social_role")
    receipt=execute_outcome_accept!(f,supplier,reply["offer_id"],2_000_000;notify=false)
    @test !haskey(f.items["offers"],offered["offer_id"])
    @test f.states[buyer]["trade_opportunity"]["pending"]!==nothing
    outcome_tick!(f,3_000_000) # notice must win over the missing-offer fallback
    record=outcome_record(f,buyer)
    @test record["success"] && record["reason"]=="exchanged" && record["terms_evaluated"]
    @test record["actual"]≈trial.benefit
    @test record["food_delta"]==[-1,0,0,0,0,0,1,0]
    @test f.states[buyer]["camp_trade"]["meeting"]===nothing
    @test f.states[supplier]["camp_trade"]["meeting"]===nothing
    CALL_OUTCOME_INTEGRATION_EVIDENCE["completed_future_notice"]=deepcopy(record)
    outcome_audit(f)
end

@testset "stale roots and unrelated item operations cannot settle a new call" begin
    f=camp_fixture();a,b,c=f.ids
    start_outcome_trial!(f)
    offered=execute_outcome_offer!(f,a,b,1_000_000;given=[0,0,0,0,0,0,1,0],wanted=[1,0,0,0,0,0,0,0])
    old_receipt=execute_outcome_accept!(f,b,offered["offer_id"],2_000_000)
    old_notice=deepcopy(last(f.items["notices"][a]))
    trial=start_outcome_trial!(f;now=3_000_000)
    current=execute_outcome_offer!(f,a,b,4_000_000;given=[0,0,0,0,0,0,1,0],wanted=[1,0,0,0,0,0,0,0])
    pending=deepcopy(f.states[a]["trade_opportunity"]["pending"])
    LW.configured_camp_trade_result!(f.states,b,old_receipt,4_000_000;items=f.items)
    LW.configured_camp_trade_result!(f.states,a,old_notice,4_000_000;items=f.items)
    # Independently exercise the root guard after the timestamp guard.
    old_notice["us"]=4_000_000
    LW.configured_camp_trade_result!(f.states,a,old_notice,4_000_000;items=f.items)
    unrelated=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"unrelated-retrieve","item_retrieve",5_000_000;item_id=999)
    @test unrelated["status"]=="unavailable"
    LW.configured_camp_trade_result!(f.states,a,unrelated,5_000_000;items=f.items)
    outcome_tick!(f,6_000_000)
    @test f.states[a]["trade_opportunity"]["pending"]==pending
    @test f.states[a]["trade_opportunity"]["evidence"][trial.key]["trials"]==1
    @test f.states[a]["camp_trade"]["meeting"]["offer_id"]==current["offer_id"]
    execute_outcome_accept!(f,b,current["offer_id"],7_000_000)
    @test f.states[a]["trade_opportunity"]["evidence"][trial.key]["trials"]==2
    outcome_audit(f)
end

@testset "expiry is a failure, peer and legacy cleanup are interruptions" begin
    f=camp_fixture();a,b,c=f.ids;trial=start_outcome_trial!(f)
    offered=execute_outcome_offer!(f,a,b,1_000_000;given=[0,0,0,0,0,0,1,0],wanted=[1,0,0,0,0,0,0,0])
    expires=f.items["offers"][offered["offer_id"]]["expires_us"]
    LW.item_expire!(f.items,expires);outcome_tick!(f,expires)
    record=outcome_record(f,a)
    @test !record["success"] && record["reason"]=="expired"
    @test record["occurrence_H"]≈trial.benefit*LW.TRADE_OPPORTUNITY_RULES.initial_probability
    @test record["terms_H"]==0 && !record["terms_evaluated"]
    @test f.states[a]["camp_trade"]["meeting"]===nothing
    CALL_OUTCOME_INTEGRATION_EVIDENCE["expired_offer"]=deepcopy(record)
    for legacy in (false,true)
        f=camp_fixture();a,b,c=f.ids;start_outcome_trial!(f;initiator=b)
        if legacy
            for participant in (a,b)
                delete!(f.states[participant]["camp_trade"]["meeting"],"call_event")
                delete!(f.states[participant]["camp_trade"]["meeting"],"call_owner")
            end
        else
            # The buyer abandoned its proposal; the seller owns the call.
            f.states[b]["camp_trade"]["meeting"]=nothing
        end
        outcome_tick!(f,1_000_000)
        @test f.states[a]["trade_opportunity"]["pending"]===nothing
        @test isempty(f.states[a]["trade_opportunity"]["evidence"])
        @test f.states[a]["camp_trade"]["meeting"]===nothing
        @test f.states[b]["camp_trade"]["meeting"]===nothing
        @test any(r->r["event"]=="opportunity_interrupted",f.states[a]["camp_trade"]["records"])
    end
end
println(JSON3.write(D("trade_call_outcome_integration"=>CALL_OUTCOME_INTEGRATION_EVIDENCE)))
if haskey(ENV,"TRADE_CALL_OUTCOME_INTEGRATION_EVIDENCE")
    evidence_path=ENV["TRADE_CALL_OUTCOME_INTEGRATION_EVIDENCE"]
    mkpath(dirname(evidence_path))
    open(evidence_path,"w") do io;JSON3.write(io,CALL_OUTCOME_INTEGRATION_EVIDENCE);end
end
