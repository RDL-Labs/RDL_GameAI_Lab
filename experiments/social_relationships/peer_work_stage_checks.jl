include("peer_work_observation_checks.jl")
@testset "coarse work appearance and stage forecasts" begin
    w=LW.world(true);a,b=LW.IDS[1:2];w.positions[a]=(0.,0.);w.positions[b]=(0.,1.)
    work=(progress=Dict(b=>(3,10)),)
    actions=Dict(b=>(nothing,nothing,"process_food",nothing,"processing"))
    sight(;rho="coarse",attention=nothing)=LW.social_sight(w,a,0.,0;visual_obstacles=[],activities=actions,food_work=work,rho,attention,illumination=1.)
    peer(v)=only(filter(p->p["ref"]==b,v["peers"]))
    @test peer(sight())["work_stage"]=="early"
    work.progress[b]=(3,60);@test peer(sight())["work_stage"]=="middle"
    work.progress[b]=(3,100);@test peer(sight())["work_stage"]=="late"
    @test !haskey(peer(sight()),"progress") && !haskey(peer(sight()),"remaining_seconds")
    w.positions[b]=(0.,2.)
    @test peer(sight())["work_stage"]===nothing
    @test peer(sight(rho="fine",attention=b))["work_stage"]=="late"
    s=LW.incidental_item_state(a,1)
    s["trade_opportunity"]=LW.D("pending"=>LW.D("benefit"=>100.))
    cue(stage,t)=LW.D("peers"=>[LW.D("ref"=>b,"activity"=>"processing","work_stage"=>stage)],"capture_us"=>t)
    meeting=LW.D("peer"=>b)
    LW.peer_work_observe!(s,cue("early",0),0)
    LW.peer_work_wait_plan!(s,meeting,w.bodies[a],0)
    @test last(s["peer_work"]["records"])["remaining_seconds"]==100.
    LW.peer_work_observe!(s,cue("middle",40_000_000),40_000_000)
    LW.peer_work_wait_plan!(s,meeting,w.bodies[a],40_000_000)
    @test last(s["peer_work"]["records"])["remaining_seconds"]==60.
    LW.peer_work_observe!(s,cue("late",80_000_000),80_000_000)
    LW.peer_work_wait_plan!(s,meeting,w.bodies[a],80_000_000)
    @test last(s["peer_work"]["records"])["remaining_seconds"]==20.
    LW.peer_work_observe!(s,cue("late",96_000_000),96_000_000)
    LW.peer_work_wait_plan!(s,meeting,w.bodies[a],96_000_000)
    @test last(s["peer_work"]["records"])["remaining_seconds"]==4.
    LW.peer_work_observe!(s,cue("late",112_000_000),112_000_000)
    LW.peer_work_wait_plan!(s,meeting,w.bodies[a],112_000_000)
    @test last(s["peer_work"]["records"])["H"]≈.6
end
