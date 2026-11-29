using Test, Serialization
include("../../src/lw/LW.jl")
const DAY=17_280_000_000
function loss_case(effort; nutrition=1.,survival=nothing)
    map=LW.mb_map_state(first(LW.IDS))
    LW.food_remember_taste!(map,7,2,1.,0)
    map["food_taste_experiences"][LW.food_taste_key(7,2)]["composition"]=(0.,nutrition,0.)
    LW.acquisition_result!(map,"fishing",1,100.,100.,false;now=1,energy=effort/2)
    LW.acquisition_result!(map,"fishing",1,100.,100.,true;now=2,energy=effort/2)
    acquired=deepcopy(map["acquisition"])
    fresh=[0,0,0,0,1,0,0,0];spoiled=[0,0,0,0,0,1,0,0]
    LW.food_condition_observe!(map,Int[],fresh,true,0,DAY)
    survival===nothing || (map["food_conditions"]["views"]["stored:5"]["loss_forecast"]["survival"]=survival)
    # Restore the actual saved observer forecast before seeing the outcome.
    buffer=IOBuffer();serialize(buffer,map);seekstart(buffer);map=deserialize(buffer)
    LW.food_condition_observe!(map,Int[],spoiled,true,DAY,DAY)
    @test map["acquisition"]==acquired
    @test fresh==[0,0,0,0,1,0,0,0] && spoiled==[0,0,0,0,0,1,0,0]
    pending=only(map["food_conditions"]["pending"])
    weight=map["food_conditions"]["storage"]["5"]["loss_weight"]
    LW.food_condition_result!(map,6,false,DAY+1)
    LW.food_condition_observe!(map,Int[],spoiled,true,DAY+64_000_000,DAY)
    @test map["food_conditions"]["storage"]["5"]["loss_weight"]==weight
    @test LW.food_storage_survival(map,1,1)==.9
    (;map,pending,retention=LW.food_storage_survival(map,5,1))
end
@testset "generalized acquisition cost weights observed spoilage" begin
    easy=loss_case(10.);hard=loss_case(80.);rich=loss_case(10.;nutrition=2.)
    @test easy.pending["loss_forecast"]["effort"]==10.
    @test hard.pending["loss_forecast"]["effort"]==80.
    @test hard.pending["unexpected_loss"]>easy.pending["unexpected_loss"]
    @test hard.retention<easy.retention
    @test rich.retention<easy.retention
    expected=loss_case(80.;survival=0.)
    @test expected.pending["unexpected_loss"]==0.
    @test expected.retention==.25
    for (name,result) in (("easy",easy),("hard",hard),("rich",rich),("predicted",expected))
        println((;name,gross=result.pending["gross_loss"],unexpected=result.pending["unexpected_loss"],retention=result.retention))
    end
    unknown=LW.mb_map_state(first(LW.IDS))
    @test LW.food_storage_loss_forecast(unknown,5)===nothing
    LW.food_remember_taste!(unknown,7,2,1.,0)
    @test !LW.food_storage_loss_forecast(unknown,5)["effort_known"]
    fresh=[1,0,0,0,1,0,0,0];changed=[0,0,0,0,0,1,0,0]
    LW.food_condition_observe!(unknown,Int[],fresh,true,0,DAY)
    LW.food_condition_observe!(unknown,Int[],changed,false,DAY,DAY)
    @test isempty(unknown["food_conditions"]["pending"])
    LW.food_condition_observe!(unknown,Int[],changed,true,DAY+64_000_000,DAY)
    @test all(!haskey(p,"gross_loss") for p in unknown["food_conditions"]["pending"])
end
