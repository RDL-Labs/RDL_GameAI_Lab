using Test, Random, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
# Explicit local opt-in only; neither adapter is added to normal LW/day loading.
isdefined(LW,:configured_symbol_repair_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_repair_local.jl"))
isdefined(LW,:configured_symbol_requested_meeting_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_requested_meeting.jl"))

# 暫定固定の局所機会: three owners attend one visible non-food object. Initial
# own observations, attention, execution receipts and phase times are fixtures.
# Choice still uses each owner's MB loop: one draw per independent evidence set.
const SRM_DISPLAY="visible-item:1"
srm_field(value,key,default=nothing)=LW.configured_symbol_agreement_field(value,key,default)
srm_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
srm_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
srm_memory(state)=state["symbol_mb_language"]["memory"]
srm_H(state,word,ref)=only(filter(row->row.ref==ref,LW.symbol_distribution(srm_memory(state),word))).H
srm_rng(state)=(naming=rand(deepcopy(srm_memory(state)["rng"]),UInt64,4),
    meanings=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,4) for (word,node) in srm_memory(state)["words"]),
    repair=rand(deepcopy(state["symbol_repair"]["loop"].rng),UInt64,4))

function srm_owner(actor,seed,appearance;profile="hiragana",enabled=true)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed,word_profile=profile)
    ref,payload=LW.configured_symbol_mb_object!(state,appearance)
    payload["samples"]+=1 # explicit prior own visual experience
    own_word=LW.symbol_name!(srm_memory(state),ref)
    LW.configured_symbol_repair_setup!(state,enabled;seed)
    LW.configured_symbol_requested_meeting_setup!(state,enabled)
    (state=state,ref=ref,word=own_word)
end

# Sensor boundary: world geometry supplies ordinary hearing, peer visibility and
# visible item features. The public pointing handle is never used as an MB ref.
# Gesture/text are supplied only for the explicitly performed public event.
function srm_sense(f,observer,event;heading_offset=0.)
    speaker=srm_field(event,"speaker",srm_field(event,"actor"))
    now=srm_field(event,"us");text=srm_field(event,"word",srm_field(event,"text"))
    delta=f.world.positions[speaker].-f.world.positions[observer]
    yaw=LW.wrap_angle(atand(delta[1],delta[2])+heading_offset)
    acoustic=LW.ALPHABET_LANGUAGE_RULES
    heard=f.world.hearing[observer] && LW.received_sound_strength(acoustic.volume,hypot(delta...);
        reference_distance=acoustic.reference_distance)>=acoustic.word_strength
    peers=LW.social_sight(f.world,observer,yaw,now;illumination=1.)["peers"]
    peer_visible=speaker==observer || any(row->row["ref"]==speaker,peers)
    rows=LW.item_visible(f.items,f.world,(0.,0.),observer,yaw,now;illumination=1.)["visible"]
    visible_rows=filter(row->"visible-item:"*string(row["ref"])==SRM_DISPLAY,rows)
    visible=peer_visible && length(visible_rows)==1
    feature=visible ? LW.incidental_item_feature(only(visible_rows)) : nothing
    appearance=feature===nothing ? nothing : "item-features:"*repr((feature["color"],feature["size"],feature["light_source"]))
    (observer=observer,source=srm_field(event,"id"),actor=speaker,us=now,
        heard=heard,visible=visible,text=heard ? text : "",gesture=srm_field(event,"gesture"),
        display=visible ? SRM_DISPLAY : nothing,appearance=appearance)
end

function srm_fixture(;seed=91)
    world=LW.world(true);empty!(world.obstacles)
    teacher,requester,peer=LW.IDS[1:3]
    for actor in LW.IDS
        world.positions[actor]=(40.,0.)
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,90.,0.)
    end
    world.positions[teacher]=(0.,0.);world.positions[requester]=(-1.,1.);world.positions[peer]=(1.,1.)
    items=LW.portable_items((portable_items=[(id=1,kind=65000,location="ground",
        x=0.,z=.4,color="magenta",size=.4,light_source=.02)],),world)
    scene=(world=world,items=items)
    probe=(id="prior-visible-object",speaker=teacher,text="a",gesture="show",us=0)
    states=Dict{String,Any}();refs=Dict{String,String}();words=Dict{String,String}()
    appearances=Dict{String,String}()
    for (index,actor) in enumerate((teacher,requester,peer))
        observation=srm_sense(scene,actor,probe)
        observation.visible || error("local fixture object must be visible")
        appearances[actor]=observation.appearance
        owner=srm_owner(actor,seed+index,observation.appearance;profile=actor==teacher ? "english" : "hiragana")
        states[actor]=owner.state;refs[actor]=owner.ref;words[actor]=owner.word
    end
    (world=world,items=items,teacher=teacher,requester=requester,peer=peer,
        members=[requester,peer],states=states,refs=refs,words=words,appearances=appearances)
end

function srm_mismatch!(state,peer,own_ref;source="mismatch",now=1_000_000)
    wrong_ref,_=LW.configured_symbol_mb_object!(state,"prior-observed-cyan-object")
    for episode in 1:3
        LW.symbol_observe!(srm_memory(state),"prior:brin:$episode","brin",Dict(wrong_ref=>1.))
    end
    event=(id=source,speaker=peer,text="brin",us=now)
    decision=LW.configured_symbol_repair_listen!(state,event)
    issue=LW.configured_symbol_repair_compare!(state,event.id,Dict(own_ref=>1.);now)
    (event=event,decision=decision,issue=issue,wrong_ref=wrong_ref)
end

@testset "repair requires heard and comparable own evidence, not aliases or refusal" begin
    f=srm_fixture();state=f.states[f.requester];memory=srm_memory(state)
    @test isempty(state["symbol_repair"]["issues"])
    @test f.words[f.teacher]!=f.words[f.requester] # separate coined aliases are harmless
    @test all(actor->haskey(srm_memory(f.states[actor])["words"],f.words[actor]),keys(f.states))
    off=srm_owner("off-owner",1,"own-observed-object";enabled=false).state
    off_before=srm_bytes(off)
    @test LW.configured_symbol_repair_listen!(off,(id="off",speaker=f.peer,text="brin",us=0))===nothing
    @test srm_bytes(off)==off_before
    unheard=(id="unheard",speaker=f.peer,text="fesh",us=0)
    before=srm_bytes(state)
    @test LW.configured_symbol_repair_listen!(state,unheard;heard=false)===nothing
    @test srm_bytes(state)==before
    for (source,activations,comparable) in (("trade-refusal",Dict(f.refs[f.requester]=>1.),false),
            ("unobserved-reference",Dict{String,Float64}(),true))
        event=(id=source,speaker=f.peer,text=f.words[f.requester],us=1)
        own_H=srm_H(state,event.text,f.refs[f.requester])
        @test LW.configured_symbol_repair_listen!(state,event)!==nothing
        @test LW.configured_symbol_repair_compare!(state,event.id,activations;now=1,comparable)===nothing
        @test srm_H(state,event.text,f.refs[f.requester])==own_H
        @test memory["pending"]===nothing
    end
    unknown=(id="heard-unknown",speaker=f.peer,text="fesh",us=2)
    @test LW.configured_symbol_repair_listen!(state,unknown)===nothing
    @test !haskey(memory["words"],"fesh")
    unknown_issue=LW.configured_symbol_repair_compare!(state,unknown.id,Dict(f.refs[f.requester]=>1.);now=2)
    @test unknown_issue["reason"]=="unknown_word" && unknown_issue["status"]=="open"
    @test only(LW.symbol_distribution(memory,"fesh")).H==0.
    @test only(LW.symbol_distribution(memory,"fesh")).ref==f.refs[f.requester]
    others_before=Dict(actor=>srm_bytes(f.states[actor]) for actor in (f.teacher,f.peer))
    mismatch=srm_mismatch!(state,f.peer,f.refs[f.requester])
    @test mismatch.decision.ref==mismatch.wrong_ref
    @test mismatch.issue["reason"]=="reference_mismatch"
    @test srm_H(state,"brin",mismatch.wrong_ref)≈mismatch.decision.expected
    @test all(actor->srm_bytes(f.states[actor])==others_before[actor],(f.teacher,f.peer))
    after=srm_bytes(state);rng_after=srm_rng(state)
    @test LW.configured_symbol_repair_listen!(state,mismatch.event)==mismatch.decision
    @test LW.configured_symbol_repair_compare!(state,mismatch.event.id,Dict(f.refs[f.requester]=>1.);now=mismatch.event.us)===mismatch.issue
    @test srm_bytes(state)==after && srm_rng(state)==rng_after
end

function srm_finish_meeting!(episode)
    f=episode.fixture;meeting=episode.meeting;request=episode.request
    teacher_state=f.states[f.teacher];requester_state=f.states[f.requester]
    for actor in f.members
        state=f.states[actor];event=LW.configured_symbol_requested_meeting_presentation(meeting;now=3_000_000)
        observation=srm_sense(f,actor,event)
        plan=LW.configured_symbol_requested_meeting_present!(state,meeting,observation;now=event["us"])
        @test plan["gesture"]=="point"
        @test LW.configured_symbol_agreement_word(state,f.refs[actor];group=meeting["group"])===nothing
        later_event=LW.configured_symbol_requested_meeting_presentation(meeting;now=3_000_001)
        later_plan=LW.configured_symbol_requested_meeting_present!(state,meeting,
            srm_sense(f,actor,later_event);now=later_event["us"])
        @test later_plan["gesture"]=="point" && later_plan["id"]!=plan["id"]
        performed_us=3_000_002
        receipt=merge(deepcopy(plan),LW.D("status"=>"performed","us"=>performed_us))
        canceled=merge(deepcopy(receipt),LW.D("status"=>"canceled"));before=srm_bytes(state)
        @test LW.configured_symbol_requested_meeting_perform!(state,meeting,plan,canceled;now=performed_us)===nothing
        @test srm_bytes(state)==before
        reply=LW.configured_symbol_requested_meeting_perform!(state,meeting,plan,receipt;now=performed_us)
        @test reply["status"]=="performed" && !haskey(reply,"ref")
        before=srm_bytes(state)
        @test LW.configured_symbol_requested_meeting_perform!(state,meeting,plan,receipt;now=performed_us)==reply
        @test srm_bytes(state)==before
        sensed_reply=srm_sense(f,f.teacher,reply)
        @test LW.configured_symbol_requested_meeting_reply!(teacher_state,meeting,reply,sensed_reply;now=performed_us)
        before=srm_bytes(teacher_state)
        @test !LW.configured_symbol_requested_meeting_reply!(teacher_state,meeting,reply,sensed_reply;now=performed_us)
        @test srm_bytes(teacher_state)==before
        later_receipt=merge(deepcopy(later_plan),LW.D("status"=>"performed","us"=>performed_us))
        before=srm_bytes(state)
        @test LW.configured_symbol_requested_meeting_perform!(state,meeting,later_plan,later_receipt;now=performed_us)===nothing
        @test state["symbol_requested_meeting"]["participations"][meeting["proposal"]]["confirmed"]==reply["id"]
        @test srm_bytes(state)==before
    end
    @test meeting["status"]=="ready"
    detached_meeting=deepcopy(meeting);stale_meeting=deepcopy(meeting)
    announcement=LW.configured_symbol_requested_meeting_announce(teacher_state,detached_meeting;now=4_000_000)
    @test meeting["status"]=="complete" && detached_meeting==meeting
    before=srm_bytes(teacher_state)
    @test LW.configured_symbol_requested_meeting_announce(teacher_state,stale_meeting;now=4_000_000)==announcement
    @test stale_meeting==meeting && srm_bytes(teacher_state)==before
    @test Set(keys(announcement["confirmation_ids"]))==Set(f.members)
    @test !LW.configured_symbol_repair_meeting_result!(requester_state,request["id"],announcement;now=4_000_000)
    for actor in f.members
        state=f.states[actor];observation=srm_sense(f,actor,announcement)
        @test !LW.configured_symbol_requested_meeting_hear!(state,announcement,merge(observation,(heard=false,));now=4_000_000)
        @test LW.configured_symbol_agreement_word(state,f.refs[actor];group=meeting["group"])===nothing
        @test LW.configured_symbol_requested_meeting_hear!(state,announcement,observation;now=4_000_000)
        before=srm_bytes(state)
        @test !LW.configured_symbol_requested_meeting_hear!(state,announcement,observation;now=4_000_000)
        @test srm_bytes(state)==before
        @test LW.configured_symbol_agreement_word(state,f.refs[actor];group=meeting["group"])==meeting["word"]
        @test haskey(srm_memory(state)["words"],f.words[actor])
        @test !haskey(srm_memory(state)["targets"],f.refs[f.teacher])
    end
    @test LW.configured_symbol_repair_meeting_result!(requester_state,request["id"],announcement;now=4_000_000)
    after=srm_bytes(requester_state)
    @test !LW.configured_symbol_repair_meeting_result!(requester_state,request["id"],announcement;now=4_000_000)
    @test srm_bytes(requester_state)==after
    @test requester_state["symbol_repair"]["issues"][episode.issue_id]["status"]=="resolved"
    @test requester_state["symbol_repair"]["loop"].trial===nothing
    @test srm_H(requester_state,"brin",episode.wrong_ref)==episode.semantic_H
    @test all(actor->srm_memory(f.states[actor])["pending"]===nothing,keys(f.states))
    announcement
end

@testset "one independently selected request reaches owner-heard agreement and resumes exactly" begin
    f=srm_fixture();mode_counts=Dict("hold"=>0,"confirm_peer"=>0,"request_teacher"=>0)
    selected=nothing
    # Fixed 16 independent seeds, one decision each; never redraw one issue until
    # it chooses the desired method. The trace uses the first selected request.
    for seed in 1:16
        owner=srm_owner(f.requester,seed,f.appearances[f.requester])
        mismatch=srm_mismatch!(owner.state,f.peer,owner.ref;source="seed-$seed")
        candidates=LW.configured_symbol_repair_candidates(owner.state,mismatch.issue["id"])
        @test Set(row["method"] for row in candidates)==Set(keys(mode_counts))
        @test only(LW.configured_symbol_repair_candidates(owner.state,mismatch.issue["id"];
            teacher_available=false,peer_available=false))["method"]=="hold"
        source="repair-choice:$seed"
        plan=LW.configured_symbol_repair_choose!(owner.state,mismatch.issue["id"],source)
        mode_counts[plan["method"]]+=1
        after=srm_bytes(owner.state)
        @test LW.configured_symbol_repair_choose!(owner.state,mismatch.issue["id"],source)==plan
        @test srm_bytes(owner.state)==after
        if selected===nothing && plan["method"]=="request_teacher"
            selected=(owner=owner,mismatch=mismatch,plan=plan,seed=seed)
        else
            @test LW.configured_symbol_repair_finish!(owner.state,source)
            after=srm_bytes(owner.state)
            @test LW.configured_symbol_repair_choose!(owner.state,mismatch.issue["id"],source*":retry")===nothing
            @test srm_bytes(owner.state)==after
        end
    end
    @test sum(values(mode_counts))==16
    @test selected!==nothing
    selected===nothing && error("fixed seed batch had no request episode")
    owner=selected.owner;state=owner.state
    f.states[f.requester]=state;f.refs[f.requester]=owner.ref;f.words[f.requester]=owner.word
    @test f.items["items"][1]["kind"]==65000 # audit only; never supplied to learning
    resources_before=srm_bytes(f.items)
    semantic_H=srm_H(state,"brin",selected.mismatch.wrong_ref)
    receipt=(id=selected.plan["id"],actor=f.requester,text=selected.plan["word"],
        gesture="request_meeting",display=SRM_DISPLAY,us=1_000_000,status="performed")
    before=srm_bytes(state)
    @test LW.configured_symbol_repair_request!(state,selected.plan,f.teacher;now=receipt.us,
        receipt=merge(receipt,(status="planned",)))===nothing
    @test srm_bytes(state)==before
    request=LW.configured_symbol_repair_request!(state,selected.plan,f.teacher;now=receipt.us,receipt)
    @test Set(keys(request))==Set(("id","speaker","addressee","word","reason","display","us","gesture","status"))
    before=srm_bytes(state)
    @test LW.configured_symbol_repair_request!(state,selected.plan,f.teacher;now=receipt.us,receipt)==request
    @test srm_bytes(state)==before
    teacher_state=f.states[f.teacher];teacher_before=srm_bytes(teacher_state)
    f.world.hearing[f.teacher]=false
    inaudible=srm_sense(f,f.teacher,request)
    f.world.hearing[f.teacher]=true
    @test !inaudible.heard
    @test LW.configured_symbol_requested_meeting_open!(teacher_state,request,inaudible;members=f.members,now=receipt.us)===nothing
    unseen=srm_sense(f,f.teacher,request;heading_offset=180.)
    @test !unseen.visible
    @test LW.configured_symbol_requested_meeting_open!(teacher_state,request,unseen;members=f.members,now=receipt.us)===nothing
    @test srm_bytes(teacher_state)==teacher_before
    observation=srm_sense(f,f.teacher,request)
    @test observation.heard && observation.visible
    meeting=LW.configured_symbol_requested_meeting_open!(teacher_state,request,observation;members=f.members,now=receipt.us)
    @test meeting["word"]==f.words[f.teacher] && meeting["word"]!="brin"
    @test LW.configured_symbol_english_valid_word(meeting["word"])
    @test !any(haskey(meeting,key) for key in ("ref","kind","appearance","memory","H"))
    before=srm_bytes(teacher_state)
    @test LW.configured_symbol_requested_meeting_open!(teacher_state,request,observation;members=f.members,now=receipt.us)===meeting
    @test srm_bytes(teacher_state)==before
    for actor in f.members
        state=f.states[actor];event=LW.configured_symbol_requested_meeting_presentation(meeting;now=2_000_000)
        observation=srm_sense(f,actor,event)
        @test observation.heard && observation.visible
        plan=LW.configured_symbol_requested_meeting_present!(state,meeting,observation;now=event["us"])
        @test plan["gesture"]=="question"
        @test isempty(meeting["confirmations"])
        after=srm_bytes(state);rng_after=srm_rng(state)
        @test LW.configured_symbol_requested_meeting_present!(state,meeting,observation;now=event["us"])==plan
        @test srm_bytes(state)==after && srm_rng(state)==rng_after
        performed=merge(deepcopy(plan),LW.D("status"=>"performed"))
        reply=LW.configured_symbol_requested_meeting_perform!(state,meeting,plan,performed;now=event["us"])
        @test !LW.configured_symbol_requested_meeting_reply!(teacher_state,meeting,reply,
            srm_sense(f,f.teacher,reply);now=event["us"])
    end
    episode=(fixture=f,meeting=meeting,request=request,issue_id=selected.mismatch.issue["id"],
        wrong_ref=selected.mismatch.wrong_ref,semantic_H=semantic_H)
    restored=srm_roundtrip(episode)
    announcements=[srm_finish_meeting!(episode),srm_finish_meeting!(restored)]
    @test announcements[1]==announcements[2]
    @test srm_bytes(f.items)==resources_before==srm_bytes(restored.fixture.items)
    for actor in keys(f.states)
        original_state=f.states[actor];restored_state=restored.fixture.states[actor]
        @test LW.symbol_snapshot(srm_memory(original_state))==LW.symbol_snapshot(srm_memory(restored_state))
        @test srm_rng(original_state)==srm_rng(restored_state)
        @test LW.loop_snapshot(original_state["symbol_repair"]["loop"])==LW.loop_snapshot(restored_state["symbol_repair"]["loop"])
        @test srm_memory(restored_state)["targets"][f.refs[actor]]===restored_state["symbol_mb_language"]["objects"][f.appearances[actor]]
    end
    for current in (episode,restored)
        state=current.fixture.states[current.fixture.requester];memory=srm_memory(state)
        rng_before=srm_rng(state);known_before=Set(keys(memory["words"]))
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,word_profile="english")
        @test srm_rng(state)==rng_before && Set(keys(memory["words"]))==known_before
        @test LW.configured_symbol_agreement_word(state,current.fixture.refs[current.fixture.requester];group=current.meeting["group"])==current.meeting["word"]
        new_ref,_=LW.configured_symbol_mb_object!(state,"new-own-visible-feature")
        @test LW.configured_symbol_english_valid_word(LW.symbol_name!(memory,new_ref))
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,word_profile="hiragana")
        newer_ref,_=LW.configured_symbol_mb_object!(state,"another-own-visible-feature")
        @test LW.configured_symbol_mora_count(LW.symbol_name!(memory,newer_ref)) in 1:4
        @test srm_H(state,"brin",current.wrong_ref)==semantic_H
    end
    @test LW.symbol_snapshot(srm_memory(f.states[f.requester]))==LW.symbol_snapshot(srm_memory(restored.fixture.states[f.requester]))
    println("symbol_repair_meeting_summary=",(independent_seeds=16,mode_counts=mode_counts,
        trace_seed=selected.seed,own_names=f.words,agreed_word=meeting["word"],
        observed_by=copy(f.members),semantic_H_before=semantic_H,
        semantic_H_after=srm_H(f.states[f.requester],"brin",selected.mismatch.wrong_ref),
        status=meeting["status"],resume_equal=true,normal_lw_enabled=false))
end
