using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Explicit local fixtures for the normal language adapter. Shared teaching
# opportunities are configured scaffolding, never mandatory trading outcomes.
const SML_DAY_US=86_400_000_000
const SML_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
sml_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end

function sml_check_teacher()
    fixture=sml_teacher_fixture()
    @test LW.configured_alphabet_teacher_emit!(fixture.station,0)===nothing
    LW.configured_processing_teacher_start!(fixture.station,0)
    LW.configured_processing_teacher_tick!(fixture.station,0)
    packet=LW.configured_processing_teacher_view(fixture.station,fixture.world,
        fixture.actor,0.,0;illumination=1.)
    emission=LW.configured_alphabet_teacher_emit!(fixture.station,0)
    @test packet!==nothing && emission!==nothing
    @test Set(keys(emission))==Set((:id,:speaker,:text,:us,:position,:attention_role))
    @test all(key->!(key in keys(emission)),(:kind,:appearance,:ref,:payload,:recipe))
    memory=fixture.state["symbol_mb_language"]["memory"]
    before=LW.symbol_snapshot(memory)
    hidden=LW.configured_processing_teacher_view(fixture.station,fixture.world,
        fixture.actor,180.,0;illumination=1.)
    @test hidden===nothing
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,hidden,emission,
        fixture.world,fixture.actor,0;map=fixture.map)
    fixture.world.hearing[fixture.actor]=false
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,packet,emission,
        fixture.world,fixture.actor,0;map=fixture.map)
    fixture.world.hearing[fixture.actor]=true
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,packet,emission,
        fixture.world,fixture.actor,1;map=fixture.map)
    wrong_peer=copy(packet);wrong_peer["peer"]="not_the_speaker"
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,wrong_peer,emission,
        fixture.world,fixture.actor,0;map=fixture.map)
    @test LW.symbol_snapshot(memory)==before
    LW.configured_processing_teaching_observe!(fixture.map,packet,0)
    @test LW.configured_alphabet_teacher_observe!(fixture.state,packet,emission,
        fixture.world,fixture.actor,0;map=fixture.map)
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,packet,emission,
        fixture.world,fixture.actor,0;map=fixture.map)
    for second in 1:246;sml_teacher_step!(fixture,second*1_000_000);end
    language=fixture.state["symbol_mb_language"]
    @test !isempty(memory["words"])
    @test !isempty(language["objects"])
    @test !isempty(language["places"])
    @test !isempty(language["actions"])
    @test length(fixture.map["processing_mb"]["relations"])==2
    for payload in values(fixture.map["processing_mb"]["relations"])
        @test any(candidate->candidate===payload,values(memory["targets"]))
    end
    # Seeing a material supplies an object MB, not a taste or runtime food kind.
    @test isempty(language["kind_refs"])
    @test LW.configured_alphabet_word(fixture.state,fixture.map,3)===nothing
    LW.food_remember_taste!(fixture.map,3,2,.4,247_000_000)
    LW.configured_symbol_mb_sync_food!(fixture.state,fixture.map;kind=3)
    word=LW.configured_alphabet_word(fixture.state,fixture.map,3)
    @test word!==nothing
    @test LW.configured_alphabet_kind(fixture.state,fixture.map,word)==3
    @test LW.configured_alphabet_word(fixture.state,fixture.map,8)===nothing
    @test LW.configured_alphabet_kind(sml_state("stranger"),LW.D(),word)===nothing
end
sml_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
function sml_state(actor="observer";enabled=true,symbol_mb=true,seed=17)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,enabled;symbol_mb,seed)
    state
end
function sml_teacher_fixture(;seed=19)
    world=LW.world(true)
    for (index,actor) in enumerate(LW.IDS);world.positions[actor]=(100. + index,100.);end
    actor=first(LW.IDS);world.positions[actor]=(0.,0.)
    state=sml_state(actor;seed)
    map=LW.mb_map_state(actor)
    LW.configured_processing_teaching_begin!(map,0)
    station=LW.configured_processing_teacher_station(
        (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
        SML_FACILITIES,(0.,.75);day_us=SML_DAY_US)
    LW.configured_alphabet_teacher_setup!(station,seed;symbol_mb=true)
    (world=world,actor=actor,state=state,map=map,station=station)
end
function sml_teacher_step!(fixture,now)
    LW.configured_processing_teacher_tick!(fixture.station,now)
    packet=LW.configured_processing_teacher_view(fixture.station,fixture.world,
        fixture.actor,0.,now;illumination=1.)
    emission=LW.configured_alphabet_teacher_emit!(fixture.station,now)
    LW.configured_processing_teaching_observe!(fixture.map,packet,now;
        finished=fixture.station["status"]=="complete")
    learned=LW.configured_alphabet_teacher_observe!(fixture.state,packet,emission,
        fixture.world,fixture.actor,now;map=fixture.map)
    (packet=packet,emission=emission,learned=learned)
end

@testset "generic language OFF retains old mode and private RNG" begin
    off=sml_state("off";enabled=false,symbol_mb=false)
    @test !haskey(off,"symbol_mb_language")
    legacy=sml_state("legacy";symbol_mb=false)
    before_rng=rand(deepcopy(legacy["loop"].rng),UInt64)
    @test !haskey(legacy,"symbol_mb_language")
    @test LW.configured_alphabet_kind(legacy,LW.D(),"Q")===nothing
    for observation in 1:2
        @test LW.configured_alphabet_learn!(legacy,"legacy:$observation","Q",
            LW.RDLBody.FOOD_APPEARANCE[1],observation)
    end
    @test LW.configured_alphabet_kind(legacy,LW.D(),"Q")==1
    @test LW.configured_alphabet_word(legacy,LW.D(),1)=="Q"
    @test rand(deepcopy(legacy["loop"].rng),UInt64)==before_rng
    @test !haskey(legacy,"symbol_mb_language")
end

@testset "normal teacher: real sight, hearing and owner MBs" begin
    sml_check_teacher()
end

@testset "teaching serialization preserves owner aliases, words and RNG" begin
    fixture=sml_teacher_fixture(;seed=32)
    LW.configured_processing_teacher_start!(fixture.station,0)
    for second in 0:90;sml_teacher_step!(fixture,second*1_000_000);end
    restored=sml_roundtrip(fixture)
    memory=fixture.state["symbol_mb_language"]["memory"]
    restored_memory=restored.state["symbol_mb_language"]["memory"]
    @test LW.symbol_snapshot(memory)==LW.symbol_snapshot(restored_memory)
    for second in 91:246
        original_frame=sml_teacher_step!(fixture,second*1_000_000)
        restored_frame=sml_teacher_step!(restored,second*1_000_000)
        @test original_frame==restored_frame
    end
    @test LW.symbol_snapshot(memory)==LW.symbol_snapshot(restored_memory)
    @test rand(deepcopy(memory["rng"]),UInt64)==rand(deepcopy(restored_memory["rng"]),UInt64)
    for (key,payload) in fixture.map["processing_mb"]["relations"]
        ref=only([ref for (ref,target) in memory["targets"] if target===payload])
        restored_payload=restored.map["processing_mb"]["relations"][key]
        @test restored_memory["targets"][ref]===restored_payload
        @test restored_payload!==payload
        previous=payload["self_successes"]
        restored_payload["self_successes"]+=1
        @test restored_memory["targets"][ref]["self_successes"]==previous+1
        @test payload["self_successes"]==previous
    end
    before=deepcopy(LW.configured_alphabet_snapshot(restored.state))
    LW.configured_alphabet_setup!(restored.state,true;symbol_mb=true,seed=999)
    @test LW.configured_alphabet_snapshot(restored.state)==before
    @test rand(deepcopy(restored_memory["rng"]),UInt64)==rand(deepcopy(memory["rng"]),UInt64)
end

function sml_packet(actor,appearance,now;peer="visible_demonstrator",activity="not_processing")
    LW.D("observer"=>actor,"peer"=>peer,"source"=>"ob:$now:$actor","capture_us"=>now,
        "appearance"=>appearance,"place"=>"visible_facility:cyan","activity"=>activity)
end
function sml_teach_food!(state,map,word,kind)
    LW.food_remember_taste!(map,kind,2,.5,0)
    LW.configured_symbol_mb_sync_food!(state,map;kind)
    ref=state["symbol_mb_language"]["kind_refs"][kind]
    for sample in 1:2
        LW.symbol_observe!(state["symbol_mb_language"]["memory"],"fixture:$word:$kind:$sample",word,Dict(ref=>1.))
    end
    ref
end

@testset "nonfood observations stay nonfood; kind bridge remains owner-local" begin
    state=sml_state("a");map=LW.mb_map_state("a")
    packet=sml_packet("a","faceted-violet-object",0;activity="processing")
    activation=LW.configured_symbol_mb_observation!(state,map,packet,0)
    ref=only(keys(activation["object"]));memory=state["symbol_mb_language"]["memory"]
    @test memory["targets"][ref]===state["symbol_mb_language"]["objects"]["faceted-violet-object"]
    @test !isempty(activation["place"]) && !isempty(activation["action"])
    @test isempty(activation["episode"])
    observed_before=sml_bytes(memory["targets"])
    @test LW.configured_symbol_mb_observation!(state,map,packet,0)==activation
    @test sml_bytes(memory["targets"])==observed_before
    @test_throws ErrorException LW.configured_symbol_mb_observation!(state,LW.mb_map_state("b"),packet,0)
    @test_throws ErrorException LW.configured_alphabet_learn!(state,"invalid-shortcut","Z","fruit",0)
    @test LW.symbol_observe!(memory,"observed-nonfood","Z",activation["object"])
    @test LW.symbol_name!(memory,ref)=="Z"
    @test LW.configured_alphabet_kind(state,map,"Z")===nothing
    @test LW.configured_alphabet_word(state,map,1)===nothing
    @test isempty(state["symbol_mb_language"]["kind_refs"])
    @test memory["pending"]===nothing
    @test all(row->row.H==0,LW.symbol_distribution(memory,"Z"))
    foreign_map=LW.mb_map_state("b");LW.food_remember_taste!(foreign_map,1,2,.5,0)
    @test_throws ErrorException LW.configured_symbol_mb_sync_food!(state,foreign_map)
    @test isempty(state["symbol_mb_language"]["kind_refs"])
    # A different owner can associate Z with their own edible remembered object.
    other=sml_state("b")
    other_ref=sml_teach_food!(other,foreign_map,"Z",1)
    @test other_ref!=ref
    @test LW.configured_alphabet_kind(other,foreign_map,"Z")==1
    @test LW.configured_alphabet_kind(state,map,"Z")===nothing
    @test sml_bytes(memory["targets"])==observed_before
end

@testset "teacher correction updates only the chosen symbol relationship" begin
    fixture=sml_teacher_fixture()
    actor=fixture.actor;memory=fixture.state["symbol_mb_language"]["memory"]
    first_packet=sml_packet(actor,"violet-marker",0)
    active=LW.configured_symbol_mb_observation!(fixture.state,fixture.map,first_packet,0)
    first_ref=only(keys(active["object"]))
    for word in ("Q","R"),sample in 1:2
        LW.symbol_observe!(memory,"first:$word:$sample",word,active["object"])
    end
    expected=only(LW.symbol_distribution(memory,"Q")).expected
    before_payload=deepcopy(memory["targets"][first_ref])
    other_word=LW.symbol_distribution(memory,"R")
    next_packet=sml_packet(actor,"amber-marker",1_000_000)
    emission=(id="correction:1",speaker="visible_demonstrator",text="Q",us=1_000_000,
        position=fixture.world.positions[actor],attention_role="object")
    @test LW.configured_alphabet_teacher_observe!(fixture.state,next_packet,emission,
        fixture.world,actor,1_000_000;map=fixture.map)
    rows=LW.symbol_distribution(memory,"Q")
    selected=only(filter(row->row.ref==first_ref,rows))
    @test selected.H≈expected
    @test selected.probability<1
    @test all(row->row.ref==first_ref || row.H==0,rows)
    @test memory["targets"][first_ref]==before_payload
    @test memory["words"]["Q"]["loop"].H==0
    @test LW.symbol_distribution(memory,"R")==other_word
    completed=LW.symbol_snapshot(memory)
    @test !LW.configured_alphabet_teacher_observe!(fixture.state,next_packet,emission,
        fixture.world,actor,1_000_000;map=fixture.map)
    @test LW.symbol_snapshot(memory)==completed
    H_before=Dict(row.ref=>row.H for row in rows)
    @test LW.configured_alphabet_kind(fixture.state,fixture.map,"Q")===nothing
    @test Dict(row.ref=>row.H for row in LW.symbol_distribution(memory,"Q"))==H_before
end

function sml_codec_fixture(actor)
    state=sml_state(actor);map=LW.mb_map_state(actor)
    for (word,kind) in (("F",7),("A",1),("R",5));sml_teach_food!(state,map,word,kind);end
    (state=state,map=map)
end
function sml_call_event(actor="a")
    LW.D("id"=>"call:generic","caller"=>actor,"kind"=>7,"offered"=>Dict(1=>2),
        "created_us"=>0,"expires_us"=>128_000_000,"addressee"=>nothing,"direction"=>"buy",
        "processing_inputs"=>Dict(5=>LW.D("input"=>5,"output"=>7,"private_recipe"=>"secret")),
        "row"=>LW.D("kind"=>7,"quantity"=>1,"private_value"=>999))
end

@testset "camp packets use remembered symbols and cache repeated word interpretations" begin
    speaker=sml_codec_fixture("a");listener=sml_codec_fixture("b")
    event=sml_call_event()
    @test LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,0)
    counts_before=listener.state["symbol_mb_language"]["interpretations"]
    decoded=LW.configured_alphabet_decode_call(listener.state,listener.map,event,1)
    @test decoded["kind"]==7 && decoded["offered"]==Dict(1=>2)
    @test decoded["processing_inputs"]==Dict(5=>LW.D("input"=>5,"output"=>7))
    @test listener.state["symbol_mb_language"]["interpretations"]-counts_before==3
    poisoned=deepcopy(event)
    for key in ("kind","offered","processing_inputs","row");poisoned[key]="private-unreadable";end
    poisoned["private_stock"]="never infer words from this"
    @test LW.configured_alphabet_decode_call(listener.state,listener.map,poisoned,2)==decoded
    @test !haskey(decoded,"row") && !haskey(decoded,"private_stock")
    unknown=sml_state("unknown")
    @test LW.configured_alphabet_decode_call(unknown,LW.mb_map_state("unknown"),poisoned,3)===nothing
    changed=sml_state("changed");changed_map=LW.mb_map_state("changed")
    for (word,kind) in (("F",1),("A",7),("R",3));sml_teach_food!(changed,changed_map,word,kind);end
    changed_read=LW.configured_alphabet_decode_call(changed,changed_map,poisoned,4)
    @test changed_read["kind"]==1 && changed_read["offered"]==Dict(7=>2)
    @test changed_read["processing_inputs"]==Dict(3=>LW.D("input"=>3,"output"=>1))
    reply=LW.D("peer"=>"b","wanted"=>1,"offered"=>Dict(7=>1),"gradient"=>LW.D("total"=>1.),
        "supply"=>LW.D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120,
            "private_recipe"=>"secret"),"delivered"=>7)
    count_before=speaker.state["symbol_mb_language"]["interpretations"]
    projected=LW.configured_alphabet_reply_projection!(listener.state,listener.map,
        speaker.state,speaker.map,reply,event,decoded,5)
    @test projected!==nothing && projected["wanted"]==1 && projected["delivered"]==7
    @test projected["supply"]==LW.D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120)
    @test speaker.state["symbol_mb_language"]["interpretations"]-count_before==3
    @test projected["owner_reply"]===reply
    projected["supply"]["input"]=99
    @test reply["supply"]["input"]==5
    @test all(state->state["symbol_mb_language"]["memory"]["pending"]===nothing,(speaker.state,listener.state))
end

function sml_camp_fixture(seed)
    world=LW.world(true);ids=collect(LW.IDS)
    for actor in ids
        world.positions[actor]=(0.,0.);world.inventory[actor]=0
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    counts=Dict(Symbol(actor)=>[index<=2 && kind==(index==1 ? 7 : 1) ? 8 : 0 for kind in 1:8]
        for (index,actor) in enumerate(ids))
    stores=Dict(actor=>sum(counts[Symbol(actor)]) for actor in ids)
    spec=(typed_food=true,initial_personal_food_counts=counts,portable_items=Any[])
    foods=LW.food_resources(spec,world,Any[],Int[],0,stores);items=LW.portable_items(spec,world)
    states=Dict(actor=>sml_state(actor;seed) for actor in ids)
    maps=Dict(actor=>LW.mb_map_state(actor) for actor in ids)
    for actor in ids,(word,kind) in (("A",1),("F",7))
        LW.food_remember_taste!(maps[actor],kind,2,.5,0)
        actor in ids[1:2] && sml_teach_food!(states[actor],maps[actor],word,kind)
    end
    (w=world,ids=ids,stores=stores,foods=foods,items=items,states=states,maps=maps)
end
sml_relation_H(state)=Dict(word=>Dict(row.ref=>row.H for row in LW.symbol_distribution(
    state["symbol_mb_language"]["memory"],word)) for word in keys(state["symbol_mb_language"]["memory"]["words"]))

@testset "generic MB words reach ordinary camp negotiation and preserve resources" begin
    calls=0;meetings=0;offers=0;exchanges=0
    for seed in 1:16
        f=sml_camp_fixture(seed);a,b=f.ids[1:2]
        event=LW.configured_camp_trade_call!(f.states[a],f.maps[a],f.w.bodies[a],nothing,
            f.foods.personal[a],0,SML_DAY_US)
        event===nothing && continue
        calls+=1
        @test event["alphabet_packet"]["word"]=="A"
        @test event["alphabet_packet"]["offered"]==[LW.D("word"=>"F","quantity"=>1)]
        LW.configured_camp_trade_tick!(f.states,f.maps,f.w,f.foods,nothing,nothing,
            1_000_000,actor->true,actor->false,actor->false)
        if length(f.ids)>=3
            @test f.states[f.ids[3]]["camp_trade"]["meeting"]===nothing
            @test get(f.states[f.ids[3]]["alphabet_language"]["counters"],"call_unknown",0)==1
        end
        meeting=f.states[a]["camp_trade"]["meeting"]
        meeting===nothing && continue
        meetings+=1
        @test meeting["peer"]==b && meeting["call_event"]==event["id"]
        view=LW.configured_camp_trade_view(f.states[a],
            LW.item_visible(f.items,f.w,(0.,0.),a,0.,2_000_000;foods=f.foods),2_000_000)
        plan=LW.configured_camp_trade_plan!(f.states[a],view,f.w.bodies[a],nothing,
            f.foods.personal[a],2_000_000;map=f.maps[a])
        plan===nothing && continue
        offers+=1
        receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"symbol-offer:$seed",
            "item_offer",2_000_000;target=b,give_items=plan["give_items"],want_items=plan["want_items"],
            give_food=plan["give_food"],want_food=plan["want_food"])
        @test receipt["status"]=="offered"
        LW.item_social_executed!(f.states[a],plan,receipt)
        LW.configured_camp_trade_result!(f.states,a,receipt,2_000_000;items=f.items)
        @test f.states[a]["camp_trade"]["meeting"]["root_id"]==receipt["offer_id"]
        reply_view=LW.item_visible(f.items,f.w,(0.,0.),b,0.,3_000_000;foods=f.foods)
        response=LW.item_social_plan!(f.states[b],reply_view,f.w.bodies[b],nothing,
            f.foods.personal[b],3_000_000;map=f.maps[b])
        response===nothing && continue
        language_H=Dict(actor=>sml_relation_H(f.states[actor]) for actor in (a,b))
        outcome=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"symbol-response:$seed",
            response["action"],3_000_000;offer_id=response["offer_id"],
            give_items=get(response,"give_items",Int[]),want_items=get(response,"want_items",Int[]),
            give_food=get(response,"give_food",zeros(Int,8)),want_food=get(response,"want_food",zeros(Int,8)))
        LW.item_social_executed!(f.states[b],response,outcome)
        LW.configured_camp_trade_result!(f.states,b,outcome,3_000_000;items=f.items)
        @test sum(sum(v) for v in values(f.foods.personal))==16
        @test all(actor->sml_relation_H(f.states[actor])==language_H[actor],(a,b))
        counters=Dict(actor=>copy(f.states[actor]["alphabet_language"]["counters"]) for actor in (a,b))
        @test sum(get(counters[actor],"trade_outcome_$(outcome["status"])",0) for actor in (a,b))==1
        LW.configured_camp_trade_result!(f.states,b,outcome,3_000_000;items=f.items)
        LW.configured_camp_trade_result!(f.states,a,outcome,3_000_000;items=f.items)
        @test all(actor->f.states[actor]["alphabet_language"]["counters"]==counters[actor],(a,b))
        outcome["status"]=="exchanged" && (exchanges+=1)
    end
    # Coverage of a controlled integration fixture, not target daily frequencies.
    @test calls>0 && meetings>0 && offers>0
    println("symbol MB camp fixture: calls=$calls meetings=$meetings offers=$offers exchanges=$exchanges / 16 seeds")
end
