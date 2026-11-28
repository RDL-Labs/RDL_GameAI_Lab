include("alternative_food_counter_checks.jl")
@testset "net observed item transfers" begin
    feature=LW.D("color"=>"white","size"=>.08,"light_source"=>0.)
    prepared=(by_ref=Dict(109=>copy(feature),119=>copy(feature),110=>copy(feature)),
        values=Dict(109=>.2,119=>.2,110=>.2))
    give=[109];want=[119]
    @test LW.trade_net_items(prepared,give,want,[109,119])==(Int[],Int[])
    @test give==[109] && want==[119]
    @test LW.trade_net_items(prepared,[109,110],[119],[109,110,119])==([110],Int[])
    prepared.by_ref[119]["size"]=.081
    @test LW.trade_net_items(prepared,give,want,[109,119])==(give,want)
    @test !LW.trade_use_equivalent(prepared,give,want,zeros(Int,8),zeros(Int,8),[109,119])
    prepared.by_ref[119]=copy(feature);prepared.by_ref[119]["quality"]=2
    @test LW.trade_net_items(prepared,give,want,[109,119])==(give,want)
    prepared.by_ref[119]=copy(feature);prepared.values[119]=.3
    @test LW.trade_net_items(prepared,give,want,[109,119])==(give,want)
    prepared.values[119]=.2
    @test LW.trade_net_items(prepared,give,want,[109])==(give,want)
    @test LW.trade_net_items(prepared,give,[999],[109])==(give,[999])
end
@testset "normal proposal does not attach neutral salt swaps" begin
    f=item_fixture(objects=[placed_item(109,4;owner=ITEM_A,location="held"),
        placed_item(119,4;owner=ITEM_B,location="held")],
        food_counts=[[0,0,12,0,0,0,0,0],zeros(Int,8),zeros(Int,8)])
    for a in LW.IDS;f.w.positions[a]=(0.,0.);end
    observed=item_view(f,ITEM_A;open_stores=true)
    selected=0
    for seed in 1:32
        plan=LW.item_social_plan!(LW.incidental_item_state(ITEM_A,seed),observed,
            f.w.bodies[ITEM_A],nothing,f.foods.personal[ITEM_A],1)
        plan===nothing && continue
        selected+=1
        @test isempty(plan["give_items"]) || isempty(plan["want_items"])
    end
    @test selected>0
    @test item_checks(f)===nothing
end
