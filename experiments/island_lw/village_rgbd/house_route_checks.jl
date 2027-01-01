include("../village_obstacles/storage_checks.jl")

@testset "Perceived corridors and private entry trials" begin
    rules=LW.HOUSE_ROUTE_RULES
    surface(low=LW.ApproachPoint[])=(;low,floor=LW.ApproachPoint[],upper=LW.ApproachPoint[])
    chain(s,H=0.)=LW.approach_chain(s,(0.,1.5),.2,.5,1.,H,rules)
    clear=chain(surface())
    @test all(p->p[1]==0,clear.points)
    @test clear.risk>0 # unobserved floor has a cost
    @test chain(merge(surface(),(;floor=[(0.,z) for z in (.25,.75,1.25)]))).risk<clear.risk
    left=chain(surface([(.08,.75)]))
    right=chain(surface([(-.08,.75)]))
    @test first(left.points)[1]<0<first(right.points)[1]
    @test left.cost≈right.cost
    barrier=surface([(x,.75) for x in -.7:.1:.7])
    @test chain(barrier)===nothing
    @test chain(barrier,1.)!==nothing
    @test chain(surface([(x,.75) for x in -2.:.1:2.]),1.)===nothing

    # A taught entrance directly ahead, with a staging point one step outside.
    h=(x=0.,z=2.7,radius=.6)
    memory=LW.D("mouth"=>(dx=0.,dz=-.7),"H"=>0.)
    target=LW.D("right"=>0.,"forward"=>h.z)
    state=LW.configured_house_state()
    plan(s,now;recall=(weight=2/3,))=LW.configured_entry_route!(
        state,"house:test",target,0.,memory,recall,s,.5,2,now,.48)
    @test plan(surface(),0;recall=nothing)===nothing
    @test plan(surface([(0.,1.8)]),0)===nothing # after the front, before the mouth
    @test plan(surface([(0.,2.35)]),0)===nothing # inside the threshold
    @test !haskey(state,"entry_route")
    initial=plan(surface(),0)
    @test initial.built && initial.angle==0
    trial=state["entry_route"]["trial"]
    collision()=LW.configured_entry_result!(state,h,(0.,0.),0,Dict("energy"=>-.5),"blocked",(0.,.5))
    collision()
    collision()
    @test trial["energy"]==.5 && trial["elapsed"]==1 && trial["H"]>0
    change=plan(surface(),1_000_000)
    @test change.built && change.angle!=0 && change.pressure>0
    @test trial["status"]=="failed" && memory["H"]==0
    @test state["entry_route"]["trial"]!==trial
    # A peer can change the realized endpoint without creating a wall.
    LW.configured_entry_result!(state,h,(0.,.1),1_000_000,Dict("reserve"=>-.25),"performed",(0.,.1))
    @test !haskey(state["entry_route"],"blocked_at")
    LW.configured_house_transition!(state,"idle","other_activity",2_000_000)
    @test state["last_entry_trial"]["status"]=="interrupted"
    @test !haskey(state,"entry_route")
end
