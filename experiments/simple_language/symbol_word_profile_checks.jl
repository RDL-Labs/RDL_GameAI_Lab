using Test, Random, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Local contract fixtures: explicit observations, teaching frames and meeting
# receipts exercise adapters without a daily planner or long simulation.
const SWP_DAY_US=17_280_000_000
const SWP_FACILITIES=[(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
swp_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
swp_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
swp_rng(memory)=(naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8) for (word,node) in memory["words"]))
function swp_owner(actor;seed=47,word_profile="hiragana")
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed,word_profile)
    (state=state,map=LW.mb_map_state(actor),memory=state["symbol_mb_language"]["memory"])
end
function swp_teach_food!(fixture,word,kind)
    LW.food_remember_taste!(fixture.map,kind,2,.5,0)
    LW.configured_symbol_mb_sync_food!(fixture.state,fixture.map;kind)
    ref=fixture.state["symbol_mb_language"]["kind_refs"][kind]
    for episode in 1:3
        @test LW.symbol_observe!(fixture.memory,"prior:$word:$kind:$episode",word,Dict(ref=>1.))
    end
    ref
end
swp_teacher()=LW.configured_processing_teacher_station(
    (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
    SWP_FACILITIES,(0.,.5);day_us=SWP_DAY_US)

@testset "word profiles select spelling without changing shared recognition" begin
    for profile in ("hiragana",:hiragana,"english",:english)
        @test LW.configured_symbol_word_profile(profile)==String(profile)
    end
    for profile in ("English","ENGLISH"," english","english ","kana","",:unknown,1,true,nothing)
        @test_throws Exception LW.configured_symbol_word_profile(profile)
    end
    for (word,syllables) in (("a",1),("brin",1),("plom",1),("fesh",1),
            ("brinbrin",2),("brinbrinbrin",3),("brinbrinbrinbrin",4))
        @test LW.configured_symbol_english_syllable_count(word)==syllables
        @test join(LW.configured_symbol_english_syllables(word))==word
        @test LW.configured_symbol_english_valid_word(word)
        @test LW.symbol_valid_word(word)
        @test LW.configured_symbol_mora_count(word)===nothing
    end
    for word in ("", "brn", "brinbrinbrinbrinbrin", "Brin", "BRIN", "brin ",
            "brin\n", "b rin", "brin!", "brin1", "brin-brin", "brin'brin", "brín", "brinもも")
        @test LW.configured_symbol_english_syllables(word)===nothing
        @test !LW.configured_symbol_english_valid_word(word)
        @test !LW.symbol_valid_word(word)
    end
    for word in ("もも","きゃきゅきょしゅ","A","Z")
        @test LW.symbol_valid_word(word)
        @test LW.configured_symbol_english_syllable_count(word)===nothing
    end
    for value in (nothing,1,true,:brin,['b','r','i','n'])
        @test !LW.configured_symbol_english_valid_word(value)
        @test !LW.symbol_valid_word(value)
    end
end

@testset "English coinage is bounded and reproducible; default kana keeps its RNG stream" begin
    english_rng=MersenneTwister(419);english_replay=MersenneTwister(419)
    english_words=[LW.configured_symbol_new_word(english_rng,word->false;profile="english") for _ in 1:512]
    @test english_words==[LW.configured_symbol_new_word(english_replay,word->false;profile=:english) for _ in 1:512]
    @test all(word->occursin(r"^[a-z]+$",word),english_words)
    @test all(word->LW.configured_symbol_english_syllable_count(word) in 1:4,english_words)
    @test Set(LW.configured_symbol_english_syllable_count.(english_words))==Set(1:4)
    @test length(unique(english_words))>26
    attempts=Ref(0)
    exhausted=LW.configured_symbol_new_word(MersenneTwister(420),word->begin
        attempts[]+=1;true
    end;profile="english")
    @test attempts[]==16
    @test LW.configured_symbol_english_valid_word(exhausted)

    default_rng=MersenneTwister(421);explicit_rng=MersenneTwister(421);old_rng=MersenneTwister(421)
    for _ in 1:128
        # The previous generator drew the length once then one kana candidate.
        old_word=LW.configured_symbol_word_candidate(old_rng,rand(old_rng,1:4))
        @test LW.configured_symbol_new_word(default_rng,word->false)==old_word
        @test LW.configured_symbol_new_word(explicit_rng,word->false;profile=:hiragana)==old_word
    end
    @test rand(default_rng,UInt64,8)==rand(explicit_rng,UInt64,8)==rand(old_rng,UInt64,8)
    invalid_rng=MersenneTwister(422);invalid_rng_before=copy(invalid_rng);predicate_calls=Ref(0)
    @test_throws Exception LW.configured_symbol_new_word(invalid_rng,word->begin
        predicate_calls[]+=1;false
    end;profile="unknown")
    @test predicate_calls[]==0
    @test rand(invalid_rng,UInt64,8)==rand(invalid_rng_before,UInt64,8)
end

@testset "profile switches preserve known forms, MB identity, H and pending trials" begin
    owner=swp_owner("profile-owner")
    kana_ref=swp_teach_food!(owner,"もも",1)
    english_ref=swp_teach_food!(owner,"brin",7)
    correction_ref,_=LW.configured_symbol_mb_object!(owner.state,"visible-correction")
    trial=LW.symbol_begin!(owner.memory,"もも","prior-correction")
    @test LW.symbol_feedback!(owner.memory,trial.source,Dict(correction_ref=>1.))
    @test only(filter(row->row.ref==kana_ref,LW.symbol_distribution(owner.memory,"もも"))).H>0
    pending=LW.symbol_begin!(owner.memory,"brin","pending-across-switch")
    memory_before=deepcopy(owner.memory);rng_before=swp_rng(owner.memory)
    kana_payload=owner.memory["targets"][kana_ref]
    english_payload=owner.memory["targets"][english_ref]
    LW.configured_alphabet_setup!(owner.state,true;symbol_mb=true,seed=999,word_profile=:english)
    @test owner.state["symbol_mb_language"]["memory"]===owner.memory
    @test owner.memory["word_profile"]=="english"
    @test owner.memory["seed"]==47
    @test owner.memory["pending"]==pending
    @test owner.memory["targets"][kana_ref]===kana_payload
    @test owner.memory["targets"][english_ref]===english_payload
    @test swp_rng(owner.memory)==rng_before
    memory_before["word_profile"]="english"
    @test LW.symbol_snapshot(owner.memory)==LW.symbol_snapshot(memory_before)
    @test LW.symbol_name!(owner.memory,kana_ref)=="もも"
    @test LW.symbol_name!(owner.memory,english_ref)=="brin"
    @test LW.symbol_feedback!(owner.memory,pending.source,nothing)
    fresh_english_ref=LW.symbol_register!(owner.memory,"profile-owner:new-english",LW.D("observed"=>true))
    english_word=LW.symbol_name!(owner.memory,fresh_english_ref)
    @test LW.configured_symbol_english_valid_word(english_word)
    LW.configured_alphabet_setup!(owner.state,true;symbol_mb=true)
    LW.configured_symbol_mb_setup!(owner.state,true)
    @test owner.memory["word_profile"]=="english"
    @test LW.configured_alphabet_snapshot(owner.state)["word_profile"]=="english"
    @test LW.symbol_snapshot(owner.memory)["word_profile"]=="english"

    restored=swp_roundtrip(owner)
    @test restored.memory["word_profile"]=="english"
    @test restored.memory["targets"][kana_ref]===restored.state["symbol_mb_language"]["objects"][LW.RDLBody.FOOD_APPEARANCE[1]]
    for fixture in (owner,restored)
        next_ref=LW.symbol_register!(fixture.memory,"profile-owner:resume",LW.D("observed"=>true))
        LW.symbol_name!(fixture.memory,next_ref)
        LW.configured_alphabet_setup!(fixture.state,true;symbol_mb=true,word_profile="hiragana")
        kana_new_ref=LW.symbol_register!(fixture.memory,"profile-owner:new-kana",LW.D("observed"=>true))
        @test LW.configured_symbol_mora_count(LW.symbol_name!(fixture.memory,kana_new_ref)) in 1:4
        @test LW.symbol_name!(fixture.memory,english_ref)=="brin"
        @test LW.symbol_name!(fixture.memory,fresh_english_ref)==english_word
    end
    @test LW.symbol_snapshot(owner.memory)==LW.symbol_snapshot(restored.memory)
    @test swp_rng(owner.memory)==swp_rng(restored.memory)
end

@testset "old checkpoints default to kana and invalid setups do not mutate" begin
    old_memory=LW.symbol_memory("old-owner";seed=423)
    delete!(old_memory,"word_profile")
    old_ref=LW.symbol_register!(old_memory,"old-owner:object",LW.D("observed"=>true))
    @test LW.configured_symbol_mora_count(LW.symbol_name!(old_memory,old_ref)) in 1:4
    @test LW.symbol_snapshot(old_memory)["word_profile"]=="hiragana"
    old_owner=swp_owner("old-setup")
    delete!(old_owner.memory,"word_profile")
    delete!(old_owner.state["alphabet_language"],"word_profile")
    LW.configured_alphabet_setup!(old_owner.state,true;symbol_mb=true)
    @test old_owner.memory["word_profile"]=="hiragana"
    @test old_owner.state["alphabet_language"]["word_profile"]=="hiragana"
    teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(teacher,424;symbol_mb=true,word_profile="english")
    LW.configured_alphabet_teacher_setup!(teacher,999;symbol_mb=true)
    @test teacher["alphabet_teacher"]["word_profile"]=="english"
    @test teacher["symbol_mb_language"]["memory"]["word_profile"]=="english"
    for profile in ("unknown","English",1,true)
        state_before=swp_bytes(old_owner.state);teacher_before=swp_bytes(teacher)
        @test_throws Exception LW.symbol_memory("invalid";word_profile=profile)
        @test_throws Exception LW.configured_alphabet_setup!(old_owner.state,true;symbol_mb=true,word_profile=profile)
        @test swp_bytes(old_owner.state)==state_before
        @test_throws Exception LW.configured_symbol_mb_setup!(old_owner.state,true;word_profile=profile)
        @test swp_bytes(old_owner.state)==state_before
        @test_throws Exception LW.configured_alphabet_teacher_setup!(teacher,1;symbol_mb=true,word_profile=profile)
        @test swp_bytes(teacher)==teacher_before
    end
end

@testset "normal population setup applies one profile without distributing vocabulary" begin
    ids=collect(LW.IDS)
    states=Dict(actor=>LW.incidental_item_state(actor,425) for actor in ids)
    teacher=swp_teacher()
    LW.configured_alphabet_population_setup!(states,teacher,ids,425;
        enabled=true,symbol_mb=true,word_profile=:english)
    all_states=[values(states)...,teacher]
    @test all(state->state["symbol_mb_language"]["memory"]["word_profile"]=="english",all_states)
    @test all(state->isempty(state["symbol_mb_language"]["memory"]["words"]),all_states)
    @test length(unique(objectid(state["symbol_mb_language"]["memory"]) for state in all_states))==length(all_states)
    for state in all_states
        memory=state["symbol_mb_language"]["memory"]
        ref=LW.symbol_register!(memory,state["actor"]*":local-target",LW.D("observed"=>true))
        @test LW.configured_symbol_english_valid_word(LW.symbol_name!(memory,ref))
    end
    before=swp_bytes((states,teacher))
    @test_throws Exception LW.configured_alphabet_population_setup!(states,teacher,ids,425;
        enabled=true,symbol_mb=true,word_profile="not-a-profile")
    @test swp_bytes((states,teacher))==before
    LW.configured_alphabet_population_setup!(states,teacher,ids,999;enabled=true,symbol_mb=true)
    @test swp_bytes((states,teacher))==before
    names_before=[Set(keys(state["symbol_mb_language"]["memory"]["words"])) for state in all_states]
    LW.configured_alphabet_population_setup!(states,teacher,ids,999;
        enabled=true,symbol_mb=true,word_profile="hiragana")
    @test all(state->state["symbol_mb_language"]["memory"]["word_profile"]=="hiragana",all_states)
    @test [Set(keys(state["symbol_mb_language"]["memory"]["words"])) for state in all_states]==names_before
end

@testset "mixed profiles interpret camp calls and replies only from private experience" begin
    speaker=swp_owner("speaker";word_profile="english")
    listener=swp_owner("listener");changed=swp_owner("changed")
    unknown=swp_owner("unknown";word_profile="english")
    for fixture in (speaker,listener), (word,kind) in (("brin",7),("もも",1),("plom",5))
        swp_teach_food!(fixture,word,kind)
    end
    for (word,kind) in (("brin",1),("もも",7),("plom",3))
        swp_teach_food!(changed,word,kind)
    end
    # Even an English-profile listener that knows the object does not know its name.
    LW.food_remember_taste!(unknown.map,7,2,.5,0)
    LW.configured_symbol_mb_sync_food!(unknown.state,unknown.map;kind=7)
    @test LW.configured_alphabet_kind(unknown.state,unknown.map,"brin")===nothing
    @test isempty(unknown.memory["words"])
    event=LW.D("id"=>"mixed-call","caller"=>"speaker","kind"=>7,"offered"=>Dict(1=>2),
        "created_us"=>0,"expires_us"=>128_000_000,"addressee"=>nothing,"direction"=>"buy",
        "processing_inputs"=>Dict(5=>LW.D("input"=>5,"output"=>7,"private_recipe"=>"hidden")))
    @test LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,0)
    @test event["alphabet_packet"]["word"]=="brin"
    @test event["alphabet_packet"]["offered"]==[LW.D("word"=>"もも","quantity"=>2)]
    @test event["alphabet_packet"]["processing"]==[LW.D("input_word"=>"plom","output_word"=>"brin")]
    @test all(key->!haskey(event["alphabet_packet"],key),("ref","refs","kind_refs","private_recipe"))
    for key in ("kind","offered","processing_inputs");event[key]="private-unreadable";end
    decoded=LW.configured_alphabet_decode_call(listener.state,listener.map,event,1)
    @test decoded["kind"]==7 && decoded["offered"]==Dict(1=>2)
    changed_read=LW.configured_alphabet_decode_call(changed.state,changed.map,event,1)
    @test changed_read["kind"]==1 && changed_read["offered"]==Dict(7=>2)
    @test changed_read["processing_inputs"]==Dict(3=>LW.D("input"=>3,"output"=>1))
    @test LW.configured_alphabet_decode_call(unknown.state,unknown.map,event,1)===nothing
    @test isempty(unknown.memory["words"])
    reply=LW.D("peer"=>"listener","wanted"=>1,"offered"=>Dict(7=>1),"gradient"=>LW.D("total"=>1.),
        "supply"=>LW.D("input"=>5,"output"=>7,"mode"=>"processing","cost"=>.2,"ticks"=>120,
            "private_recipe"=>"hidden"),"delivered"=>7)
    projected=LW.configured_alphabet_reply_projection!(listener.state,listener.map,
        speaker.state,speaker.map,reply,event,decoded,2)
    @test projected["wanted"]==1 && projected["delivered"]==7
    @test projected["alphabet_packet"]["delivered_word"]=="brin"
    @test projected["alphabet_packet"]["wanted_word"]=="もも"
    @test projected["alphabet_packet"]["input_word"]=="plom"
    @test projected["owner_reply"]===reply
    @test !haskey(projected["supply"],"private_recipe")
    @test all(fixture->fixture.memory["pending"]===nothing,(speaker,listener,changed,unknown))
end

function swp_world()
    world=LW.world(true);empty!(world.obstacles);ids=collect(LW.IDS)
    owners=Dict(actor=>swp_owner(actor;seed=430+index) for (index,actor) in enumerate(ids))
    for (index,actor) in enumerate(ids)
        world.positions[actor]=((index-1)*.4,0.)
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    (world=world,ids=ids,owners=owners,states=Dict(actor=>owners[actor].state for actor in ids),
        maps=Dict(actor=>owners[actor].map for actor in ids),yaw=Dict(actor=>0. for actor in ids))
end
function swp_consensus_tick!(fixture,teacher,now)
    participants=LW.configured_symbol_consensus_prepare!(teacher,fixture.states,fixture.world,now,SWP_DAY_US)
    plans=Dict{String,Any}()
    for actor in fixture.ids
        plan=LW.configured_symbol_consensus_plan!(teacher,fixture.states[actor],fixture.world,
            actor,fixture.yaw[actor],Any[],now,SWP_DAY_US;participating=actor in participants)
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

@testset "English teacher names are observed and agreed by kana-profile learners" begin
    fixture=swp_world();actor=first(fixture.ids);owner=fixture.owners[actor]
    teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(teacher,441;symbol_mb=true,word_profile="english")
    LW.configured_processing_teacher_start!(teacher,0)
    LW.configured_processing_teacher_tick!(teacher,0)
    packet=LW.configured_processing_teacher_view(teacher,fixture.world,actor,0.,0;illumination=1.)
    emission=LW.configured_alphabet_teacher_emit!(teacher,0)
    @test packet!==nothing && emission!==nothing
    @test LW.configured_symbol_english_valid_word(emission.text)
    @test all(key->!(key in keys(emission)),(:kind,:ref,:payload))
    @test isempty(owner.memory["words"])
    LW.configured_processing_teaching_begin!(owner.map,0)
    LW.configured_processing_teaching_observe!(owner.map,packet,0)
    @test LW.configured_alphabet_teacher_observe!(owner.state,packet,emission,fixture.world,actor,0;map=owner.map)
    @test !isempty(LW.symbol_distribution(owner.memory,emission.text))
    @test owner.memory["word_profile"]=="hiragana"

    meeting=swp_world();meeting_teacher=swp_teacher()
    for participant in meeting.ids;swp_teach_food!(meeting.owners[participant],"もも",1);end
    LW.configured_alphabet_teacher_setup!(meeting_teacher,442;symbol_mb=true,word_profile="english")
    LW.configured_symbol_consensus_setup!(meeting_teacher,meeting.states,true;day_us=SWP_DAY_US,seed=442)
    control=meeting_teacher["symbol_consensus"];agreed_word=control["word"]
    @test LW.configured_symbol_english_valid_word(agreed_word)
    for participant in meeting.ids
        meeting.world.positions[participant]=LW.configured_symbol_consensus_target(meeting_teacher,participant)
    end
    frames=Any[]
    for second in 0:25
        frame=swp_consensus_tick!(meeting,meeting_teacher,SWP_DAY_US+second*1_000_000)
        frame===nothing || push!(frames,frame)
    end
    @test control["phase"]=="complete"
    @test control["announced"]==Set(meeting.ids)
    @test !isempty(frames) && all(frame->frame.event.text==agreed_word,frames)
    @test any(frame->any(reply->reply.gesture=="point" && reply.text==agreed_word,values(frame.replies)),frames)
    @test LW.configured_symbol_consensus_audit!(meeting_teacher)===nothing
    for participant in meeting.ids
        @test meeting.owners[participant].memory["word_profile"]=="hiragana"
        @test LW.configured_alphabet_word(meeting.states[participant],meeting.maps[participant],1)==agreed_word
        @test haskey(meeting.owners[participant].memory["words"],"もも")
    end
end

@testset "legacy teacher switching preserves production and adapters inherit stored profiles" begin
    legacy_teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(legacy_teacher,451;word_profile="english")
    LW.configured_processing_teacher_start!(legacy_teacher,0)
    LW.configured_processing_teacher_tick!(legacy_teacher,0)
    english_emission=LW.configured_alphabet_teacher_emit!(legacy_teacher,0)
    @test LW.configured_symbol_english_valid_word(english_emission.text)
    @test !LW.configured_symbol_mb_enabled(legacy_teacher)
    legacy_memory=legacy_teacher["alphabet_teacher"]
    production_before=deepcopy(legacy_memory["production"])
    naming_rng_before=rand(deepcopy(legacy_memory["rng"]),UInt64,8)
    LW.configured_alphabet_teacher_setup!(legacy_teacher,999;word_profile="hiragana")
    @test legacy_teacher["alphabet_teacher"]===legacy_memory
    @test legacy_memory["word_profile"]=="hiragana"
    @test legacy_memory["production"]==production_before
    @test rand(deepcopy(legacy_memory["rng"]),UInt64,8)==naming_rng_before
    @test LW.configured_alphabet_teacher_emit!(legacy_teacher,0).text==english_emission.text
    @test rand(deepcopy(legacy_memory["rng"]),UInt64,8)==naming_rng_before
    # Fixture selects another object already in the teacher's own lesson stock.
    legacy_teacher["lesson_index"]=2
    @test LW.configured_symbol_mora_count(LW.configured_alphabet_teacher_emit!(legacy_teacher,0).text) in 1:4
    @test all(legacy_memory["production"][appearance]==word for (appearance,word) in production_before)

    mb_teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(mb_teacher,452;symbol_mb=true,word_profile="hiragana")
    LW.configured_processing_teacher_start!(mb_teacher,0)
    LW.configured_processing_teacher_tick!(mb_teacher,0)
    mb_emission=LW.configured_alphabet_teacher_emit!(mb_teacher,0)
    @test LW.configured_symbol_mora_count(mb_emission.text) in 1:4
    mb_memory=mb_teacher["symbol_mb_language"]["memory"]
    mb_before=swp_bytes(mb_memory)
    LW.configured_alphabet_teacher_setup!(mb_teacher,999;symbol_mb=false,word_profile="english")
    @test !LW.configured_symbol_mb_enabled(mb_teacher)
    @test mb_teacher["symbol_mb_language"]["memory"]===mb_memory
    @test swp_bytes(mb_memory)==mb_before
    legacy_emission=LW.configured_alphabet_teacher_emit!(mb_teacher,0)
    @test LW.configured_symbol_english_valid_word(legacy_emission.text)
    @test !(:attention_role in keys(legacy_emission))
    @test swp_bytes(mb_memory)==mb_before
    LW.configured_alphabet_teacher_setup!(mb_teacher,999;symbol_mb=true)
    @test LW.configured_symbol_mb_enabled(mb_teacher)
    @test mb_teacher["symbol_mb_language"]["memory"]===mb_memory
    @test mb_memory["word_profile"]=="english"
    @test haskey(mb_memory["words"],mb_emission.text)

    owner_state=LW.incidental_item_state("legacy-owner",453)
    LW.configured_alphabet_setup!(owner_state,true;word_profile="english")
    legacy_evidence=owner_state["alphabet_language"]["evidence"]
    LW.configured_alphabet_setup!(owner_state,true;symbol_mb=true)
    @test owner_state["symbol_mb_language"]["memory"]["word_profile"]=="english"
    @test owner_state["alphabet_language"]["evidence"]===legacy_evidence
    inherited_teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(inherited_teacher,454;word_profile="english")
    LW.configured_alphabet_teacher_setup!(inherited_teacher,999;symbol_mb=true)
    @test inherited_teacher["symbol_mb_language"]["memory"]["word_profile"]=="english"

    old_teacher=swp_teacher()
    LW.configured_alphabet_teacher_setup!(old_teacher,455)
    delete!(old_teacher["alphabet_teacher"],"word_profile")
    LW.configured_processing_teacher_start!(old_teacher,0)
    LW.configured_processing_teacher_tick!(old_teacher,0)
    @test LW.configured_symbol_mora_count(LW.configured_alphabet_teacher_emit!(old_teacher,0).text) in 1:4
    old_production=deepcopy(old_teacher["alphabet_teacher"]["production"])
    LW.configured_alphabet_teacher_setup!(old_teacher,999)
    @test old_teacher["alphabet_teacher"]["word_profile"]=="hiragana"
    @test old_teacher["alphabet_teacher"]["production"]==old_production
end
