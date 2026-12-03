using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

sdc_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
sdc_clone(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
const SDC_SPECS=(("process_food","processing"),("process_food","processed"),("fish","fishing"))
sdc_descriptor(action,outcome)=LW.D("type"=>"action_outcome","action"=>action,"outcome"=>outcome)
sdc_key(action,outcome)=LW.configured_symbol_diary_descriptor_key(sdc_descriptor(action,outcome))
sdc_topic(state,action,outcome)=state["symbol_mb_language"]["diary_topics"]["topics"][sdc_key(action,outcome)]
sdc_memory(state)=state["symbol_mb_language"]["memory"]
function sdc_state(actor=first(LW.IDS);enabled=true,seed=311,profile="hiragana")
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed,word_profile=profile)
    LW.configured_symbol_diary_combinations_setup!(state,enabled)
    state
end
function sdc_episode!(state,id,action,outcome;actor=state["actor"],us=10)
    payload=LW.D("actor"=>actor,"id"=>id,"action"=>action,"outcome"=>outcome,
        "executed_us"=>us,"H"=>3.25,"context"=>LW.D("private_story"=>"DO_NOT_SEND","reward"=>-2.))
    LW.configured_symbol_mb_bind!(state,"episode",id,payload)
end
function sdc_fixture(;missing=nothing)
    states=LW.D();teacher=LW.D("actor"=>"teacher");originals=LW.D()
    daily=Any[LW.D("symbol_diary"=>LW.D()) for _ in 1:3]
    for (index,actor) in enumerate(LW.IDS)
        state=sdc_state(actor;seed=310+index);states[actor]=state
        for day in 1:3
            entries=Any[]
            for (action,outcome) in SDC_SPECS
                actor==missing && outcome=="processed" && continue
                ref=sdc_episode!(state,"episode:$actor:$day:$action:$outcome",action,outcome;us=day*100)
                originals[ref]=sdc_bytes(sdc_memory(state)["targets"][ref])
                LW.configured_symbol_diary_combinations_sync!(state,[ref])
                # A retained earlier diary may have used an atomic nickname.
                # No composed phrase is written, heard, spoken or preconfirmed.
                push!(entries,LW.D("source"=>"diary:$day:$ref","us"=>day*100,"text"=>"むかし",
                    "annotations"=>Any[LW.D("ref"=>ref,"expression"=>"むかし",
                        "terms"=>Any[LW.D("word"=>"むかし","ref"=>ref)])],"unexpressed"=>Any[]))
            end
            daily[day]["symbol_diary"][actor]=LW.D("owner"=>actor,"entries"=>entries,
                "text"=>join([entry["text"] for entry in entries],"\n"))
        end
    end
    LW.configured_symbol_diary_meeting_setup!(teacher,states,true;
        max_topics_per_actor=3,allow_new_combinations=true)
    (;states,teacher,daily,originals)
end
function sdc_propose(presentations,names;profile)
    @test profile=="hiragana"
    @test !occursin("symbol-target",JSON3.write((presentations,names)))
    @test !occursin("DO_NOT_SEND",JSON3.write((presentations,names)))
    @test all(isempty(topic["known_expressions"]) for topic in presentations)
    @test all(length(topic["allowed_compositions"])==1 for topic in presentations)
    proposals=[LW.D("topic_id"=>topic["topic_id"],"word"=>
        topic["descriptor"]["action"]=="fish" ? "つる とちゅう" :
        topic["descriptor"]["outcome"]=="processed" ? "つくる おわり" : "つくる とちゅう")
        for topic in presentations]
    public=LW.configured_symbol_teacher_public(presentations,names;allow_new_combinations=true)
    @test isempty(LW.configured_symbol_teacher_validate(proposals,public.topics,public.names,profile;
        allow_new_combinations=true).errors)
    LW.D("status"=>"validated","proposals"=>proposals,"usage"=>nothing,
        "request_hash"=>"fake-local-only","cache_hit"=>false,"attempts"=>1)
end
sdc_finish(fixture;propose=sdc_propose)=LW.configured_symbol_diary_meeting_finish!(
    fixture.teacher,fixture.states,fixture.daily,3,100;propose)

sdc_checks=@testset "normal diary owner action-stage combinations" begin
    @testset "OFF remains inert; initial teaching is explicit and once only" begin
        state=sdc_state(;enabled=false);before=sdc_bytes(state)
        @test LW.configured_symbol_diary_combinations_setup!(state,false)===nothing
        @test LW.configured_symbol_diary_combinations_sync!(state,["unknown"])===nothing
        @test sdc_bytes(state)==before
        @test !haskey(state["symbol_mb_language"],"diary_combinations")
        ref=sdc_episode!(state,"off","process_food","processed")
        before=sdc_bytes(state)
        @test LW.configured_symbol_diary_topic_ref(state,ref)==ref
        @test LW.configured_symbol_diary_combinations_sync!(state,[ref])===nothing
        @test sdc_bytes(state)==before
        @test_throws ErrorException LW.configured_symbol_diary_combinations_setup!(state,1)
        raw=LW.D("actor"=>"no-memory");before=sdc_bytes(raw)
        @test_throws ErrorException LW.configured_symbol_diary_combinations_setup!(raw,true)
        @test sdc_bytes(raw)==before

        state=sdc_state();memory=sdc_memory(state);initial=state["symbol_mb_language"]["diary_combinations"]
        @test Set(keys(memory["words"]))==Set(["つくる","つる","とちゅう","おわり"])
        @test length(initial["records"])==4
        @test isempty(state["symbol_mb_language"]["diary_topics"]["topics"])
        @test !haskey(memory,"compositions")
        @test all(record["origin"]=="configured_initial_knowledge" for record in initial["records"])
        @test all(link["outcome_samples"]==0 for node in values(memory["words"]) for link in values(node["links"]))
        before=sdc_bytes(state)
        LW.configured_symbol_diary_combinations_setup!(state,true)
        @test sdc_bytes(state)==before
        restored=sdc_clone(state);restored_before=sdc_bytes(restored)
        LW.configured_symbol_diary_combinations_setup!(restored,true)
        @test sdc_bytes(restored)==restored_before
        for node in values(memory["words"]),link in values(node["links"])
            link["active"]=false;link["support"]=0.
        end
        forgotten=sdc_bytes(memory)
        LW.configured_symbol_diary_combinations_setup!(state,false)
        LW.configured_symbol_diary_combinations_setup!(state,true)
        @test sdc_bytes(memory)==forgotten
        english=sdc_state(;profile="english")
        @test all(LW.configured_symbol_teacher_expression_valid(word,"english") for word in keys(sdc_memory(english)["words"]))
    end
    @testset "only retained own supported episodes produce one category composition" begin
        state=sdc_state();memory=sdc_memory(state)
        foreign=sdc_episode!(state,"foreign","process_food","processed";actor="other")
        unsupported=sdc_episode!(state,"walk","walk","performed")
        before=sdc_bytes(state)
        LW.configured_symbol_diary_combinations_sync!(state,[foreign,unsupported,"missing-owner-ref"])
        @test sdc_bytes(state)==before
        refs=[sdc_episode!(state,"process:$i","process_food","processed") for i in 1:3]
        originals=Dict(ref=>sdc_bytes(memory["targets"][ref]) for ref in refs)
        LW.configured_symbol_diary_combinations_sync!(state,refs)
        topic=sdc_topic(state,"process_food","processed")
        @test Set(topic["evidence_refs"])==Set(refs)
        @test length(memory["compositions"])==1
        @test all(!haskey(memory["compositions"],ref) for ref in refs)
        @test all(LW.configured_symbol_diary_topic_ref(state,ref)==topic["ref"] for ref in refs)
        rows=LW.symbol_expression_distribution(memory,"つくる おわり")
        @test length(rows)==1 && only(rows).ref==topic["ref"] && only(rows).probability==1.
        @test all(!haskey(node["links"],topic["ref"]) for node in values(memory["words"]))
        @test all(sdc_bytes(memory["targets"][ref])==originals[ref] for ref in refs)
        before=sdc_bytes(state);LW.configured_symbol_diary_combinations_sync!(state,refs)
        @test sdc_bytes(state)==before
        diary=LW.SymbolDiary.diary_readout(state,[(owner=state["actor"],source="own",us=10,refs=refs)];start_us=0,end_us=100)
        @test diary.text==join(fill("つくる おわり",3)," ")
        @test all(note.meaning_origin=="configured_owner_episode_category" for note in only(diary.entries).annotations)
        @test all(term.origin=="configured_initial_knowledge" for note in only(diary.entries).annotations for term in note.terms)
        @test !diary.learning_applied
        @test sdc_bytes(state)==before
        LW.configured_symbol_diary_combinations_setup!(state,false)
        @test all(LW.configured_symbol_diary_topic_ref(state,ref)==ref for ref in refs)
    end
    @testset "unwritten combinations pass public slots and owner confirmation" begin
        fixture=sdc_fixture();diaries_before=sdc_bytes(fixture.daily)
        for state in values(fixture.states)
            @test !haskey(sdc_memory(state),"phrase_nodes")
            @test all(length(LW.symbol_expression_distribution(sdc_memory(state),word))==1
                for word in ("つくる とちゅう","つくる おわり","つる とちゅう"))
        end
        result=sdc_finish(fixture)
        @test length(result["topics"])==3
        @test all(topic["status"]=="agreed" for topic in result["topics"])
        @test all(Set(topic["adopted_by"])==Set(LW.IDS) for topic in result["topics"])
        @test sdc_bytes(fixture.daily)==diaries_before
        for state in values(fixture.states)
            memory=sdc_memory(state)
            @test memory["pending"]===nothing
            for topic in values(state["symbol_mb_language"]["diary_topics"]["topics"])
                @test all(sdc_bytes(memory["targets"][ref])==fixture.originals[ref] for ref in topic["evidence_refs"])
                @test all(!haskey(node["links"],topic["ref"]) for node in values(memory["words"]))
                @test LW.configured_symbol_agreement_word(state,topic["ref"])!==nothing
            end
        end
        before=sdc_bytes(fixture);@test sdc_finish(fixture)==result;@test sdc_bytes(fixture)==before
        restored=sdc_clone(fixture);before=sdc_bytes(restored)
        @test sdc_finish(restored)==result;@test sdc_bytes(restored)==before
    end
    @testset "missing evidence, forgotten words, and unknown relations cannot confirm" begin
        missing=last(LW.IDS)
        fixture=sdc_fixture(;missing)
        result=sdc_finish(fixture)
        topic=only(filter(topic->topic["descriptor"]["outcome"]=="processed",result["topics"]))
        @test topic["participants"][missing]=="no_own_evidence"
        @test topic["status"]=="deferred" && isempty(topic["adopted_by"])
        for fault in ("forgotten_word","unknown_relation")
            fixture=sdc_fixture();state=fixture.states[missing];memory=sdc_memory(state)
            topic=sdc_topic(state,"process_food","processed")
            if fault=="forgotten_word"
                component_ref=state["symbol_mb_language"]["diary_combinations"]["component_refs"]["completed"]
                memory["words"]["おわり"]["links"][component_ref]["active"]=false
            else
                delete!(memory["compositions"],topic["ref"])
            end
            originals=sdc_bytes(memory["targets"])
            result=sdc_finish(fixture)
            topic=only(filter(topic->topic["descriptor"]["outcome"]=="processed",result["topics"]))
            @test topic["participants"][missing]=="uninterpretable"
            @test topic["status"]=="deferred" && isempty(topic["adopted_by"])
            @test sdc_bytes(memory["targets"])==originals
        end
    end
    @testset "normal day-end adapter composes retained owner examples" begin
        state=sdc_state();actor=state["actor"]
        owner_map=LW.D("actor"=>actor,"food_taste_experiences"=>LW.D())
        general=LW.general_sleep_state()
        for (index,(action,outcome)) in enumerate(SDC_SPECS)
            LW.remember_general!(general,actor,"runtime:$index",action,outcome,
                "own-observed-target","day",index*10;
                context=LW.D("H"=>2.75,"private_story"=>"DO_NOT_SEND"),retain=true)
        end
        LW.configured_symbol_diary_setup!(state,true;name_missing=true)
        originals=sdc_bytes(general);map_before=sdc_bytes(owner_map)
        diary=LW.configured_symbol_diary_finish!(state,owner_map,general,1,100)
        @test diary["status"]=="written"
        @test Set(split(diary["text"],'\n'))==Set(["つくる とちゅう","つくる おわり","つる とちゅう"])
        @test diary["metrics"]["registered_episode_targets"]==3
        @test diary["metrics"]["new_names"]==0
        @test !diary["experience_learning_applied"]
        @test sdc_bytes(general)==originals && sdc_bytes(owner_map)==map_before
        @test length(sdc_memory(state)["compositions"])==3
        @test all(note["meaning_origin"]=="configured_owner_episode_category" for entry in diary["entries"] for note in entry["annotations"])
        @test all(term["origin"]=="configured_initial_knowledge" for entry in diary["entries"] for note in entry["annotations"] for term in note["terms"])
        before=sdc_bytes(state)
        @test LW.configured_symbol_diary_finish!(state,owner_map,general,1,100)==diary
        @test sdc_bytes(state)==before
    end
    @testset "wrong but known stage gets ordinary feedback, never forced correction" begin
        fixture=sdc_fixture();actor=first(LW.IDS);state=fixture.states[actor]
        callback=(presentations,names;profile)->LW.D("status"=>"validated","proposals"=>[
            LW.D("topic_id"=>topic["topic_id"],"word"=>"つくる とちゅう")
            for topic in presentations if topic["descriptor"]["outcome"]=="processed"])
        result=sdc_finish(fixture;propose=callback)
        topic=only(filter(topic->topic["descriptor"]["outcome"]=="processed",result["topics"]))
        @test all(status=="reference_mismatch" for status in values(topic["participants"]))
        @test isempty(topic["confirmed_by"]) && isempty(topic["adopted_by"])
        process_ref=sdc_topic(state,"process_food","processing")["ref"]
        @test sdc_memory(state)["phrase_nodes"]["つくる とちゅう"]["loop"].methods[process_ref].H>0
        @test sdc_memory(state)["pending"]===nothing
    end
end
println("diary combination tests: ",Test.get_test_counts(sdc_checks))
