using Test, Serialization
include("../../src/lw/LW.jl")

# Controlled owner receipts exercise frozen valuation branches. These are not
# world transfers or evidence of any long-run sale/processing frequency.
const TCV_ACTOR=first(LW.IDS)
tcv_counts(kind,quantity)=begin counts=zeros(Int,8);counts[kind]=quantity;counts;end
tcv_owned(food;held=Any[],stored=Any[])=LW.D("food"=>copy(food),
    "items"=>LW.D("held"=>deepcopy(held),"stored"=>deepcopy(stored)))
tcv_receipt(before,after;before_held=Any[],after_held=Any[])=LW.D("status"=>"exchanged",
    "own_before"=>tcv_owned(before;held=before_held),"own_after"=>tcv_owned(after;held=after_held))
tcv_item(ref; color="red",kind="unobserved_kind")=LW.D("ref"=>ref,"color"=>color,
    "size"=>1.,"light_source"=>.02,"kind"=>kind)
function tcv_frozen(state,model,stock;object_weights=nothing)
    LW.configured_trade_opportunity_enable!(state)
    @test LW.configured_trade_opportunity_begin!(state,"fixture",1.,LW.D("id"=>"valuation");
        evaluation_model=model,stock,object_weights)
    state["trade_opportunity"]["pending"]["evaluation_model"]
end

@testset "sale use model and actual receipt share one food-use correction" begin
    map=LW.mb_map_state(TCV_ACTOR);map["trade_use_outlook"]=true
    for (kind,taste) in ((1,10.),(7,.4),(8,4.));LW.food_remember_taste!(map,kind,2,taste,0);end
    body=LW.Body(10.,0.,100.,0.);stock=tcv_counts(7,8)
    salt=tcv_item(101;color="white",kind="salt")
    salt["owner"]=TCV_ACTOR;salt["location"]=LW.ITEM_HELD
    map["salt_appearance_samples"]=LW.D("white:1.0:0.02"=>true)
    items=LW.D("initial_ids"=>[101],"items"=>Dict(101=>salt))
    kitchen=(foods=(inventory=Dict(TCV_ACTOR=>Int[]),),actor=TCV_ACTOR,
        facilities=[(x=0.,z=0.,work_radius=2.,processing_kinds=[5])],position=(0.,0.),processing=true)
    state=LW.incidental_item_state(TCV_ACTOR,1)
    row=only(filter(r->r["kind"]==7,LW.configured_surplus_candidates(map,body,nothing,stock;state,kitchen,items)))
    @test row["use_transition"]!==nothing && row["use_transition"].after.goal==1
    @test row["want_food"][1]==1 && row["give_food"][7]==1
    model=tcv_frozen(state,row["evaluation_model"],stock)
    @test model["use_model"]["salt_refs"]==[101]
    after=stock.-row["give_food"].+row["want_food"]
    receipt=tcv_receipt(stock,after;before_held=[salt],after_held=[salt])
    actual=LW.trade_call_actual(model,receipt)
    @test actual≈row["gradient"]["total"]
    @test row["gradient"]["material"]≈row["use_transition"].after.value-row["use_transition"].before.value
    additive_food=sum(model["weights"][k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
    @test !isapprox(additive_food,row["gradient"]["material"])
    @test LW.trade_call_actual(model,tcv_receipt(stock,after))≈actual # unchanged salt has no separate reward

    # Giving up the recognized salt changes reachability once. Its generic
    # object value must not be subtracted again on top of that lost food use.
    raw=tcv_counts(5,1)
    salt_payment=tcv_receipt(raw,raw;before_held=[salt])
    salt_use=LW.trade_use_delta(raw,raw,1,0,model["weights"],model["use_model"])
    expected=LW.trade_compound_gradient(raw,raw,salt_use.correction,model["valuation"];realized=true)["total"]
    @test salt_use.after.value<salt_use.before.value
    @test LW.trade_call_actual(model,salt_payment)≈expected
    @test LW.trade_call_actual(model,salt_payment)<LW.trade_call_actual(model,tcv_receipt(raw,raw;before_held=[salt],after_held=[salt]))

    frozen_before=deepcopy(model)
    for recipe in row["evaluation_model"]["use_model"]["recipes"];recipe["value"]=-999.;end
    empty!(row["evaluation_model"]["use_model"]["salt_refs"])
    row["evaluation_model"]["valuation"]["required"]=999.
    fill!(row["evaluation_model"]["weights"],0.)
    @test model==frozen_before
    @test LW.trade_call_actual(model,receipt)≈actual
end

@testset "objects received or paid use frozen appearance and exchange memory" begin
    map=LW.mb_map_state(TCV_ACTOR)
    for kind in (1,7);LW.food_remember_taste!(map,kind,2,.5,0);end
    body=LW.Body(10.,0.,100.,0.);stock=tcv_counts(7,8)
    desire=LW.trade_request_desire(body,nothing,stock;map)
    state=LW.incidental_item_state(TCV_ACTOR,1);state["metric"]["weights"][1]=1.
    prototype=LW.incidental_item_feature(tcv_item(1;color="blue"))
    given=LW.D("items"=>Any[prototype],"food"=>zeros(Int,8))
    wanted=LW.D("items"=>Any[],"food"=>tcv_counts(1,10))
    LW.item_exchange_accumulate!(LW.item_exchange_memory!(state),given,wanted,"remembered_peer",0.,10,0,0)
    model=tcv_frozen(state,desire.evaluation_model,stock)
    item=tcv_item(202)
    received=tcv_receipt(stock,stock;after_held=[item])
    paid=tcv_receipt(stock,stock;before_held=[item])
    empty_receipt=tcv_receipt(stock,stock)
    base=LW.trade_call_actual(model,empty_receipt)
    # The receipt is this owner's observation. The match has one color step,
    # no size/light step, and the remembered single-object tender yields fruit.
    proceeds=model["object_weights"][1]*log1p(10)
    recalled_option=exp(-1.)*(10/12)*max(0.,proceeds-.002)
    novelty=LW.incidental_item_interest(LW.incidental_item_feature(item))
    @test recalled_option>novelty
    @test LW.trade_call_actual(model,received)-base≈recalled_option
    @test base-LW.trade_call_actual(model,paid)≈recalled_option
    @test LW.trade_call_actual(model,received)>base>LW.trade_call_actual(model,paid)

    disguised=deepcopy(received)
    disguised["own_after"]["items"]["held"][1]["kind"]="entirely_different_hidden_kind"
    disguised["unobserved_peer_stock"]=fill(1_000,8)
    @test LW.trade_call_actual(model,disguised)==LW.trade_call_actual(model,received)
    different_appearance=deepcopy(received)
    different_appearance["own_after"]["items"]["held"][1]["color"]="blue"
    @test LW.trade_call_actual(model,different_appearance)>LW.trade_call_actual(model,received)

    frozen_before=deepcopy(model)
    state["metric"]["weights"][1]=100.
    state["exchange_relations"][1]["want"]["food"][1]=0
    @test model==frozen_before
    @test LW.trade_call_actual(model,received)-base≈recalled_option
    future_model=LW.trade_call_evaluation_model(state,desire.evaluation_model,stock)
    @test LW.trade_call_actual(future_model,received)-base≈novelty
    @test LW.trade_call_actual(future_model,received)<LW.trade_call_actual(model,received)
    io=IOBuffer();serialize(io,model);seekstart(io)
    @test LW.trade_call_actual(deserialize(io),received)==LW.trade_call_actual(model,received)
end

@testset "meal call includes held food and frozen future-stock value" begin
    map=LW.D("meal_goal_enabled"=>true,"food_clock"=>(now=0,day_us=17_280_000_000))
    for (kind,taste) in ((4,.4),(5,-1.),(7,2.));LW.food_remember_taste!(map,kind,2,taste,0);end
    stock=tcv_counts(4,1);body=LW.Body(10.,0.,80.,0.)
    held=[4]
    kitchen=(foods=(inventory=Dict(TCV_ACTOR=>held),),actor=TCV_ACTOR,
        facilities=(),position=(0.,0.),processing=false)
    stock_model=LW.trade_stock_model(map,6.,0.)
    map["food_security"]=LW.D("required"=>6.,"expiry"=>nothing,"stock_outlook"=>stock_model)
    desire=LW.trade_request_desire(body,nothing,stock;map,kitchen)
    @test desire.kind==7
    @test desire.evaluation_model["held"]==tcv_counts(4,1)
    @test desire.gradient["stock_future"]>0
    @test desire.gradient["meal_after"]>desire.gradient["meal_before"]
    state=LW.incidental_item_state(TCV_ACTOR,1)
    model=tcv_frozen(state,desire.evaluation_model,stock;object_weights=LW.food_trade_weights(body,nothing;map,kitchen))
    after=copy(stock);after[desire.kind]+=1
    receipt=tcv_receipt(stock,after)
    actual=LW.trade_call_actual(model,receipt)
    @test actual≈desire.gradient["total"]
    available_before=stock.+model["held"];available_after=after.+model["held"]
    expected_stock=LW.trade_stock_value(available_after,model["stock_model"]).value-
        LW.trade_stock_value(available_before,model["stock_model"]).value
    @test expected_stock≈desire.gradient["stock_future"]
    @test actual≈desire.gradient["meal_after"]-desire.gradient["meal_before"]+expected_stock
    noheld=deepcopy(model);fill!(noheld["held"],0)
    @test !isapprox(LW.trade_call_actual(noheld,receipt),actual)

    frozen_before=deepcopy(model)
    stock_model["survival"].=0.;stock_model["needs"].=999.;stock_model["units"].=0.
    desire.evaluation_model["meal_values"].=0.;desire.evaluation_model["held"].=100
    push!(held,7)
    @test model==frozen_before
    @test LW.trade_call_actual(model,receipt)≈actual
    io=IOBuffer();serialize(io,state);seekstart(io);restored=deserialize(io)
    @test LW.trade_call_actual(restored["trade_opportunity"]["pending"]["evaluation_model"],receipt)≈actual
end

println("trade call valuation checks: use, object appearance, held meal and future-stock branches")
