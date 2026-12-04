using Test, Random, Serialization
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))

# Explicit local initial-familiarity fixtures. Shared author-given nouns are
# initial priors, not sensory observations, shared mutable MBs, tastes or stock.
const SSV_DAY_US = 17_280_000_000
const SSV_FACILITIES = [(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
# Production-wrapper checks need enough unused reviews to cross the current
# configurable floor, rather than assuming the former 30-day duration.
ssv_unused_reviews(memory)=max(3,2+ceil(Int,
    log(LW.SYMBOL_FORGETTING_RULES.minimum_support/maximum(link["support"]
        for node in values(memory["words"]) for link in values(node["links"]))) /
    log(LW.SYMBOL_FORGETTING_RULES.retention)))
ssv_roundtrip(value) = begin
    buffer=IOBuffer(); serialize(buffer,value); seekstart(buffer); deserialize(buffer)
end
ssv_rng(memory) = (naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8)
        for (word,node) in memory["words"]),
    phrases=Dict(text=>rand(deepcopy(node["loop"].rng),UInt64,8)
        for (text,node) in get(memory,"phrase_nodes",LW.D())))
function ssv_owner(actor; profile="hiragana", starter=true, seed=82)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed,word_profile=profile)
    map=LW.mb_map_state(actor)
    LW.configured_symbol_starter_setup!(state,starter)
    (state=state,map=map,memory=state["symbol_mb_language"]["memory"])
end
ssv_teacher() = LW.configured_processing_teacher_station(
    (food_batch_expiry=true,game_proficiency=true,food_aroma=false),
    SSV_FACILITIES,(0.,.5);day_us=SSV_DAY_US)
ssv_word(row,profile) = profile=="hiragana" ? row.hiragana : row.english

@testset "starter components describe six foods without whole-product aliases" begin
    @test Set(row.kind for row in LW.SYMBOL_STARTER_VOCABULARY)==Set((1,3,4,5,7,8))
    @test length(LW.SYMBOL_STARTER_VOCABULARY)==6
    for profile in ("hiragana","english")
        owner=ssv_owner("starter:"*profile;profile)
        channel=owner.state["symbol_mb_language"]
        metadata=channel["starter_vocabulary"]
        @test metadata["enabled"] && metadata["applied"]
        @test metadata["version"]==LW.SYMBOL_STARTER_VOCABULARY_RULES.version
        @test metadata["profile"]==profile
        @test length(channel["kind_refs"])==6
        @test length(owner.memory["words"])==6
        @test length(owner.memory["compositions"])==3
        @test metadata["version"]=="food-composition-v2"
        @test length(metadata["records"])==6
        @test length(metadata["food_expressions"])==6
        @test isempty(owner.memory["observations"])
        @test isempty(owner.memory["completed"])
        @test owner.memory["pending"]===nothing
        @test isempty(LW.trade_request_recall(owner.map))
        @test isempty(get(owner.map,"food_taste_experiences",LW.D()))
        @test isempty(get(get(owner.map,"processing_mb",LW.D()),"relations",LW.D()))
        for (word,node) in owner.memory["words"]
            @test LW.symbol_valid_word(word)
            if profile=="hiragana"
                @test 1<=length(LW.configured_symbol_word_moras(word))<=4
            else
                @test LW.configured_symbol_english_valid_word(word)
            end
            @test all(link->link["support"]==LW.SYMBOL_STARTER_VOCABULARY_RULES.support &&
                !link["used_since_sleep"],values(node["links"]))
        end
        for row in LW.SYMBOL_STARTER_VOCABULARY
            word=ssv_word(row,profile);ref=channel["kind_refs"][row.kind]
            @test LW.symbol_expression_valid(word)
            @test LW.symbol_expression_live(owner.memory,word,ref)
            @test LW.symbol_target_named(owner.memory,ref)
            @test row.appearance==LW.RDLBody.FOOD_APPEARANCE[row.kind]
            @test owner.memory["targets"][ref]===channel["objects"][row.appearance]
            @test channel["objects"][row.appearance]["samples"]==0
            @test isempty(channel["objects"][row.appearance]["taste_sources"])
            if length(split(word))>1
                @test !haskey(owner.memory["words"],word)
                @test all(!haskey(node["links"],ref) for node in values(owner.memory["words"]))
            end
            @test LW.configured_alphabet_word(owner.state,owner.map,row.kind)==word
            @test LW.configured_alphabet_kind(owner.state,owner.map,word)==row.kind
        end
        @test count(record->record["event"]=="configured_starter_name",owner.memory["records"])==6
        snapshot=LW.configured_alphabet_snapshot(owner.state)
        @test snapshot["symbol_mb"]["starter_vocabulary"]["applied"]
    end
end

@testset "ordinary calls and replies use private seeded MBs" begin
    speaker=ssv_owner("speaker");listener=ssv_owner("listener")
    unknown=ssv_owner("unknown";starter=false)
    speaker_map_before=deepcopy(speaker.map);listener_map_before=deepcopy(listener.map)
    event=LW.D("id"=>"starter-call","caller"=>"speaker","kind"=>7,
        "offered"=>Dict(1=>2),"created_us"=>0,"expires_us"=>128_000_000,
        "addressee"=>nothing,"direction"=>"buy",
        "processing_inputs"=>Dict(5=>LW.D("input"=>5,"output"=>7,"private_recipe"=>"hidden")))
    @test LW.configured_alphabet_encode_call!(speaker.state,speaker.map,event,0)
    @test event["alphabet_packet"]["word"]=="やき さかな"
    @test event["alphabet_packet"]["offered"]==[LW.D("word"=>"くだもの","quantity"=>2)]
    @test all(key->!haskey(event["alphabet_packet"],key),("kind","ref","kind_refs","private_recipe"))
    for key in ("kind","offered","processing_inputs");event[key]="private-unreadable";end
    decoded=LW.configured_alphabet_decode_call(listener.state,listener.map,event,1)
    @test decoded["kind"]==7 && decoded["offered"]==Dict(1=>2)
    @test decoded["processing_inputs"]==Dict(5=>LW.D("input"=>5,"output"=>7))
    @test LW.configured_alphabet_decode_call(unknown.state,unknown.map,event,1)===nothing
    @test isempty(unknown.memory["words"])
    reply=LW.D("peer"=>"listener","wanted"=>1,"offered"=>Dict(7=>1),
        "gradient"=>LW.D("total"=>1.),"supply"=>LW.D("input"=>5,"output"=>7,
            "mode"=>"processing","cost"=>.2,"ticks"=>120,"private_recipe"=>"hidden"),"delivered"=>7)
    projected=LW.configured_alphabet_reply_projection!(listener.state,listener.map,
        speaker.state,speaker.map,reply,event,decoded,2)
    @test projected["wanted"]==1 && projected["delivered"]==7
    @test projected["alphabet_packet"]["input_word"]=="さかな"
    @test projected["alphabet_packet"]["output_word"]=="やき さかな"
    @test !haskey(projected["supply"],"private_recipe")
    @test speaker.map==speaker_map_before && listener.map==listener_map_before
    @test isempty(LW.trade_request_recall(speaker.map))
    @test isempty(LW.trade_request_recall(listener.map))
    @test speaker.memory["pending"]===nothing && listener.memory["pending"]===nothing
    @test !haskey(listener.memory["words"],"やき さかな")
    roasted_ref=listener.state["symbol_mb_language"]["kind_refs"][7]
    @test all(!haskey(node["links"],roasted_ref) for node in values(listener.memory["words"]))
    # Knowing the six words does not create another food or resolve a new word.
    @test LW.configured_alphabet_word(speaker.state,speaker.map,2)===nothing
    @test LW.configured_alphabet_word(speaker.state,speaker.map,6)===nothing
    @test LW.configured_alphabet_kind(listener.state,listener.map,"にく")===nothing
    @test !haskey(listener.state["symbol_mb_language"]["kind_refs"],2)
    # Real later taste and a local new name still work through the ordinary bridge.
    LW.food_remember_taste!(speaker.map,2,2,.7,3)
    meat_word=LW.configured_alphabet_word(speaker.state,speaker.map,2)
    @test meat_word!==nothing
    @test LW.configured_alphabet_kind(speaker.state,speaker.map,meat_word)==2
    @test !haskey(listener.state["symbol_mb_language"]["kind_refs"],2)
end

@testset "unknown component or missing composition never becomes raw fish" begin
    missing=ssv_owner("missing-composition")
    fish_ref=missing.state["symbol_mb_language"]["kind_refs"][5]
    roast_ref=missing.state["symbol_mb_language"]["kind_refs"][7]
    delete!(missing.memory["compositions"],roast_ref)
    @test LW.configured_alphabet_kind(missing.state,missing.map,"やき さかな")===nothing
    @test LW.configured_alphabet_kind(missing.state,missing.map,"さかな")==5
    @test !LW.symbol_observe_expression!(missing.memory,"unparsed-product","やき さかな",Dict(roast_ref=>1.))
    @test !haskey(missing.memory["words"],"やき さかな")
    @test all(!haskey(node["links"],roast_ref) for node in values(missing.memory["words"]))
    unknown=ssv_owner("unknown-modifier")
    for link in values(unknown.memory["words"]["やき"]["links"]);link["active"]=false;end
    @test LW.configured_alphabet_kind(unknown.state,unknown.map,"やき さかな")===nothing
    @test LW.configured_alphabet_kind(unknown.state,unknown.map,"さかな")==5
    @test isempty(LW.symbol_distribution(unknown.memory,"ふしぎ さかな"))
    @test !haskey(unknown.memory["words"],"ふしぎ")
end

@testset "old starter checkpoint keeps its original vocabulary version" begin
    owner=ssv_owner("old-starter";starter=false)
    channel=owner.state["symbol_mb_language"]
    ref,_=LW.configured_symbol_mb_object!(owner.state,"roasted_fish")
    channel["kind_refs"][7]=ref
    link=LW.symbol_link!(LW.symbol_node!(owner.memory,"やきうお"),ref)
    link["support"]=2.
    channel["starter_vocabulary"]=LW.D("enabled"=>true,"applied"=>true,
        "version"=>"food-six-v1","profile"=>"hiragana","records"=>Any[])
    restored=ssv_roundtrip(owner)
    before=LW.symbol_snapshot(restored.memory);rng_before=ssv_rng(restored.memory)
    LW.configured_symbol_starter_setup!(restored.state,true)
    @test LW.symbol_snapshot(restored.memory)==before && ssv_rng(restored.memory)==rng_before
    @test restored.state["symbol_mb_language"]["starter_vocabulary"]["version"]=="food-six-v1"
    @test LW.configured_alphabet_word(restored.state,restored.map,7)=="やきうお"
    @test !haskey(restored.memory,"compositions") || isempty(restored.memory["compositions"])
end

@testset "population includes teacher but never shares owner MBs" begin
    ids=collect(LW.IDS)
    states=Dict(actor=>LW.incidental_item_state(actor,84) for actor in ids)
    teacher=ssv_teacher()
    LW.configured_alphabet_population_setup!(states,teacher,ids,84;
        enabled=true,symbol_mb=true,word_profile="hiragana",starter_vocabulary=true)
    owners=[values(states)...,teacher]
    @test length(unique(objectid(owner["symbol_mb_language"]["memory"]) for owner in owners))==length(owners)
    for row in LW.SYMBOL_STARTER_VOCABULARY
        refs=[owner["symbol_mb_language"]["kind_refs"][row.kind] for owner in owners]
        @test length(unique(refs))==length(owners)
        @test all(owner->LW.symbol_name!(owner["symbol_mb_language"]["memory"],
            owner["symbol_mb_language"]["kind_refs"][row.kind])==row.hiragana,owners)
    end
    first_owner=states[first(ids)]
    ref=first_owner["symbol_mb_language"]["kind_refs"][1]
    first_owner["symbol_mb_language"]["memory"]["words"]["くだもの"]["links"][ref]["support"]+=5
    @test all(owner->owner["symbol_mb_language"]["memory"]["words"]["くだもの"]["links"][
        owner["symbol_mb_language"]["kind_refs"][1]]["support"]==2,owners[findall(owner->owner!==first_owner,owners)])
    # The ordinary teacher emitter obtains its noun from the same local relation.
    LW.configured_processing_teacher_start!(teacher,0)
    LW.configured_processing_teacher_tick!(teacher,0)
    emission=LW.configured_alphabet_teacher_emit!(teacher,0)
    @test emission!==nothing && emission.attention_role=="object"
    @test emission.text=="どんぐり"
    # Explicit fixture: the teacher next holds an already prepared fish.
    # This checks utterance generation, not an additional cooking lesson.
    teacher["foods"].inventory[teacher["internal_actor"]][2]=7
    teacher["lesson_index"]=2;teacher["last_tick_us"]=1
    teacher["status"]="before";teacher["symbol_teacher_sequence"]=0
    cooked_emission=LW.configured_alphabet_teacher_emit!(teacher,1)
    @test cooked_emission!==nothing && cooked_emission.attention_role=="object"
    @test cooked_emission.text=="やき さかな"
end

@testset "composite reference repair and requested agreement preserve constituents" begin
    teacher=ssv_owner("phrase-teacher");requester=ssv_owner("phrase-requester")
    peer=ssv_owner("phrase-peer")
    owners=(teacher,requester,peer)
    for owner in owners
        LW.configured_symbol_repair_setup!(owner.state,true;seed=91)
        LW.configured_symbol_requested_meeting_setup!(owner.state,true)
    end
    member_ids=[requester.state["actor"],peer.state["actor"]]
    requester_ref=requester.state["symbol_mb_language"]["kind_refs"][7]
    fish_ref=requester.state["symbol_mb_language"]["kind_refs"][5]
    primitive_before=Dict(word=>LW.symbol_distribution(requester.memory,word)
        for word in keys(requester.memory["words"]))
    utterance=(id="composite-repair",speaker=peer.state["actor"],text="やき さかな",us=1)
    @test LW.configured_symbol_repair_listen!(requester.state,utterance).ref==requester_ref
    issue=LW.configured_symbol_repair_compare!(requester.state,utterance.id,Dict(fish_ref=>1.);now=1)
    @test issue["reason"]=="reference_mismatch"
    @test Dict(word=>LW.symbol_distribution(requester.memory,word)
        for word in keys(requester.memory["words"]))==primitive_before
    @test !haskey(requester.memory["words"]["やき"]["links"],requester_ref)
    # Explicit local interaction opportunities with performed/sensed receipts.
    # No ordinary world timing or participant availability is claimed by fixture.
    display="local-displayed-fish"
    request=LW.D("id"=>"composite-request","speaker"=>requester.state["actor"],
        "addressee"=>teacher.state["actor"],"word"=>"やき さかな","reason"=>"reference_mismatch",
        "us"=>2,"gesture"=>"request_meeting","status"=>"performed","display"=>display)
    sense(observer,source,actor,text,gesture,now)=(observer=observer,source=source,actor=actor,
        text=text,gesture=gesture,us=now,heard=true,visible=true,display=display,appearance="roasted_fish")
    meeting=LW.configured_symbol_requested_meeting_open!(teacher.state,request,
        sense(teacher.state["actor"],request["id"],requester.state["actor"],request["word"],"request_meeting",2);
        members=member_ids,now=2)
    @test meeting!==nothing && meeting["word"]=="やき さかな"
    for owner in (requester,peer)
        actor=owner.state["actor"]
        for now in (3,4)
            presentation=LW.configured_symbol_requested_meeting_presentation(meeting;now)
            plan=LW.configured_symbol_requested_meeting_present!(owner.state,meeting,
                sense(actor,presentation["id"],teacher.state["actor"],meeting["word"],"show",now);now)
            @test plan["gesture"]==(now==3 ? "question" : "point")
            if now==4
                receipt=merge(deepcopy(plan),LW.D("status"=>"performed"))
                reply=LW.configured_symbol_requested_meeting_perform!(owner.state,meeting,plan,receipt;now)
                @test reply!==nothing && reply["status"]=="performed"
                @test LW.configured_symbol_requested_meeting_reply!(teacher.state,meeting,reply,
                    sense(teacher.state["actor"],reply["id"],actor,meeting["word"],"point",now);now)
            end
        end
        ref=owner.state["symbol_mb_language"]["kind_refs"][7]
        @test !haskey(owner.memory["words"],"やき さかな")
        @test all(!haskey(node["links"],ref) for node in values(owner.memory["words"]))
    end
    @test meeting["status"]=="ready"
    announcement=LW.configured_symbol_requested_meeting_announce(teacher.state,meeting;now=5)
    @test announcement!==nothing
    for owner in (requester,peer)
        actor=owner.state["actor"];ref=owner.state["symbol_mb_language"]["kind_refs"][7]
        @test LW.configured_symbol_requested_meeting_hear!(owner.state,announcement,
            sense(actor,announcement["id"],teacher.state["actor"],meeting["word"],"announce",5);now=5)
        @test LW.configured_symbol_agreement_word(owner.state,ref;group=meeting["group"])=="やき さかな"
    end
    # Forgetting one constituent closes the former consent; relearning the word
    # is not a fresh public agreement and cannot resurrect that consent.
    for day in 1:ssv_unused_reviews(requester.memory)
        LW.configured_symbol_mb_sleep!(requester.state,day,day*SSV_DAY_US)
    end
    @test LW.configured_symbol_agreement_word(requester.state,requester_ref;group=meeting["group"])===nothing
    for (word,ref) in (("やき",only(keys(requester.memory["words"]["やき"]["links"]))),("さかな",fish_ref))
        LW.symbol_observe!(requester.memory,"relearn:"*word,word,Dict(ref=>1.))
    end
    @test LW.symbol_expression_live(requester.memory,"やき さかな",requester_ref)
    @test LW.configured_symbol_agreement_word(requester.state,requester_ref;group=meeting["group"])===nothing
end

@testset "starter settings preserve H, RNG, aliases and saved lifecycle" begin
    owner=ssv_owner("restore")
    channel=owner.state["symbol_mb_language"];memory=owner.memory
    fruit_ref=channel["kind_refs"][1];fish_ref=channel["kind_refs"][5]
    LW.symbol_observe!(memory,"own-alias","もも",Dict(fruit_ref=>1.))
    LW.symbol_begin!(memory,"くだもの","wrong-follow-up")
    LW.symbol_feedback!(memory,"wrong-follow-up",Dict(fish_ref=>1.))
    @test only(filter(row->row.ref==fruit_ref,LW.symbol_distribution(memory,"くだもの"))).H>0
    before=LW.symbol_snapshot(memory);rng_before=ssv_rng(memory)
    LW.configured_symbol_starter_setup!(owner.state,true)
    @test LW.symbol_snapshot(memory)==before && ssv_rng(memory)==rng_before
    restored=ssv_roundtrip(owner)
    restored_channel=restored.state["symbol_mb_language"]
    @test restored.memory["targets"][fruit_ref]===restored_channel["objects"][LW.RDLBody.FOOD_APPEARANCE[1]]
    @test restored.memory["targets"][fruit_ref]!==memory["targets"][fruit_ref]
    LW.configured_symbol_starter_setup!(restored.state,true)
    @test LW.symbol_snapshot(restored.memory)==before && ssv_rng(restored.memory)==rng_before
    LW.configured_symbol_starter_setup!(restored.state,false)
    @test !restored_channel["starter_vocabulary"]["enabled"]
    @test LW.symbol_snapshot(restored.memory)==before
    LW.configured_symbol_starter_setup!(restored.state,nothing)
    @test !restored_channel["starter_vocabulary"]["enabled"]
    LW.configured_alphabet_setup!(restored.state,true;symbol_mb=true,word_profile="english")
    LW.configured_symbol_starter_setup!(restored.state,true)
    @test Set(keys(restored.memory["words"]))==Set(keys(memory["words"]))
    @test restored_channel["starter_vocabulary"]["profile"]=="hiragana"
    @test ssv_rng(restored.memory)==rng_before
end

@testset "unused initial names can fade without setup resurrecting them" begin
    owner=ssv_owner("unused")
    for day in 1:ssv_unused_reviews(owner.memory)
        LW.configured_symbol_mb_sleep!(owner.state,day,day*SSV_DAY_US)
    end
    @test all(isempty(LW.symbol_distribution(owner.memory,row.hiragana))
        for row in LW.SYMBOL_STARTER_VOCABULARY)
    before=LW.symbol_snapshot(owner.memory);rng_before=ssv_rng(owner.memory)
    LW.configured_symbol_starter_setup!(owner.state,true)
    LW.configured_symbol_starter_setup!(owner.state,false)
    LW.configured_symbol_starter_setup!(owner.state,true)
    @test LW.symbol_snapshot(owner.memory)==before && ssv_rng(owner.memory)==rng_before
    # The remembered object survives; a later self-name is allowed.
    ref=owner.state["symbol_mb_language"]["kind_refs"][1]
    @test haskey(owner.memory["targets"],ref)
    @test LW.symbol_valid_word(LW.symbol_name!(owner.memory,ref))
end

@testset "opt-in validation and omitted setup preserve old states" begin
    owner=ssv_owner("default";starter=false)
    @test !haskey(owner.state["symbol_mb_language"],"starter_vocabulary")
    before=LW.symbol_snapshot(owner.memory);rng_before=ssv_rng(owner.memory)
    LW.configured_symbol_starter_setup!(owner.state,nothing)
    @test LW.symbol_snapshot(owner.memory)==before
    for invalid in (1,"true",Symbol("true"))
        @test_throws Exception LW.configured_symbol_starter_setup!(owner.state,invalid)
    end
    @test LW.symbol_snapshot(owner.memory)==before && ssv_rng(owner.memory)==rng_before
    legacy=LW.incidental_item_state("legacy",86)
    LW.configured_alphabet_setup!(legacy,true;symbol_mb=false,seed=86)
    @test_throws Exception LW.configured_symbol_starter_setup!(legacy,true)
    ids=collect(LW.IDS);states=Dict(actor=>LW.incidental_item_state(actor,87) for actor in ids)
    teacher=ssv_teacher()
    @test_throws Exception LW.configured_alphabet_population_setup!(states,teacher,ids,87;
        enabled=true,symbol_mb=false,starter_vocabulary=true)
    LW.configured_alphabet_population_setup!(states,teacher,ids,87;
        enabled=true,symbol_mb=true,starter_vocabulary=true)
    snapshots=[LW.symbol_snapshot(owner["symbol_mb_language"]["memory"]) for owner in [values(states)...,teacher]]
    LW.configured_alphabet_population_setup!(states,teacher,ids,999;
        enabled=true,symbol_mb=true)
    @test [LW.symbol_snapshot(owner["symbol_mb_language"]["memory"]) for owner in [values(states)...,teacher]]==snapshots
end
