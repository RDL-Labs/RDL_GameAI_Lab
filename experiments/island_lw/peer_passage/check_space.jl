using Test
include("space.jl")

@testset "Directional owner memory and personal space" begin
    a,b,c=LW.IDS[1:3]
    rules=configured_personal_space(BODY_ACTION;enabled=true)
    @test configured_personal_space(BODY_ACTION)===nothing
    records=NamedTuple[]
    read_peer=space_observer(D(),1,rules,records)
    profile(actor,other,n)=read_peer(1,aid_history(actor,other,n))(other)
    @test profile(a,b,0)>profile(a,b,2)>profile(a,b,8)>0
    @test [r.support for r in records]==[0.,.5,.8]
    known=aid_history(a,b,8)
    present=deepcopy(known)
    @test read_peer(1,known)(c)==rules.unfamiliar_margin
    @test read_peer(1,known)(b)<profile(b,a,0)
    @test present==known
    # Recognition alone is limited. Negative and positive outcomes belong
    # to the owner, and opposite readings of the same event are possible.
    weak=aid_history(a,b,0)
    weak["peers"][b]=LW.social_relation_peer()
    weak["peers"][b]["contact_seconds"]=1e6
    @test rules.unfamiliar_margin/2<read_peer(1,weak)(b)<rules.unfamiliar_margin
    for sign in (-1,1)
        s=aid_history(a,b,0)
        LW.social_relation_event!(s,b,"trade_offer","test",1;outcome="exchanged",value=sign*3.)
        @test sign*(rules.unfamiliar_margin-read_peer(1,s)(b))>0
    end
    fixtures=D(a=>known)
    switch=space_observer(fixtures,25,rules,records)
    @test switch(24,weak)===nothing
    @test switch(25,weak)(b)≈rules.unfamiliar_margin*(1-.8)
    @test iszero(LW.social_relation_profile(weak,b)["aid_credit"])
    @test space_observer(fixtures,1,nothing,records)(25,weak)===nothing
    # New observations in a longer outing must survive the fixture and must
    # never be counted again just because the observer looks a second time.
    live=aid_history(a,b,0)
    for k in 1:2
        LW.social_relation_event!(live,b,"aid_received","observed-$k",10+k;outcome="given")
    end
    @test switch(25,live)(b)≈rules.unfamiliar_margin*(1-10/12)
    @test switch(26,live)(b)≈switch(25,live)(b)
    @test LW.social_relation_profile(live,b)["aid_credit"]==.5
    @test LW.social_relation_profile(known,b)["aid_credit"]==.8
end

@testset "One read per observed peer, no memory of an unseen obstacle" begin
    a,b=LW.IDS[1:2]
    rules=configured_personal_space(BODY_ACTION;enabled=true)
    sight=D("capture_us"=>0,"peers"=>[D("ref"=>b,"angle"=>0.,"distance"=>1.625,
        "range_lower"=>1.25,"range_upper"=>2.,"contact"=>false)])
    reset_gradient!()
    state=outing[]=contact_state(20261007,configured_body_contact(BODY_ACTION;enabled=true,pain=true))
    plan()=D("action"=>"walk","direction"=>2)
    records=NamedTuple[]
    lookup=space_observer(D(),1,rules,records)
    owner=aid_history(a,b,2)
    gradient_walk!(a,0,plan(),0.,sight,nothing,nothing;space_for=lookup(1,owner))
    @test only(records).other==b && only(records).support==.5
    unseen=plan()
    gradient_walk!(a,1,unseen,0.,nothing,nothing,nothing;space_for=lookup(2,owner))
    @test length(records)==1 && length(peer_steps)==1 && unseen==plan()
    @test isempty(state.pending) && isempty(peer_observations)
    t=(position=(.75,.5),velocity=(0.,0.))
    step=(0.,.5)
    near=(range=.5,clearance=2.)
    cost(m)=peer_cost(merge(t,(space_margin=m,)),step,gradient_rules,near)
    @test cost(.5)>cost(.25)>=cost(0.)==peer_cost(t,step,gradient_rules,near)
    @test peer_pressure(t,step,gradient_rules)==peer_pressure(merge(t,(space_margin=.5,)),step,gradient_rules)
    @test peer_cost(merge(t,(space_margin=.5,)),step,gradient_rules,near)==
        max(peer_pressure(t,step,gradient_rules),LW.rho_boundary_repulsion(.75-HUMAN_COLLISION_RADIUS,2.,1.))
end

@testset "Mutual sight and asymmetric approach in the saved trial" begin
    report=JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"space.json"))))
    hit=report.hit
    run(mode;from=hit)=only(r for r in report.runs if r.from==from && r.mode==mode)
    @test length(report.runs)==2*length(SPACE_CASES)
    for i in 1:2
        steps=[first(run(mode).history).actors[i] for mode in ("stranger","middle","close")]
        @test abs(steps[1].turn)>abs(steps[2].turn)>abs(steps[3].turn)
        @test all(a->a.pace==1,steps)
    end
    # Reconstruct the observed loss of sight *after* the step. No world
    # coordinate or other person's heading enters the steering algorithm.
    low=run("stranger")
    step,following=low.history[1:2]
    @test step.impact==0 && following.impact>0
    @test !any(p->p.t==following.t,low.profiles)
    for i in 1:2
        a=step.actors[i]
        dx,dz=last(step.paths[3-i]).-last(step.paths[i])
        bearing=rem(atand(dx,dz)-a.yaw-a.heading-a.turn,360,RoundNearest)
        @test abs(bearing)>90
        @test following.actors[i].turn==0 && following.actors[i].pace==1
    end
    @test isempty(run("stranger";from=1).impacts)
    @test isempty(run("b_close";from=1).impacts)
    @test !isempty(run("a_close";from=1).impacts)
end
