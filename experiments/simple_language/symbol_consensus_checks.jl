using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Configured classroom fixture: each actor has personally tasted the same real
# fruit and has used its own form Y/M/Q. Neither participation nor being within
# hearing range is evidence that the actor agreed to a shared name.
const SC_CHECK_DAY_US=17_280_000_000
sc_check_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
sc_check_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
function sc_check_fixture(;seed=29)
    world=LW.world(true);ids=collect(LW.IDS)
    length(ids)>=3 || error("consensus fixture needs three participants")
    stores=Dict(actor=>2 for actor in ids)
    states=Dict(actor=>LW.incidental_item_state(actor,seed+index) for (index,actor) in enumerate(ids))
    maps=Dict(actor=>LW.mb_map_state(actor) for actor in ids)
    refs=Dict{String,String}();words=Dict{String,String}()
    for (index,actor) in enumerate(ids)
        world.positions[actor]=((index-1)*.4,0.)
        world.inventory[actor]=1
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        LW.configured_alphabet_setup!(states[actor],true;symbol_mb=true,seed=seed+index)
        LW.food_remember_taste!(maps[actor],1,2,.5,0)
        LW.configured_symbol_mb_sync_food!(states[actor],maps[actor];kind=1)
        refs[actor]=states[actor]["symbol_mb_language"]["kind_refs"][1]
        words[actor]=("Y","M","Q")[mod1(index,3)]
        for episode in 1:3
            LW.symbol_observe!(states[actor]["symbol_mb_language"]["memory"],
                "own-fruit:$actor:$episode",words[actor],Dict(refs[actor]=>1.))
        end
    end
    foods=LW.food_resources((typed_food=true,initial_inventory_kinds=[[1] for actor in ids]),
        world,Any[],Int[],0,stores)
    (w=world,ids=ids,states=states,maps=maps,refs=refs,words=words,foods=foods,
        stores=stores,home=(0.,0.),yaw=Dict(actor=>0. for actor in ids))
end
sc_check_memory(f,actor)=f.states[actor]["symbol_mb_language"]["memory"]
sc_check_resources(f)=(foods=LW.food_snapshot(f.foods),inventory=copy(f.w.inventory),
    stores=copy(f.stores),consumed=f.w.consumed)

function sc_check_classroom(;seed=29,enabled=true)
    f=sc_check_fixture(;seed)
    facilities=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
        color="brown",processing_kinds=[3,5])]
    teacher=LW.configured_processing_teacher_station(
        (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
        facilities,(0.,.5);day_us=SC_CHECK_DAY_US)
    LW.configured_alphabet_teacher_setup!(teacher,seed;symbol_mb=true)
    LW.configured_symbol_consensus_setup!(teacher,f.states,enabled;day_us=SC_CHECK_DAY_US,seed)
    if enabled
        for actor in f.ids
            f.w.positions[actor]=LW.configured_symbol_consensus_target(teacher,actor)
        end
    end
    merge(f,(teacher=teacher,))
end
function sc_check_tick!(f,now;eligible=a->true,illumination=1.,reject=a->false)
    participants=LW.configured_symbol_consensus_prepare!(f.teacher,f.states,f.w,
        now,SC_CHECK_DAY_US;eligible)
    plans=Dict{String,Any}()
    for actor in f.ids
        plan=LW.configured_symbol_consensus_plan!(f.teacher,f.states[actor],f.w,
            actor,f.yaw[actor],Any[],now,SC_CHECK_DAY_US;participating=actor in participants)
        plan===nothing || (plans[actor]=plan)
    end
    frame=LW.configured_symbol_consensus_frame(f.teacher,f.states,f.maps,f.w,
        plans,f.yaw,now;illumination,visual_obstacles=f.w.obstacles)
    receipts=Dict{String,Any}()
    for actor in f.ids
        haskey(plans,actor) || continue
        plan=plans[actor];action=plan["action"]
        if action=="scan"
            f.yaw[actor]=mod(f.yaw[actor]+plan["scan_angle"]+180,360)-180
        elseif action!="rest"
            error("unexpected consensus fixture action $action")
        end
        receipts[actor]=(action=action,status=reject(actor) ? "unavailable" : "performed",
            method=plan["method"])
        LW.configured_symbol_consensus_receipt!(f.states[actor],plan,receipts[actor].status,now)
    end
    outcome=LW.configured_symbol_consensus_finish!(f.teacher,f.states,frame,receipts,now)
    (plans=plans,frame=frame,receipts=receipts,outcome=outcome)
end

@testset "teacher observes replies, announces consensus and rehearses next day" begin
    f=sc_check_classroom();resources=sc_check_resources(f)
    original_teacher_foods=LW.food_snapshot(f.teacher["foods"])
    display=f.teacher["symbol_consensus"]
    display_foods=LW.food_snapshot(display["foods"]);frames=Any[]
    @test isempty(sc_check_tick!(f,0).plans)
    @test isempty(display["confirmed"])
    for second in 0:25
        tick=sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000)
        tick.frame===nothing || push!(frames,tick.frame)
        second==2 && @test isempty(display["confirmed"])
        second==5 && @test isempty(display["announced"])
    end
    @test display["phase"]=="complete"
    @test Set(keys(display["confirmed"]))==Set(f.ids)
    @test display["announced"]==Set(f.ids)
    @test all(frame->!(:ref in keys(frame.event)) && !(:kind in keys(frame.event)),frames)
    @test any(frame->any(reply->reply.gesture=="question",values(frame.replies)),frames)
    @test any(frame->frame.event.stage=="ack",frames)
    for actor in f.ids
        @test LW.configured_alphabet_word(f.states[actor],f.maps[actor],1)==display["word"]
        @test only(LW.symbol_distribution(sc_check_memory(f,actor),f.words[actor])).ref==f.refs[actor]
        @test all(peer->peer==actor || !haskey(sc_check_memory(f,actor)["targets"],f.refs[peer]),f.ids)
        @test get(f.states[actor]["symbol_consensus"]["counters"],"teacher_ack_observed",0)>0
    end
    @test sc_check_resources(f)==resources
    @test LW.food_snapshot(f.teacher["foods"])==original_teacher_foods
    @test LW.food_snapshot(display["foods"])==display_foods
    @test LW.configured_symbol_consensus_audit!(f.teacher)===nothing
    println("configured consensus: initial ",join([f.words[a] for a in f.ids],"/"),
        " -> ",display["word"],"; public confirmations ",length(display["confirmed"]),
        "; observed announcements ",length(display["announced"]))
    proposal=display["proposal"];word=display["word"]
    for second in 0:6;sc_check_tick!(f,2SC_CHECK_DAY_US+second*1_000_000);end
    @test display["round"]==2 && display["proposal"]!=proposal
    @test display["word"]==word && display["phase"]=="complete"
end

@testset "missing participant carries unfinished confirmations, without shared dictionary" begin
    f=sc_check_classroom();absent=last(f.ids);display=f.teacher["symbol_consensus"]
    absent_memory=LW.symbol_snapshot(sc_check_memory(f,absent));proposal=display["proposal"]
    for second in 0:25
        sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000;eligible=a->a!=absent)
    end
    @test !haskey(display["confirmed"],absent)
    @test isempty(display["announced"])
    @test LW.symbol_snapshot(sc_check_memory(f,absent))==absent_memory
    @test all(a->LW.configured_symbol_agreement_word(f.states[a],f.refs[a])===nothing,f.ids)
    confirmed=copy(display["confirmed"]);restored=sc_check_roundtrip(f)
    for second in 0:25
        now=2SC_CHECK_DAY_US+second*1_000_000
        @test sc_check_tick!(f,now)==sc_check_tick!(restored,now)
        if second==0
            @test display["proposal"]==proposal && display["round"]==1
            @test display["confirmed"]==confirmed
        end
    end
    @test display["phase"]=="complete"
    @test LW.configured_symbol_consensus_snapshot(f.teacher)==LW.configured_symbol_consensus_snapshot(restored.teacher)
    for actor in f.ids
        @test LW.configured_alphabet_snapshot(f.states[actor])==LW.configured_alphabet_snapshot(restored.states[actor])
        @test LW.configured_symbol_consensus_actor_snapshot(f.states[actor])==LW.configured_symbol_consensus_actor_snapshot(restored.states[actor])
    end
end

@testset "unheard, unseen, unperformed replies and unheard announcements" begin
    for mode in (:deaf,:occluded,:unperformed)
        f=sc_check_classroom();actor=last(f.ids);display=f.teacher["symbol_consensus"]
        mode==:deaf && (f.w.hearing[actor]=false)
        if mode==:occluded
            midpoint=(f.w.positions[actor].+display["position"])./2
            push!(f.w.obstacles,LW.RDLMigrationProbe.Circle(midpoint[1],midpoint[2],.1))
        end
        for second in 0:25
            sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000;
                reject=a->mode==:unperformed && a==actor)
        end
        @test !haskey(display["confirmed"],actor)
        @test isempty(display["announced"])
        @test all(a->LW.configured_symbol_agreement_word(f.states[a],f.refs[a])===nothing,f.ids)
    end
    f=sc_check_classroom();actor=last(f.ids);display=f.teacher["symbol_consensus"]
    for second in 0:14;sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000);end
    @test length(display["confirmed"])==length(f.ids)
    f.w.hearing[actor]=false
    tick=sc_check_tick!(f,SC_CHECK_DAY_US+15_000_000)
    @test !(actor in display["announced"])
    @test LW.configured_symbol_agreement_word(f.states[actor],f.refs[actor])===nothing
    @test length(display["announced"])==length(f.ids)-1
    before=LW.configured_symbol_consensus_snapshot(f.teacher)
    @test !LW.configured_symbol_consensus_finish!(f.teacher,f.states,tick.frame,tick.receipts,SC_CHECK_DAY_US+15_000_000)
    @test LW.configured_symbol_consensus_snapshot(f.teacher)==before
    f.w.hearing[actor]=true
    for second in 16:26;sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000);end
    @test display["phase"]=="complete"
end

@testset "consensus initially OFF has no meeting or naming side effect" begin
    f=sc_check_classroom(;enabled=false);before=sc_check_bytes(f)
    @test isempty(sc_check_tick!(f,SC_CHECK_DAY_US).plans)
    @test sc_check_bytes(f)==before
    @test !haskey(f.teacher,"symbol_consensus")
    @test all(a->!haskey(f.states[a],"symbol_consensus"),f.ids)
    @test all(a->LW.configured_alphabet_word(f.states[a],f.maps[a],1)==f.words[a],f.ids)
end

@testset "meeting OFF stops teaching while remembered agreement remains usable" begin
    f=sc_check_classroom()
    for second in 0:25;sc_check_tick!(f,SC_CHECK_DAY_US+second*1_000_000);end
    word=f.teacher["symbol_consensus"]["word"]
    before=Dict(actor=>LW.configured_alphabet_snapshot(f.states[actor]) for actor in f.ids)
    LW.configured_symbol_consensus_setup!(f.teacher,f.states,false;day_us=SC_CHECK_DAY_US)
    @test isempty(sc_check_tick!(f,2SC_CHECK_DAY_US).plans)
    @test LW.configured_symbol_consensus_snapshot(f.teacher)===nothing
    for actor in f.ids
        @test LW.configured_alphabet_word(f.states[actor],f.maps[actor],1)==word
        @test LW.configured_alphabet_snapshot(f.states[actor])==before[actor]
    end
end

# Comparable referent evidence and the performed pointing reply are distinct
# inputs. This helper is only a core-contract fixture; runtime tests below use
# actual sensor frames and the normal teacher/participant receipt sequence.
function sc_check_self_confirmation!(f,actor;word="K",proposal="fixture-proposal",now=100)
    memory=sc_check_memory(f,actor);ref=f.refs[actor]
    LW.symbol_observe!(memory,"visible:$proposal:$actor",word,Dict(ref=>1.))
    decision=LW.symbol_begin!(memory,word,"interpret:$proposal:$actor")
    LW.symbol_feedback!(memory,decision.source,Dict(ref=>1.))
    receipt=(id="reply:$proposal:$actor",actor=actor,text=word,gesture="point",
        display="fixture-visible-fruit",status="performed",us=now)
    (decision=decision,receipt=receipt)
end
function sc_check_announced!(f,actor,confirmation_ids;proposal="fixture-proposal",
        word="K",source="fixture-announcement",now=200,heard=true)
    receipt=(id=source,observer=actor,display="fixture-visible-fruit",heard=heard,us=now)
    LW.configured_symbol_agreement_announce!(f.states[actor],"home",proposal,word,
        confirmation_ids;source,now,receipt)
end

@testset "self confirmation and group announcement are separate evidence" begin
    f=sc_check_fixture();proposal="fixture-proposal";confirmations=Dict{String,String}()
    for actor in f.ids
        LW.configured_symbol_agreement_setup!(f.states[actor],true;group="home",members=f.ids)
        prepared=sc_check_self_confirmation!(f,actor)
        prior_name=LW.configured_alphabet_word(f.states[actor],f.maps[actor],1)
        @test LW.configured_symbol_agreement_word(f.states[actor],f.refs[actor])===nothing
        @test LW.configured_symbol_agreement_confirm!(f.states[actor],"home",proposal,
            prepared.decision;now=100,receipt=prepared.receipt)
        confirmations[actor]=prepared.receipt.id
        @test LW.configured_symbol_agreement_word(f.states[actor],f.refs[actor])===nothing
        @test LW.configured_alphabet_word(f.states[actor],f.maps[actor],1)==prior_name
    end
    first_actor=first(f.ids);short_confirmations=copy(confirmations);delete!(short_confirmations,last(f.ids))
    @test !sc_check_announced!(f,first_actor,short_confirmations;source="incomplete")
    @test !sc_check_announced!(f,first_actor,confirmations;source="unheard",heard=false)
    @test LW.configured_symbol_agreement_word(f.states[first_actor],f.refs[first_actor])===nothing
    restored=sc_check_roundtrip(f)
    for actor in f.ids
        @test sc_check_announced!(f,actor,confirmations)
        @test sc_check_announced!(restored,actor,confirmations)
        @test LW.configured_alphabet_word(f.states[actor],f.maps[actor],1)=="K"
        @test LW.configured_alphabet_word(restored.states[actor],restored.maps[actor],1)=="K"
        @test only(LW.symbol_distribution(sc_check_memory(f,actor),f.words[actor])).ref==f.refs[actor]
        @test all(peer->peer==actor || !haskey(sc_check_memory(f,actor)["targets"],f.refs[peer]),f.ids)
        @test LW.configured_alphabet_snapshot(f.states[actor])==LW.configured_alphabet_snapshot(restored.states[actor])
        @test rand(deepcopy(sc_check_memory(f,actor)["rng"]),UInt64,8)==rand(deepcopy(sc_check_memory(restored,actor)["rng"]),UInt64,8)
        channel=restored.states[actor]["symbol_mb_language"]
        @test any(record->record===channel["memory"]["targets"][f.refs[actor]],values(channel["objects"]))
    end
    before=sc_check_bytes(f)
    @test !sc_check_announced!(f,first_actor,confirmations)
    @test sc_check_bytes(f)==before
    meanings=LW.symbol_snapshot(sc_check_memory(f,first_actor))
    @test LW.configured_symbol_agreement_reopen!(f.states[first_actor],f.refs[first_actor];
        source="question-agreement",now=300,reason="new ambiguity")
    @test LW.configured_symbol_agreement_word(f.states[first_actor],f.refs[first_actor])===nothing
    @test !sc_check_announced!(f,first_actor,confirmations;source="late-repeat",now=400)
    @test LW.symbol_snapshot(sc_check_memory(f,first_actor))==meanings
    second_actor=f.ids[2]
    LW.configured_symbol_agreement_setup!(f.states[second_actor],false)
    @test LW.configured_symbol_agreement_word(f.states[second_actor],f.refs[second_actor])===nothing
    @test LW.configured_alphabet_word(f.states[second_actor],f.maps[second_actor],1)==LW.symbol_name!(sc_check_memory(f,second_actor),f.refs[second_actor])
end

@testset "echo, refusal, absence and mistaken reference do not certify consensus" begin
    for mode in (:unknown,:no_observation,:wrong_reference,:ambiguous,:refused)
        f=sc_check_fixture();actor=first(f.ids);memory=sc_check_memory(f,actor)
        LW.configured_symbol_agreement_setup!(f.states[actor],true;members=f.ids)
        wrong_ref,_=LW.configured_symbol_mb_object!(f.states[actor],"local-dark-stone")
        interpreted_ref=mode==:wrong_reference ? wrong_ref : f.refs[actor]
        decision=nothing
        if mode!=:unknown
            LW.symbol_observe!(memory,"first-K","K",Dict(interpreted_ref=>1.))
            decision=LW.symbol_begin!(memory,"K","confirm-K")
            evidence=mode==:no_observation ? nothing : mode==:ambiguous ?
                Dict(f.refs[actor]=>.5,wrong_ref=>.5) : Dict(f.refs[actor]=>1.)
            LW.symbol_feedback!(memory,"confirm-K",evidence)
        end
        receipt=(id="public-reply",actor=actor,text="K",gesture="point",
            display="fixture-visible-fruit",status=mode==:refused ? "declined" : "performed",us=100)
        before=LW.configured_symbol_agreement_snapshot(f.states[actor])
        @test !LW.configured_symbol_agreement_confirm!(f.states[actor],"home","fixture-proposal",decision;
            now=100,receipt)
        @test LW.configured_symbol_agreement_snapshot(f.states[actor])==before
        @test !sc_check_announced!(f,actor,Dict(peer=>"public-reply" for peer in f.ids))
        @test LW.configured_symbol_agreement_word(f.states[actor],f.refs[actor])===nothing
    end
end
