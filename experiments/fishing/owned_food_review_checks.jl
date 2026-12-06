using Test, Serialization, Random
include("../../src/lw/LW.jl")
const B=LW.RDLBody
@testset "owned forecast survives satiety without a forced meal or work" begin
    actor="npc_a";map=LW.D("owned_food_outlook_enabled"=>true)
    gut=LW.Digestion(macronutrients=true);physical=gut.macro_body.body
    physical.sugar=15.;physical.fat=180.;physical.amino=0.
    body=LW.HumanBody(physical,gut.macro_body.hours_per_second)
    B.Macronutrients.feed!(physical,(15.,6.,20.),B.MACRO_PARAMETERS)
    foods=(inventory=Dict(actor=>UInt8[5]),)
    stores=zeros(Int,8)
    facility=(id=1,x=0.,z=0.,work_radius=2.,processing_kinds=[3,5])
    LW.food_remember_taste!(map,7,2,1.,0)
    loop=LW.BasicLoop("owned-food";probabilistic=true,seed=41)
    rng=copy(loop.rng)
    @test LW.food_eating_demand(gut,LW.body_energy(body))==0
    @test LW.food_desire_plan!(map,loop,foods,actor,gut,body,true,stores,[facility],(0.,0.),1;requested=true)===nothing
    state=map["owned_food_outlook"];forecast=state["forecast"]
    @test forecast["counts"][5]==1
    @test only(forecast["rows"])["quantity"]==1
    @test map["food_desire"]["intent"]===nothing
    @test isempty(map["food_desire"]["records"])
    @test rand(copy(loop.rng))==rand(rng)
    @test LW.owned_food_review!(map,foods,actor,gut,body,true,stores,[facility],(0.,0.),2)===forecast
    # Consumption / acquisition changes the signature immediately, not after 64s.
    push!(foods.inventory[actor],1)
    changed=LW.owned_food_review!(map,foods,actor,gut,body,true,stores,[facility],(0.,0.),3)
    @test changed!==forecast && changed["counts"][1]==1
    @test forecast["counts"][1]==0
    unavailable=LW.owned_food_review!(map,foods,actor,gut,body,false,stores,[facility],(10.,0.),4)
    row=only(r for r in unavailable["rows"] if r["kind"]==5)
    @test any(o->get(o,"reason",nothing)=="no_facility",row["options"])
    @test unavailable["counts"][5]==1
    # Pure plan snapshots/cached state survive serialization without new RNG use.
    io=IOBuffer();serialize(io,map);seekstart(io);restored=deserialize(io)
    @test restored==map
    future=LW.owned_food_review!(restored,foods,actor,gut,body,false,stores,[facility],(10.,0.),65_000_004)
    @test future["us"]==65_000_004
    map["owned_food_outlook_enabled"]=false
    @test LW.owned_food_review!(map,foods,actor,gut,body,true,stores,[facility],(0.,0.),6)===nothing
end
@testset "unavailable meal does not rebuild the forecast on every hungry tick" begin
    actor="npc_a";map=LW.D("owned_food_outlook_enabled"=>true)
    body=B.Body(10.,0.,60.,0.);foods=(inventory=Dict(actor=>UInt8[5]),)
    loop=LW.BasicLoop("no-workshop";probabilistic=true,seed=10)
    stores=zeros(Int,8)
    @test LW.food_desire_plan!(map,loop,foods,actor,nothing,body,false,stores,[],(0.,0.),1;requested=true)===nothing
    forecast=map["owned_food_outlook"]["forecast"]
    @test LW.food_desire_plan!(map,loop,foods,actor,nothing,body,false,stores,[],(0.,0.),2;requested=true)===nothing
    @test map["owned_food_outlook"]["forecast"]===forecast
end
@testset "meal comparison replaces urgency and spends the shared opportunity" begin
    actor="npc_a";map=LW.D();body=B.Body(10.,0.,95.,0.);gut=B.Digestion()
    foods=(inventory=Dict(actor=>UInt8[1,7]),);stores=zeros(Int,8)
    for kind in (1,7);LW.food_remember_taste!(map,kind,2,1.,0);end
    outlook=LW.owned_food_outlook(map,foods,actor,gut,body,true,stores,[],(0.,0.),17_279_000_000)
    legacy=LW.food_desire_candidates(map,foods,actor,gut,95.,true,stores,[],(0.,0.))
    current=LW.food_desire_candidates(map,foods,actor,gut,95.,true,stores,[],(0.,0.);owned_outlook=outlook)
    for c in current
        get(c,"defer",false) && continue
        prior=only(p for p in legacy if p["method"]==c["method"])
        @test c["priority"]≈prior["priority"]-prior["expiry_relief"]+c["expiry_relief"]
        @test haskey(c,"owned_food_change")
    end
    fish=only(c for c in current if get(c,"food_kind",0)==7)
    fruit=only(c for c in current if get(c,"food_kind",0)==1)
    @test fish["expiry_relief"]>fruit["expiry_relief"]
end
