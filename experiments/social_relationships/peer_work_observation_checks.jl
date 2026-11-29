using Test, Serialization
include("../../src/lw/LW.jl")
@testset "visible work only; waiting is a choice" begin
    w=LW.world(true);a,b=LW.IDS[1:2]
    w.positions[a]=(0.,0.);w.positions[b]=(0.,1.)
    activities=Dict(b=>(nothing,nothing,"process_food",nothing,"processing"))
    view=LW.social_sight(w,a,0.,0;visual_obstacles=[],activities,illumination=1.)
    @test only(filter(p->p["ref"]==b,view["peers"]))["activity"]=="processing"
    hidden=LW.social_sight(w,a,180.,0;visual_obstacles=[],activities,illumination=1.)
    @test all(p->p["ref"]!=b,hidden["peers"])
    w.positions[b]=(0.,5.)
    distant=LW.social_sight(w,a,0.,0;visual_obstacles=[],activities,illumination=1.)
    @test only(filter(p->p["ref"]==b,distant["peers"]))["activity"]===nothing
    w.positions[b]=(0.,1.)
    state=LW.incidental_item_state(a,1)
    LW.peer_work_observe!(state,view,0)
    meeting=LW.D("peer"=>b)
    before=deepcopy(w.bodies)
    selections=Set{String}()
    for seed in 1:32
        s=LW.incidental_item_state(a,seed);LW.peer_work_observe!(s,view,0)
        push!(selections,LW.peer_work_wait_plan!(s,meeting,w.bodies[a],0)["method"])
    end
    @test selections==Set(["observe_peer_work","leave_peer_work"])
    @test LW.peer_work_wait_plan!(state,meeting,w.bodies[a],1)!==nothing
    @test last(state["peer_work"]["records"])["evidence"]=="memory"
    @test LW.peer_work_state!(state)["peers"][b]["cue"]=="processing"
    @test w.bodies==before
    buffer=IOBuffer();serialize(buffer,state);seekstart(buffer)
    @test deserialize(buffer)["peer_work"]["peers"]==state["peer_work"]["peers"]
    # Observe a full episode, learn duration. No world's progress/end time input.
    cue(x,t)=LW.D("peers"=>[LW.D("ref"=>b,"activity"=>x)],"capture_us"=>t)
    LW.peer_work_observe!(state,cue("not_processing",2),2)
    LW.peer_work_observe!(state,cue("processing",1_000_000),1_000_000)
    LW.peer_work_observe!(state,cue("not_processing",11_000_000),11_000_000)
    @test state["peer_work"]["peers"][b]["duration"]==10.
    @test LW.peer_work_wait_plan!(state,meeting,w.bodies[a],11_000_000)===nothing
    LW.peer_work_observe!(state,cue("processing",12_000_000),12_000_000)
    memory=state["peer_work"]
    memory["trial"]=LW.D("peer"=>b,"start_us"=>0,"expected_seconds"=>10.,"benefit"=>1.,"next_us"=>0,"H"=>0.)
    @test LW.peer_work_wait_plan!(state,meeting,w.bodies[a],20_000_000)!==nothing
    @test last(memory["records"])["elapsed"]==20.
    memory["trial"]=LW.D("peer"=>b,"start_us"=>0,"expected_seconds"=>10.,"benefit"=>1.,"next_us"=>0,"H"=>0.)
    LW.peer_work_observe!(state,cue("processing",40_000_000),40_000_000)
    LW.peer_work_wait_plan!(state,meeting,w.bodies[a],40_000_000)
    @test last(memory["records"])["H"]==3.
    @test last(memory["records"])["expected_seconds"]==10.
    memory["trial"]=LW.D("peer"=>b,"meeting_expires"=>50_000_000,"start_us"=>0,"expected_seconds"=>10.,"benefit"=>1.,"next_us"=>0,"H"=>0.)
    LW.peer_work_wait_plan!(state,LW.D("peer"=>b,"expires_us"=>100_000_000),w.bodies[a],40_000_000)
    @test last(memory["records"])["elapsed"]==0.
end
