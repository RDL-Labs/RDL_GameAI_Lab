using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

const PRODUCT_VALUE_FISH=7
const PRODUCT_VALUE_FISH_APPEARANCE=LW.RDLBody.FOOD_APPEARANCE[PRODUCT_VALUE_FISH]

# Independent physical meals populate taste memory through ordinary ingestion.
# A new gut per sample avoids inventing a free meal while an old gut is full.
function product_value_actual_meal!(map,kind,quality,now)
    gut=LW.RDLBody.Digestion(;reserve=80.)
    liking=LW.food_fresh_ingest!(map,gut,kind,quality,80.,now)
    LW.food_aroma_learn!(map,kind,quality)
    @test gut.eaten==1 && last(gut.records).kind==kind
    liking
end
function product_value_roundtrip(map)
    checkpoint=IOBuffer();serialize(checkpoint,map);seekstart(checkpoint);deserialize(checkpoint)
end

@testset "unknown products get no global taste prior or aroma-created knowledge" begin
    map=LW.D()
    @test LW.food_expected_taste(map,PRODUCT_VALUE_FISH,nothing,80.)>0
    @test LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
    @test LW.food_experienced_product_value(nothing,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
    cue=(actor="teacher_robot",position=(0.,0.),features=LW.food_aroma_feature(PRODUCT_VALUE_FISH),strength=1.)
    LW.food_aroma_observe!(map,"learner",(0.,0.),[cue],0)
    @test map["food_aroma"]["observed_ticks"]==1
    @test isempty(map["food_aroma"]["active"])
    @test LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
    @test !haskey(map,"food_taste_experiences")

    key=LW.food_taste_key(PRODUCT_VALUE_FISH,2)
    legacy=LW.D("food_taste_experiences"=>LW.D(key=>LW.D("samples"=>1,"mean_liking"=>99.)))
    @test LW.food_experienced_product_value(legacy,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
    prior=LW.D("food_taste_experiences"=>LW.D(key=>LW.D("samples"=>0,"mean_liking"=>99.,
        "kind"=>PRODUCT_VALUE_FISH,"quality"=>2,"appearance"=>PRODUCT_VALUE_FISH_APPEARANCE)))
    @test LW.food_experienced_product_value(prior,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
    delete!(prior["food_taste_experiences"][key],"mean_liking")
    prior["food_taste_experiences"][key]["samples"]=1
    prior["food_taste_experiences"][key]["base_liking"]=99.
    @test LW.food_experienced_product_value(prior,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)===nothing
end

@testset "actual quality samples bind appearance and weight remembered taste" begin
    map=LW.D()
    for (index,quality) in enumerate((1,1,3))
        product_value_actual_meal!(map,PRODUCT_VALUE_FISH,quality,index*1_000_000)
    end
    key1=LW.food_taste_key(PRODUCT_VALUE_FISH,1);key3=LW.food_taste_key(PRODUCT_VALUE_FISH,3)
    experience1=map["food_taste_experiences"][key1];experience3=map["food_taste_experiences"][key3]
    @test experience1["kind"]==experience3["kind"]==PRODUCT_VALUE_FISH
    @test experience1["quality"]==1 && experience3["quality"]==3
    @test experience1["appearance"]==experience3["appearance"]==PRODUCT_VALUE_FISH_APPEARANCE
    @test experience1["samples"]==2 && experience3["samples"]==1
    before=deepcopy(map)
    value=LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)
    @test value.keys==[key1,key3] && value.qualities==[1,3]
    @test value.kinds==[PRODUCT_VALUE_FISH,PRODUCT_VALUE_FISH]
    @test value.weights≈[2/3,1/3] && value.samples==3
    expected_liking=(2experience1["mean_liking"]+experience3["mean_liking"])/3
    @test value.expected_liking≈expected_liking
    @test value.benefit≈LW.food_taste_value(expected_liking,80.,nothing)
    @test value.pressure==value.nutrition==value.aroma_bonus==0
    @test map==before
    @test LW.food_experienced_product_value(map,LW.RDLBody.FOOD_APPEARANCE[4],nothing,80.)===nothing
    hungry=LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,nothing,0.)
    @test hungry.expected_liking==value.expected_liking
    @test hungry.pressure==5LW.food_eating_demand(nothing,0.)>value.pressure
    @test hungry.benefit≈hungry.pressure+LW.food_taste_value(expected_liking,0.,nothing)
    @test hungry.benefit>value.benefit

    cue=(actor="teacher_robot",position=(0.,0.),features=LW.food_aroma_feature(PRODUCT_VALUE_FISH),strength=1.)
    LW.food_aroma_observe!(map,"learner",(0.,0.),[cue],4_000_000)
    aromatic=LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)
    expected_aroma=(2LW.food_aroma_bonus(map,PRODUCT_VALUE_FISH,1,experience1["mean_liking"])+
        LW.food_aroma_bonus(map,PRODUCT_VALUE_FISH,3,experience3["mean_liking"]))/3
    @test aromatic.aroma_bonus≈expected_aroma
    @test aromatic.aroma_bonus>0
    @test aromatic.benefit-value.benefit≈aromatic.aroma_bonus
    @test aromatic.expected_liking==value.expected_liking && aromatic.weights==value.weights
    restored=product_value_roundtrip(map)
    @test LW.food_experienced_product_value(restored,PRODUCT_VALUE_FISH_APPEARANCE,nothing,80.)==aromatic
end

@testset "meal-goal components share current demand without credit or duplicate aroma" begin
    map=LW.D("meal_goal_enabled"=>true)
    product_value_actual_meal!(map,PRODUCT_VALUE_FISH,1,0)
    product_value_actual_meal!(map,PRODUCT_VALUE_FISH,3,1_000_000)
    cue=(actor="teacher_robot",position=(0.,0.),features=LW.food_aroma_feature(PRODUCT_VALUE_FISH),strength=.5)
    LW.food_aroma_observe!(map,"learner",(0.,0.),[cue],2_000_000)
    gut=LW.RDLBody.Digestion(;macronutrients=true,reserve=20.)
    body=LW.RDLBody.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second)
    energy=LW.body_energy(body)
    map["meal_goal"]=LW.D("records"=>Any[],"pending"=>LW.D("method"=>"unconsumed-product"),"H"=>2.)
    before=deepcopy(map);physical_before=deepcopy(LW.digestion_snapshot(gut))
    value=LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,gut,energy)
    goal1=LW.meal_goal_value(map,PRODUCT_VALUE_FISH,1,gut,energy;cost=0.,delay_seconds=0.)
    goal3=LW.meal_goal_value(map,PRODUCT_VALUE_FISH,3,gut,energy;cost=0.,delay_seconds=0.)
    @test value.expected_liking≈(goal1.taste+goal3.taste)/2
    @test value.pressure≈5LW.food_eating_demand(gut,energy)
    @test value.nutrition≈LW.food_nutrient_trade_evidence(map,gut,PRODUCT_VALUE_FISH).utility
    @test value.nutrition≈(goal1.nutrition+goal3.nutrition)/2
    @test value.benefit≈value.pressure+LW.food_taste_value(value.expected_liking,energy,gut)+value.nutrition+value.aroma_bonus
    @test map==before && LW.digestion_snapshot(gut)==physical_before
    plain=deepcopy(map);plain["meal_goal_enabled"]=false
    ordinary=LW.food_experienced_product_value(plain,PRODUCT_VALUE_FISH_APPEARANCE,gut,energy)
    @test ordinary.nutrition==0 && ordinary.aroma_bonus≈value.aroma_bonus
    @test value.benefit-ordinary.benefit≈value.nutrition
    LW.RDLBody.ingest!(gut,1,energy,3_000_000)
    fed=LW.food_experienced_product_value(map,PRODUCT_VALUE_FISH_APPEARANCE,gut,energy)
    @test fed.pressure≈5LW.food_eating_demand(gut,energy)
    @test fed.pressure<=value.pressure
    @test map==before
end

@testset "experienced aversion stays negative in both valuation modes" begin
    map=LW.D();kind=3;appearance=LW.RDLBody.FOOD_APPEARANCE[kind]
    liking=product_value_actual_meal!(map,kind,2,0)
    @test liking<0
    for enabled in (false,true)
        map["meal_goal_enabled"]=enabled
        value=LW.food_experienced_product_value(map,appearance,nothing,80.)
        @test value.expected_liking==liking
        @test value.benefit≈LW.food_taste_value(liking,80.,nothing)
        @test value.benefit<0
        @test value.nutrition==value.pressure==value.aroma_bonus==0
    end
    @test LW.meal_goal_value(map,kind,2,nothing,80.).fulfillment==0
    @test !haskey(map,"meal_goal")
end
