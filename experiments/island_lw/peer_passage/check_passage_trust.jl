using Test, Serialization
include("passage_trust.jl")

@testset "One peer, two experiences and independent downstream choices" begin
    @test configured_passage_history()===nothing
    neutral,touch,give,both=compare_trust()
    @test length(both.walks)==39
    @test neutral.walks==give.walks
    @test touch.walks==both.walks
    @test neutral.request==touch.request
    @test give.request==both.request
    @test both.request.B>both.request.C
    @test both.request.B>neutral.request.B
    @test both.request.B+both.request.C+both.request.defer≈1
    for (i,experience) in enumerate(both.history)
        @test experience.receipts==experience.passages==i
        @test experience.aid_probability≈(1+i)/(2+i)
        @test experience.touch_probability≈(1+i)/(2+i)
        @test experience.margin≈touch.history[i].margin
        @test experience.aid_probability==give.history[i].aid_probability
        @test touch.history[i].aid_probability==give.history[i].touch_probability==.5
    end
    @test all(p->p[1].risk<=p[2].risk,zip(neutral.walks,both.walks))
    @test any(p->abs(p[2].turn)>abs(p[1].turn),zip(neutral.walks,both.walks))
end

@testset "No person inferred from touch alone, ambiguity, or a missing observation" begin
    a,b,c=LW.IDS[1:3]
    owner=LW.social_relations_state(a;relational=true)
    w=LW.world(true)
    function see(peers;cap=16)
        LW.social_sight(w,a,90.,0;illumination=1.,peer_ids=peers,max_peers=cap)
    end
    event=(source=1,evidence=:touch)
    for sight in (nothing,see((a,)),see((a,b,c)),see((a,b,c);cap=1))
        @test !LW.social_passage_outcome!(owner,sight,event)
    end
    close_sight=see((a,b))
    @test !LW.social_passage_outcome!(owner,close_sight,(source=2,evidence=:touch))
    for evidence in (:missing,:unexecuted,:sight,:cutoff)
        @test !LW.social_passage_outcome!(owner,close_sight,(;source=1,evidence))
    end
    w.positions[b]=(2.,0.)
    @test !LW.social_passage_outcome!(owner,see((a,b)),event)
    @test isempty(owner["records"])
    w.inventory[b]=0
    @test !trust_share!(owner,w,1)
    @test isempty(owner["records"])
end

@testset "Separation observed after a touch reduces caution only" begin
    a,b,c=LW.IDS[1:3]
    owner=LW.social_relations_state(a;relational=true)
    setting=configured_passage_history(enabled=true)
    frame=trust_frame(setting)
    w=LW.world(true)
    @test trust_share!(owner,w,1)
    previous=trust_prediction(owner,b)
    request=trust_request(owner)
    c_step=trust_walk(owner,setting.seed,c,1.5,0.)
    @test trust_encounter!(owner,frame,2)==:touch
    wary=trust_prediction(owner,b)
    @test wary.margin>previous.margin && wary.aid_probability==previous.aid_probability
    @test trust_walk(owner,setting.seed,c,1.5,0.)==c_step
    @test trust_request(owner)==request
    @test trust_prediction(LW.social_relations_state(b;relational=true),a).margin==previous.margin
    # Each side takes a normal step. The near peer is still in view in the
    # next distance band. No one is credited for a missing observation.
    points=[(0.,0.),(1.,.65)]
    strides=[(0.,TRUST_RULES.step),(TRUST_RULES.step,0.)]
    before=trust_view(2,points,0.)
    reset_gradient!()
    tracks=observed_peers!(a,before,nothing,TRUST_RULES)
    memory=avoidance_memory()
    begin_avoidance!(memory,3,"walk",(0.,1.),tracks,first(strides),TRUST_RULES)
    result=BodyContact.solve(points,strides,TRUST_RULES.diameter)
    @test isempty(result.impacts)
    avoidance_receipt!(memory,3,"walk","performed",!isempty(result.impacts))
    following=trust_view(3,last.(result.paths),0.)
    @test avoidance_sight!(memory,4,following)
    event=only(memory.events)
    @test event.evidence==:sight
    @test !LW.social_passage_outcome!(owner,before,event;following=trust_view(3,points,0.))
    @test LW.social_passage_outcome!(owner,before,event;following)
    @test !LW.social_passage_outcome!(owner,before,event;following)
    io=IOBuffer()
    serialize(io,owner)
    seekstart(io)
    restored=deserialize(io)
    after=trust_prediction(restored,b)
    @test after.passages==2 && after.margin==previous.margin
    @test after.receipts==1 && after.aid_probability==wary.aid_probability
    @test trust_request(restored)==request
    @test isempty(trust_passage(restored,b)["kind_probabilities"])
    @test all(x->startswith(x,"passage:"),trust_passage(restored,b)["source_refs"])
    @test all(x->startswith(x,"aid_received:"),LW.social_relation_bias(restored,b,"request")["source_refs"])
    println((;before=previous,after_touch=wary,after_clear=after))
end
