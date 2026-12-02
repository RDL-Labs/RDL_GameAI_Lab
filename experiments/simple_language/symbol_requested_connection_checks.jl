using Test, Random, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
for (entry,file) in ((:configured_symbol_repair_setup!,"symbol_repair_local.jl"),
        (:configured_symbol_requested_meeting_setup!,"symbol_requested_meeting.jl"))
    isdefined(LW,entry) || Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths",file))
end

isdefined(LW,:configured_symbol_requested_runtime_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_requested_runtime.jl"))
const SRC_DAY_US=17_280_000_000
src_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
src_restore(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
src_memory(state)=state["symbol_mb_language"]["memory"]

# 暫定固定fixture: all normal human IDs are awake near the teacher and each holds
# one actual tasted fruit. Tick opportunities and eligibility are test inputs;
# physical rest/scan/retrieve receipts are separate from captured observations.
function src_runtime_fixture(seed)
    world=LW.world(true);empty!(world.obstacles)
    states=Dict{String,Any}();maps=Dict{String,Any}();words=Dict{String,String}()
    stores=Dict(actor=>0 for actor in LW.IDS)
    teacher=LW.D("actor"=>"name_teacher","position"=>(0.,0.))
    LW.configured_alphabet_setup!(teacher,true;symbol_mb=true,seed=seed+100)
    for (index,actor) in enumerate(LW.IDS)
        world.inventory[actor]=1;world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        state=LW.incidental_item_state(actor,seed+index);map=LW.mb_map_state(actor)
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=seed+index)
        LW.food_remember_taste!(map,Int(LW.RDLBody.FRUIT_FOOD),2,.5,0)
        words[actor]=LW.configured_alphabet_word(state,map,Int(LW.RDLBody.FRUIT_FOOD))
        states[actor]=state;maps[actor]=map
        world.positions[actor]=LW.configured_symbol_requested_runtime_target(teacher,actor)
    end
    foods=LW.food_resources((typed_food=true,initial_inventory_kinds=[[Int(LW.RDLBody.FRUIT_FOOD)] for actor in LW.IDS]),
        world,Any[],Int[],0,stores)
    LW.configured_symbol_requested_runtime_setup!(teacher,states,true;seed)
    (world=world,states=states,maps=maps,teacher=teacher,foods=foods,stores=stores,
        yaw=Dict(actor=>0. for actor in LW.IDS),words=words)
end
src_resources(f)=(foods=LW.food_snapshot(f.foods),inventory=copy(f.world.inventory),stores=copy(f.stores),consumed=f.world.consumed)
function src_runtime_tick!(f,now;eligible=a->true,reject=a->false,damage_ack=nothing)
    f.world.seconds=now/1e6
    participants=LW.configured_symbol_requested_runtime_prepare!(f.teacher,f.states,f.maps,f.world,f.foods,
        now,SRC_DAY_US;eligible)
    plans=Dict{String,Any}()
    for actor in LW.IDS
        plan=LW.configured_symbol_requested_runtime_plan!(f.teacher,f.states[actor],f.world,f.foods,
            actor,f.yaw[actor],Any[],now,SRC_DAY_US;participating=actor in participants)
        plan===nothing || (plans[actor]=plan)
    end
    frame=LW.configured_symbol_requested_runtime_frame(f.teacher,f.states,f.world,f.foods,plans,f.yaw,now;illumination=1.)
    receipts=Dict{String,Any}()
    for actor in LW.IDS
        haskey(plans,actor) || continue
        plan=plans[actor];action=plan["action"];status=reject(actor) ? "cancelled" : "performed"
        if status=="performed"
            if action=="scan"
                f.yaw[actor]=LW.wrap_angle(f.yaw[actor]+plan["scan_angle"])
            elseif action=="retrieve"
                LW.food_retrieve!(f.foods,actor,false,nothing,LW.body_energy(f.world.bodies[actor]);kind=plan["food_kind"])
                f.stores[actor]-=1;f.world.inventory[actor]+=1
            elseif action!="rest"
                error("unexpected local runtime action $action")
            end
        end
        receipts[actor]=(action=action,status=status,method=plan["method"])
        LW.configured_symbol_requested_runtime_receipt!(f.states[actor],plan,status,now)
    end
    if damage_ack!==nothing && frame!==nothing && frame.stage=="reply"
        actor,failure=damage_ack
        if haskey(frame.observations,actor) && haskey(frame.events,actor) && frame.events[actor]["gesture"]=="point"
            # Fault injection at the teacher sensory boundary, AFTER the
            # participant's normal rest execution receipt. A physical reply is
            # still performed, but the teacher cannot confirm what it missed.
            damaged=failure==:heard ? (heard=false,) : (visible=false,)
            frame.observations[actor]=merge(frame.observations[actor],damaged)
        end
    end
    LW.configured_symbol_requested_runtime_finish!(f.teacher,f.states,frame,receipts,now)
    (participants=participants,plans=plans,frame=frame,receipts=receipts)
end
function src_until_complete!(f,start_us;reject_announcement=nothing)
    for step in 0:80
        now=start_us+step*1_000_000
        reject=a->reject_announcement==a && f.teacher["symbol_requested_runtime"]["stage"]=="announce"
        src_runtime_tick!(f,now;reject)
        control=f.teacher["symbol_requested_runtime"]
        if get(control["counters"],"completed",0)>0
            return now
        end
    end
    nothing
end

@testset "normal requested controller shows, requests, agrees and preserves restart" begin
    unopened=src_runtime_fixture(7);before=Dict(a=>LW.symbol_snapshot(src_memory(unopened.states[a])) for a in LW.IDS)
    src_runtime_tick!(unopened,SRC_DAY_US;eligible=a->false)
    @test unopened.teacher["symbol_requested_runtime"]["stage"]=="idle"
    @test all(a->LW.symbol_snapshot(src_memory(unopened.states[a]))==before[a],LW.IDS)
    # Fixed independent episode seeds. No choice is repeated until it changes:
    # each runtime attempts its own current evidence at its normal opportunity.
    selected=nothing
    for seed in 1:8
        f=src_runtime_fixture(seed)
        for step in 0:25
            now=SRC_DAY_US+step*1_000_000
            src_runtime_tick!(f,now)
            if f.teacher["symbol_requested_runtime"]["stage"]=="present"
                selected=(fixture=f,now=now,seed=seed)
                break
            end
        end
        selected===nothing || break
    end
    @test selected!==nothing
    selected===nothing && error("fixed fixture seeds produced no request")
    f=selected.fixture;control=f.teacher["symbol_requested_runtime"];meeting=control["meeting"]
    members=copy(meeting["members"]);requester=control["requester"]
    @test length(members)==length(LW.IDS)
    @test all(a->haskey(src_memory(f.states[a])["words"],f.words[a]),LW.IDS)
    @test any(a->get(f.states[a]["symbol_requested_runtime"]["counters"],"self_named_show",0)>0,LW.IDS)
    @test any(a->get(f.states[a]["symbol_requested_runtime"]["counters"],"show_observed",0)>0,LW.IDS)
    @test all(a->isempty(f.states[a]["symbol_requested_runtime"]["groups"]),members)
    resources_before=src_resources(f)
    restored=src_restore(f);unheard=src_restore(f);sleeping=src_restore(f)
    for failure in (:heard,:visible)
        missed_ack=src_restore(f);missed_control=missed_ack.teacher["symbol_requested_runtime"]
        target=nothing;fault_us=nothing
        for step in 1:80
            if missed_control["stage"]=="reply"
                for actor in members
                    point_plan=missed_ack.states[actor]["symbol_requested_runtime"]["reply_plan"]
                    if point_plan!==nothing && point_plan["gesture"]=="point"
                        target=actor;fault_us=selected.now+step*1_000_000;break
                    end
                end
            end
            target===nothing || break
            src_runtime_tick!(missed_ack,selected.now+step*1_000_000)
        end
        @test target!==nothing
        target===nothing && error("ACK fault fixture did not reach a point reply")
        request_source=missed_ack.states[requester]["symbol_requested_runtime"]["selection"]["id"]
        proposal=missed_control["meeting"]["proposal"]
        semantic_H=Dict(actor=>Dict(word=>Dict(row.ref=>row.H for row in LW.symbol_distribution(src_memory(missed_ack.states[actor]),word))
            for word in keys(src_memory(missed_ack.states[actor])["words"])) for actor in members)
        repair_H=Dict(key=>method.H for (key,method) in missed_ack.states[requester]["symbol_repair"]["loop"].methods)
        tick=src_runtime_tick!(missed_ack,fault_us;damage_ack=(target,failure))
        @test tick.receipts[target].status=="performed" && tick.receipts[target].method=="symbol_requested:reply"
        @test missed_ack.states[target]["symbol_requested_meeting"]["participations"][proposal]["confirmed"]!==nothing
        @test missed_control["stage"]=="idle" && missed_control["requester"]===nothing && missed_control["meeting"]===nothing
        @test missed_ack.teacher["symbol_requested_meeting"]["active"]===nothing
        @test last(missed_control["records"])["reason"]=="reply_unobserved"
        choice=missed_ack.states[requester]["symbol_repair"]["choices"][request_source]
        @test choice["finished"] && choice["outcome"]===nothing
        @test missed_ack.states[requester]["symbol_repair"]["loop"].trial===nothing
        @test Dict(key=>method.H for (key,method) in missed_ack.states[requester]["symbol_repair"]["loop"].methods)==repair_H
        @test Dict(actor=>Dict(word=>Dict(row.ref=>row.H for row in LW.symbol_distribution(src_memory(missed_ack.states[actor]),word))
            for word in keys(src_memory(missed_ack.states[actor])["words"])) for actor in members)==semantic_H
        @test all(a->isempty(missed_ack.states[a]["symbol_requested_runtime"]["groups"]),members)
        @test src_resources(missed_ack)==resources_before
    end
    # Sleep/unavailability may interrupt attendance; it is never private consent.
    src_runtime_tick!(sleeping,selected.now+1_000_000;eligible=a->a!=requester)
    @test get(sleeping.teacher["symbol_requested_runtime"]["counters"],"interrupted",0)==1
    @test all(a->isempty(sleeping.states[a]["symbol_requested_runtime"]["groups"]),members)
    completed_us=src_until_complete!(f,selected.now+1_000_000)
    restored_us=src_until_complete!(restored,selected.now+1_000_000)
    @test completed_us!==nothing && completed_us==restored_us
    @test src_resources(f)==resources_before==src_resources(restored)
    @test LW.configured_symbol_requested_runtime_snapshot(f.teacher)==LW.configured_symbol_requested_runtime_snapshot(restored.teacher)
    agreed_words=String[]
    for actor in members
        state=f.states[actor];resumed=restored.states[actor]
        @test LW.symbol_snapshot(src_memory(state))==LW.symbol_snapshot(src_memory(resumed))
        @test LW.configured_symbol_requested_runtime_actor_snapshot(state)==LW.configured_symbol_requested_runtime_actor_snapshot(resumed)
        @test rand(deepcopy(state["symbol_repair"]["loop"].rng),UInt64,4)==rand(deepcopy(resumed["symbol_repair"]["loop"].rng),UInt64,4)
        ref=state["symbol_mb_language"]["kind_refs"][Int(LW.RDLBody.FRUIT_FOOD)]
        word=LW.configured_symbol_requested_runtime_word(state,ref)
        @test word!==nothing
        push!(agreed_words,word)
        @test LW.configured_alphabet_word(state,f.maps[actor],Int(LW.RDLBody.FRUIT_FOOD))==word
        @test LW.configured_symbol_requested_runtime_word(state,ref;group="elsewhere")===nothing
        @test haskey(src_memory(state)["words"],f.words[actor])
        @test src_memory(resumed)["targets"][ref]===resumed["symbol_mb_language"]["objects"][LW.RDLBody.FOOD_APPEARANCE[LW.RDLBody.FRUIT_FOOD]]
    end
    @test length(unique(agreed_words))==1
    @test f.states[requester]["symbol_repair"]["loop"].trial===nothing
    @test src_until_complete!(unheard,selected.now+1_000_000;reject_announcement=requester)!==nothing
    rejected_state=unheard.states[requester]
    rejected_ref=rejected_state["symbol_mb_language"]["kind_refs"][Int(LW.RDLBody.FRUIT_FOOD)]
    @test LW.configured_symbol_requested_runtime_word(rejected_state,rejected_ref)===nothing
    @test isempty(rejected_state["symbol_requested_runtime"]["groups"])
    @test rejected_state["symbol_repair"]["loop"].trial===nothing
    @test src_resources(unheard)==resources_before
    # Remembered agreement remains owner-local and is valid only while the
    # lower agreement relation is live. It is not a permanent global lookup.
    actor=first(members);state=f.states[actor]
    ref=state["symbol_mb_language"]["kind_refs"][Int(LW.RDLBody.FRUIT_FOOD)]
    group=state["symbol_requested_runtime"]["groups"][ref]
    @test LW.configured_symbol_agreement_reopen!(state,ref;group,source="observed-contradiction",now=completed_us+1,reason="new evidence")
    @test LW.configured_symbol_requested_runtime_word(state,ref)===nothing
    println("symbol_requested_connection_summary=",(seed=selected.seed,members=members,
        private_names=f.words,agreed_word=only(unique(agreed_words)),completed_us=completed_us,
        resume_equal=true,resources_equal=true,unperformed_does_not_adopt=true))
end

function src_owner(actor,seed;repair=false)
    state=LW.incidental_item_state(actor,seed);map=LW.mb_map_state(actor)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    for kind in (Int(LW.RDLBody.FRUIT_FOOD),Int(LW.RDLBody.RAW_ACORN))
        LW.food_remember_taste!(map,kind,2,.5,0)
    end
    LW.configured_symbol_mb_sync_food!(state,map)
    refs=state["symbol_mb_language"]["kind_refs"]
    # The fixture recalls two actual own taste/object MBs under the same word.
    # It supplies uncertainty, not another actor's correct food identifier.
    LW.symbol_observe!(src_memory(state),"own-ambiguous-name","brin",
        Dict(refs[Int(LW.RDLBody.FRUIT_FOOD)]=>.5,refs[Int(LW.RDLBody.RAW_ACORN)]=>.5))
    LW.configured_symbol_repair_setup!(state,repair;seed)
    (state=state,map=map,refs=refs)
end

@testset "normal packet decode uses one interpretation with repair ON or OFF" begin
    for seed in 1:16
        base=src_owner("packet-owner",seed)
        enabled=deepcopy(base)
        LW.configured_symbol_repair_setup!(enabled.state,true;seed)
        kwargs=(use_source="heard-call:one",use_us=1_000_000,use_peer="public-speaker")
        old_kind=LW.configured_alphabet_kind(base.state,base.map,"brin";kwargs...)
        new_kind=LW.configured_alphabet_kind(enabled.state,enabled.map,"brin";kwargs...)
        @test old_kind==new_kind
        old_memory=src_memory(base.state);new_memory=src_memory(enabled.state)
        @test LW.symbol_distribution(old_memory,"brin")==LW.symbol_distribution(new_memory,"brin")
        @test rand(deepcopy(old_memory["words"]["brin"]["loop"].rng),UInt64,4)==
            rand(deepcopy(new_memory["words"]["brin"]["loop"].rng),UInt64,4)
        @test length(old_memory["completed"])==length(new_memory["completed"])==1
        @test old_memory["pending"]===new_memory["pending"]===nothing
        @test base.state["symbol_mb_language"]["interpretations"]==enabled.state["symbol_mb_language"]["interpretations"]==1
        @test isempty(enabled.state["symbol_repair"]["issues"])
        @test all(row->row.H==0.,LW.symbol_distribution(new_memory,"brin"))
        after=src_bytes(enabled.state)
        @test LW.configured_alphabet_kind(enabled.state,enabled.map,"brin";kwargs...)==new_kind
        @test src_bytes(enabled.state)==after
        # A cache is optional; stable public source prevents resampling across
        # repeated decode invocations even with a new empty packet cache.
        @test LW.configured_alphabet_kind(enabled.state,enabled.map,"brin";
            cache=Dict{String,Any}(),kwargs...)==new_kind
        @test src_bytes(enabled.state)==after
        restored=src_restore(enabled)
        @test LW.configured_alphabet_kind(restored.state,restored.map,"brin";kwargs...)==new_kind
        @test LW.symbol_snapshot(src_memory(restored.state))==LW.symbol_snapshot(new_memory)
    end
end

@testset "unknown ordinary request stays unknown without an observed exhibit" begin
    owner=src_owner("packet-owner",41;repair=true);other=deepcopy(owner)
    packet=LW.D("role"=>"buy","word"=>"fesh","offered"=>Any[],"processing"=>Any[])
    event=LW.D("id"=>"unknown-normal-call","caller"=>"public-speaker","created_us"=>0,
        "expires_us"=>10_000_000,"addressee"=>nothing,"direction"=>"buy",
        "kind"=>Int(LW.RDLBody.FRUIT_FOOD),"offered"=>Dict(1=>99),"alphabet_packet"=>packet)
    poisoned=deepcopy(event);poisoned["kind"]=65000;poisoned["offered"]=Dict(65000=>999)
    @test LW.configured_alphabet_decode_call(owner.state,owner.map,event,1_000_000)===nothing
    @test LW.configured_alphabet_decode_call(other.state,other.map,poisoned,1_000_000)===nothing
    @test LW.symbol_snapshot(src_memory(owner.state))==LW.symbol_snapshot(src_memory(other.state))
    issue=only(values(owner.state["symbol_repair"]["issues"]))
    @test issue["reason"]=="unknown_word" && issue["status"]=="open"
    @test issue["peer"]=="public-speaker" && issue["word"]=="fesh"
    @test !haskey(src_memory(owner.state)["words"],"fesh")
    @test !haskey(issue,"appearance") && !haskey(issue,"display")
    @test isempty(owner.state["symbol_repair"]["requests"])
    @test src_memory(owner.state)["pending"]===nothing
    @test all(row->row.H==0.,LW.symbol_distribution(src_memory(owner.state),"brin"))
    repair_before=src_bytes(owner.state["symbol_repair"])
    @test LW.configured_alphabet_decode_call(owner.state,owner.map,event,1_000_000)===nothing
    @test src_bytes(owner.state["symbol_repair"])==repair_before
    # No stock/offer acceptance is passed as semantic evidence. A known word
    # refused on economic grounds remains a successfully decoded unknown-outcome
    # trial, not a fabricated failed-reference trial.
    known=deepcopy(event);known["id"]="known-refused-call";known["alphabet_packet"]["word"]="brin"
    interpreted=LW.configured_alphabet_decode_call(owner.state,owner.map,known,2_000_000)
    @test interpreted!==nothing
    @test all(row->row.H==0.,LW.symbol_distribution(src_memory(owner.state),"brin"))
    @test length(owner.state["symbol_repair"]["issues"])==1
    @test all(entry->entry["comparison"].comparable===false,
        values(owner.state["symbol_repair"]["utterances"]))
end
