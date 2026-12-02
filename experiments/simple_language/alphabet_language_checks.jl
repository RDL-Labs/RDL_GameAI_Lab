using Test, Serialization, Random
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))
const ALPHA_D = LW.D
const ALPHA_DAY_US = 86_400_000_000
const ALPHA_FACILITIES = [(id=1, x=0., z=.5, work_radius=1.25, height=1., radius=.2,
    color="brown", processing_kinds=[3,5])]

# Explicit test observations, not a production vocabulary initializer.
function alpha_state(actor="observer"; enabled=true)
    state=ALPHA_D("actor"=>actor)
    LW.configured_alphabet_setup!(state,enabled)
    state
end
function alpha_teach!(state,word,kind)
    for sample in 1:2
        LW.configured_alphabet_learn!(state,"fixture:$word:$kind:$sample",word,
            LW.RDLBody.FOOD_APPEARANCE[kind],sample)
    end
    state
end
function alpha_roundtrip(value)
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
function alpha_station(seed=19)
    station=LW.configured_processing_teacher_station(
        (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
        ALPHA_FACILITIES,(0.,.75);day_us=ALPHA_DAY_US)
    LW.configured_alphabet_teacher_setup!(station,seed)
    station
end
function alpha_world()
    world=LW.world(true)
    for (i,actor) in enumerate(LW.IDS);world.positions[actor]=(100. + i,100.);end
    world.positions[first(LW.IDS)]=(0.,0.)
    world
end
alpha_view(station,world,now;kwargs...)=LW.configured_processing_teacher_view(
    station,world,first(LW.IDS),0.,now;illumination=1.,kwargs...)

@testset "alphabet evidence is private, provisional and replay safe" begin
    a=alpha_state("a");b=alpha_state("b")
    @test isempty(a["alphabet_language"]["evidence"])
    @test LW.configured_alphabet_prediction(a,"A")===nothing
    @test LW.configured_alphabet_kind(a,ALPHA_D(),"A")===nothing
    @test LW.configured_alphabet_word(a,ALPHA_D(),1)===nothing
    @test LW.configured_alphabet_learn!(a,"one","A",LW.RDLBody.FOOD_APPEARANCE[1],1)
    @test LW.configured_alphabet_prediction(a,"A")===nothing
    @test !LW.configured_alphabet_learn!(a,"one","A",LW.RDLBody.FOOD_APPEARANCE[7],2)
    @test LW.configured_alphabet_learn!(a,"two","A",LW.RDLBody.FOOD_APPEARANCE[1],2)
    @test LW.configured_alphabet_prediction(a,"A").samples==2
    @test LW.configured_alphabet_prediction(a,"A").share==1
    @test LW.configured_alphabet_kind(a,ALPHA_D(),"A")==1
    @test LW.configured_alphabet_word(a,ALPHA_D(),1)=="A"
    @test LW.configured_alphabet_kind(b,ALPHA_D(),"A")===nothing
    alpha_teach!(b,"A",7)
    @test LW.configured_alphabet_kind(b,ALPHA_D(),"A")==7
    @test LW.configured_alphabet_kind(a,ALPHA_D(),"A")==1
    @test !LW.configured_alphabet_learn!(a,"bad","AA","invalid",3)
    @test !LW.configured_alphabet_learn!(a,"bad","?","invalid",3)
    @test !("bad" in a["alphabet_language"]["seen"])
    LW.configured_alphabet_learn!(a,"conflict1","A",LW.RDLBody.FOOD_APPEARANCE[7],3)
    LW.configured_alphabet_learn!(a,"conflict2","A",LW.RDLBody.FOOD_APPEARANCE[7],4)
    @test LW.configured_alphabet_prediction(a,"A")===nothing
    @test LW.configured_alphabet_word(a,ALPHA_D(),1)===nothing
    @test LW.configured_alphabet_kind(b,ALPHA_D(),"A")==7
    restored=alpha_roundtrip(b)
    @test LW.configured_alphabet_snapshot(restored)==LW.configured_alphabet_snapshot(b)
    @test !LW.configured_alphabet_learn!(restored,"fixture:A:7:1","A",LW.RDLBody.FOOD_APPEARANCE[1],5)
    snapshot=LW.configured_alphabet_snapshot(b)
    snapshot["evidence"]["A"][LW.RDLBody.FOOD_APPEARANCE[7]]=999
    @test LW.configured_alphabet_prediction(b,"A").samples==2
    LW.configured_alphabet_setup!(restored,true)
    @test LW.configured_alphabet_kind(restored,ALPHA_D(),"A")==7
    @test_throws ErrorException LW.configured_alphabet_setup!(ALPHA_D(),1)
end

@testset "teacher words require actual sight and hearing" begin
    world=alpha_world();actor=first(LW.IDS);station=alpha_station();state=alpha_state(actor)
    @test LW.configured_alphabet_teacher_emit!(station,0)===nothing
    LW.configured_processing_teacher_start!(station,0)
    LW.configured_processing_teacher_tick!(station,0)
    packet=alpha_view(station,world,0)
    emission=LW.configured_alphabet_teacher_emit!(station,0)
    @test Set(keys(emission))==Set((:id,:speaker,:text,:us,:position))
    @test LW.configured_symbol_mora_count(emission.text) in 1:4
    @test !LW.configured_symbol_legacy_word(emission.text)
    @test packet!==nothing
    @test LW.configured_alphabet_teacher_emit!(station,500_000)===nothing
    backward=LW.configured_processing_teacher_view(station,world,actor,180.,0;illumination=1.)
    @test backward===nothing
    @test !LW.configured_alphabet_teacher_observe!(state,backward,emission,world,actor,0)
    blocked=alpha_view(station,world,0;visual_obstacles=[LW.RDLMigrationProbe.Circle(0.,.375,.1)])
    @test blocked===nothing
    @test !LW.configured_alphabet_teacher_observe!(state,blocked,emission,world,actor,0)
    world.hearing[actor]=false
    @test !LW.configured_alphabet_teacher_observe!(state,packet,emission,world,actor,0)
    world.hearing[actor]=true
    @test !LW.configured_alphabet_teacher_observe!(state,packet,emission,world,actor,1)
    wrong_peer=copy(packet);wrong_peer["peer"]="other_teacher"
    @test !LW.configured_alphabet_teacher_observe!(state,wrong_peer,emission,world,actor,0)
    @test isempty(state["alphabet_language"]["evidence"])
    @test LW.configured_alphabet_teacher_observe!(state,packet,emission,world,actor,0)
    @test !LW.configured_alphabet_teacher_observe!(state,packet,emission,world,actor,0)
    @test LW.configured_alphabet_prediction(state,emission.text)===nothing
    LW.configured_processing_teacher_tick!(station,1_000_000)
    emission2=LW.configured_alphabet_teacher_emit!(station,1_000_000)
    @test emission2.text==emission.text
    @test LW.configured_alphabet_teacher_observe!(state,alpha_view(station,world,1_000_000),emission2,world,actor,1_000_000)
    @test LW.configured_alphabet_kind(state,ALPHA_D(),emission.text)==3
    LW.configured_processing_teacher_tick!(station,2_000_000)
    emission3=LW.configured_alphabet_teacher_emit!(station,2_000_000)
    @test !LW.configured_alphabet_teacher_observe!(state,alpha_view(station,world,2_000_000),emission3,world,actor,2_000_000)
    @test LW.configured_alphabet_prediction(state,emission.text).samples==2
    @test !haskey(world.positions,station["actor"])
end

@testset "teacher and learner serialization keeps subsequent words and RNG" begin
    station=alpha_station();world=alpha_world();actor=first(LW.IDS);state=alpha_state(actor)
    LW.configured_processing_teacher_start!(station,0)
    for sec in 0:2
        now=sec*1_000_000;LW.configured_processing_teacher_tick!(station,now)
        emission=LW.configured_alphabet_teacher_emit!(station,now)
        LW.configured_alphabet_teacher_observe!(state,alpha_view(station,world,now),emission,world,actor,now)
    end
    restored_station,restored_state=alpha_roundtrip((station,state))
    original_rng=deepcopy(restored_station["alphabet_teacher"]["rng"])
    LW.configured_alphabet_teacher_setup!(restored_station,999)
    @test rand(deepcopy(restored_station["alphabet_teacher"]["rng"]),UInt64)==rand(original_rng,UInt64)
    for sec in 3:246
        now=sec*1_000_000
        LW.configured_processing_teacher_tick!(station,now)
        LW.configured_processing_teacher_tick!(restored_station,now)
        emission=LW.configured_alphabet_teacher_emit!(station,now)
        restored_emission=LW.configured_alphabet_teacher_emit!(restored_station,now)
        @test emission==restored_emission
        LW.configured_alphabet_teacher_observe!(state,alpha_view(station,world,now),emission,world,actor,now)
        LW.configured_alphabet_teacher_observe!(restored_state,alpha_view(restored_station,world,now),restored_emission,world,actor,now)
    end
    @test LW.configured_alphabet_snapshot(state)==LW.configured_alphabet_snapshot(restored_state)
    @test LW.configured_processing_teacher_snapshot(station)==LW.configured_processing_teacher_snapshot(restored_station)
    @test rand(deepcopy(station["alphabet_teacher"]["rng"]),UInt64)==rand(deepcopy(restored_station["alphabet_teacher"]["rng"]),UInt64)
    @test length(state["alphabet_language"]["evidence"])==4
    @test sum(sum(values(e)) for e in values(state["alphabet_language"]["evidence"]))==8
end

function alpha_event(;direction="buy")
    ALPHA_D("id"=>"call:1","caller"=>"a","kind"=>7,"offered"=>Dict(1=>2),
        "created_us"=>0,"expires_us"=>128_000_000,"addressee"=>nothing,"direction"=>direction,
        "processing_inputs"=>Dict(5=>ALPHA_D("input"=>5,"output"=>7,"private_recipe"=>"secret")),
        "row"=>ALPHA_D("kind"=>7,"quantity"=>1,"private_value"=>999))
end
function alpha_codec_state(actor)
    state=alpha_state(actor)
    for (word,kind) in (("F",7),("R",5),("A",1));alpha_teach!(state,word,kind);end
    state
end
@testset "call decoding reads learned words, never hidden event meanings" begin
    speaker=alpha_codec_state("a");listener=alpha_codec_state("b");map=ALPHA_D()
    event=alpha_event()
    @test LW.configured_alphabet_encode_call!(speaker,map,event,0)
    observed=LW.configured_alphabet_decode_call(listener,map,event,1)
    @test observed["kind"]==7 && observed["offered"]==Dict(1=>2)
    @test observed["processing_inputs"]==Dict(5=>ALPHA_D("input"=>5,"output"=>7))
    @test !haskey(observed,"row")
    poisoned=deepcopy(event)
    for key in ("kind","offered","processing_inputs","row");poisoned[key]="private-unreadable";end
    poisoned["private_stock"]="must_not_copy"
    @test LW.configured_alphabet_decode_call(listener,map,poisoned,2)==observed
    @test !haskey(LW.configured_alphabet_decode_call(listener,map,poisoned,3),"private_stock")
    reversed=alpha_state("different")
    for (word,kind) in (("F",1),("A",7),("R",3));alpha_teach!(reversed,word,kind);end
    different=LW.configured_alphabet_decode_call(reversed,map,event,4)
    @test different["kind"]==1 && different["offered"]==Dict(7=>2)
    @test different["processing_inputs"]==Dict(3=>ALPHA_D("input"=>3,"output"=>1))
    unknown=alpha_state("unknown")
    @test LW.configured_alphabet_decode_call(unknown,map,event,5)===nothing
    plain=alpha_event()
    @test LW.configured_alphabet_decode_call(listener,map,plain,6)===nothing
    @test !LW.configured_alphabet_encode_call!(unknown,map,plain,6)
    @test !haskey(plain,"alphabet_packet")
    partial=alpha_state("partial");alpha_teach!(partial,"F",7)
    partial_event=LW.configured_alphabet_decode_call(partial,map,event,7)
    @test isempty(partial_event["offered"]) && isempty(partial_event["processing_inputs"])
    sale=alpha_event(direction="sell");LW.configured_alphabet_encode_call!(speaker,map,sale,8)
    sale["row"]="private-unreadable";sale["kind"]=-1
    @test LW.configured_alphabet_decode_call(listener,map,sale,9)["row"]==ALPHA_D("kind"=>7,"quantity"=>1)
end

@testset "replies require both owners' learned interpretations" begin
    speaker=alpha_codec_state("b");listener=alpha_codec_state("a");map=ALPHA_D()
    call=alpha_event();LW.configured_alphabet_encode_call!(listener,map,call,0)
    observed=LW.configured_alphabet_decode_call(speaker,map,call,1)
    reply=ALPHA_D("peer"=>"b","wanted"=>1,"offered"=>Dict(7=>1),"gradient"=>ALPHA_D("total"=>1.),
        "supply"=>ALPHA_D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120,"private_recipe"=>"secret"),"delivered"=>7)
    decoded=LW.configured_alphabet_reply_projection!(speaker,map,listener,map,reply,call,observed,2)
    @test decoded!==nothing && decoded["wanted"]==1 && decoded["delivered"]==7
    @test decoded["offered"]==Dict(7=>1)
    @test decoded["supply"]==ALPHA_D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120)
    @test decoded["owner_reply"]===reply
    @test decoded["owner_call_offered"]==observed["offered"]
    decoded["owner_call_offered"][1]=99
    @test observed["offered"][1]==2
    decoded["supply"]["input"]=99
    @test reply["supply"]["input"]==5
    unknown=alpha_state("a");alpha_teach!(unknown,"F",7);alpha_teach!(unknown,"R",5)
    @test LW.configured_alphabet_reply_projection!(speaker,map,unknown,map,reply,call,observed,3)===nothing
    reversed=alpha_state("a")
    for (word,kind) in (("F",1),("A",7),("R",3));alpha_teach!(reversed,word,kind);end
    changed=LW.configured_alphabet_reply_projection!(speaker,map,reversed,map,reply,call,observed,4)
    @test changed["wanted"]==7 && changed["delivered"]==1 && changed["supply"]["input"]==3
    @test changed["owner_reply"]["wanted"]==1 && changed["owner_reply"]["delivered"]==7
end

# Same ordinary-camp fixture shape as camp_trade_calls_checks.jl. No forced trade
# decision: successful call/offer/exchange counts are asserted across fixed seeds.
function alpha_camp_fixture(seed;enabled=true)
    world=LW.world(true);ids=collect(LW.IDS)
    for actor in ids
        world.positions[actor]=(0.,0.);world.inventory[actor]=0
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    counts=Dict(Symbol(a)=>[i<=2 && k==(i==1 ? 7 : 1) ? 8 : 0 for k in 1:8] for (i,a) in enumerate(ids))
    stores=Dict(a=>sum(counts[Symbol(a)]) for a in ids)
    spec=(typed_food=true,initial_personal_food_counts=counts,portable_items=Any[])
    foods=LW.food_resources(spec,world,Any[],Int[],0,stores);items=LW.portable_items(spec,world)
    states=Dict(a=>LW.incidental_item_state(a,seed) for a in ids);maps=Dict(a=>ALPHA_D() for a in ids)
    for actor in ids
        LW.configured_alphabet_setup!(states[actor],enabled)
        for (word,kind) in (("A",1),("F",7))
            LW.food_remember_taste!(maps[actor],kind,2,.5,0)
            enabled && alpha_teach!(states[actor],word,kind)
        end
    end
    (w=world,ids=ids,stores=stores,foods=foods,items=items,states=states,maps=maps)
end
alpha_camp_tick(f,now)=LW.configured_camp_trade_tick!(f.states,f.maps,f.w,f.foods,nothing,nothing,now,a->true,a->false,a->false)
alpha_camp_call(f)=LW.configured_camp_trade_call!(f.states[first(f.ids)],f.maps[first(f.ids)],
    f.w.bodies[first(f.ids)],nothing,f.foods.personal[first(f.ids)],0,ALPHA_DAY_US)

@testset "processing completion preserves listener interpretation" begin
    for enabled in (false,true)
        f=alpha_camp_fixture(1;enabled);supplier,receiver=f.ids[1:2]
        supplier_meeting=ALPHA_D("peer"=>receiver,"preparation"=>ALPHA_D("input"=>5,"output"=>8))
        receiver_meeting=ALPHA_D("peer"=>supplier,"alphabet_language"=>enabled,
            "supply"=>ALPHA_D("input"=>3,"output"=>1),"announced"=>Dict{Int,Int}())
        LW.configured_camp_trade_state!(f.states[supplier])["meeting"]=supplier_meeting
        LW.configured_camp_trade_state!(f.states[receiver])["meeting"]=receiver_meeting
        before=deepcopy(f.foods.personal)
        LW.configured_camp_processing_ready!(f.states,f.foods,1_000_000)
        @test isempty(receiver_meeting["announced"])
        @test haskey(supplier_meeting,"preparation") # Receiver's stock cannot complete supplier work.
        supplier_meeting["preparation"]["output"]=7 # Supplier actually holds cooked fish.
        LW.configured_camp_processing_ready!(f.states,f.foods,2_000_000)
        @test receiver_meeting["announced"]==Dict((enabled ? 1 : 7)=>1)
        @test receiver_meeting["supply"]["output"]==1
        @test !haskey(supplier_meeting,"preparation")
        @test f.foods.personal==before
    end
end

@testset "future agreement and own memory retain each participant's terms" begin
    for enabled in (false,true)
        agreed=false
        for seed in 1:16
            f=alpha_camp_fixture(seed;enabled);caller,supplier=f.ids[1:2]
            if enabled
                f.states[caller]["alphabet_language"]=alpha_state(caller)["alphabet_language"]
                for (word,kind) in (("F",1),("A",7),("R",3));alpha_teach!(f.states[caller],word,kind);end
                alpha_teach!(f.states[supplier],"R",5)
            end
            call=alpha_event();call["caller"]=caller;call["kind"]=1;call["offered"]=Dict(7=>1)
            empty!(call["processing_inputs"])
            @test LW.configured_alphabet_encode_call!(f.states[caller],f.maps[caller],call,0)
            observed=LW.configured_alphabet_decode_call(f.states[supplier],f.maps[supplier],call,1)
            own_reply=ALPHA_D("peer"=>supplier,"wanted"=>(enabled ? 1 : 7),
                "offered"=>Dict((enabled ? 7 : 1)=>1),"gradient"=>ALPHA_D("total"=>1.),
                "supply"=>ALPHA_D("input"=>(enabled ? 5 : 3),"output"=>(enabled ? 7 : 1),
                    "mode"=>"supplier_processing","cost"=>.2,"ticks"=>120),"delivered"=>(enabled ? 7 : 1))
            reply=LW.configured_alphabet_reply_projection!(f.states[supplier],f.maps[supplier],
                f.states[caller],f.maps[caller],own_reply,call,observed,2)
            @test reply!==nothing && reply["wanted"]==7 && reply["supply"]["output"]==1
            for (actor,peer) in ((caller,supplier),(supplier,caller))
                LW.configured_camp_trade_state!(f.states[actor])["meeting"]=ALPHA_D("peer"=>peer)
            end
            before=deepcopy(f.foods.personal)
            agreed=LW.configured_future_begin!(f.states,f.maps,f.w,f.foods,nothing,nothing,
                caller,supplier,reply,3_000_000;kitchen_for=actor->nothing)
            agreed || continue
            for actor in (caller,supplier)
                own_output=enabled && actor==supplier ? 7 : 1
                own_payment=enabled && actor==supplier ? 1 : 7
                future=f.states[actor]["camp_trade"]["meeting"]["future"]
                @test future["output"]==own_output && future["payment"]==own_payment
                record=only(filter(r->r["event"]=="future_agreed",f.states[actor]["camp_trade"]["records"]))
                @test record["output"]==own_output && record["payment"]==own_payment
                @test record["id"]==future["id"]
            end
            @test f.foods.personal==before
            @test f.states[caller]["camp_trade"]["meeting"]["future"]!==f.states[supplier]["camp_trade"]["meeting"]["future"]
            break
        end
        @test agreed
    end
end

@testset "flag OFF keeps legacy camp API and does not create language memory" begin
    state=alpha_state("off";enabled=false);before=deepcopy(state)
    @test !LW.configured_alphabet_enabled(state)
    @test !LW.configured_alphabet_learn!(state,"one","A","fruit",0)
    @test LW.configured_alphabet_snapshot(state)===nothing
    event=alpha_event();original=deepcopy(event)
    @test LW.configured_alphabet_encode_call!(state,ALPHA_D(),event,0)
    @test event==original
    @test LW.configured_alphabet_decode_call(state,ALPHA_D(),event,0)===event
    reply=ALPHA_D("opaque"=>true)
    @test LW.configured_alphabet_reply_projection!(state,ALPHA_D(),state,ALPHA_D(),reply,event,event,0)===reply
    @test state==before
    f=alpha_camp_fixture(1;enabled=false);a,b=f.ids[1:2]
    event=alpha_camp_call(f)
    @test event["kind"]==1 && event["offered"]==Dict(7=>1)
    @test !haskey(event,"alphabet_packet")
    alpha_camp_tick(f,1_000_000)
    @test f.states[a]["camp_trade"]["meeting"]["peer"]==b
    @test f.states[b]["camp_trade"]["meeting"]["peer"]==a
    @test all(s->!haskey(s,"alphabet_language"),values(f.states))
end

@testset "learned camp words reach ordinary meetings and exchange" begin
    calls=0;meetings=0;offers=0;exchanges=0
    for seed in 1:16
        f=alpha_camp_fixture(seed);a,b=f.ids[1:2];event=alpha_camp_call(f)
        event===nothing && continue
        calls+=1
        @test event["alphabet_packet"]["word"]=="A"
        @test event["alphabet_packet"]["offered"]==[ALPHA_D("word"=>"F","quantity"=>1)]
        # A third person knows tastes but has no observed words: no semantic fallback.
        if length(f.ids)>=3;empty!(f.states[f.ids[3]]["alphabet_language"]["evidence"]);end
        alpha_camp_tick(f,1_000_000)
        if length(f.ids)>=3
            @test f.states[f.ids[3]]["camp_trade"]["meeting"]===nothing
            @test get(f.states[f.ids[3]]["alphabet_language"]["counters"],"call_unknown",0)==1
        end
        meeting=f.states[a]["camp_trade"]["meeting"]
        meeting===nothing && continue
        meetings+=1
        @test meeting["peer"]==b && meeting["call_event"]==event["id"]
        @test f.states[b]["camp_trade"]["meeting"]["call_event"]==event["id"]
        @test f.states[a]["alphabet_language"]["counters"]["reply_understood"]==1
        @test f.states[b]["alphabet_language"]["counters"]["call_understood"]==1
        view=LW.configured_camp_trade_view(f.states[a],LW.item_visible(f.items,f.w,(0.,0.),a,0.,2_000_000;foods=f.foods),2_000_000)
        plan=LW.configured_camp_trade_plan!(f.states[a],view,f.w.bodies[a],nothing,f.foods.personal[a],2_000_000;map=f.maps[a])
        plan===nothing && continue
        offers+=1
        @test plan["action"]=="item_offer"
        receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"alpha-offer:$seed","item_offer",2_000_000;
            target=b,give_items=plan["give_items"],want_items=plan["want_items"],give_food=plan["give_food"],want_food=plan["want_food"])
        @test receipt["status"]=="offered"
        LW.item_social_executed!(f.states[a],plan,receipt)
        LW.configured_camp_trade_result!(f.states,a,receipt,2_000_000;items=f.items)
        for participant in (a,b)
            @test f.states[participant]["camp_trade"]["meeting"]["root_id"]==receipt["offer_id"]
            @test f.states[participant]["camp_trade"]["meeting"]["offer_id"]==receipt["offer_id"]
        end
        bound_counts=Dict(p=>copy(f.states[p]["alphabet_language"]["counters"]) for p in (a,b))
        @test sum(get(bound_counts[p],"meeting_bind",0) for p in (a,b))==1
        LW.configured_camp_trade_result!(f.states,a,receipt,2_000_000;items=f.items)
        @test all(p->f.states[p]["alphabet_language"]["counters"]==bound_counts[p],(a,b))
        reply_view=LW.item_visible(f.items,f.w,(0.,0.),b,0.,3_000_000;foods=f.foods)
        response=LW.item_social_plan!(f.states[b],reply_view,f.w.bodies[b],nothing,f.foods.personal[b],3_000_000;map=f.maps[b])
        response===nothing && continue
        outcome=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"alpha-response:$seed",response["action"],3_000_000;offer_id=response["offer_id"],
            give_items=get(response,"give_items",Int[]),want_items=get(response,"want_items",Int[]),give_food=get(response,"give_food",zeros(Int,8)),want_food=get(response,"want_food",zeros(Int,8)))
        LW.item_social_executed!(f.states[b],response,outcome)
        LW.configured_camp_trade_result!(f.states,b,outcome,3_000_000;items=f.items)
        outcome_counts=Dict(p=>copy(f.states[p]["alphabet_language"]["counters"]) for p in (a,b))
        for status in ("exchanged","declined","expired","unavailable")
            @test sum(get(outcome_counts[p],"trade_outcome_$status",0) for p in (a,b))==(outcome["status"]==status ? 1 : 0)
        end
        LW.configured_camp_trade_result!(f.states,b,outcome,3_000_000;items=f.items)
        LW.configured_camp_trade_result!(f.states,a,outcome,3_000_000;items=f.items)
        @test all(p->f.states[p]["alphabet_language"]["counters"]==outcome_counts[p],(a,b))
        @test sum(sum(v) for v in values(f.foods.personal))==16
        if outcome["status"]=="exchanged"
            exchanges+=1
            @test f.foods.personal[a][1]>0 && f.foods.personal[b][7]>0
        end
    end
    @test calls>0 && meetings>0 && offers>0 && exchanges>0
    println("alphabet camp: calls=$calls meetings=$meetings offers=$offers exchanges=$exchanges / 16 seeds")
end

@testset "legacy semantic negotiation is excluded from learned-language totals" begin
    f=alpha_camp_fixture(1;enabled=false);a,b=f.ids[1:2]
    event=alpha_camp_call(f);alpha_camp_tick(f,1_000_000)
    @test !haskey(event,"alphabet_packet")
    @test !get(f.states[a]["camp_trade"]["meeting"],"alphabet_language",false)
    for actor in f.ids;LW.configured_alphabet_setup!(f.states[actor],true);end
    offered=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"legacy-offer","item_offer",2_000_000;
        target=b,give_food=[0,0,0,0,0,0,1,0],want_food=[1,0,0,0,0,0,0,0])
    @test offered["status"]=="offered"
    LW.configured_camp_trade_result!(f.states,a,offered,2_000_000;items=f.items)
    @test f.states[a]["camp_trade"]["meeting"]["root_id"]==offered["offer_id"]
    accepted=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"legacy-accept","item_accept",3_000_000;
        offer_id=offered["offer_id"])
    @test accepted["status"]=="exchanged"
    LW.configured_camp_trade_result!(f.states,b,accepted,3_000_000;items=f.items)
    @test f.states[a]["camp_trade"]["meeting"]===nothing
    @test f.states[b]["camp_trade"]["meeting"]===nothing
    @test all(p->isempty(f.states[p]["alphabet_language"]["counters"]),(a,b))
end
