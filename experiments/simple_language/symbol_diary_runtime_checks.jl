using Test, Random, Serialization, JSON3
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))

# 暫定固定の境界検査。本人の記憶、語の使用、時刻だけを明示的に設定し、
# 通常の記憶APIと実際の一日終了adapterを通す。行動や学習成功は強制しない。
# lw_day全体の接続は別のdiary_lw_run.jlで検査する。この短い検査は長期実験ではない。
sdr_bytes(value) = begin
    stream=IOBuffer(); serialize(stream,value); take!(stream)
end
sdr_roundtrip(value) = begin
    stream=IOBuffer(); serialize(stream,value); seekstart(stream); deserialize(stream)
end
sdr_memory(fixture)=fixture.state["symbol_mb_language"]["memory"]
# Writing may append deduplicated usage receipts; it cannot relearn meanings.
sdr_content_bytes(memory)=sdr_bytes(LW.D(key=>memory[key] for key in
    ("targets","words","rng","completed","pending")))
sdr_written_records(memory)=filter(record->get(record,"role",nothing)=="written" &&
    get(record,"event",nothing) in ("name_used","expression_used"),memory["records"])
function sdr_fixture(actor;seed=241)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    map=LW.D("actor"=>actor,"food_taste_experiences"=>LW.D(),
        "parent_mb"=>LW.D("food"=>3.25,"home"=>1.5),"H"=>.75)
    (;state,map,general=LW.general_sleep_state())
end
function sdr_episode!(fixture,source,us;action="walk",outcome="performed")
    LW.remember_general!(fixture.general,fixture.state["actor"],source,action,outcome,
        "owner-observed-target","night",us;context=LW.D("H"=>1.25,"unknown_reason"=>nothing),retain=true)
    last(fixture.general["retained"])
end
function sdr_target!(fixture,key;word=nothing)
    payload=LW.D("owner"=>fixture.state["actor"],"observed"=>key,"H"=>2.5,
        "reward"=>-.25,"unknown_reason"=>nothing)
    ref=LW.configured_symbol_mb_bind!(fixture.state,"object",key,payload)
    word===nothing || LW.symbol_observe!(sdr_memory(fixture),"prior:"*key,word,Dict(ref=>1.))
    ref
end
sdr_finish!(fixture,day=1;can_write=true)=LW.configured_symbol_diary_finish!(
    fixture.state,fixture.map,fixture.general,day,100;can_write)
sdr_sources(diary)=Set(entry["source"] for entry in diary["entries"])
sdr_without_metrics(diary)=LW.D(key=>value for (key,value) in diary if key!="metrics")
const sdr_evidence=LW.D("conditions"=>LW.D("local_memory_fixture"=>true,
    "normal_day_end_adapter"=>true,"full_lw_run"=>false,"day_us"=>100,
    "general_interval"=>"start < executed_us <= end","symbol_interval"=>"start <= us < end"))

diary_runtime_testset=@testset "normal symbol diary runtime" begin
    @testset "OFF has no effects; ON requires the owner's symbol memory" begin
        raw=LW.incidental_item_state("off-without-language",240)
        before=sdr_bytes(raw)
        @test LW.configured_symbol_diary_setup!(raw,false)===nothing
        @test LW.configured_symbol_diary_finish!(raw,nothing,nothing,1,100)===nothing
        @test LW.configured_symbol_diary_snapshot(raw)===nothing
        @test sdr_bytes(raw)==before
        @test_throws ErrorException LW.configured_symbol_diary_setup!(raw,true)
        @test sdr_bytes(raw)==before

        fixture=sdr_fixture("off-with-language")
        sdr_episode!(fixture,"off-memory",40)
        sdr_target!(fixture,"off-unnamed")
        before=sdr_bytes(fixture)
        LW.configured_symbol_diary_setup!(fixture.state,false)
        @test sdr_finish!(fixture)===nothing
        @test sdr_bytes(fixture)==before
        wrong=sdr_fixture("mismatched-owner")
        sdr_memory(wrong)["owner"]="another-owner"
        wrong_before=sdr_bytes(wrong)
        @test_throws ErrorException LW.configured_symbol_diary_setup!(wrong.state,true)
        @test sdr_bytes(wrong)==wrong_before
    end

    @testset "native time conventions preserve adjacent-day boundaries and order" begin
        fixture=sdr_fixture("clock-owner")
        memory=sdr_memory(fixture)
        for us in (0,99,100,101,199,200)
            ref=sdr_target!(fixture,"remembered-word:$us";word="A")
            @test LW.symbol_mark_used!(memory,"A",ref;source="use:$us",role="heard",now=us)
        end
        LW.configured_symbol_diary_setup!(fixture.state,true)
        memory_before=sdr_content_bytes(memory);map_before=sdr_bytes(fixture.map)
        first_day=sdr_finish!(fixture)
        @test sdr_sources(first_day)==Set(["use:0:heard","use:99:heard"])
        @test [entry["us"] for entry in first_day["entries"]]==[0,99]
        @test first_day["text"]=="A\nA"
        @test !first_day["naming_enabled"] && !first_day["learning_applied"]
        @test !first_day["experience_learning_applied"]
        @test first_day["vocabulary_use_applied"]
        @test length(sdr_written_records(memory))==2
        second_day=sdr_finish!(fixture,2)
        @test sdr_sources(second_day)==Set(["use:100:heard","use:101:heard","use:199:heard"])
        @test [entry["us"] for entry in second_day["entries"]]==[100,101,199]
        @test isempty(intersect(sdr_sources(first_day),sdr_sources(second_day)))
        @test sdr_content_bytes(memory)==memory_before && sdr_bytes(fixture.map)==map_before
        @test length(sdr_written_records(memory))==5
        @test all(word->word in second_day["available_vocabulary"],split(second_day["text"]))
        sdr_evidence["language_boundaries"]=LW.D("day1"=>sdr_without_metrics(first_day),
            "day2"=>sdr_without_metrics(second_day))
    end

    @testset "general episodes are owner-local representatives, never fabricated facts" begin
        fixture=sdr_fixture("episode-owner")
        sdr_episode!(fixture,"at-start",0;action="scan")
        sdr_episode!(fixture,"older-walk",10)
        failed=sdr_episode!(fixture,"failed-walk",60;outcome="blocked")
        sleeping=sdr_episode!(fixture,"sleeping-memory",70;action="rest")
        newest=sdr_episode!(fixture,"latest-walk",90)
        boundary=sdr_episode!(fixture,"at-end",100;action="eat",outcome="ate")
        future=sdr_episode!(fixture,"next-day",101;action="pickup",outcome="picked_up")
        general_before=sdr_bytes(fixture.general);map_before=sdr_bytes(fixture.map)
        LW.configured_symbol_diary_setup!(fixture.state,true;name_missing=true)
        diary=sdr_finish!(fixture)
        expected=Set(["failed-walk","sleeping-memory","latest-walk","at-end"])
        @test sdr_sources(diary)==expected
        @test [entry["us"] for entry in diary["entries"]]==[60,70,90,100]
        @test length(diary["created_names"])==4
        @test diary["metrics"]["representative_omissions"]>=1
        @test diary["metrics"]["duplicate_sources"]>=1
        @test diary["status"]=="written" && diary["day"]==1
        @test !diary["experience_learning_applied"]
        @test sdr_bytes(fixture.general)==general_before && sdr_bytes(fixture.map)==map_before
        memory=sdr_memory(fixture)
        @test length(memory["targets"])==4
        for original in (failed,sleeping,newest,boundary)
            ref=LW.configured_symbol_mb_ref(fixture.state,"episode","diary-runtime:"*original["id"])
            @test memory["targets"][ref]===original
            @test original["context"]["H"]==1.25
            @test original["context"]["unknown_reason"]===nothing
        end
        @test all(payload["actor"]==fixture.state["actor"] for payload in values(memory["targets"]))
        second_day=sdr_finish!(fixture,2)
        @test sdr_sources(second_day)==Set(["next-day"])
        @test only(second_day["entries"])["us"]==101
        @test isempty(intersect(sdr_sources(diary),sdr_sources(second_day)))
        @test sdr_bytes(fixture.general)==general_before
        sdr_evidence["general_representatives"]=sdr_without_metrics(diary)

        wrong=sdr_fixture("correct-owner")
        sdr_episode!(wrong,"valid-first",10)
        foreign=sdr_episode!(wrong,"foreign-second",20;action="eat")
        foreign["actor"]="foreign-owner"
        LW.configured_symbol_diary_setup!(wrong.state,true;name_missing=true)
        wrong_before=sdr_bytes(wrong)
        @test_throws ErrorException sdr_finish!(wrong)
        @test sdr_bytes(wrong)==wrong_before
        wrong_map=sdr_fixture("correct-map-owner")
        wrong_map.map["actor"]="foreign-owner"
        LW.configured_symbol_diary_setup!(wrong_map.state,true;name_missing=true)
        wrong_map_before=sdr_bytes(wrong_map)
        @test_throws ErrorException sdr_finish!(wrong_map)
        @test sdr_bytes(wrong_map)==wrong_map_before
    end

    @testset "latest tastes use owner links and duplicate mentions stay compact" begin
        fixture=sdr_fixture("taste-owner")
        memory=sdr_memory(fixture)
        for us in (0,99,100,200)
            taste_key="taste:$us";appearance="owner-seen:$us"
            fixture.map["food_taste_experiences"][taste_key]=LW.D("samples"=>1,
                "last_us"=>us,"kind"=>1,"appearance"=>appearance,"H"=>2.75)
            ref,payload=LW.configured_symbol_mb_object!(fixture.state,appearance)
            push!(payload["taste_sources"],taste_key)
            LW.symbol_observe!(memory,"taste-prior:$us","T",Dict(ref=>1.))
            us==99 && LW.symbol_mark_used!(memory,"T",ref;source="earlier-mention",role="heard",now=50)
        end
        LW.configured_symbol_diary_setup!(fixture.state,true)
        memory_before=sdr_content_bytes(memory);map_before=sdr_bytes(fixture.map)
        diary=sdr_finish!(fixture)
        @test sdr_sources(diary)==Set(["own-taste:taste:0","own-taste:taste:99"])
        @test [entry["us"] for entry in diary["entries"]]==[0,99]
        @test diary["metrics"]["source_counts"]["latest_taste"]==2
        @test diary["metrics"]["source_counts"]["language_use"]==1
        @test diary["metrics"]["duplicate_refs"]==1
        @test diary["metrics"]["material_entries"]==3
        @test sdr_content_bytes(memory)==memory_before && sdr_bytes(fixture.map)==map_before
        @test diary["vocabulary_use_applied"] && length(sdr_written_records(memory))==2
        second_day=sdr_finish!(fixture,2)
        @test sdr_sources(second_day)==Set(["own-taste:taste:100"])
        @test sdr_content_bytes(memory)==memory_before && sdr_bytes(fixture.map)==map_before
        @test length(sdr_written_records(memory))==3
        sdr_evidence["taste_boundaries"]=LW.D("day1"=>sdr_without_metrics(diary),
            "day2"=>sdr_without_metrics(second_day),"duplicate_mentions"=>1)
    end

    @testset "optional naming changes lexical links only and never feeds the diary back" begin
        fixture=sdr_fixture("preserved-owner")
        known=sdr_target!(fixture,"known";word="K")
        unknown=sdr_target!(fixture,"already-remembered-unnamed")
        memory=sdr_memory(fixture)
        # Real owner records with a remembered unnamed referent are valid diary
        # material; an absent target in a malformed diagnostic record is not.
        LW.symbol_record!(memory,"name_used";source="unnamed-memory",role="heard",ref=unknown,us=20)
        LW.symbol_record!(memory,"name_used";source="foreign-diagnostic",role="heard",ref="foreign:absent",us=21)
        @test LW.symbol_mark_used!(memory,"K",known;source="known-memory",role="spoken",now=30)
        pending=LW.symbol_begin!(memory,"K","pending-independent-evidence")
        @test pending!==nothing
        LW.configured_symbol_diary_setup!(fixture.state,true)
        plain_before=sdr_content_bytes(memory)
        plain=sdr_finish!(fixture)
        @test isempty(plain["created_names"]) && !plain["naming_applied"]
        @test sdr_content_bytes(memory)==plain_before
        @test plain["vocabulary_use_applied"] && length(sdr_written_records(memory))==1
        @test !haskey(memory["targets"],"foreign:absent")

        naming=sdr_fixture("naming-preserved-owner")
        naming_known=sdr_target!(naming,"known";word="K")
        naming_unknown=sdr_target!(naming,"unknown")
        naming_memory=sdr_memory(naming)
        LW.symbol_record!(naming_memory,"name_used";source="own-unknown",role="heard",ref=naming_unknown,us=20)
        LW.symbol_record!(naming_memory,"name_used";source="next-day-unknown",role="heard",ref=naming_unknown,us=120)
        @test LW.symbol_mark_used!(naming_memory,"K",naming_known;source="own-known",role="spoken",now=30)
        naming_pending=LW.symbol_begin!(naming_memory,"K","independent-pending")
        LW.configured_symbol_diary_setup!(naming.state,true;name_missing=true)
        original_payloads=copy(naming_memory["targets"])
        payload_bytes=Dict(ref=>sdr_bytes(payload) for (ref,payload) in original_payloads)
        known_bytes=sdr_bytes(naming_memory["words"]["K"])
        preserved=Dict(key=>sdr_bytes(naming_memory[key]) for key in ("completed","pending"))
        observations_before=deepcopy(naming_memory["observations"])
        records_before=length(naming_memory["records"])
        general_before=sdr_bytes(naming.general);map_before=sdr_bytes(naming.map)
        named=sdr_finish!(naming)
        @test named["naming_applied"] && named["learning_applied"]
        @test !named["experience_learning_applied"]
        @test Set(origin["ref"] for origin in named["created_names"])==Set([naming_unknown])
        @test naming_memory["pending"]==naming_pending
        @test sdr_bytes(naming_memory["words"]["K"])==known_bytes
        @test all(sdr_bytes(naming_memory[key])==serialized for (key,serialized) in preserved)
        @test all(naming_memory["observations"][key]==receipt for (key,receipt) in observations_before)
        @test named["vocabulary_use_applied"] && length(sdr_written_records(naming_memory))==2
        @test Set(keys(naming_memory["targets"]))==Set(keys(original_payloads))
        for (ref,payload) in original_payloads
            @test naming_memory["targets"][ref]===payload
            @test sdr_bytes(payload)==payload_bytes[ref]
        end
        @test sdr_bytes(naming.map)==map_before && sdr_bytes(naming.general)==general_before
        @test all(record["event"]=="self_named" ||
            (record["event"]=="name_used" && record["role"]=="written")
            for record in naming_memory["records"][records_before+1:end])
        for origin in named["created_names"]
            link=naming_memory["words"][origin["word"]]["links"][origin["ref"]]
            @test link["support"]==1. && link["outcome_samples"]==0 && link["outcome_sum"]==0.
            @test link["used_since_sleep"]
            @test isempty(naming_memory["words"][origin["word"]]["loop"].methods)
        end
        named_before=sdr_content_bytes(naming_memory)
        next_named=sdr_finish!(naming,2)
        @test !next_named["naming_applied"] && isempty(next_named["created_names"])
        @test next_named["text"]==only(named["created_names"])["word"]
        @test sdr_content_bytes(naming_memory)==named_before
        @test next_named["vocabulary_use_applied"] && length(sdr_written_records(naming_memory))==3
        sdr_evidence["optional_naming"]=sdr_without_metrics(named)
    end

    @testset "duplicate days and serialization cannot name or learn twice" begin
        fixture=sdr_fixture("restore-owner")
        sdr_episode!(fixture,"own-episode",40)
        LW.configured_symbol_diary_setup!(fixture.state,true;name_missing=true)
        diary=sdr_finish!(fixture)
        after=sdr_bytes(fixture)
        @test sdr_finish!(fixture)==diary
        @test sdr_bytes(fixture)==after
        restored=sdr_roundtrip(fixture)
        restored_before=sdr_bytes(restored)
        @test sdr_finish!(restored)==diary
        @test sdr_bytes(restored)==restored_before
        @test LW.configured_symbol_diary_snapshot(restored.state)==LW.configured_symbol_diary_snapshot(fixture.state)
        symbol_before=sdr_bytes(sdr_memory(restored))
        next_day=sdr_finish!(restored,2)
        @test isempty(next_day["entries"]) && isempty(next_day["created_names"])
        @test !next_day["vocabulary_use_applied"]
        @test sdr_bytes(sdr_memory(restored))==symbol_before
        completed_before=sdr_bytes(restored)
        @test_throws ErrorException sdr_finish!(restored,1)
        @test sdr_bytes(restored)==completed_before
        sdr_evidence["idempotence"]=LW.D("same_day_equal"=>true,"serialized_replay_equal"=>true,
            "empty_next_day_no_naming"=>true,"rewind_rejected"=>true)
    end

    @testset "incapacitation skips output without modifying remembered or lexical state" begin
        fixture=sdr_fixture("incapacitated-owner")
        sdr_episode!(fixture,"remembered-before-collapse",40)
        LW.configured_symbol_diary_setup!(fixture.state,true;name_missing=true)
        memory_before=sdr_bytes(sdr_memory(fixture));general_before=sdr_bytes(fixture.general)
        map_before=sdr_bytes(fixture.map)
        diary=sdr_finish!(fixture;can_write=false)
        @test diary["status"]=="incapacitated"
        @test isempty(diary["text"]) && isempty(diary["entries"]) && isempty(diary["created_names"])
        @test diary["naming_enabled"] && !diary["naming_applied"]
        @test !diary["experience_learning_applied"] && !diary["learning_applied"]
        @test !diary["vocabulary_use_applied"] && isempty(sdr_written_records(sdr_memory(fixture)))
        @test sdr_bytes(sdr_memory(fixture))==memory_before
        @test sdr_bytes(fixture.general)==general_before && sdr_bytes(fixture.map)==map_before
        after=sdr_bytes(fixture)
        @test sdr_finish!(fixture;can_write=true)==diary
        @test sdr_bytes(fixture)==after
        @test all(haskey(diary["metrics"],key) for key in ("seconds","bytes","gc_seconds","new_names","active_words"))
        sdr_evidence["incapacitated"]=sdr_without_metrics(diary)
    end
end

test_counts=Test.get_test_counts(diary_runtime_testset)
sdr_evidence["checks"]=LW.D("passed"=>test_counts.passes+test_counts.cumulative_passes,
    "failed"=>test_counts.fails+test_counts.cumulative_fails,
    "errors"=>test_counts.errors+test_counts.cumulative_errors)
if !isempty(ARGS)
    output_directory=abspath(ARGS[1]);mkpath(output_directory)
    open(joinpath(output_directory,"runtime_checks.json"),"w") do stream
        JSON3.pretty(stream,sdr_evidence)
    end
end
println(JSON3.write(sdr_evidence["checks"]))
