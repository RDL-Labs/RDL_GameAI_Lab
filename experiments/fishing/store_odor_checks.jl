using Test
include("../../src/lw/LW.jl")
@testset "odor cues and private inspection" begin
    a="npc_a";b="npc_b";day=17_280_000_000
    foods=(shared=zeros(Int,8),personal=Dict(a=>zeros(Int,8),b=>zeros(Int,8)),
        inventory=Dict(a=>Int[],b=>Int[]),game=(age=(enabled=false,),))
    @test LW.store_odor_signal(foods,(0.,0.),(0.,0.))==0.
    foods.personal[b][6]=1
    near=LW.store_odor_signal(foods,(0.,0.),(0.,0.))
    @test near>LW.store_odor_signal(foods,(4.,0.),(0.,0.))>0
    @test LW.store_odor_signal(foods,(100.,0.),(0.,0.))==0.
    m=LW.D();LW.store_odor_observe!(m,near,0)
    @test !haskey(m,"food_conditions") # smell alone cannot identify contents
    @test LW.store_odor_plan!(m,a,(4.,0.),(0.,0.),0)===nothing
    selected=nothing
    for i in 0:30
        selected=LW.store_odor_plan!(m,a,(0.,0.),(0.,0.),i*LW.STORE_ODOR_RULE.review_us)
        selected===nothing || break
    end
    @test selected!==nothing && selected["action"]=="scan"
    LW.store_odor_inspect!(m,foods,a,day,day)
    @test isempty(m["food_conditions"]["storage"])
    @test m["food_conditions"]["views"]["stored:5"]["fresh"]==0
    @test m["store_odor"]["checks"]==1 # B's stock was not exposed
    @test LW.store_odor_plan!(m,a,(0.,0.),(0.,0.),day+1)===nothing
    # A remembers its own fish. Later inspection sees the changed pile.
    foods.personal[a][5]=1
    LW.store_odor_inspect!(m,foods,a,2day,day)
    foods.personal[a][5]=0;foods.personal[a][6]=1
    LW.store_odor_inspect!(m,foods,a,3day,day)
    @test LW.food_storage_survival(m,5,1.)==.25
    LW.store_odor_inspect!(m,foods,a,3day+1,day)
    @test m["food_conditions"]["storage"]["5"]["unusable_episodes"]==1
    foods.personal[a][6]=0;foods.personal[b][6]=0
    LW.store_odor_observe!(m,LW.store_odor_signal(foods,(0.,0.),(0.,0.)),4day)
    @test LW.store_odor_plan!(m,a,(0.,0.),(0.,0.),4day)===nothing
end
