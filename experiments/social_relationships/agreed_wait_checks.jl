include("peer_work_stage_checks.jl")
@testset "agreement continuation and forecast boundary" begin
    a,b=LW.IDS[1:2];w=LW.world(true);s=LW.incidental_item_state(a,2)
    meeting=LW.D("peer"=>b,"agreement_id"=>"first")
    observe(t)=LW.peer_work_observe!(s,LW.D("peers"=>[LW.D("ref"=>b,"activity"=>"processing")]),t)
    for t in (0,120_000_000)
        observe(t);plan=LW.peer_work_wait_plan!(s,meeting,w.bodies[a],t)
        @test plan["method"]=="observe_peer_work"
        @test !haskey(s["peer_work"],"loop") # no selection / RNG consumption
        @test last(s["peer_work"]["records"])["H"]==0
    end
    observe(136_000_000);LW.peer_work_wait_plan!(s,meeting,w.bodies[a],136_000_000)
    @test last(s["peer_work"]["records"])["H"]>0
    @test last(s["peer_work"]["records"])["selection"]=="reconsider"
    @test haskey(s["peer_work"],"loop")
    meeting["agreement_id"]="second"
    observe(140_000_000);LW.peer_work_wait_plan!(s,meeting,w.bodies[a],140_000_000)
    @test s["peer_work"]["trial"]["agreement_id"]=="second"
    @test last(s["peer_work"]["records"])["elapsed"]==0
    @test last(s["peer_work"]["records"])["H"]==0
end
