using Test, Random, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Local contract fixtures only. Teaching opportunities and visible displays are
# explicitly supplied; no daily planner or long simulation is run here.
const HW_CHECK_DAY_US=17_280_000_000
const HW_CHECK_WORD="きゃきゅきょしゅ" # Four moras, eight Unicode characters.
const HW_CHECK_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
hw_check_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
hw_check_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
hw_check_rng(memory)=(naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8) for (word,node) in memory["words"]))

@testset "hiragana tokens count moras, preserve legacy forms and reject malformed forms" begin
    ordinary=collect("あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわがぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽ")
    @test length(ordinary)==69
    for kana in ordinary
        @test LW.configured_symbol_word_moras(string(kana))==[string(kana)]
        @test LW.symbol_valid_word(string(kana))
    end
    yoon=[string(base,small) for base in "きしちにひみりぎじびぴ" for small in "ゃゅょ"]
    @test length(yoon)==33
    for mora in yoon
        @test LW.configured_symbol_word_moras(mora)==[mora]
    end
    @test length(HW_CHECK_WORD)==8
    @test LW.configured_symbol_word_moras(HW_CHECK_WORD)==["きゃ","きゅ","きょ","しゅ"]
    @test LW.configured_symbol_mora_count(HW_CHECK_WORD)==4
    for (word,moras) in (("あ",1),("あおい",3),("いい",2),("もも",2),
            ("ここ",2),("ああああ",4),("かん",2),("かんかん",4),
            ("かっぱ",3),("きゃっか",3),("がっこ",3),("ぱっしゅ",3))
        @test LW.configured_symbol_mora_count(word)==moras
        @test LW.symbol_valid_word(word)
    end
    for word in ("", "あいうえお", "きゃきゅきょしゅちゃ", "ん", "んか", "かんん", "っ", "っか",
            "かっ", "かっあ", "かっな", "かっが", "かっば", "かっは", "かっっか", "かんっか",
            "ゃ", "きゃゅ", "あゃ", "ぢゃ", "てぃ", "ふぁ", "ぁ", "ゎ", "ゕ", "ゖ", "を", "ゔ",
            "カナ", "漢字", "かなー", "か な", "かな\n", "かな!", "AB", "1", "か\u3099", "かA")
        @test LW.configured_symbol_mora_count(word)===nothing
        @test !LW.symbol_valid_word(word)
    end
    # English-profile coinages are recognized across profiles but have no moras.
    @test LW.configured_symbol_mora_count("a")===nothing
    @test LW.symbol_valid_word("a")
    for word in string.(collect('A':'Z'))
        @test LW.configured_symbol_legacy_word(word)
        @test LW.symbol_valid_word(word)
        @test LW.configured_symbol_mora_count(word)===nothing
    end
    for value in (nothing,1,true,:かな,['か','な'])
        @test !LW.symbol_valid_word(value)
    end
end

@testset "new forms are deterministic owner RNG draws with bounded collision handling" begin
    first_rng=MersenneTwister(418);replayed_rng=MersenneTwister(418)
    generated=[LW.configured_symbol_new_word(first_rng,word->false) for _ in 1:512]
    @test generated==[LW.configured_symbol_new_word(replayed_rng,word->false) for _ in 1:512]
    @test all(word->LW.configured_symbol_mora_count(word) in 1:4,generated)
    @test all(word->!LW.configured_symbol_legacy_word(word),generated)
    @test Set(LW.configured_symbol_mora_count.(generated))==Set(1:4)
    @test length(unique(generated))>26
    attempts=Ref(0)
    exhausted=LW.configured_symbol_new_word(MersenneTwister(419),word->begin
        attempts[]+=1
        true
    end)
    @test attempts[]==16
    @test LW.configured_symbol_mora_count(exhausted) in 1:4
end

function hw_check_owner(actor;seed=17)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    map=LW.mb_map_state(actor)
    (state=state,map=map,memory=state["symbol_mb_language"]["memory"])
end
function hw_check_teach_food!(fixture,word,kind;prefix="prior")
    LW.food_remember_taste!(fixture.map,kind,2,.5,0)
    LW.configured_symbol_mb_sync_food!(fixture.state,fixture.map;kind)
    ref=fixture.state["symbol_mb_language"]["kind_refs"][kind]
    for episode in 1:3
        LW.symbol_observe!(fixture.memory,"$prefix:$word:$kind:$episode",word,Dict(ref=>1.))
    end
    ref
end

@testset "multi-character words keep private meaning, H, pending trials and sleep history" begin
    owner=hw_check_owner("owner");other=hw_check_owner("other")
    own_ref=hw_check_teach_food!(owner,HW_CHECK_WORD,1)
    other_ref=hw_check_teach_food!(other,HW_CHECK_WORD,7)
    correction_ref,_=LW.configured_symbol_mb_object!(owner.state,"locally-observed-stone")
    targets_before=hw_check_bytes(owner.memory["targets"])
    @test own_ref!=other_ref
    @test LW.configured_alphabet_word(owner.state,owner.map,1)==HW_CHECK_WORD
    @test LW.configured_alphabet_kind(owner.state,owner.map,HW_CHECK_WORD)==1
    @test LW.configured_alphabet_kind(other.state,other.map,HW_CHECK_WORD)==7
    @test !haskey(owner.memory["targets"],other_ref)
    @test !LW.symbol_observe!(owner.memory,"foreign-ref",HW_CHECK_WORD,Dict(other_ref=>1.))
    @test LW.symbol_observe!(owner.memory,"legacy-learn","A",Dict(own_ref=>1.))
    @test only(LW.symbol_distribution(owner.memory,"A")).ref==own_ref
    @test LW.symbol_observe!(owner.memory,"tokenized",HW_CHECK_WORD*" もも "*HW_CHECK_WORD*" あいうえお",Dict(own_ref=>1.))
    @test !haskey(owner.memory["words"],"あいうえお")
    @test only(LW.symbol_distribution(owner.memory,"もも")).support==1.

    trial=LW.symbol_begin!(owner.memory,HW_CHECK_WORD,"visible-correction")
    @test trial.ref==own_ref && trial.word==HW_CHECK_WORD
    protected_links=deepcopy(owner.memory["words"][HW_CHECK_WORD]["links"])
    @test LW.symbol_sleep_forget!(owner.memory,1).pending==1
    @test owner.memory["pending"]==trial
    @test owner.memory["words"][HW_CHECK_WORD]["links"]==protected_links
    restored=hw_check_roundtrip(owner)
    @test restored.memory["pending"]==trial
    @test hw_check_rng(restored.memory)==hw_check_rng(owner.memory)
    @test restored.memory["targets"][own_ref]===restored.state["symbol_mb_language"]["objects"][LW.RDLBody.FOOD_APPEARANCE[1]]
    for fixture in (owner,restored)
        @test LW.symbol_feedback!(fixture.memory,trial.source,Dict(correction_ref=>1.))
        rows=LW.symbol_distribution(fixture.memory,HW_CHECK_WORD)
        @test only(filter(row->row.ref==own_ref,rows)).H≈trial.expected
        @test only(filter(row->row.ref==correction_ref,rows)).H==0.
        @test fixture.memory["pending"]===nothing
        @test !LW.symbol_feedback!(fixture.memory,trial.source,Dict(correction_ref=>1.))
    end
    # Accelerate this serialization/relearning fixture independently of the
    # configurable default sleep-retention rate.
    for day in 2:4
        @test LW.symbol_sleep_forget!(owner.memory,day;retention=.01)==LW.symbol_sleep_forget!(restored.memory,day;retention=.01)
    end
    @test isempty(LW.symbol_distribution(owner.memory,HW_CHECK_WORD))
    @test !LW.symbol_observe!(owner.memory,"prior:$HW_CHECK_WORD:1:1",HW_CHECK_WORD,Dict(own_ref=>1.))
    @test isempty(LW.symbol_distribution(owner.memory,HW_CHECK_WORD))
    for fixture in (owner,restored)
        @test LW.symbol_observe!(fixture.memory,"new-visible-use",HW_CHECK_WORD,Dict(own_ref=>1.))
        @test only(LW.symbol_distribution(fixture.memory,HW_CHECK_WORD)).ref==own_ref
        @test only(LW.symbol_distribution(fixture.memory,HW_CHECK_WORD)).H≈trial.expected
        fresh_ref=LW.symbol_register!(fixture.memory,"owner:new-target",LW.D("observed"=>true))
        LW.symbol_name!(fixture.memory,fresh_ref)
    end
    @test LW.symbol_snapshot(owner.memory)==LW.symbol_snapshot(restored.memory)
    @test hw_check_rng(owner.memory)==hw_check_rng(restored.memory)
    delete!(owner.memory["targets"],"owner:new-target")
    @test hw_check_bytes(owner.memory["targets"])==targets_before
end

@testset "call and reply packets carry whole hiragana words with owner-local interpretations" begin
    speaker=hw_check_owner("speaker");listener=hw_check_owner("listener")
    changed=hw_check_owner("changed");unknown=hw_check_owner("unknown")
    for fixture in (speaker,listener), (word,kind) in ((HW_CHECK_WORD,7),("かっぱ",1),("もも",5))
        hw_check_teach_food!(fixture,word,kind)
    end
    for (word,kind) in ((HW_CHECK_WORD,1),("かっぱ",7),("もも",3))
        hw_check_teach_food!(changed,word,kind)
    end
    event=LW.D("id"=>"hiragana-call","caller"=>"speaker","kind"=>7,"offered"=>Dict(1=>2),
        "created_us"=>0,"expires_us"=>128_000_000,"addressee"=>nothing,"direction"=>"buy",
        "processing_inputs"=>Dict(5=>LW.D("input"=>5,"output"=>7,"private_recipe"=>"hidden")))
    @test LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,0)
    packet=event["alphabet_packet"]
    @test packet["word"]==HW_CHECK_WORD
    @test packet["offered"]==[LW.D("word"=>"かっぱ","quantity"=>2)]
    @test packet["processing"]==[LW.D("input_word"=>"もも","output_word"=>HW_CHECK_WORD)]
    @test all(key->!(key in keys(packet)),("ref","refs","kind_refs","private_recipe"))
    interpretations_before=listener.state["symbol_mb_language"]["interpretations"]
    decoded=LW.configured_alphabet_decode_call(listener.state,listener.map,event,1)
    @test decoded["kind"]==7 && decoded["offered"]==Dict(1=>2)
    @test listener.state["symbol_mb_language"]["interpretations"]-interpretations_before==3
    poisoned=deepcopy(event)
    for key in ("kind","offered","processing_inputs");poisoned[key]="private-unreadable";end
    @test LW.configured_alphabet_decode_call(listener.state,listener.map,poisoned,2)==decoded
    @test LW.configured_alphabet_decode_call(unknown.state,unknown.map,poisoned,2)===nothing
    changed_read=LW.configured_alphabet_decode_call(changed.state,changed.map,poisoned,2)
    @test changed_read["kind"]==1 && changed_read["offered"]==Dict(7=>2)
    @test changed_read["processing_inputs"]==Dict(3=>LW.D("input"=>3,"output"=>1))
    reply=LW.D("peer"=>"listener","wanted"=>1,"offered"=>Dict(7=>1),"gradient"=>LW.D("total"=>1.),
        "supply"=>LW.D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120,
            "private_recipe"=>"hidden"),"delivered"=>7)
    projected=LW.configured_alphabet_reply_projection!(listener.state,listener.map,
        speaker.state,speaker.map,reply,event,decoded,3)
    @test projected["wanted"]==1 && projected["delivered"]==7
    @test projected["alphabet_packet"]["delivered_word"]==HW_CHECK_WORD
    @test projected["alphabet_packet"]["wanted_word"]=="かっぱ"
    @test projected["alphabet_packet"]["input_word"]=="もも"
    @test !haskey(projected["supply"],"private_recipe")
    @test projected["owner_reply"]===reply
    @test all(fixture->fixture.memory["pending"]===nothing,(speaker,listener,changed,unknown))
end

function hw_check_world()
    world=LW.world(true);empty!(world.obstacles);ids=collect(LW.IDS)
    owners=Dict(actor=>hw_check_owner(actor;seed=51+index) for (index,actor) in enumerate(ids))
    stores=Dict(actor=>2 for actor in ids)
    for (index,actor) in enumerate(ids)
        world.positions[actor]=((index-1)*.4,0.)
        world.inventory[actor]=1
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    foods=LW.food_resources((typed_food=true,initial_inventory_kinds=[[1] for _ in ids]),
        world,Any[],Int[],0,stores)
    (world=world,ids=ids,owners=owners,stores=stores,foods=foods,
        states=Dict(actor=>owners[actor].state for actor in ids),
        maps=Dict(actor=>owners[actor].map for actor in ids),yaw=Dict(actor=>0. for actor in ids))
end
hw_check_teacher()=LW.configured_processing_teacher_station(
    (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
    HW_CHECK_FACILITIES,(0.,.5);day_us=HW_CHECK_DAY_US)

@testset "teacher sensing and peer meeting preserve complete hiragana forms" begin
    fixture=hw_check_world();actor=first(fixture.ids);owner=fixture.owners[actor]
    teacher=hw_check_teacher()
    LW.configured_alphabet_teacher_setup!(teacher,53;symbol_mb=true)
    LW.configured_processing_teacher_start!(teacher,0)
    LW.configured_processing_teacher_tick!(teacher,0)
    packet=LW.configured_processing_teacher_view(teacher,fixture.world,actor,0.,0;illumination=1.)
    @test packet!==nothing
    teacher_ref,_=LW.configured_symbol_mb_object!(teacher,packet["appearance"])
    LW.symbol_observe!(teacher["symbol_mb_language"]["memory"],"teacher-prior",HW_CHECK_WORD,Dict(teacher_ref=>1.))
    emission=LW.configured_alphabet_teacher_emit!(teacher,0)
    @test emission.text==HW_CHECK_WORD && emission.attention_role=="object"
    @test all(key->!(key in keys(emission)),(:kind,:ref,:payload))
    LW.configured_processing_teaching_begin!(owner.map,0)
    LW.configured_processing_teaching_observe!(owner.map,packet,0)
    @test LW.configured_alphabet_teacher_observe!(owner.state,packet,emission,fixture.world,actor,0;map=owner.map)
    @test !isempty(LW.symbol_distribution(owner.memory,HW_CHECK_WORD))

    meeting=hw_check_world();speaker=first(meeting.ids)
    speaker_ref=hw_check_teach_food!(meeting.owners[speaker],HW_CHECK_WORD,1)
    for participant in meeting.ids
        LW.configured_symbol_meeting_setup!(meeting.states[participant],true)
        meeting.world.positions[participant]=LW.configured_symbol_meeting_target((0.,0.),participant)
    end
    plans=Dict(participant=>LW.D("action"=>"rest","method"=>"symbol_meeting:listen",
        "symbol_speaker"=>speaker) for participant in meeting.ids)
    plans[speaker]=LW.D("action"=>"rest","method"=>"symbol_meeting:show",
        "symbol_day"=>2,"symbol_slot"=>0,"symbol_food_index"=>1)
    for listener in meeting.ids[2:end]
        delta=meeting.world.positions[speaker].-meeting.world.positions[listener]
        meeting.yaw[listener]=LW.wrap_angle(atand(delta[1],delta[2]))
    end
    frame=LW.configured_symbol_meeting_frame(meeting.states,meeting.maps,meeting.world,
        meeting.foods,plans,meeting.yaw,HW_CHECK_DAY_US;illumination=1.)
    @test frame.event.text==HW_CHECK_WORD
    @test Set(keys(frame.event))==Set((:id,:speaker,:text,:us))
    receipts=Dict(participant=>(action="rest",status="performed",method=plans[participant]["method"])
        for participant in meeting.ids)
    @test LW.configured_symbol_meeting_finish!(meeting.states,frame,receipts,HW_CHECK_DAY_US)
    @test !LW.configured_symbol_meeting_finish!(meeting.states,frame,receipts,HW_CHECK_DAY_US)
    for listener in meeting.ids[2:end]
        memory=meeting.owners[listener].memory
        @test !haskey(memory["targets"],speaker_ref)
        @test only(LW.symbol_distribution(memory,HW_CHECK_WORD)).ref!=speaker_ref
    end
end

function hw_check_consensus_tick!(fixture,teacher,now)
    participants=LW.configured_symbol_consensus_prepare!(teacher,fixture.states,fixture.world,now,HW_CHECK_DAY_US)
    plans=Dict{String,Any}()
    for actor in fixture.ids
        plan=LW.configured_symbol_consensus_plan!(teacher,fixture.states[actor],fixture.world,
            actor,fixture.yaw[actor],Any[],now,HW_CHECK_DAY_US;participating=actor in participants)
        plan===nothing || (plans[actor]=plan)
    end
    frame=LW.configured_symbol_consensus_frame(teacher,fixture.states,fixture.maps,
        fixture.world,plans,fixture.yaw,now;illumination=1.)
    receipts=Dict{String,Any}()
    for (actor,plan) in plans
        action=plan["action"]
        action=="scan" && (fixture.yaw[actor]=mod(fixture.yaw[actor]+plan["scan_angle"]+180,360)-180)
        action in ("rest","scan") || error("unexpected local consensus action $action")
        receipts[actor]=(action=action,status="performed",method=plan["method"])
        LW.configured_symbol_consensus_receipt!(fixture.states[actor],plan,"performed",now)
    end
    LW.configured_symbol_consensus_finish!(teacher,fixture.states,frame,receipts,now)
    frame
end

@testset "teacher consensus confirms, announces and restores a four-mora word" begin
    fixture=hw_check_world();teacher=hw_check_teacher()
    for actor in fixture.ids
        hw_check_teach_food!(fixture.owners[actor],"もも",1)
    end
    LW.configured_alphabet_teacher_setup!(teacher,59;symbol_mb=true)
    teacher_ref,_=LW.configured_symbol_mb_object!(teacher,LW.RDLBody.FOOD_APPEARANCE[1])
    LW.symbol_observe!(teacher["symbol_mb_language"]["memory"],"consensus-teacher-prior",HW_CHECK_WORD,Dict(teacher_ref=>1.))
    LW.configured_symbol_consensus_setup!(teacher,fixture.states,true;day_us=HW_CHECK_DAY_US,seed=59)
    control=teacher["symbol_consensus"]
    @test control["word"]==HW_CHECK_WORD
    for actor in fixture.ids
        fixture.world.positions[actor]=LW.configured_symbol_consensus_target(teacher,actor)
    end
    resources=LW.food_snapshot(fixture.foods);frames=Any[]
    for second in 0:25
        frame=hw_check_consensus_tick!(fixture,teacher,HW_CHECK_DAY_US+second*1_000_000)
        frame===nothing || push!(frames,frame)
    end
    @test control["phase"]=="complete"
    @test control["announced"]==Set(fixture.ids)
    @test all(frame->frame.event.text==HW_CHECK_WORD,frames)
    @test any(frame->any(reply->reply.gesture=="point" && reply.text==HW_CHECK_WORD,values(frame.replies)),frames)
    @test LW.food_snapshot(fixture.foods)==resources
    @test LW.configured_symbol_consensus_audit!(teacher)===nothing
    restored=hw_check_roundtrip((fixture=fixture,teacher=teacher))
    for actor in fixture.ids
        @test LW.configured_alphabet_word(fixture.states[actor],fixture.maps[actor],1)==HW_CHECK_WORD
        @test LW.configured_alphabet_word(restored.fixture.states[actor],restored.fixture.maps[actor],1)==HW_CHECK_WORD
        @test LW.symbol_snapshot(fixture.owners[actor].memory)==LW.symbol_snapshot(restored.fixture.owners[actor].memory)
        @test hw_check_rng(fixture.owners[actor].memory)==hw_check_rng(restored.fixture.owners[actor].memory)
        @test !haskey(fixture.owners[actor].memory["targets"],teacher_ref)
    end
end
