using Test, Random, Serialization
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))

# Explicit local initial-familiarity fixtures. Shared author-given nouns are
# initial priors, not sensory observations, shared mutable MBs, tastes or stock.
const SSV_DAY_US = 17_280_000_000
const SSV_FACILITIES = [(id=1,x=0.,z=.5,work_radius=1.25,height=1.,radius=.2,
    color="brown",processing_kinds=[3,5])]
ssv_roundtrip(value) = begin
    buffer=IOBuffer(); serialize(buffer,value); seekstart(buffer); deserialize(buffer)
end
ssv_rng(memory) = (naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8)
        for (word,node) in memory["words"]))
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

@testset "starter vocabulary is six explicit initial owner relations" begin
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
        @test isempty(owner.memory["observations"])
        @test isempty(owner.memory["completed"])
        @test owner.memory["pending"]===nothing
        @test isempty(LW.trade_request_recall(owner.map))
        @test isempty(get(owner.map,"food_taste_experiences",LW.D()))
        @test isempty(get(get(owner.map,"processing_mb",LW.D()),"relations",LW.D()))
        for row in LW.SYMBOL_STARTER_VOCABULARY
            word=ssv_word(row,profile);ref=channel["kind_refs"][row.kind]
            @test LW.symbol_valid_word(word)
            if profile=="hiragana"
                @test 1<=length(LW.configured_symbol_word_moras(word))<=4
            else
                @test LW.configured_symbol_english_valid_word(word)
            end
            @test row.appearance==LW.RDLBody.FOOD_APPEARANCE[row.kind]
            @test owner.memory["targets"][ref]===channel["objects"][row.appearance]
            @test channel["objects"][row.appearance]["samples"]==0
            @test isempty(channel["objects"][row.appearance]["taste_sources"])
            link=owner.memory["words"][word]["links"][ref]
            @test link["support"]==LW.SYMBOL_STARTER_VOCABULARY_RULES.support
            @test !link["used_since_sleep"]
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
    @test event["alphabet_packet"]["word"]=="やきうお"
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
    @test projected["alphabet_packet"]["input_word"]=="なまうお"
    @test !haskey(projected["supply"],"private_recipe")
    @test speaker.map==speaker_map_before && listener.map==listener_map_before
    @test isempty(LW.trade_request_recall(speaker.map))
    @test isempty(LW.trade_request_recall(listener.map))
    @test speaker.memory["pending"]===nothing && listener.memory["pending"]===nothing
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
    for day in 1:30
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
