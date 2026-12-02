using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Explicit initial fixture experiences: each participant has tasted fruit, owns
# real fruit and has named its own remembered object Y/M/Q. These names are not
# installed in the other participants' memories. Meeting attendance is a
# configured opportunity, not evidence of consent, friendship or shared meaning.
const SM_CHECK_DAY_US=17_280_000_000
sm_check_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
sm_check_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
function sm_check_fixture(;seed=17,held=true)
    world=LW.world(true);ids=collect(LW.IDS)
    length(ids)>=3 || error("symbol meeting fixture needs three actors")
    stores=Dict(actor=>2 for actor in ids)
    for (index,actor) in enumerate(ids)
        world.positions[actor]=((index-1)*.4,0.)
        world.inventory[actor]=held ? 1 : 0
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    spec=(typed_food=true,initial_inventory_kinds=[held ? [1] : Int[] for actor in ids])
    foods=LW.food_resources(spec,world,Any[],Int[],0,stores)
    states=Dict(actor=>LW.incidental_item_state(actor,seed+index) for (index,actor) in enumerate(ids))
    maps=Dict(actor=>LW.mb_map_state(actor) for actor in ids)
    refs=Dict{String,String}();words=Dict{String,String}()
    for (index,actor) in enumerate(ids)
        LW.configured_alphabet_setup!(states[actor],true;symbol_mb=true,seed=seed+index)
        LW.food_remember_taste!(maps[actor],1,2,.5,0)
        LW.configured_symbol_mb_sync_food!(states[actor],maps[actor];kind=1)
        refs[actor]=states[actor]["symbol_mb_language"]["kind_refs"][1]
        words[actor]=("Y","M","Q")[mod1(index,3)]
        # Three prior own-reference episodes keep the original forms available
        # through the first round; later convergence is left to normal scoring.
        for episode in 1:3
            LW.symbol_observe!(states[actor]["symbol_mb_language"]["memory"],
                "own-name:$actor:$episode",words[actor],Dict(refs[actor]=>1.))
        end
    end
    (w=world,ids=ids,foods=foods,stores=stores,states=states,maps=maps,
        refs=refs,words=words,home=(0.,0.),yaw=Dict(actor=>0. for actor in ids))
end
sm_check_memory(f,actor)=f.states[actor]["symbol_mb_language"]["memory"]
sm_check_snapshots(f)=Dict(actor=>LW.symbol_snapshot(sm_check_memory(f,actor)) for actor in f.ids)
sm_check_resources(f)=(foods=LW.food_snapshot(f.foods),inventory=copy(f.w.inventory),
    stores=copy(f.stores),consumed=f.w.consumed)

function sm_check_enable!(f)
    for actor in f.ids
        LW.configured_symbol_meeting_setup!(f.states[actor],true)
        f.w.positions[actor]=LW.configured_symbol_meeting_target(f.home,actor)
    end
    f
end
function sm_check_plans(f,now;eligible=a->true)
    participants=LW.configured_symbol_meeting_prepare!(f.states,f.maps,f.w,f.foods,
        f.home,now,SM_CHECK_DAY_US;eligible)
    plans=Dict{String,Any}()
    for actor in f.ids
        plan=LW.configured_symbol_meeting_plan!(f.states[actor],f.maps[actor],f.w,
            f.foods,f.home,actor,f.yaw[actor],Any[],now,SM_CHECK_DAY_US;
            participating=actor in participants)
        plan===nothing || (plans[actor]=plan)
    end
    plans
end
# The sensor frame is captured BEFORE scan changes yaw, as in normal LW.
# These tests use the normal resource operations and receipt contract. They do
# not run the full daily planner/body loop; the separate multi-day run does.
function sm_check_tick!(f,now;eligible=a->true,illumination=1.)
    plans=sm_check_plans(f,now;eligible)
    frame=LW.configured_symbol_meeting_frame(f.states,f.maps,f.w,f.foods,plans,
        f.yaw,now;illumination)
    receipts=Dict{String,Any}()
    for actor in f.ids
        haskey(plans,actor) || continue
        plan=plans[actor];action=plan["action"];status="performed"
        if action=="scan"
            f.yaw[actor]=mod(f.yaw[actor]+plan["scan_angle"]+180,360)-180
        elseif action=="retrieve"
            if f.stores[actor]>0
                LW.food_retrieve!(f.foods,actor,false,nothing,LW.body_energy(f.w.bodies[actor]);kind=plan["food_kind"])
                f.stores[actor]-=1;f.w.inventory[actor]+=1
            else
                status="unavailable"
            end
        elseif action=="deposit"
            LW.food_deposit!(f.foods,actor,false)
            f.stores[actor]+=f.w.inventory[actor];f.w.inventory[actor]=0
        elseif action!="rest"
            error("unexpected fixture action $action")
        end
        receipts[actor]=(action=action,status=status,method=plan["method"])
        LW.configured_symbol_meeting_receipt!(f.states[actor],plan,status,now)
    end
    learned=LW.configured_symbol_meeting_finish!(f.states,frame,receipts,now)
    (plans=plans,frame=frame,receipts=receipts,learned=learned)
end
function sm_check_explicit_frame(f,now;illumination=1.)
    speaker=first(f.ids)
    plans=Dict(actor=>LW.D("action"=>"rest","method"=>"symbol_meeting:listen",
        "symbol_speaker"=>speaker) for actor in f.ids)
    plans[speaker]=LW.D("action"=>"rest","method"=>"symbol_meeting:show",
        "symbol_day"=>2,"symbol_slot"=>0,"symbol_food_index"=>1)
    for actor in f.ids[2:end]
        delta=f.w.positions[speaker].-f.w.positions[actor]
        f.yaw[actor]=LW.wrap_angle(atand(delta[1],delta[2]))
    end
    frame=LW.configured_symbol_meeting_frame(f.states,f.maps,f.w,f.foods,plans,
        f.yaw,now;illumination)
    receipts=Dict(actor=>(action="rest",status="performed",method=plans[actor]["method"]) for actor in f.ids)
    (plans=plans,frame=frame,receipts=receipts)
end
sm_check_counter(f,actor,key)=get(f.states[actor]["symbol_meeting"]["counters"],key,0)

@testset "meeting OFF and first-day training isolation" begin
    f=sm_check_fixture();before=sm_check_bytes(f)
    for actor in f.ids
        LW.configured_symbol_meeting_setup!(f.states[actor],false)
        @test !haskey(f.states[actor],"symbol_meeting")
        @test LW.configured_symbol_meeting_snapshot(f.states[actor])===nothing
    end
    @test isempty(sm_check_plans(f,SM_CHECK_DAY_US))
    @test sm_check_bytes(f)==before
    sm_check_enable!(f);language=sm_check_snapshots(f)
    @test isempty(sm_check_plans(f,0))
    @test sm_check_snapshots(f)==language
    @test isempty(sm_check_plans(f,SM_CHECK_DAY_US;eligible=a->false))
    @test all(a->sm_check_counter(f,a,"joined")==0,f.ids)
end

@testset "completed action awaiting evaluation does not block attendance" begin
    actor=first(LW.IDS);pending=Dict{String,Any}()
    @test !LW.configured_symbol_meeting_pending_busy(pending,actor)
    for status in ("unexecuted","performed","picked_up","not_found","unavailable")
        trial=(status=status,source="prior-op",family="food")
        pending[actor]=trial;before=sm_check_bytes(pending)
        @test LW.configured_symbol_meeting_pending_busy(pending,actor)==(status=="unexecuted")
        @test sm_check_bytes(pending)==before
    end
    pending[actor]=(source="prior-op",family="food")
    @test LW.configured_symbol_meeting_pending_busy(pending,actor)
    f=sm_check_enable!(sm_check_fixture());language=sm_check_snapshots(f)
    pending[actor]=(status="performed",source="prior-op",family="food")
    participants=LW.configured_symbol_meeting_prepare!(f.states,f.maps,f.w,f.foods,
        f.home,SM_CHECK_DAY_US,SM_CHECK_DAY_US;
        eligible=a->!LW.configured_symbol_meeting_pending_busy(pending,a))
    @test actor in participants
    @test pending[actor].source=="prior-op" # Normal LW still resolves this later.
    @test sm_check_snapshots(f)==language   # Preparing attendance is not learning.
    pending[actor]=(status="unexecuted",source="next-op",family="food")
    participants=LW.configured_symbol_meeting_prepare!(f.states,f.maps,f.w,f.foods,
        f.home,SM_CHECK_DAY_US+1_000_000,SM_CHECK_DAY_US;
        eligible=a->!LW.configured_symbol_meeting_pending_busy(pending,a))
    @test !(actor in participants)
    @test all(a->a==actor || a in participants,f.ids)
end

@testset "daily real presentation learns owner-local aliases" begin
    f=sm_check_enable!(sm_check_fixture());before=sm_check_resources(f)
    own_maps=deepcopy(f.maps);frames=Any[];scans=0
    for second in 0:111
        tick=sm_check_tick!(f,SM_CHECK_DAY_US+second*1_000_000)
        scans+=count(p->p["action"]=="scan",values(tick.plans))
        tick.frame===nothing || push!(frames,tick.frame)
        if second<20
            @test tick.frame===nothing
            @test all(a->length(sm_check_memory(f,a)["words"])==1,f.ids)
        end
    end
    @test scans>0
    @test length(frames)>length(f.ids)
    @test length(unique(frame.event.id for frame in frames))==length(frames)
    @test Set(frame.event.text for frame in frames[1:length(f.ids)])==Set(values(f.words))
    for frame in frames
        @test Set(keys(frame.event))==Set((:id,:speaker,:text,:us))
        @test all(v->Set(keys(v))==Set((:heard,:appearance)),values(frame.observations))
    end
    for actor in f.ids
        memory=sm_check_memory(f,actor)
        @test sm_check_counter(f,actor,"joined")==1
        @test sm_check_counter(f,actor,"learned")>0
        for word in unique(values(f.words))
            rows=LW.symbol_distribution(memory,word)
            @test length(rows)==1
            @test only(rows).ref==f.refs[actor]
        end
        @test Set(keys(memory["targets"]))==Set((f.refs[actor],))
        @test all(other->other==actor || !haskey(memory["targets"],f.refs[other]),f.ids)
    end
    @test f.maps==own_maps # Participation is not a social/taste/reward update.
    @test sm_check_resources(f)==before
    for second in 112:120;sm_check_tick!(f,SM_CHECK_DAY_US+second*1_000_000);end
    @test all(a->!f.states[a]["symbol_meeting"]["participating"],f.ids)
    @test all(a->sm_check_counter(f,a,"released")==1,f.ids)
    sm_check_tick!(f,2SM_CHECK_DAY_US)
    @test all(a->sm_check_counter(f,a,"joined")==2,f.ids)
    @test all(a->f.states[a]["symbol_meeting"]["day"]==3,f.ids)
end

@testset "one utterance, one observation and retry after an unperformed action" begin
    f=sm_check_enable!(sm_check_fixture());now=SM_CHECK_DAY_US+21_000_000
    item=sm_check_explicit_frame(f,now);speaker=first(f.ids)
    @test item.frame!==nothing
    failed=copy(item.receipts);failed[speaker]=(action="rest",status="unavailable",method="symbol_meeting:show")
    before=sm_check_snapshots(f)
    @test !LW.configured_symbol_meeting_finish!(f.states,item.frame,failed,now)
    @test sm_check_snapshots(f)==before
    @test LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
    after=sm_check_bytes(f)
    @test !LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
    @test sm_check_bytes(f)==after
    @test LW.configured_symbol_meeting_frame(f.states,f.maps,f.w,f.foods,
        item.plans,f.yaw,now;illumination=1.)===nothing
    restored=sm_check_roundtrip(f)
    @test !LW.configured_symbol_meeting_finish!(restored.states,item.frame,item.receipts,now)
    @test sm_check_snapshots(restored)==sm_check_snapshots(f)
    @test_throws ErrorException LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now+1)
end

@testset "attention turns before evidence, with arrival roundoff margin" begin
    f=sm_check_enable!(sm_check_fixture());speaker=f.ids[1];listener=f.ids[2]
    delta=f.w.positions[speaker].-f.w.positions[listener]
    f.yaw[listener]=LW.wrap_angle(atand(delta[1],delta[2])+180.)
    first=sm_check_tick!(f,SM_CHECK_DAY_US+20_000_000)
    @test first.plans[speaker]["method"]=="symbol_meeting:prepare"
    @test first.plans[listener]["action"]=="scan"
    @test first.frame===nothing
    @test isempty(LW.symbol_distribution(sm_check_memory(f,listener),f.words[speaker]))
    second=sm_check_tick!(f,SM_CHECK_DAY_US+21_000_000)
    @test second.frame===nothing
    third=sm_check_tick!(f,SM_CHECK_DAY_US+22_000_000)
    @test third.frame.observations[listener].appearance!==nothing
    @test third.learned
    @test only(LW.symbol_distribution(sm_check_memory(f,listener),f.words[speaker])).ref==f.refs[listener]
    # A rounded arrival boundary must not demand an impossible zero-span walk.
    target=LW.configured_symbol_meeting_target(f.home,speaker)
    f.w.positions[speaker]=(target[1]+nextfloat(LW.SYMBOL_MEETING_RULES.arrival_tolerance),target[2])
    plan=LW.configured_symbol_meeting_plan!(f.states[speaker],f.maps[speaker],f.w,
        f.foods,f.home,speaker,f.yaw[speaker],Any[],SM_CHECK_DAY_US,SM_CHECK_DAY_US;
        participating=true)
    @test plan!==nothing && plan["action"]=="rest"
end

@testset "a contrary visible referent updates only its interpreted relation" begin
    f=sm_check_enable!(sm_check_fixture());listener=f.ids[2];speaker=f.ids[1]
    memory=sm_check_memory(f,listener)
    wrong_ref,wrong_payload=LW.configured_symbol_mb_object!(f.states[listener],"local-dark-stone")
    for sample in 1:3
        LW.symbol_observe!(memory,"prior-stone:$sample",f.words[speaker],Dict(wrong_ref=>1.))
    end
    wrong_before=only(LW.symbol_distribution(memory,f.words[speaker]))
    other_before=LW.symbol_distribution(memory,f.words[listener])
    wrong_payload_before=deepcopy(wrong_payload)
    now=SM_CHECK_DAY_US+22_000_000;item=sm_check_explicit_frame(f,now)
    @test LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
    rows=LW.symbol_distribution(memory,f.words[speaker])
    wrong_after=only(filter(row->row.ref==wrong_ref,rows))
    own_after=only(filter(row->row.ref==f.refs[listener],rows))
    @test wrong_after.H>wrong_before.H
    @test wrong_after.probability<wrong_before.probability
    @test own_after.H==0
    @test LW.symbol_distribution(memory,f.words[listener])==other_before
    @test wrong_payload==wrong_payload_before
    @test !haskey(memory["targets"],f.refs[speaker])
    @test memory["pending"]===nothing
    println("meeting correction: selected H ",wrong_before.H," -> ",wrong_after.H,
        "; probability ",wrong_before.probability," -> ",wrong_after.probability)
end

@testset "hearing, sight, privacy and actual material boundary" begin
    for mode in (:deaf,:far,:occluded,:dark,:unperformed)
        f=sm_check_enable!(sm_check_fixture());listener=f.ids[2];speaker=f.ids[1]
        now=SM_CHECK_DAY_US+21_000_000
        mode==:deaf && (f.w.hearing[listener]=false)
        mode==:far && (f.w.positions[listener]=(40.,0.))
        if mode==:occluded
            midpoint=(f.w.positions[listener].+f.w.positions[speaker])./2
            push!(f.w.obstacles,LW.RDLMigrationProbe.Circle(midpoint[1],midpoint[2],.18))
        end
        item=sm_check_explicit_frame(f,now;illumination=mode==:dark ? 0. : 1.)
        mode==:unperformed && (item.receipts[listener]=(action="rest",status="unavailable",method="symbol_meeting:listen"))
        before=LW.symbol_snapshot(sm_check_memory(f,listener))
        @test LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
        @test LW.symbol_snapshot(sm_check_memory(f,listener))==before
        @test isempty(LW.symbol_distribution(sm_check_memory(f,listener),f.words[speaker]))
    end
    f=sm_check_enable!(sm_check_fixture(;held=false));now=SM_CHECK_DAY_US+21_000_000
    before=sm_check_snapshots(f)
    item=sm_check_explicit_frame(f,now)
    @test item.frame===nothing # Private warehouse counts do not present a food.
    @test sm_check_snapshots(f)==before
    @test !LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
    # Real observation can name an unknown object, but never grants taste/kind.
    f=sm_check_enable!(sm_check_fixture());listener=f.ids[2]
    f.states[listener]=LW.incidental_item_state(listener,87)
    LW.configured_alphabet_setup!(f.states[listener],true;symbol_mb=true,seed=87)
    LW.configured_symbol_meeting_setup!(f.states[listener],true)
    f.maps[listener]=LW.mb_map_state(listener)
    item=sm_check_explicit_frame(f,now)
    @test LW.configured_symbol_meeting_finish!(f.states,item.frame,item.receipts,now)
    @test length(LW.symbol_distribution(sm_check_memory(f,listener),"Y"))==1
    @test isempty(f.states[listener]["symbol_mb_language"]["kind_refs"])
    @test LW.configured_alphabet_kind(f.states[listener],f.maps[listener],"Y")===nothing
end

@testset "warehouse retrieval and cleanup preserve ownership and totals" begin
    f=sm_check_enable!(sm_check_fixture(;held=false))
    original_stores=copy(f.stores);original_inventory=copy(f.w.inventory)
    first=sm_check_tick!(f,SM_CHECK_DAY_US)
    @test all(p->p["action"]=="retrieve",values(first.plans))
    @test first.frame===nothing
    @test all(a->f.stores[a]==original_stores[a]-1 && f.w.inventory[a]==1,f.ids)
    for second in 1:120;sm_check_tick!(f,SM_CHECK_DAY_US+second*1_000_000);end
    @test f.stores==original_stores
    @test f.w.inventory==original_inventory
    @test all(a->isempty(f.foods.inventory[a]) && f.foods.personal[a][1]==original_stores[a],f.ids)
    @test f.w.consumed==0
    @test LW.food_audit!(f.foods,f.w,Int[],0,f.stores)===nothing
    @test all(a->sm_check_counter(f,a,"action_retrieve")==1 && sm_check_counter(f,a,"action_deposit")==1,f.ids)
end

@testset "replay preserves private RNG, aliases, clock and OFF continuation" begin
    f=sm_check_enable!(sm_check_fixture())
    for second in 0:40;sm_check_tick!(f,SM_CHECK_DAY_US+second*1_000_000);end
    restored=sm_check_roundtrip(f)
    for second in 41:120
        now=SM_CHECK_DAY_US+second*1_000_000
        @test sm_check_tick!(f,now)==sm_check_tick!(restored,now)
    end
    @test sm_check_snapshots(f)==sm_check_snapshots(restored)
    @test sm_check_resources(f)==sm_check_resources(restored)
    for actor in f.ids
        @test LW.configured_symbol_meeting_snapshot(f.states[actor])==LW.configured_symbol_meeting_snapshot(restored.states[actor])
        @test rand(deepcopy(sm_check_memory(f,actor)["rng"]),UInt64,8)==rand(deepcopy(sm_check_memory(restored,actor)["rng"]),UInt64,8)
        channel=restored.states[actor]["symbol_mb_language"]
        payload=channel["memory"]["targets"][f.refs[actor]]
        @test any(record->record===payload,values(channel["objects"]))
        LW.configured_symbol_meeting_setup!(restored.states[actor],false)
    end
    before=sm_check_bytes(restored)
    @test isempty(sm_check_plans(restored,2SM_CHECK_DAY_US))
    @test sm_check_bytes(restored)==before
end

