using Test, Serialization, Random
include("../../src/lw/LW.jl")
isdefined(LW,:owned_food_outlook) || Base.include(LW,joinpath(@__DIR__,"../../src/lw/decision/owned_food_outlook.jl"))

const OWNED_DAY_US=17_280_000_000
const OWNED_ACTOR=first(LW.IDS)
owned_bytes(value)=begin buffer=IOBuffer();serialize(buffer,value);take!(buffer) end
function owned_fixture(;known=true,held=(5,7),stored_raw=4)
    world=LW.world(true)
    stores=Dict(actor=>0 for actor in LW.IDS)
    for actor in LW.IDS;world.inventory[actor]=0;end
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),world,Any[],Int[],0,stores)
    for kind in held;LW.food_push!(foods,OWNED_ACTOR,kind);end
    foods.personal[OWNED_ACTOR][5]=stored_raw
    map=LW.mb_map_state(OWNED_ACTOR)
    map["food_clock"]=(now=0,day_us=OWNED_DAY_US)
    if known
        LW.food_remember_taste!(map,7,2,1.,0)
        map["food_taste_experiences"][LW.food_taste_key(7,2)]["composition"]=(0.,1.,0.)
    end
    facilities=[(id=1,x=0.,z=0.,work_radius=2.,processing_kinds=[5])]
    body=LW.Body(10.,0.,95.,0.)
    (;map,foods,body,facilities,stock=foods.personal[OWNED_ACTOR])
end
owned_forecast(f;at_home=true,facilities=f.facilities,now=0)=LW.owned_food_outlook(
    f.map,f.foods,OWNED_ACTOR,nothing,f.body,at_home,f.stock,facilities,(0.,0.),now)

@testset "owned ingredients have a pure outlook without present appetite" begin
    fixture=owned_fixture()
    @test LW.food_eating_demand(nothing,LW.body_energy(fixture.body))==0
    before_map=owned_bytes(fixture.map);before_foods=owned_bytes(fixture.foods)
    Random.seed!(421);expected_random=rand();Random.seed!(421)
    forecast=owned_forecast(fixture)
    @test rand()==expected_random
    @test owned_bytes(fixture.map)==before_map
    @test owned_bytes(fixture.foods)==before_foods
    @test forecast["counts"][5]==5 && forecast["counts"][7]==1
    @test forecast["capacity"]≈1.
    @test sum(row["expected_used"] for row in forecast["rows"])≈forecast["capacity"]
    @test forecast["expected_waste"]≈2.5
    @test forecast["known_expected_loss"]≈2.5
    @test forecast["expected_loss"]≈2.5
    @test forecast["unknown_expected_waste"]==0
    @test owned_forecast(fixture)==forecast
    buffer=IOBuffer();serialize(buffer,fixture);seekstart(buffer);restored=deserialize(buffer)
    @test owned_forecast(restored)==forecast
end

@testset "preparation is an option, without imaginary fish preservation" begin
    fixture=owned_fixture();forecast=owned_forecast(fixture)
    raw=only(row for row in forecast["rows"] if row["kind"]==5)
    prepare=only(option for option in raw["options"] if option["method"]=="prepare_and_hold")
    use=only(option for option in raw["options"] if option["method"]=="prepare_and_use")
    @test prepare["available_here"]
    @test prepare["output"]==7
    @test prepare["input_retention"]==prepare["output_retention"]==.5
    @test prepare["preservation_gain"]==0
    @test prepare["cost"]<use["use_cost"]
    @test prepare["completion_seconds"]+1==use["completion_seconds"]
    no_facility=owned_forecast(fixture;facilities=[])
    raw_without=only(row for row in no_facility["rows"] if row["kind"]==5)
    blocked=only(option for option in raw_without["options"] if get(option,"reason",nothing)=="no_facility")
    @test !blocked["available_here"] && blocked["expected_use"]===nothing
    @test no_facility["expected_loss"]==forecast["expected_loss"] # optimistic use is not certainty of loss
    @test any(option->option["method"]=="hold",raw_without["options"])
    offered=only(option for option in raw_without["options"] if option["method"]=="offer")
    @test offered["conditional"] && !offered["payment_observed"]
    @test offered["total_utility"]===nothing
    @test offered["potential_known_loss_relief"]>0
end

@testset "shared capacity is spent once when a meal consumes one unit" begin
    fixture=owned_fixture();forecast=owned_forecast(fixture)
    consumed=LW.owned_food_consumption_delta(forecast,5)
    @test consumed["capacity_after"]==0
    @test consumed["known_loss_relief"]==0 # six -> five foods, one -> zero remaining meals
    @test consumed["waste_relief"]==0
    @test forecast["counts"][5]==5 && forecast["capacity"]≈1.
    absent=LW.owned_food_consumption_delta(forecast,1)
    @test absent["quantity"]==0 && absent["known_loss_relief"]==0
    @test absent["capacity_before"]==absent["capacity_after"]
    late=owned_forecast(fixture;now=OWNED_DAY_US-1_000_000)
    @test late["expected_waste"]>forecast["expected_waste"]
    @test LW.owned_food_consumption_delta(late,5)["known_loss_relief"]>0
    # Consuming the durable alternative can worsen losses of the perishable one.
    mixed=owned_fixture(held=(1,7),stored_raw=0)
    LW.food_remember_taste!(mixed.map,1,2,1.,0)
    mixed.map["food_taste_experiences"][LW.food_taste_key(1,2)]["composition"]=(1.,0.,0.)
    mixed_forecast=owned_forecast(mixed)
    @test LW.owned_food_consumption_delta(mixed_forecast,1)["known_loss_relief"]<0
    @test LW.owned_food_consumption_delta(mixed_forecast,7)["known_loss_relief"]≈0
end

@testset "holding counts source survival until preparation, without an eating tick" begin
    fixture=owned_fixture(held=(5,),stored_raw=0)
    before_boundary=owned_forecast(fixture;now=OWNED_DAY_US-121_000_000)
    raw=only(before_boundary["rows"])
    hold=only(option for option in raw["options"] if option["method"]=="prepare_and_hold")
    use=only(option for option in raw["options"] if option["method"]=="prepare_and_use")
    @test hold["completion_seconds"]==120
    @test hold["survival_to_preparation"]==1.
    @test use["survival_to_use"]==.5 # only the extra eating tick crosses the day
    @test hold["later_use_value"]≈hold["output_retention"]*hold["taste_value"]
    at_boundary=owned_forecast(fixture;now=OWNED_DAY_US-120_000_000)
    crossed=only(option for option in only(at_boundary["rows"])["options"] if option["method"]=="prepare_and_hold")
    @test crossed["survival_to_preparation"]==.5
    @test crossed["survival_to_use"]==.25
    @test crossed["later_use_value"]≈.25*crossed["taste_value"]
    @test crossed["expected_use"]≈crossed["later_use_value"]-crossed["cost"]
end

@testset "unknown nutrition, remote stock and hidden deadlines remain separate" begin
    fixture=owned_fixture(known=false)
    forecast=owned_forecast(fixture)
    @test forecast["expected_loss"]===nothing
    @test forecast["known_expected_loss"]==0
    @test forecast["unknown_expected_waste"]≈forecast["expected_waste"]>0
    @test all(!row["loss_evidence"]["known"] for row in forecast["rows"])
    @test LW.owned_food_consumption_delta(forecast,5)["loss_relief"]===nothing
    away=owned_forecast(fixture;at_home=false)
    @test away["counts"][5]==1 && away["counts"][7]==1
    fixture.foods.personal[OWNED_ACTOR][5]+=100
    @test owned_forecast(fixture;at_home=false)==away
    fixture.foods.personal[OWNED_ACTOR][5]-=100
    fixture.foods.game.age.inventory[OWNED_ACTOR].+=100
    fixture.map["unobserved_peer_stock"]=LW.D("someone"=>fill(999,8))
    @test owned_forecast(fixture)==forecast
    empty=owned_fixture(held=(),stored_raw=0)
    empty_forecast=owned_forecast(empty)
    @test isempty(empty_forecast["rows"]) && empty_forecast["expected_waste"]==0
end

@testset "untasted food has a provisional opportunity cost, never invented nutrition" begin
    raw=LW.RDLBody.RAW_SHELLFISH
    cooked=LW.RDLBody.COOKED_SHELLFISH
    fruit=LW.RDLBody.FRUIT_FOOD
    f=owned_fixture(known=false,held=(fruit,raw,raw,raw,raw),stored_raw=0)
    LW.food_remember_taste!(f.map,fruit,2,1.,0)
    f.map["food_taste_experiences"][LW.food_taste_key(fruit,2)]["composition"]=(1.,0.,0.)
    kitchen=[(id=1,x=0.,z=0.,work_radius=2.,processing_kinds=[raw])]
    f.map["food_clock"]=(now=OWNED_DAY_US÷4,day_us=OWNED_DAY_US)
    outlook()=owned_forecast(f;facilities=kitchen,now=OWNED_DAY_US÷4)
    initial=outlook()
    @test initial["capacity"]≈.75
    @test isnothing(initial["loss_units"][raw])
    @test isnothing(initial["expected_loss"])
    shell=LW.owned_food_consumption_delta(initial,raw)
    @test shell["known_loss_relief"]==0
    @test shell["provisional_loss_relief"]≈.5*(1-.75)
    @test shell["estimated_loss_relief"]≈.125
    @test isnothing(shell["loss_relief"])
    other=LW.owned_food_consumption_delta(initial,fruit)
    @test other["provisional_loss_relief"]≈-.5*.75
    @test other["estimated_loss_relief"]≈.1-.5*.75
    menu=LW.food_desire_candidates(f.map,f.foods,OWNED_ACTOR,nothing,LW.body_energy(f.body),
        true,f.stock,kitchen,(0.,0.);owned_outlook=initial)
    @test only(c for c in menu if get(c,"raw_kind",0)==raw)["expiry_relief"]≈.125
    @test isnothing(LW.food_storage_loss_forecast(f.map,raw))
    # A visibly deteriorated fruit can still displace an unknown shellfish.
    f.map["food_conditions"]=LW.food_condition_state()
    f.map["food_conditions"]["visual_conditions"]=LW.D(string(fruit)=>LW.D("condition"=>1.))
    older=LW.owned_food_consumption_delta(outlook(),raw)
    @test older["known_loss_relief"]≈-.55*.75
    @test older["estimated_loss_relief"]≈.5-.55*.75
    # Replace the prior, do not add it on top of learned evidence.
    LW.food_remember_taste!(f.map,cooked,2,.7,0)
    f.map["food_taste_experiences"][LW.food_taste_key(cooked,2)]["composition"]=(.5,.5,.25)
    learned=LW.owned_food_consumption_delta(outlook(),raw)
    @test learned["provisional_loss_relief"]==0
    @test learned["estimated_loss_relief"]≈1.25*.5-.55*.75
    @test learned["estimated_loss_relief"]==learned["known_loss_relief"]
end
