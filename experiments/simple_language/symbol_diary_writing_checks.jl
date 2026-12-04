using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# Explicit owner-local test vocabulary and H values. This fixture tests writing
# and the common sleep review, not natural word acquisition or a full LW run.
sdw_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
sdw_clone(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
sdw_memory(state)=state["symbol_mb_language"]["memory"]
function sdw_owner(actor="writing-owner")
    state=LW.incidental_item_state(actor,413)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=413)
    state
end
function sdw_target!(state,key;domain="object")
    LW.configured_symbol_mb_bind!(state,domain,key,LW.D("owner"=>state["actor"],
        "observed_feature"=>key,"H"=>3.25,"reward"=>-.5,"unknown_reason"=>nothing))
end
function sdw_lexeme!(state,word,ref;support=2.)
    memory=sdw_memory(state);node=LW.symbol_node!(memory,word)
    link=LW.symbol_link!(node,ref)
    link["support"]=support;link["outcome_sum"]=.25;link["outcome_samples"]=2
    node["loop"].methods[ref]=LW.MethodNode(.25,2.,0,.75,2,.5)
    nothing
end
function sdw_fixture()
    state=sdw_owner();memory=sdw_memory(state)
    fruit=sdw_target!(state,"fruit")
    other=sdw_target!(state,"same-spelling-other-meaning")
    action=sdw_target!(state,"process";domain="action")
    stage=sdw_target!(state,"completed";domain="stage")
    whole=sdw_target!(state,"own-completed-example";domain="episode")
    sdw_lexeme!(state,"くだもの",fruit)
    sdw_lexeme!(state,"くだもの",other)
    sdw_lexeme!(state,"み",fruit;support=1.)
    sdw_lexeme!(state,"つくる",action)
    sdw_lexeme!(state,"おわり",stage)
    LW.symbol_composition!(memory,whole,[action,stage])
    phrase=LW.symbol_expression_node!(memory,"つくる おわり")
    phrase["loop"].methods[whole]=LW.MethodNode(1.75,2.,0,.5,1,.75)
    (;state,fruit,other,action,stage,whole)
end
sdw_experiences(fixture,day=1;refs=[fixture.fruit,fixture.whole])=
    [(owner=fixture.state["actor"],source="own-memory:$day",us=(day-1)*100+30,refs=refs)]
sdw_written(memory)=filter(record->get(record,"role",nothing)=="written" &&
    get(record,"event",nothing) in ("name_used","expression_used"),memory["records"])
sdw_supports(memory)=Dict((word,ref)=>link["support"] for (word,node) in memory["words"] for (ref,link) in node["links"])
sdw_outcomes(memory)=Dict((word,ref)=>(link["outcome_sum"],link["outcome_samples"])
    for (word,node) in memory["words"] for (ref,link) in node["links"])
function sdw_evidence_bytes(memory)
    sdw_bytes((targets=memory["targets"],rng=memory["rng"],
        word_loops=Dict(word=>node["loop"] for (word,node) in memory["words"]),
        phrase_nodes=get(memory,"phrase_nodes",LW.D()),
        compositions=get(memory,"compositions",LW.D()),outcomes=sdw_outcomes(memory),
        completed=memory["completed"],pending=memory["pending"]))
end
sdw_write(fixture,day=1;kwargs...)=LW.SymbolDiary.diary_write!(fixture.state,sdw_experiences(fixture,day);
    start_us=(day-1)*100,end_us=day*100,kwargs...)
# Let an unused support-2 alias cross the configured floor. The writing/use
# contract stays the same when the production sleep-retention rate changes.
const SDW_SLEEP_CYCLES=max(20,2+ceil(Int,
    log(LW.SYMBOL_FORGETTING_RULES.minimum_support/2.)/log(LW.SYMBOL_FORGETTING_RULES.retention)))

sdw_checks=@testset "diary writing marks lexical use without experience relearning" begin
    @testset "default-rate writing/sleep cycles preserve chosen words, not every alias" begin
        fixture=sdw_fixture();memory=sdw_memory(fixture.state)
        evidence_before=sdw_evidence_bytes(memory)
        original_payloads=copy(memory["targets"])
        for day in 1:SDW_SLEEP_CYCLES
            supports_before=sdw_supports(memory)
            diary=sdw_write(fixture,day)
            @test diary.text=="くだもの つくる おわり"
            @test diary.vocabulary_use_applied
            @test diary.vocabulary_use_counts==(expressions=2,word_links=3)
            @test !diary.learning_applied && !diary.experience_learning_applied
            @test sdw_supports(memory)==supports_before
            @test sdw_evidence_bytes(memory)==evidence_before
            @test all(memory["targets"][ref]===payload for (ref,payload) in original_payloads)
            @test memory["words"]["くだもの"]["links"][fixture.fruit]["used_since_sleep"]
            @test memory["words"]["つくる"]["links"][fixture.action]["used_since_sleep"]
            @test memory["words"]["おわり"]["links"][fixture.stage]["used_since_sleep"]
            @test !memory["words"]["み"]["links"][fixture.fruit]["used_since_sleep"]
            @test !memory["words"]["くだもの"]["links"][fixture.other]["used_since_sleep"]
            review=LW.symbol_sleep_forget!(memory,day)
            @test review.applied && review.retained==3
            @test all(memory["words"][word]["links"][ref]["support"]==2. &&
                LW.symbol_link_active(memory["words"][word]["links"][ref])
                for (word,ref) in (("くだもの",fixture.fruit),("つくる",fixture.action),("おわり",fixture.stage)))
        end
        @test !LW.symbol_link_active(memory["words"]["み"]["links"][fixture.fruit])
        @test !LW.symbol_link_active(memory["words"]["くだもの"]["links"][fixture.other])
        @test sdw_evidence_bytes(memory)==evidence_before
        @test !haskey(memory["words"]["つくる"]["links"],fixture.whole)
        @test !haskey(memory["words"]["おわり"]["links"],fixture.whole)
        @test any(record["event"]=="expression_used" && record["ref"]==fixture.whole for record in sdw_written(memory))
    end
    @testset "period replay cannot renew use after sleep or serialization" begin
        fixture=sdw_fixture();memory=sdw_memory(fixture.state)
        diary=sdw_write(fixture)
        @test diary.vocabulary_use_applied
        after=sdw_bytes(fixture.state)
        replay=sdw_write(fixture)
        @test !replay.vocabulary_use_applied
        @test replay.vocabulary_use_counts==(expressions=0,word_links=0)
        @test replay.text==diary.text && sdw_bytes(fixture.state)==after
        LW.symbol_sleep_forget!(memory,1)
        after_sleep=sdw_bytes(fixture.state)
        @test !sdw_write(fixture).vocabulary_use_applied
        @test sdw_bytes(fixture.state)==after_sleep
        restored=sdw_clone(fixture);restored_before=sdw_bytes(restored.state)
        @test !sdw_write(restored).vocabulary_use_applied
        @test sdw_bytes(restored.state)==restored_before
        restored_memory=sdw_memory(restored.state)
        @test all(!link["used_since_sleep"] for node in values(restored_memory["words"]) for link in values(node["links"]))
        @test sdw_write(restored,2).vocabulary_use_applied
        @test restored_memory["words"]["つくる"]["links"][restored.action]["used_since_sleep"]

        forgotten=sdw_fixture();sdw_write(forgotten)
        # Accelerated forgotten-state fixture; replay must not restore a word.
        for day in 1:2;LW.symbol_sleep_forget!(sdw_memory(forgotten.state),day;retention=.01);end
        forgotten_before=sdw_bytes(forgotten.state)
        old_period=sdw_write(forgotten;name_missing=true)
        @test isempty(old_period.text) && isempty(old_period.created_names)
        @test !old_period.vocabulary_use_applied && !old_period.naming_applied
        @test old_period.vocabulary_use_counts==(expressions=0,word_links=0)
        @test sdw_bytes(forgotten.state)==forgotten_before
    end
    @testset "readout, composing without naming, and rendering a revision record no use" begin
        fixture=sdw_fixture();before=sdw_bytes(fixture.state)
        experiences=sdw_experiences(fixture)
        readout=LW.SymbolDiary.diary_readout(fixture.state,experiences;start_us=0,end_us=100)
        composed=LW.SymbolDiary.diary_compose!(fixture.state,experiences;start_us=0,end_us=100)
        @test readout.text==composed.text=="くだもの つくる おわり"
        @test sdw_bytes(fixture.state)==before && isempty(sdw_written(sdw_memory(fixture.state)))

        state=sdw_owner("revision-writing-owner");actor=state["actor"];memory=sdw_memory(state)
        ref=sdw_target!(state,"walk-example");sdw_lexeme!(state,"むかし",ref)
        diary=LW.SymbolDiary.diary_readout(state,[(owner=actor,source="prior-memory",us=30,refs=[ref])];start_us=0,end_us=100)
        daily=Any[LW.D("symbol_diary"=>LW.D(actor=>LW.configured_symbol_diary_json(diary)))]
        LW.configured_symbol_agreement_setup!(state,true;members=[actor])
        LW.symbol_observe_expression!(memory,"new-label","あるく",Dict(ref=>1.))
        decision=LW.symbol_begin!(memory,"あるく","comparison")
        @test decision.ref==ref
        LW.symbol_feedback!(memory,decision.source,Dict(ref=>1.))
        point=(id="own-point",actor=actor,text="あるく",display="own-demo",us=110,status="performed",gesture="point")
        @test LW.configured_symbol_agreement_confirm!(state,"home","proposal",decision;now=110,receipt=point)
        @test LW.configured_symbol_agreement_announce!(state,"home","proposal","あるく",Dict(actor=>point.id);
            source="announcement",now=111,receipt=(id="announcement",observer=actor,display="own-demo",heard=true,us=111))
        LW.symbol_sleep_forget!(memory,1)
        before=sdw_bytes(state)
        revised=LW.configured_symbol_diary_revise!(daily,LW.D(actor=>state),2)
        @test revised["changed_expressions"]==1
        @test daily[1]["symbol_diary"][actor]["revised_text"]=="あるく（むかし）"
        @test sdw_bytes(state)==before && isempty(sdw_written(memory))
        @test all(!link["used_since_sleep"] for node in values(memory["words"]) for link in values(node["links"]))
    end
    @testset "writing cannot reactivate forgotten words or bind foreign meanings" begin
        fixture=sdw_fixture();memory=sdw_memory(fixture.state)
        # This tests the inactive-link boundary, independently of calendar rate.
        for day in 1:2;LW.symbol_sleep_forget!(memory,day;retention=.01);end
        words_before=sdw_bytes(memory["words"]);evidence_before=sdw_evidence_bytes(memory)
        diary=sdw_write(fixture,21)
        @test isempty(diary.text) && !diary.vocabulary_use_applied
        @test sdw_bytes(memory["words"])==words_before && sdw_evidence_bytes(memory)==evidence_before
        @test isempty(sdw_written(memory))
        before=sdw_bytes(fixture.state)
        foreign=[(owner="foreign-owner",source="not-own",us=30,refs=[fixture.fruit])]
        @test_throws ErrorException LW.SymbolDiary.diary_write!(fixture.state,foreign;start_us=0,end_us=100)
        @test sdw_bytes(fixture.state)==before
    end
    @testset "actual meaning reference, OFF, stopped cognition, and next-day sources" begin
        state=sdw_owner("runtime-writing-owner");memory=sdw_memory(state)
        owner_map=LW.D("actor"=>state["actor"],"food_taste_experiences"=>LW.D())
        general=LW.general_sleep_state()
        LW.remember_general!(general,state["actor"],"own-completed", "process_food","processed",
            "own-observation","day",30;context=LW.D("H"=>2.75),retain=true)
        LW.configured_symbol_diary_combinations_setup!(state,true)
        LW.configured_symbol_diary_setup!(state,false)
        before=sdw_bytes((state,owner_map,general))
        @test LW.configured_symbol_diary_finish!(state,owner_map,general,1,100)===nothing
        @test sdw_bytes((state,owner_map,general))==before
        LW.configured_symbol_diary_setup!(state,true;name_missing=true)
        originals=sdw_bytes(general);rng_before=sdw_bytes(memory["rng"])
        diary=LW.configured_symbol_diary_finish!(state,owner_map,general,1,100)
        annotation=only(only(diary["entries"])["annotations"])
        @test diary["text"]=="つくる おわり" && diary["vocabulary_use_applied"]
        @test annotation["meaning_ref"]!=annotation["ref"]
        expression_record=only(filter(record->record["event"]=="expression_used",sdw_written(memory)))
        @test expression_record["ref"]==annotation["meaning_ref"]
        @test sdw_bytes(general)==originals && sdw_bytes(memory["rng"])==rng_before
        @test all(!haskey(node["links"],annotation["ref"]) && !haskey(node["links"],annotation["meaning_ref"])
            for node in values(memory["words"]))
        before=sdw_bytes(memory)
        next_day=LW.configured_symbol_diary_finish!(state,owner_map,general,2,100)
        @test isempty(next_day["entries"]) && !next_day["vocabulary_use_applied"]
        @test next_day["metrics"]["source_counts"]["language_use"]==0
        @test sdw_bytes(memory)==before
        LW.remember_general!(general,state["actor"],"later-completed","process_food","processed",
            "own-observation","day",230;context=LW.D("H"=>1.75),retain=true)
        before=sdw_bytes((memory,general,owner_map))
        stopped=LW.configured_symbol_diary_finish!(state,owner_map,general,3,100;can_write=false)
        @test stopped["status"]=="incapacitated" && !stopped["vocabulary_use_applied"]
        @test sdw_bytes((memory,general,owner_map))==before
    end
end

sdw_counts=Test.get_test_counts(sdw_checks)
sdw_summary=LW.D("passed"=>sdw_counts.passes+sdw_counts.cumulative_passes,
    "failed"=>sdw_counts.fails+sdw_counts.cumulative_fails,
    "errors"=>sdw_counts.errors+sdw_counts.cumulative_errors,
    "sleep_cycles"=>SDW_SLEEP_CYCLES,"normal_runtime_adapter"=>true,"real_api"=>false,
    "scope"=>"written lexical retention, source replay, ownership, unchanged episode/H/outcome/RNG")
if !isempty(ARGS)
    mkpath(ARGS[1]);write(joinpath(ARGS[1],"writing_checks.json"),JSON3.write(sdw_summary))
end
println(JSON3.write(sdw_summary))
