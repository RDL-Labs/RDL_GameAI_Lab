using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Local contract fixtures keep meaning MBs and naming links separate. Their
# initial aliases are actual prior co-observations; repeated candidate scoring
# below must not masquerade as a later spoken or heard episode.
sf_check_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
sf_check_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
# Fixture duration follows the configurable default, not the historical .8
# rate. Include the first protected review and one rounding-margin review.
sf_check_unused_reviews(support=1.)=max(3,2+ceil(Int,
    log(LW.SYMBOL_FORGETTING_RULES.minimum_support/support)/log(LW.SYMBOL_FORGETTING_RULES.retention)))
sf_check_max_support(memory)=maximum(link["support"] for node in values(memory["words"])
    for link in values(node["links"]))
function sf_check_fixture(;seed=37,actor=first(LW.IDS))
    state=LW.incidental_item_state(actor,seed)
    map=LW.mb_map_state(actor)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    LW.food_remember_taste!(map,1,2,.5,0)
    LW.configured_symbol_mb_sync_food!(state,map;kind=1)
    memory=state["symbol_mb_language"]["memory"]
    fruit=state["symbol_mb_language"]["kind_refs"][1]
    stone,payload=LW.configured_symbol_mb_object!(state,"locally-seen-dark-stone")
    for (word,ref) in (("X",fruit),("Y",fruit),("P",fruit),("P",stone))
        LW.symbol_observe!(memory,"prior:$word:$ref",word,Dict(ref=>1.))
    end
    (actor=actor,state=state,map=map,memory=memory,fruit=fruit,stone=stone)
end
sf_check_rng(memory)=(naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8) for (word,node) in memory["words"]))
sf_check_call(f,id,now)=LW.D("id"=>id,"caller"=>f.actor,"kind"=>1,"direction"=>"buy",
    "offered"=>Dict{Int,Int}(),"created_us"=>now,"expires_us"=>now+60_000_000,
    "addressee"=>nothing)

@testset "unused forms fade at default sleep rate while actual use protects a link" begin
    f=sf_check_fixture();targets=copy(f.memory["targets"])
    target_values=deepcopy(targets);forgotten=Any[];support=Float64[]
    review_days=max(20,sf_check_unused_reviews())
    for day in 1:review_days
        now=day*86_400_000_000
        @test LW.symbol_mark_used!(f.memory,"Y",f.fruit;source="daily-said:$day",role="spoken",now)
        @test LW.symbol_mark_used!(f.memory,"P",f.fruit;source="daily-heard:$day",role="heard",now)
        result=LW.symbol_sleep_forget!(f.memory,day)
        @test result.applied
        append!(forgotten,result.forgotten)
        push!(support,f.memory["words"]["X"]["links"][f.fruit]["support"])
    end
    @test support[1:3]≈[1.,LW.SYMBOL_FORGETTING_RULES.retention,LW.SYMBOL_FORGETTING_RULES.retention^2]
    @test isempty(LW.symbol_distribution(f.memory,"X"))
    @test only(LW.symbol_distribution(f.memory,"Y")).ref==f.fruit
    @test only(LW.symbol_distribution(f.memory,"P")).ref==f.fruit
    @test Set((item.word,item.ref) for item in forgotten)==Set((("X",f.fruit),("P",f.stone)))
    @test f.memory["targets"]==target_values
    @test all(ref->f.memory["targets"][ref]===targets[ref],keys(targets))
    @test !LW.symbol_observe!(f.memory,"prior:X:$(f.fruit)","X",Dict(f.fruit=>1.))
    @test isempty(LW.symbol_distribution(f.memory,"X")) # An old receipt is not relearning.
    @test !LW.symbol_mark_used!(f.memory,"X",f.fruit;source="stale-name",role="heard",now=(review_days+1)*86_400_000_000)
    @test isempty(LW.symbol_distribution(f.memory,"X"))
end

@testset "candidate scoring and an unknown form cannot extend retention" begin
    f=sf_check_fixture();control=sf_check_roundtrip(f)
    for day in 1:max(12,sf_check_unused_reviews())
        for repeat in 1:4
            LW.symbol_distribution(f.memory,"X")
            # Existing P is selected until this sleep; do not manufacture a new
            # name after all the old names have already become inactive.
            isempty(LW.symbol_distribution(f.memory,"P")) || LW.configured_alphabet_word(f.state,f.map,1)
        end
        @test !LW.symbol_mark_used!(f.memory,"Z",f.fruit;
            source="unknown:$day",role="heard",now=day*86_400_000_000)
        @test !haskey(f.memory["words"],"Z")
        @test LW.symbol_sleep_forget!(f.memory,day)==LW.symbol_sleep_forget!(control.memory,day)
    end
    @test LW.symbol_snapshot(f.memory)==LW.symbol_snapshot(control.memory)
    @test sf_check_rng(f.memory)==sf_check_rng(control.memory)
    @test isempty(LW.symbol_distribution(f.memory,"X"))
end

@testset "sleep and usage receipts are idempotent, pending interpretations survive" begin
    f=sf_check_fixture();LW.symbol_sleep_forget!(f.memory,1)
    decision=LW.symbol_begin!(f.memory,"P","waiting-for-context")
    before_links=deepcopy(f.memory["words"]["P"]["links"])
    result=LW.symbol_sleep_forget!(f.memory,2)
    @test result.applied
    @test f.memory["pending"]==decision
    @test f.memory["words"]["P"]["links"]==before_links
    before=sf_check_bytes(f.memory)
    @test !LW.symbol_sleep_forget!(f.memory,2).applied
    @test sf_check_bytes(f.memory)==before
    @test_throws ErrorException LW.symbol_sleep_forget!(f.memory,1)
    @test LW.symbol_feedback!(f.memory,decision.source,nothing)
    LW.symbol_sleep_forget!(f.memory,3)
    @test f.memory["words"]["P"]["links"][f.fruit]["support"]≈LW.SYMBOL_FORGETTING_RULES.retention
    @test LW.symbol_mark_used!(f.memory,"P",f.fruit;source="one-real-call",role="spoken",now=4)
    used=sf_check_bytes(f.memory)
    @test !LW.symbol_mark_used!(f.memory,"P",f.fruit;source="one-real-call",role="spoken",now=4)
    @test sf_check_bytes(f.memory)==used
    restored=sf_check_roundtrip(f)
    for day in 4:20
        @test LW.symbol_sleep_forget!(f.memory,day)==LW.symbol_sleep_forget!(restored.memory,day)
    end
    @test LW.symbol_snapshot(f.memory)==LW.symbol_snapshot(restored.memory)
    @test sf_check_rng(f.memory)==sf_check_rng(restored.memory)
    @test restored.memory["targets"][restored.fruit]===restored.state["symbol_mb_language"]["objects"][LW.RDLBody.FOOD_APPEARANCE[1]]
end

@testset "forgetting a shared form closes accepted and pending agreements" begin
    f=sf_check_fixture();proposal="old-name-agreement"
    for group in ("home","not_announced")
        LW.configured_symbol_agreement_setup!(f.state,true;group,members=[f.actor])
    end
    decision=LW.symbol_begin!(f.memory,"X","old-name-confirmation")
    LW.symbol_feedback!(f.memory,decision.source,Dict(f.fruit=>1.))
    receipt=(id="old-public-point",actor=f.actor,text="X",gesture="point",
        display="visible-fruit",status="performed",us=0)
    for group in ("home","not_announced")
        @test LW.configured_symbol_agreement_confirm!(f.state,group,proposal,decision;now=0,receipt)
    end
    announcement=(id="all-understood",observer=f.actor,display="visible-fruit",heard=true,us=1)
    confirmations=Dict(f.actor=>receipt.id)
    @test LW.configured_symbol_agreement_announce!(f.state,"home",proposal,"X",confirmations;
        source=announcement.id,now=1,receipt=announcement)
    @test LW.configured_symbol_agreement_word(f.state,f.fruit)=="X"
    review_days=sf_check_unused_reviews(sf_check_max_support(f.memory))
    for day in 1:review_days;LW.configured_symbol_mb_sleep!(f.state,day,day*86_400_000_000);end
    @test LW.configured_symbol_agreement_word(f.state,f.fruit)===nothing
    groups=f.state["symbol_mb_language"]["name_agreements"]["groups"]
    @test groups["home"]["relations"][f.fruit]["status"]=="forgotten"
    @test all(group->proposal in groups[group]["closed_proposals"],("home","not_announced"))
    @test haskey(f.memory["targets"],f.fruit)
    @test LW.symbol_observe!(f.memory,"new-real-observation","X",Dict(f.fruit=>1.))
    @test !isempty(LW.symbol_distribution(f.memory,"X"))
    @test !LW.configured_symbol_agreement_announce!(f.state,"home",proposal,"X",confirmations;
        source="late-old-announcement",now=(review_days+1)*86_400_000_000,
        receipt=merge(announcement,(id="late-old-announcement",us=(review_days+1)*86_400_000_000)))
    @test LW.configured_symbol_agreement_word(f.state,f.fruit)===nothing
end

sf_check_used(memory)=Set((word,ref) for (word,node) in memory["words"]
    for (ref,link) in node["links"] if get(link,"used_since_sleep",false))
sf_check_use_receipts(memory)=count(key->key[1]==:use,keys(memory["observations"]))
function sf_check_trade_fixture(actor)
    f=sf_check_fixture(;actor)
    for (kind,word) in ((1,"Y"),(3,"A"),(4,"D"))
        LW.food_remember_taste!(f.map,kind,2,.5,0)
        LW.configured_symbol_mb_sync_food!(f.state,f.map;kind)
        ref=f.state["symbol_mb_language"]["kind_refs"][kind]
        for episode in 1:3
            LW.symbol_observe!(f.memory,"trade:$word:$episode",word,Dict(ref=>1.))
        end
    end
    LW.symbol_sleep_forget!(f.memory,1)
    f
end

@testset "actual camp packets retain each named relation, candidates and unknowns do not" begin
    speaker=sf_check_trade_fixture(first(LW.IDS));listener=sf_check_trade_fixture(LW.IDS[2])
    @test isempty(sf_check_used(speaker.memory))
    @test LW.configured_alphabet_expressible(speaker.state,speaker.map,1)
    @test LW.configured_alphabet_word(speaker.state,speaker.map,1)=="Y"
    uses=NamedTuple{(:word,:ref),Tuple{String,String}}[]
    LW.configured_alphabet_count_packet(speaker.state,speaker.map,Dict(3=>1);uses)
    @test !isempty(uses) && isempty(sf_check_used(speaker.memory))
    event=sf_check_call(speaker,"real-call",100)
    event["offered"]=Dict(3=>1)
    event["processing_inputs"]=Dict(3=>LW.D("output"=>4))
    @test LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,100)
    expected(f)=Set((word,f.state["symbol_mb_language"]["kind_refs"][kind])
        for (kind,word) in ((1,"Y"),(3,"A"),(4,"D")))
    @test sf_check_used(speaker.memory)==expected(speaker)
    @test sf_check_use_receipts(speaker.memory)==3
    @test all(key->!(key in keys(event["alphabet_packet"])),("ref","refs","kind_refs"))
    before_interpretations=listener.state["symbol_mb_language"]["interpretations"]
    decoded=LW.configured_alphabet_decode_call(listener.state,listener.map,event,100)
    @test decoded!==nothing && decoded["kind"]==1
    @test sf_check_used(listener.memory)==expected(listener)
    @test sf_check_use_receipts(listener.memory)==3
    @test listener.state["symbol_mb_language"]["interpretations"]-before_interpretations==3
    LW.symbol_sleep_forget!(speaker.memory,2);LW.symbol_sleep_forget!(listener.memory,2)
    # Re-delivery of the same packet is not a new use after sleeping.
    LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,100)
    LW.configured_alphabet_decode_call(listener.state,listener.map,event,100)
    @test isempty(sf_check_used(speaker.memory)) && isempty(sf_check_used(listener.memory))
    unknown=LW.incidental_item_state(last(LW.IDS),53)
    LW.configured_alphabet_setup!(unknown,true;symbol_mb=true,seed=53)
    unknown_map=LW.mb_map_state(last(LW.IDS));unknown_memory=unknown["symbol_mb_language"]["memory"]
    @test LW.configured_alphabet_decode_call(unknown,unknown_map,event,100)===nothing
    @test isempty(unknown_memory["words"]) && isempty(unknown_memory["targets"])
    @test sf_check_use_receipts(unknown_memory)==0
    before=sf_check_bytes(speaker.state)
    @test LW.configured_symbol_mb_sleep!(speaker.state,3,300;enabled=false)===nothing
    @test sf_check_bytes(speaker.state)==before
end

@testset "only completed actual sleep invokes consolidation once" begin
    f=sf_check_fixture();LW.symbol_sleep_forget!(f.memory,0)
    now=LW.DAY+14_400_000_000;completed=Ref(0)
    callback=(cycle,finished)->begin
        completed[]+=1
        LW.configured_symbol_mb_sleep!(f.state,cycle["day"],finished)
    end
    interrupted=LW.sleeper(1,LW.REST-1_000_000)
    before=sf_check_bytes(f.memory)
    @test LW.receipt!(interrupted,now;phase="safety",on_complete=callback)
    @test completed[]==0 && sf_check_bytes(f.memory)==before
    learning=LW.sleeper(1,LW.REST-1_000_000)
    @test LW.receipt!(learning,now;on_complete=callback)
    @test completed[]==1
    @test f.memory["words"]["X"]["links"][f.fruit]["support"]≈LW.SYMBOL_FORGETTING_RULES.retention
    after=sf_check_bytes(f.state)
    @test !LW.receipt!(learning,now;on_complete=callback)
    @test !LW.receipt!(learning,now+1_000_000;on_complete=callback)
    @test completed[]==1 && sf_check_bytes(f.state)==after
    another_sleep=LW.sleeper(1,LW.REST-1_000_000)
    @test LW.receipt!(another_sleep,now+2_000_000;on_complete=callback)
    @test completed[]==2 && sf_check_bytes(f.state)==after # Same day, no second decay.
end

function sf_check_classroom()
    fixtures=Dict(actor=>sf_check_fixture(;actor) for actor in LW.IDS)
    states=Dict(actor=>f.state for (actor,f) in fixtures)
    maps=Dict(actor=>f.map for (actor,f) in fixtures)
    w=LW.world(true);yaw=Dict(actor=>0. for actor in LW.IDS)
    for actor in LW.IDS;w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.);end
    facilities=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,color="brown",processing_kinds=[3,5])]
    teacher=LW.configured_processing_teacher_station(
        (food_batch_expiry=true,game_proficiency=true,food_aroma=false),facilities,(0.,.5);day_us=LW.DAY)
    LW.configured_alphabet_teacher_setup!(teacher,29;symbol_mb=true)
    LW.configured_symbol_consensus_setup!(teacher,states,true;day_us=LW.DAY,seed=29)
    for actor in LW.IDS;w.positions[actor]=LW.configured_symbol_consensus_target(teacher,actor);end
    (fixtures=fixtures,states=states,maps=maps,w=w,yaw=yaw,teacher=teacher)
end
function sf_check_consensus_tick!(f,second;reject=false,teacher_observes=true)
    now=LW.DAY+second*1_000_000
    participating=LW.configured_symbol_consensus_prepare!(f.teacher,f.states,f.w,now,LW.DAY)
    plans=Dict{String,Any}()
    for actor in LW.IDS
        plan=LW.configured_symbol_consensus_plan!(f.teacher,f.states[actor],f.w,actor,
            f.yaw[actor],Any[],now,LW.DAY;participating=actor in participating)
        plan===nothing || (plans[actor]=plan)
    end
    frame=LW.configured_symbol_consensus_frame(f.teacher,f.states,f.maps,f.w,plans,
        f.yaw,now;visual_obstacles=f.w.obstacles,illumination=1.)
    # This isolated sensor-negative case models no public reply evidence at the
    # teacher's input boundary. It does not read or modify anyone's private MB.
    frame!==nothing && !teacher_observes && (frame=merge(frame,(teacher_received=Set{String}(),)))
    receipts=Dict{String,Any}()
    for (actor,plan) in plans
        plan["action"]=="scan" && (f.yaw[actor]=LW.wrap_angle(f.yaw[actor]+plan["scan_angle"]))
        receipts[actor]=(action=plan["action"],status=reject ? "unavailable" : "performed",method=plan["method"])
    end
    LW.configured_symbol_consensus_finish!(f.teacher,f.states,frame,receipts,now)
    (frame=frame,receipts=receipts,now=now)
end

@testset "forgotten consensus requires a public restart and fresh confirmation" begin
    f=sf_check_classroom();control=f.teacher["symbol_consensus"]
    for second in 0:25;sf_check_consensus_tick!(f,second);end
    @test control["phase"]=="complete"
    actor=first(LW.IDS);own=f.fixtures[actor];old_proposal=control["proposal"]
    # Accelerated local consolidation after the saved complete round. Keep the
    # controller within its current day so an automatic next-day rehearsal
    # cannot conceal a missing public restart request.
    LW.symbol_sleep_forget!(own.memory,1)
    forgotten=LW.symbol_sleep_forget!(own.memory,2;retention=.01).forgotten
    LW.configured_symbol_agreement_forget!(own.state,forgotten;now=LW.DAY+26_000_000)
    @test LW.configured_symbol_consensus_requests_restart(own.state)
    @test LW.configured_symbol_agreement_word(own.state,own.fruit)===nothing
    refused=sf_check_roundtrip(f);unseen=sf_check_roundtrip(f)
    for second in 30:32
        sf_check_consensus_tick!(f,second)
        sf_check_consensus_tick!(refused,second)
        sf_check_consensus_tick!(unseen,second)
    end
    refused_tick=sf_check_consensus_tick!(refused,33;reject=true)
    unseen_tick=sf_check_consensus_tick!(unseen,33;teacher_observes=false)
    @test refused.teacher["symbol_consensus"]["proposal"]==old_proposal
    @test unseen.teacher["symbol_consensus"]["proposal"]==old_proposal
    performed=sf_check_consensus_tick!(f,33)
    @test performed.frame.replies[actor].request=="restart_confirmation"
    @test control["proposal"]!=old_proposal && control["round"]==2
    @test isempty(control["confirmed"]) && isempty(control["announced"])
    @test !LW.configured_symbol_consensus_finish!(f.teacher,f.states,performed.frame,performed.receipts,performed.now)
    for second in 34:55;sf_check_consensus_tick!(f,second);end
    @test control["phase"]=="complete"
    @test LW.configured_symbol_agreement_word(own.state,own.fruit)==control["word"]
end
