using Test
include("../../src/lw/LW.jl")
@testset "observed meeting peer becomes movement target" begin
    state=LW.incidental_item_state("npc_a",1)
    LW.configured_camp_trade_state!(state)["meeting"]=LW.D("peer"=>"npc_b")
    rows=[LW.D("ref"=>string(i-1),"cost"=>1.,"clear"=>true) for i in eachindex(LW.ANGLES)]
    sight=LW.D("peers"=>[LW.D("ref"=>"npc_b","angle"=>90.,"distance"=>1.625,"contact"=>false)])
    plan=LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),0.,rows;sight)
    @test plan["method"]=="camp_trade_peer_approach"
    @test LW.ANGLES[plan["direction"]+1]==90
    @test LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),0.,rows)===nothing
    @test LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),0.,rows;sight=LW.D("peers"=>Any[]))===nothing
    sight["peers"][1]["contact"]=true
    @test LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),0.,rows;sight)===nothing
    sight["peers"][1]["contact"]=false
    blocked=LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),0.,Any[];sight)
    @test blocked["action"]=="scan"
    @test blocked["scan_angle"]==90
end

@testset "attention follows observed peer, not a periodic turn" begin
    state=LW.incidental_item_state("npc_a",1)
    channel=LW.configured_camp_trade_state!(state)
    channel["outgoing"]=LW.D("id"=>"call-A")
    sight=LW.D("peers"=>[LW.D("ref"=>"npc_c","angle"=>30.,"distance"=>1.),
                         LW.D("ref"=>"npc_b","angle"=>-30.,"distance"=>1.)])
    @test LW.configured_camp_trade_wait(state,sight)["scan_angle"]==0
    channel["outgoing"]=nothing
    channel["meeting"]=LW.D("call_event"=>"call-A","peer"=>"npc_b")
    @test LW.configured_camp_trade_wait(state,sight)["scan_angle"] == -30.
    LW.camp_trade_motion!(state,sight,0,0.,0.,0.,80.)
    look=LW.camp_trade_look(state,1_000_000)
    @test look ≈ -110.
    @test LW.camp_trade_look(state,2_000_000)===nothing
    @test LW.configured_camp_trade_wait(state,nothing;look)["scan_angle"]==look
    lost=LW.D("peers"=>sight["peers"][1:1])
    @test LW.configured_camp_trade_approach(state,(0.,0.),(0.,0.),80.,Any[];sight=lost,look)===nothing
    LW.camp_trade_motion!(state,lost,1_000_000,0.,0.,80.,80.)
    @test LW.camp_trade_look(state,2_000_000)===nothing
    @test LW.configured_camp_trade_wait(state,lost)["scan_angle"]==0
end

@testset "trade-only place evidence follows self motion, not another call" begin
    state=LW.incidental_item_state("npc_a",1)
    channel=LW.configured_camp_trade_state!(state)
    observed(d)=LW.D("distance"=>d,"forward"=>d,"right"=>0.)
    channel["outgoing"]=LW.D("id"=>"one")
    @test !LW.camp_trade_place!(state,nothing)
    @test LW.camp_trade_place!(state,observed(1.25))
    channel["outgoing"]=nothing
    channel["meeting"]=LW.D("call_event"=>"one","peer"=>"npc_b")
    LW.camp_trade_motion!(state,nothing,0,0.,.5,0.,90.)
    @test LW.camp_trade_place!(state,nothing)
    @test channel["place_cue"]["right"] ≈ -.75
    LW.camp_trade_motion!(state,nothing,1_000_000,0.,-.6,90.,90.)
    @test !LW.camp_trade_place!(state,nothing)
    @test LW.camp_trade_place!(state,observed(.9))
    @test !LW.camp_trade_place!(state,observed(1.8))
    @test !LW.camp_trade_place!(state,nothing)
    @test LW.camp_trade_place!(state,observed(.9))
    channel["meeting"]=LW.D("call_event"=>"two","peer"=>"npc_c")
    @test !LW.camp_trade_place!(state,nothing)
    @test LW.camp_trade_place!(state,observed(.9))
    channel["meeting"]=nothing
    @test !LW.camp_trade_place!(state,nothing)
end
