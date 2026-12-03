using Test, Random, Serialization, JSON3
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))
isdefined(@__MODULE__, :SymbolDiary) || include(joinpath(@__DIR__, "symbol_diary.jl"))

# 暫定固定の局所検査。本人の経験MB、日程、合意の指し返し・聴取機会を
# 明示的に設定する。通常LWの判断・日課には接続しない。
# 実際のsymbol_* APIで記憶と語彙を作り、日記が追加する変更だけを検査する。
sdn_bytes(value) = begin
    buffer=IOBuffer(); serialize(buffer,value); take!(buffer)
end
sdn_roundtrip(value) = begin
    buffer=IOBuffer(); serialize(buffer,value); seekstart(buffer); deserialize(buffer)
end
sdn_memory(state)=state["symbol_mb_language"]["memory"]
function sdn_owner(actor;seed=151)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    state
end
function sdn_target!(state,key;kind="object",payload=nothing)
    remembered_payload=payload===nothing ? LW.D("owner"=>state["actor"],
        "kind"=>kind,"observed_feature"=>key,"H"=>.75,"reward"=>-.25) : payload
    LW.symbol_register!(sdn_memory(state),state["actor"]*":remembered:"*key,remembered_payload)
end
sdn_experience(state,refs;us=10,source="own-memory:10")=
    (owner=state["actor"],source=source,us=us,refs=collect(refs))
sdn_compose(state,refs;start_us=0,end_us=100,us=start_us+10,
    source="own-memory:$us",group="home",name_missing=true)=
    SymbolDiary.diary_compose!(state,[sdn_experience(state,refs;us,source)];
        start_us,end_us,group,name_missing)
sdn_note(diary)=only(only(diary.entries).annotations)
sdn_rng(memory)=(naming=rand(deepcopy(memory["rng"]),UInt64,8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng),UInt64,8) for (word,node) in memory["words"]),
    phrases=Dict(phrase=>rand(deepcopy(node["loop"].rng),UInt64,8)
        for (phrase,node) in get(memory,"phrase_nodes",LW.D())))

function sdn_confirm!(state,ref,word,members;group="home",proposal="known-agreement")
    actor=state["actor"]; memory=sdn_memory(state)
    LW.configured_symbol_agreement_setup!(state,true;group,members)
    LW.symbol_observe_expression!(memory,"$proposal:teaching:$actor",word,Dict(ref=>1.))
    decision=LW.symbol_begin!(memory,word,"$proposal:comparison:$actor")
    @test decision!==nothing && decision.ref==ref
    @test LW.symbol_feedback!(memory,decision.source,Dict(ref=>1.))
    receipt=(id="$proposal:point:$actor",actor=actor,text=word,gesture="point",
        display="public-display:1",status="performed",us=20)
    @test LW.configured_symbol_agreement_confirm!(state,group,proposal,decision;now=20,receipt)
    receipt.id
end
function sdn_announce!(state,word,confirmations;group="home",proposal="known-agreement",heard=true)
    source="$proposal:announcement"
    LW.configured_symbol_agreement_announce!(state,group,proposal,word,confirmations;
        source,now=30,receipt=(id=source,observer=state["actor"],
            display="public-display:1",heard=heard,us=30))
end

@testset "diary naming is opt-in and validates all inputs before any write" begin
    state=sdn_owner("default-off"); memory=sdn_memory(state)
    unnamed=sdn_target!(state,"remembered-action";kind="action")
    experiences=[sdn_experience(state,[unnamed])]
    before=sdn_bytes(state)
    default_diary=SymbolDiary.diary_compose!(state,experiences;start_us=0,end_us=100)
    @test isempty(default_diary.text) && !default_diary.naming_enabled
    @test !default_diary.naming_applied && !default_diary.learning_applied
    @test !default_diary.experience_learning_applied && isempty(default_diary.created_names)
    @test sdn_bytes(state)==before
    @test SymbolDiary.diary_readout(state,experiences;start_us=0,end_us=100).text==default_diary.text
    @test sdn_bytes(state)==before
    @test !haskey(state["symbol_mb_language"],"diary_naming")
    # A valid unnamed entry comes first, so any premature naming is observable.
    invalid_entries=[(owner="other-owner",source="foreign",us=20,refs=[unnamed]),
        (owner=state["actor"],source="",us=20,refs=[unnamed]),
        (owner="other-owner",source="outside-window",us=200,refs=[unnamed]),
        (owner=state["actor"],source="",us=200,refs=[unnamed])]
    for invalid in invalid_entries
        @test_throws ErrorException SymbolDiary.diary_compose!(state,[experiences;[invalid]];
            start_us=0,end_us=100,name_missing=true)
        @test sdn_bytes(state)==before
    end
    @test_throws ErrorException SymbolDiary.diary_compose!(state,experiences;
        start_us=100,end_us=0,name_missing=true)
    @test_throws ErrorException SymbolDiary.diary_compose!(state,experiences;
        start_us=0,end_us=100,name_missing=1)
    @test sdn_bytes(state)==before
    wrong_owner=deepcopy(state); sdn_memory(wrong_owner)["owner"]="foreign"
    wrong_before=sdn_bytes(wrong_owner)
    @test_throws ErrorException SymbolDiary.diary_compose!(wrong_owner,experiences;
        start_us=0,end_us=100,name_missing=true)
    @test sdn_bytes(wrong_owner)==wrong_before
    outside=sdn_compose(state,[unnamed];us=100)
    @test isempty(outside.entries) && !outside.naming_applied
    @test sdn_bytes(state)==before
    @test !haskey(memory["words"],"remembered-action")
    iterator_state=sdn_owner("iterator-owner";seed=158)
    iterator_ref=sdn_target!(iterator_state,"recalled-action";kind="action")
    one_pass=Iterators.Stateful([sdn_experience(iterator_state,[iterator_ref])])
    iterator_diary=SymbolDiary.diary_compose!(iterator_state,one_pass;
        start_us=0,end_us=100,name_missing=true)
    @test length(iterator_diary.entries)==1 && length(iterator_diary.created_names)==1
    @test iterator_diary.text==only(iterator_diary.created_names).word
end

@testset "naming only adds lexical links and preserves experience learning state" begin
    state=sdn_owner("naming-owner";seed=152); memory=sdn_memory(state)
    known=sdn_target!(state,"known-object"); modifier=sdn_target!(state,"known-modifier")
    compound=sdn_target!(state,"known-composite")
    LW.symbol_observe!(memory,"prior-known","K",Dict(known=>1.))
    LW.symbol_observe!(memory,"prior-modifier","M",Dict(modifier=>1.))
    completed=LW.symbol_begin!(memory,"K","completed-original-trial")
    @test LW.symbol_feedback!(memory,completed.source,Dict(known=>1.))
    LW.symbol_composition!(memory,compound,[modifier,known])
    pending=LW.symbol_begin!(memory,"M K","pending-original-trial")
    @test pending!==nothing
    forgotten=sdn_target!(state,"forgotten-object")
    LW.symbol_observe!(memory,"old-observation","Z",Dict(forgotten=>1.))
    LW.symbol_sleep_forget!(memory,1)
    @test (word="Z",ref=forgotten) in LW.symbol_sleep_forget!(memory,2;retention=.01).forgotten
    new_refs=[sdn_target!(state,"speckled-object";kind="object"),
        sdn_target!(state,"handed-over-food";kind="action"),
        sdn_target!(state,"peer-turned-away";kind="relation"),
        sdn_target!(state,"unresolved-reason";kind="unknown-reason",payload=LW.D(
            "owner"=>state["actor"],"kind"=>"unknown-reason","observed"=>"peer-turned-away",
            "cause"=>nothing,"resolved"=>false,"H"=>1.25,"reward"=>0.))]
    missing="other-owner:unobserved-reason"
    original_payloads=copy(memory["targets"])
    original_payload_bytes=Dict(ref=>sdn_bytes(payload) for (ref,payload) in original_payloads)
    original_words=Dict(word=>sdn_bytes(node) for (word,node) in memory["words"])
    original_memory=Dict(key=>sdn_bytes(value) for (key,value) in memory
        if !(key in ("words","rng","records")))
    original_memory_keys=Set(keys(memory))
    original_state=Dict(key=>sdn_bytes(value) for (key,value) in state if key!="symbol_mb_language")
    channel=state["symbol_mb_language"]
    original_channel=Dict(key=>sdn_bytes(value) for (key,value) in channel if key!="memory")
    rng_before=sdn_rng(memory)
    original_records=copy(memory["records"])
    diary=sdn_compose(state,[known;new_refs;[missing]])
    @test diary.naming_enabled && diary.naming_applied && diary.learning_applied
    @test !diary.experience_learning_applied
    @test length(diary.created_names)==length(new_refs)==4
    @test Set(origin.ref for origin in diary.created_names)==Set(new_refs)
    @test Set(keys(memory["targets"]))==Set(keys(original_payloads))
    @test !haskey(memory["targets"],missing)
    @test only(only(diary.entries).unexpressed).ref==missing
    @test only(only(diary.entries).unexpressed).reason=="not_in_owner_symbol_memory"
    @test all(word->word in diary.available_vocabulary,split(diary.text))
    @test length(split(diary.text))==5
    @test Set(keys(memory))==original_memory_keys
    for (key,serialized) in original_state; @test sdn_bytes(state[key])==serialized; end
    for (key,serialized) in original_channel; @test sdn_bytes(channel[key])==serialized; end
    for (key,serialized) in original_memory; @test sdn_bytes(memory[key])==serialized; end
    for (word,serialized) in original_words; @test sdn_bytes(memory["words"][word])==serialized; end
    for (ref,payload) in original_payloads
        @test memory["targets"][ref]===payload
        @test sdn_bytes(payload)==original_payload_bytes[ref]
    end
    @test memory["targets"][last(new_refs)]["cause"]===nothing
    @test !memory["targets"][last(new_refs)]["resolved"]
    @test memory["pending"]==pending
    @test rng_before.words==Dict(word=>sdn_rng(memory).words[word] for word in keys(original_words))
    @test rng_before.phrases==sdn_rng(memory).phrases
    @test rng_before.naming!=sdn_rng(memory).naming
    @test !LW.symbol_link_active(memory["words"]["Z"]["links"][forgotten])
    @test memory["records"][1:length(original_records)]==original_records
    @test all(record["event"]=="self_named" for record in memory["records"][length(original_records)+1:end])
    for origin in diary.created_names
        link=memory["words"][origin.word]["links"][origin.ref]
        @test link["support"]==1. && link["outcome_sum"]==0. && link["outcome_samples"]==0
        @test link["active"] && !link["used_since_sleep"]
        @test isempty(memory["words"][origin.word]["loop"].methods)
        @test origin.origin=="diary_self_named" && origin.source=="own-memory:10"
        @test channel["diary_naming"]["origins"][(origin.word,origin.ref)]==origin
    end
    # A genuinely different next-day source reuses words without support bonus,
    # use receipts, H/reward updates, or another RNG draw.
    after_naming=sdn_bytes(state); rng_after=sdn_rng(memory)
    next_day=sdn_compose(state,[known;new_refs;[missing]];start_us=100,end_us=200)
    @test next_day.text==diary.text && !next_day.naming_applied
    @test isempty(next_day.created_names) && !next_day.learning_applied
    @test sdn_bytes(state)==after_naming && sdn_rng(memory)==rng_after
    @test SymbolDiary.diary_readout(state,[sdn_experience(state,new_refs)];start_us=0,end_us=100).text==
        join([origin.word for origin in diary.created_names]," ")
    @test sdn_bytes(state)==after_naming
    restored=sdn_roundtrip(state); restored_before=sdn_bytes(restored)
    @test sdn_compose(restored,[known;new_refs;[missing]];start_us=100,end_us=200)==next_day
    @test sdn_bytes(restored)==restored_before
    @test sdn_memory(restored)["pending"]==pending
    @test sdn_memory(restored)["completed"]==memory["completed"]
    @test sdn_rng(sdn_memory(restored))==rng_after
end

@testset "compound naming reuses known terms and never invents a composition" begin
    state=sdn_owner("compound-owner";seed=153); memory=sdn_memory(state)
    fish=sdn_target!(state,"fish-shape"); roast=sdn_target!(state,"roasted-feature")
    known_product=sdn_target!(state,"known-product")
    LW.symbol_observe!(memory,"prior-fish","F",Dict(fish=>1.))
    LW.symbol_observe!(memory,"prior-roast","R",Dict(roast=>1.))
    LW.symbol_composition!(memory,known_product,[roast,fish])
    before=sdn_bytes(state)
    known_diary=sdn_compose(state,[known_product])
    @test known_diary.text=="R F" && !known_diary.naming_applied
    @test sdn_bytes(state)==before
    missing_modifier=sdn_target!(state,"unknown-modifier")
    new_product=sdn_target!(state,"new-product")
    LW.symbol_composition!(memory,new_product,[missing_modifier,fish])
    fish_before=sdn_bytes(memory["words"]["F"])
    composition_before=sdn_bytes(memory["compositions"])
    target_refs=Set(keys(memory["targets"]))
    compound_diary=sdn_compose(state,[new_product])
    origin=only(compound_diary.created_names)
    @test origin.ref==missing_modifier && origin.recalled_ref==new_product
    @test compound_diary.text==origin.word*" F"
    @test LW.symbol_expression_live(memory,compound_diary.text,new_product)
    @test !any(haskey(node["links"],new_product) for node in values(memory["words"]))
    @test sdn_bytes(memory["words"]["F"])==fish_before
    @test sdn_bytes(memory["compositions"])==composition_before
    @test Set(keys(memory["targets"]))==target_refs
    after=sdn_bytes(state)
    @test !sdn_compose(state,[new_product];start_us=100,end_us=200).naming_applied
    @test sdn_bytes(state)==after
    uncomposed=sdn_target!(state,"no-remembered-components")
    invalid_before=sdn_bytes(state)
    @test_throws ErrorException LW.symbol_composition!(memory,uncomposed,[fish,"foreign:missing-component"])
    @test sdn_bytes(state)==invalid_before
    no_composition=sdn_compose(state,[uncomposed])
    @test only(no_composition.created_names).ref==uncomposed
    @test length(split(no_composition.text))==1
    @test !haskey(memory["compositions"],uncomposed)
    @test !haskey(memory["targets"],"foreign:missing-component")
    @test sdn_bytes(memory["compositions"])==composition_before
end

@testset "diary origin survives bounded records and serialized restoration" begin
    state=sdn_owner("persistent-origin";seed=154); memory=sdn_memory(state)
    ref=sdn_target!(state,"unnamed-action";kind="action")
    first_diary=sdn_compose(state,[ref];source="first-owned-experience")
    first_origin=only(first_diary.created_names)
    for event in 1:LW.SYMBOL_RELATION_RULES.records+1
        LW.symbol_record!(memory,"later-unrelated-event";source=string(event))
    end
    @test length(memory["records"])==128
    @test !any(record["event"]=="self_named" for record in memory["records"])
    before=sdn_bytes(state)
    later=sdn_compose(state,[ref];start_us=100,end_us=200)
    @test later.text==first_diary.text && !later.naming_applied
    @test sdn_note(later).scope=="personal_provisional"
    @test only(sdn_note(later).terms).origin=="self_named"
    @test sdn_bytes(state)==before
    restored=sdn_roundtrip(state); restored_before=sdn_bytes(restored)
    @test sdn_compose(restored,[ref];start_us=100,end_us=200)==later
    @test sdn_bytes(restored)==restored_before
    @test sdn_rng(sdn_memory(restored))==sdn_rng(memory)
    @test restored["symbol_mb_language"]["diary_naming"]["origins"][(first_origin.word,ref)]==first_origin
end

@testset "forgotten spelling keeps first origin and never revives old agreement" begin
    state=sdn_owner("recoining-owner";seed=155); memory=sdn_memory(state)
    ref=sdn_target!(state,"experienced-relation";kind="relation")
    first_rng=deepcopy(memory["rng"])
    first_diary=sdn_compose(state,[ref];source="original-experience")
    first_origin=only(first_diary.created_names); word=first_origin.word
    confirmations=Dict(state["actor"]=>sdn_confirm!(state,ref,word,[state["actor"]]))
    @test sdn_announce!(state,word,confirmations)
    @test sdn_note(sdn_compose(state,[ref])).scope=="camp_shared"
    LW.symbol_sleep_forget!(memory,1)
    forgotten=LW.symbol_sleep_forget!(memory,2;retention=.01).forgotten
    @test (word=word,ref=ref) in forgotten
    @test LW.configured_symbol_agreement_forget!(state,forgotten;now=41)==1
    @test LW.configured_symbol_agreement_word(state,ref)===nothing
    forgetting_before=sdn_bytes(memory["forgetting"])
    word_loop_before=sdn_bytes(memory["words"][word]["loop"])
    # Explicit deterministic fixture: replay only the pre-name naming RNG to
    # exercise reuse of an inactive spelling, never a normal agent operation.
    memory["rng"]=deepcopy(first_rng)
    recoined=sdn_compose(state,[ref];start_us=100,end_us=200,source="later-experience")
    @test only(recoined.created_names).word==word
    @test only(recoined.created_names).source=="later-experience"
    @test state["symbol_mb_language"]["diary_naming"]["origins"][(word,ref)]==first_origin
    @test sdn_note(recoined).scope=="personal_provisional"
    @test sdn_note(recoined).agreement===nothing
    @test LW.configured_symbol_agreement_word(state,ref)===nothing
    @test !sdn_announce!(state,word,confirmations)
    @test sdn_bytes(memory["forgetting"])==forgetting_before
    @test sdn_bytes(memory["words"][word]["loop"])==word_loop_before
end

@testset "existing camp context remains owner-local while other memories acquire names" begin
    state=sdn_owner("agreement-owner";seed=156); memory=sdn_memory(state)
    ref=sdn_target!(state,"known-object")
    personal=LW.symbol_name!(memory,ref)
    for event in 1:8; LW.symbol_observe!(memory,"personal-prior:$event",personal,Dict(ref=>1.)); end
    confirmations=Dict(state["actor"]=>sdn_confirm!(state,ref,"Q",[state["actor"]]))
    @test sdn_announce!(state,"Q",confirmations)
    unnamed=sdn_target!(state,"unresolved-relationship";kind="relation")
    agreement_before=sdn_bytes(state["symbol_mb_language"]["name_agreements"])
    home=sdn_compose(state,[ref,unnamed])
    @test first(split(home.text))=="Q"
    @test first(only(home.entries).annotations).scope=="camp_shared"
    @test first(only(home.entries).annotations).agreement.context=="home"
    @test only(home.created_names).ref==unnamed
    @test sdn_bytes(state["symbol_mb_language"]["name_agreements"])==agreement_before
    after=sdn_bytes(state)
    elsewhere=sdn_compose(state,[ref];group="other-camp")
    @test elsewhere.text==personal && sdn_note(elsewhere).scope=="personal_provisional"
    @test sdn_bytes(state)==after
    outsider=sdn_owner("unhearing-outsider";seed=157)
    outsider_before=sdn_bytes(outsider)
    outsider_diary=sdn_compose(outsider,[ref])
    @test isempty(outsider_diary.text) && !outsider_diary.naming_applied
    @test sdn_bytes(outsider)==outsider_before
end

function sdn_demo()
    state=sdn_owner("camp-A";seed=161); peer=sdn_owner("camp-B";seed=162)
    memory=sdn_memory(state)
    known=sdn_target!(state,"shared-visible-object")
    peer_known=sdn_target!(peer,"shared-visible-object")
    members=[state["actor"],peer["actor"]]
    confirmations=Dict(state["actor"]=>sdn_confirm!(state,known,"Q",members;proposal="demo-agreement"),
        peer["actor"]=>sdn_confirm!(peer,peer_known,"Q",members;proposal="demo-agreement"))
    @test sdn_announce!(state,"Q",confirmations;proposal="demo-agreement")
    @test sdn_announce!(peer,"Q",confirmations;proposal="demo-agreement")
    action=sdn_target!(state,"handed-over-food";kind="action",payload=LW.D(
        "owner"=>state["actor"],"kind"=>"action","observed"=>"handed-over-food",
        "H"=>.75,"reward"=>0.,"samples"=>1))
    relation=sdn_target!(state,"peer-turned-away";kind="relation",payload=LW.D(
        "owner"=>state["actor"],"kind"=>"relation","observed"=>"peer-turned-away",
        "cause"=>nothing,"resolved"=>false,"H"=>1.25,"reward"=>0.,"samples"=>1))
    day_us=86_400_000_000
    days=Any[]
    for day in 1:3
        day_start=(day-1)*day_us
        # Inputs are existing owner recollections; these are not new observations
        # injected into symbol learning by the diary.
        experiences=[sdn_experience(state,[known,action];us=day_start+10,source="owner-memory:day-$day:action"),
            sdn_experience(state,[relation];us=day_start+20,source="owner-memory:day-$day:unresolved-relation")]
        before=sdn_bytes(state); rng_before=sdn_rng(memory)
        diary=SymbolDiary.diary_compose!(state,experiences;start_us=day_start,
            end_us=day*day_us,name_missing=true)
        push!(days,(day=day,diary=diary,state_changed=sdn_bytes(state)!=before,
            naming_rng_changed=sdn_rng(memory).naming!=rng_before.naming))
        @test first(first(diary.entries).annotations).scope=="camp_shared"
        @test memory["targets"][relation]["cause"]===nothing
        @test !memory["targets"][relation]["resolved"]
        @test day==1 ? length(diary.created_names)==2 : isempty(diary.created_names)
        @test day==1 || sdn_bytes(state)==before
    end
    @test all(row.diary.text==first(days).diary.text for row in days)
    (conditions=(local_fixture=true,normal_lw_connected=false,name_missing=true,
        fixed_inputs=["owner remembered action and unresolved relation","daily recollection order",
            "prior agreement pointing and hearing receipts"],
        learning="New lexical links only; no diary experience bonus, reward, H change or inferred cause."),
        observer_meanings=[(ref=known,meaning="本人が合意済みの呼称Qを覚えている対象",scope="camp_shared"),
            (ref=action,meaning="本人が経験した、食べ物を渡した行為",scope="personal_provisional"),
            (ref=relation,meaning="相手が顔をそむけた関係の記憶。理由は未解明",scope="personal_provisional")],
        days=days)
end

if !isempty(ARGS)
    output_directory=abspath(ARGS[1]); mkpath(output_directory)
    demonstration=nothing
    @testset "three-day demonstration names memories once and reuses them" begin
        global demonstration=sdn_demo()
    end
    open(joinpath(output_directory,"symbol_diary_naming_examples.json"),"w") do io
        JSON3.pretty(io,demonstration)
    end
    open(joinpath(output_directory,"symbol_diary_naming_examples.md"),"w") do io
        println(io,"# 日記中の暫定命名：3日間の局所例\n")
        println(io,"固定した本人の経験MB・想起日程・指し返し・聴取機会による局所検査です。通常LWには未接続です。`name_missing=true`を明示し、初日に未命名の行為と関係へ呼び名を付けます。本文は本人の記号だけで、見出し・意味・出典は観察者注記です。\n")
        for row in demonstration.days
            diary=row.diary
            println(io,"## ",row.day,"日目\n\n```text\n",diary.text,"\n```\n")
            println(io,"観察者注記：新規命名 ",length(diary.created_names),"件。状態変更：",row.state_changed,
                "。命名RNGの変化：",row.naming_rng_changed,"。\n")
            for entry in diary.entries, note in entry.annotations
                meaning=only(filter(item->item.ref==note.ref,demonstration.observer_meanings)).meaning
                println(io,"- `",note.expression,"`：",meaning,"。範囲 `",note.scope,
                    "`。経験出典 `",entry.source,"`。")
            end
            println(io)
        end
        println(io,"初日の2語は個人の暫定名です。翌日以降は同じ語を再利用し、支持・H・報酬・使用履歴・乱数を追加更新しません。Qは本人が告知を聞いたhome文脈の合意名です。相手が顔をそむけた理由は3日後も未解明で、名前を付けても因果関係を補完しません。JSONには本文、意味、命名由来、合意、出典を分離して保存しています。")
    end
    println("Diary naming examples: ",output_directory)
end
