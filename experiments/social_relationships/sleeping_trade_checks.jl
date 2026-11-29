include("camp_trade_processing_checks.jl")
@testset "visible sleeping peer is not a normal trade candidate" begin
    f=camp_fixture();a,b,c=f.ids
    f.w.positions[b]=(0.,1.);f.w.positions[c]=(0.,8.)
    sight=LW.social_sight(f.w,a,0.,0;visual_obstacles=[],sleeping=(b,),illumination=1.)
    LW.trade_observed_sleep!(f.states[a],sight)
    @test LW.trade_peer_sleeping(f.states[a],b)
    view=LW.item_visible(f.items,f.w,(0.,0.),a,0.,0;foods=f.foods)
    filtered=LW.trade_awake_view(f.states[a],view)
    @test !(b in filtered["trade_partners"])
    @test b in view["trade_partners"]
    records=deepcopy(get(f.states[a],"exchange_relations",Any[]))
    LW.item_social_plan!(f.states[a],view,f.w.bodies[a],nothing,f.foods.personal[a],0;map=f.maps[a])
    @test get(f.states[a],"exchange_relations",Any[])==records
    awake=LW.social_sight(f.w,a,0.,1;visual_obstacles=[],sleeping=(),illumination=1.)
    LW.trade_observed_sleep!(f.states[a],awake)
    @test !LW.trade_peer_sleeping(f.states[a],b)
    @test b in LW.trade_awake_view(f.states[a],view)["trade_partners"]
    unseen=LW.social_sight(f.w,a,180.,2;visual_obstacles=[],sleeping=(b,),illumination=1.)
    LW.trade_observed_sleep!(f.states[a],unseen)
    @test !LW.trade_peer_sleeping(f.states[a],b) # no omniscient sleep access
end

