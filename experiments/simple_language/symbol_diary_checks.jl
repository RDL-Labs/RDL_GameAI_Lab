using Test, Random, Serialization, JSON3
isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))
isdefined(@__MODULE__, :SymbolDiary) || include(joinpath(@__DIR__, "symbol_diary.jl"))

# 暫定固定の局所検査: remembered targets, experience order, meeting opportunities,
# visual/pointing receipts and announcement hearing below are explicit fixtures.
# Only the observer diary adapter is under test; no normal-LW action is added.
# Personal names are generated before readout by the actual owner naming API.
sd_bytes(value) = begin
    buffer = IOBuffer(); serialize(buffer, value); take!(buffer)
end
sd_roundtrip(value) = begin
    buffer = IOBuffer(); serialize(buffer, value); seekstart(buffer); deserialize(buffer)
end
sd_memory(state) = state["symbol_mb_language"]["memory"]
function sd_owner(actor; seed=61)
    state = LW.incidental_item_state(actor, seed)
    LW.configured_alphabet_setup!(state, true; symbol_mb=true, seed)
    state
end
function sd_target!(state, key)
    LW.symbol_register!(sd_memory(state), state["actor"] * ":remembered:" * key,
        LW.D("owner"=>state["actor"], "observed_feature"=>key))
end
sd_experience(state, refs; us=10, source="own-memory:10") =
    (owner=state["actor"], source=source, us=us, refs=collect(refs))
sd_read(state, refs; group="home") = SymbolDiary.diary_readout(state,
    [sd_experience(state, refs)]; start_us=0, end_us=100, group)
sd_note(diary) = only(only(diary.entries).annotations)
sd_rng(memory) = (
    naming=rand(deepcopy(memory["rng"]), UInt64, 8),
    words=Dict(word=>rand(deepcopy(node["loop"].rng), UInt64, 8)
        for (word,node) in memory["words"]),
    phrases=Dict(text=>rand(deepcopy(node["loop"].rng), UInt64, 8)
        for (text,node) in get(memory, "phrase_nodes", LW.D())))

function sd_person(actor; seed=61)
    state = sd_owner(actor; seed)
    ref = sd_target!(state, "visible-speckled-object")
    word = LW.symbol_name!(sd_memory(state), ref)
    # Independent prior observations make the personal alias preferred outside
    # an adopted group context; this is not a diary-created support bonus.
    for episode in 1:8
        LW.symbol_observe!(sd_memory(state), "own-prior:$episode", word, Dict(ref=>1.))
    end
    (state=state, ref=ref, word=word)
end

function sd_confirm!(person, members; group="home", proposal="local-proposal", word="Q")
    state=person.state; memory=sd_memory(state); actor=state["actor"]
    LW.configured_symbol_agreement_setup!(state, true; group, members)
    LW.symbol_observe_expression!(memory, "$proposal:teaching:$actor", word, Dict(person.ref=>1.))
    decision=LW.symbol_begin!(memory, word, "$proposal:comparison:$actor")
    @test decision !== nothing && decision.ref == person.ref
    @test LW.symbol_feedback!(memory, decision.source, Dict(person.ref=>1.))
    receipt=(id="$proposal:point:$actor", actor=actor, text=word, gesture="point",
        display="public-display:1", status="performed", us=20)
    @test LW.configured_symbol_agreement_confirm!(state, group, proposal, decision; now=20, receipt)
    receipt.id
end
function sd_announce!(person, confirmations; group="home", proposal="local-proposal", word="Q", heard=true)
    source="$proposal:announcement"
    LW.configured_symbol_agreement_announce!(person.state, group, proposal, word, confirmations;
        source, now=30, receipt=(id=source, observer=person.state["actor"],
            display="public-display:1", heard=heard, us=30))
end

@testset "diary contains only owner-known fragments, with omissions outside the body" begin
    state=sd_owner("reader"); memory=sd_memory(state)
    known=sd_target!(state, "seen-light"); unnamed=sd_target!(state, "seen-unnamed")
    LW.symbol_observe!(memory, "prior-light", "A", Dict(known=>1.))
    experiences=[sd_experience(state, [known]; us=25, source="観察者だけの説明"),
        sd_experience(state, [known, unnamed, "another-owner:private"]; us=10),
        sd_experience(state, [known]; us=100, source="outside-interval")]
    before=sd_bytes(state)
    diary=SymbolDiary.diary_readout(state, experiences; start_us=0, end_us=100)
    @test diary.text == "A\nA"
    @test all(word->word in diary.available_vocabulary, split(diary.text))
    @test !occursin(r"[ぁ-んァ-ヶ一-龯]", diary.text)
    @test !occursin("private", diary.text)
    @test length(diary.entries) == 2
    @test [entry.us for entry in diary.entries] == [10,25]
    @test Set(item.reason for item in diary.entries[1].unexpressed) ==
        Set(["no_active_known_expression", "not_in_owner_symbol_memory"])
    @test length(diary.entries[1].unexpressed) == 2
    @test diary.learning_applied == false
    @test sd_bytes(state) == before
    @test_throws ErrorException SymbolDiary.diary_readout(state,
        [(owner="foreign", source="foreign", us=1, refs=[known])]; start_us=0, end_us=100)
    @test_throws ErrorException SymbolDiary.diary_readout(state,
        [sd_experience(state,[known]; source="")]; start_us=0, end_us=100)
    @test_throws ErrorException SymbolDiary.diary_readout(state, experiences; start_us=100, end_us=0)
    LW.symbol_sleep_forget!(memory, 1)
    @test only(LW.symbol_sleep_forget!(memory, 2; retention=.01).forgotten).ref == known
    @test haskey(memory["words"], "A") && haskey(memory["targets"], known)
    forgotten_before=sd_bytes(state)
    forgotten=sd_read(state, [known])
    @test isempty(forgotten.text) && isempty(forgotten.available_vocabulary)
    @test only(only(forgotten.entries).unexpressed).reason == "no_active_known_expression"
    @test sd_bytes(state) == forgotten_before
end

@testset "compound fragments need remembered composition and every active constituent" begin
    state=sd_owner("composer"); memory=sd_memory(state)
    fish=sd_target!(state,"fish-shaped"); roast=sd_target!(state,"roasted-feature")
    product=sd_target!(state,"remembered-product"); uncomposed=sd_target!(state,"other-product")
    LW.symbol_observe!(memory,"prior-fish","F",Dict(fish=>1.))
    LW.symbol_composition!(memory,product,[roast,fish])
    before=sd_bytes(state)
    @test isempty(sd_read(state,[product]).text)
    @test Set(keys(memory["words"])) == Set(["F"])
    @test sd_bytes(state) == before # no name for the missing modifier is invented
    LW.symbol_observe!(memory,"prior-roast","R",Dict(roast=>1.))
    @test sd_read(state,[product]).text == "R F"
    @test isempty(sd_read(state,[uncomposed]).text)
    @test LW.symbol_expression_live(memory,sd_read(state,[product]).text,product)
    @test Set((term.word,term.ref) for term in sd_note(sd_read(state,[product])).terms) ==
        Set([("R",roast),("F",fish)])
    LW.symbol_sleep_forget!(memory,1)
    LW.symbol_mark_used!(memory,"F",fish;source="actual-hearing",role="heard",now=35)
    LW.symbol_sleep_forget!(memory,2;retention=.01)
    @test isempty(sd_read(state,[product]).text)
    @test sd_read(state,[fish]).text == "F"
    @test haskey(memory["compositions"],product)
end

@testset "a spelling can retain several owner-local meanings" begin
    state=sd_owner("ambiguous"); memory=sd_memory(state)
    first_ref=sd_target!(state,"round"); second_ref=sd_target!(state,"flat")
    LW.symbol_observe!(memory,"round-prior","P",Dict(first_ref=>1.))
    LW.symbol_observe!(memory,"flat-prior","P",Dict(second_ref=>1.))
    diary=sd_read(state,[first_ref,second_ref])
    @test diary.text == "P P"
    @test [note.ref for note in only(diary.entries).annotations] == [first_ref,second_ref]
    for note in only(diary.entries).annotations
        meanings=only(note.terms).possible_meanings
        @test Set(row.ref for row in meanings) == Set([first_ref,second_ref])
        @test all(row->row.probability>0,meanings)
        @test sum(row.probability for row in meanings) ≈ 1
    end
end

@testset "personal provenance is provisional and bounded missing history stays unknown" begin
    person=sd_person("provisional")
    @test sd_read(person.state,[person.ref]).text == person.word
    @test sd_note(sd_read(person.state,[person.ref])).scope == "personal_provisional"
    @test only(sd_note(sd_read(person.state,[person.ref])).terms).origin == "self_named"
    for event in 1:LW.SYMBOL_RELATION_RULES.records+1
        LW.symbol_record!(sd_memory(person.state),"later-observer-record";source=string(event))
    end
    diary=sd_read(person.state,[person.ref])
    @test diary.text == person.word
    @test sd_note(diary).scope == "owner_local_unagreed"
    @test only(sd_note(diary).terms).origin == "origin_not_retained"
end

@testset "agreement knowledge belongs to the owner who heard it and to its camp" begin
    people=[sd_person("hearing-A";seed=71),sd_person("hearing-B";seed=72),sd_person("hearing-C";seed=73)]
    members=[person.state["actor"] for person in people]
    confirmations=Dict(person.state["actor"]=>sd_confirm!(person,members) for person in people)
    @test all(person->sd_note(sd_read(person.state,[person.ref])).scope == "personal_provisional",people)
    for person in people[1:2]
        @test sd_announce!(person,confirmations)
        diary=sd_read(person.state,[person.ref])
        @test diary.text == "Q" && sd_note(diary).scope == "camp_shared"
        @test Set(sd_note(diary).agreement.historical_confirmed_by) == Set(members)
        @test sd_note(diary).agreement.context == "home"
        elsewhere=sd_read(person.state,[person.ref];group="other-camp")
        @test elsewhere.text == person.word
        @test sd_note(elsewhere).scope == "personal_provisional"
    end
    unhearing=people[3]; before=sd_bytes(unhearing.state)
    @test !sd_announce!(unhearing,confirmations;heard=false)
    @test sd_bytes(unhearing.state) == before
    @test LW.symbol_expression_live(sd_memory(unhearing.state),"Q",unhearing.ref)
    @test LW.configured_symbol_agreement_word(unhearing.state,unhearing.ref) === nothing
    @test sd_read(unhearing.state,[unhearing.ref]).text == unhearing.word
    @test sd_note(sd_read(unhearing.state,[unhearing.ref])).scope == "personal_provisional"
    outsider=sd_person("outsider";seed=74)
    @test !haskey(sd_memory(outsider.state)["words"],"Q")
    @test sd_note(sd_read(outsider.state,[outsider.ref])).scope == "personal_provisional"
    @test isempty(sd_read(outsider.state,[people[1].ref]).text)

    # Forget only the shared alias, then relearn its spelling: old consent must
    # remain closed and cannot regain camp status from historical announcements.
    person=people[1]; memory=sd_memory(person.state)
    LW.symbol_sleep_forget!(memory,1)
    LW.symbol_mark_used!(memory,person.word,person.ref;source="actual-private-use",role="spoken",now=40)
    forgotten=LW.symbol_sleep_forget!(memory,2;retention=.01).forgotten
    @test LW.configured_symbol_agreement_forget!(person.state,forgotten;now=41) == 1
    @test sd_read(person.state,[person.ref]).text == person.word
    LW.symbol_observe!(memory,"fresh-Q-observation","Q",Dict(person.ref=>1.))
    @test LW.configured_symbol_agreement_word(person.state,person.ref) === nothing
    @test !sd_announce!(person,confirmations)
    @test sd_note(sd_read(person.state,[person.ref])).scope == "personal_provisional"
end

@testset "requested meeting group maps to home only after owner adoption" begin
    person=sd_person("requested-owner";seed=81)
    group="requested-name:local-fixture"; proposal=group*":proposal"
    confirmations=Dict(person.state["actor"]=>sd_confirm!(person,[person.state["actor"]];group,proposal))
    @test sd_announce!(person,confirmations;group,proposal)
    @test sd_read(person.state,[person.ref]).text == person.word
    @test sd_read(person.state,[person.ref];group).text == "Q"
    # Exact owner-side mapping normally written by requested_runtime after
    # hear! succeeds. Setting it is declared fixture setup, not diary behavior.
    person.state["symbol_requested_runtime"]=LW.D("enabled"=>true,"groups"=>LW.D(person.ref=>group))
    diary=sd_read(person.state,[person.ref])
    @test diary.text == "Q"
    @test sd_note(diary).agreement.agreement_group == group
    @test sd_note(diary).agreement.context == "home"
    @test sd_read(person.state,[person.ref];group="other-camp").text == person.word
    person.state["symbol_requested_runtime"]["enabled"]=false
    @test sd_read(person.state,[person.ref]).text == person.word
end

@testset "readout preserves MB payloads, trials, use receipts and RNG through restoration" begin
    person=sd_person("preserved";seed=91); state=person.state; memory=sd_memory(state)
    modifier=sd_target!(state,"modifier"); composite=sd_target!(state,"composite")
    LW.symbol_observe!(memory,"modifier-prior","R",Dict(modifier=>1.))
    LW.symbol_composition!(memory,composite,[modifier,person.ref])
    expression="R "*person.word
    decision=LW.symbol_begin!(memory,expression,"pending-original-evidence")
    @test decision !== nothing
    original_payloads=copy(memory["targets"])
    before=sd_bytes(state); rng_before=sd_rng(memory)
    snapshot_before=LW.symbol_snapshot(memory)
    experiences=[sd_experience(state,[composite,person.ref])]
    diary=SymbolDiary.diary_readout(state,experiences;start_us=0,end_us=100)
    for repetition in 1:3
        @test SymbolDiary.diary_readout(state,experiences;start_us=0,end_us=100) == diary
    end
    @test sd_bytes(state) == before
    @test LW.symbol_snapshot(memory) == snapshot_before
    @test sd_rng(memory) == rng_before
    @test memory["pending"] == decision
    @test all(memory["targets"][ref] === payload for (ref,payload) in original_payloads)
    restored=sd_roundtrip(state); restored_before=sd_bytes(restored)
    @test SymbolDiary.diary_readout(restored,experiences;start_us=0,end_us=100) == diary
    @test sd_bytes(restored) == restored_before
    @test sd_rng(sd_memory(restored)) == rng_before
    @test sd_memory(restored)["pending"] == decision
    @test LW.symbol_feedback!(memory,decision.source,nothing)
    @test LW.symbol_feedback!(sd_memory(restored),decision.source,nothing)
    @test LW.symbol_snapshot(memory) == LW.symbol_snapshot(sd_memory(restored))
end

function sd_demo()
    people=[sd_person("camp-A";seed=101),sd_person("camp-B";seed=102),sd_person("camp-C";seed=103)]
    outsider=sd_person("outside-D";seed=104)
    before=[sd_read(person.state,[person.ref]) for person in [people;[outsider]]]
    members=[person.state["actor"] for person in people]
    confirmations=Dict(person.state["actor"]=>sd_confirm!(person,members;proposal="demonstration") for person in people)
    for person in people
        @test sd_announce!(person,confirmations;proposal="demonstration")
    end
    after=[sd_read(person.state,[person.ref]) for person in [people;[outsider]]]
    @test all(diary->diary.text=="Q",after[1:3])
    @test after[4].text == before[4].text && sd_note(after[4]).scope == "personal_provisional"
    (conditions=(local_fixture=true,normal_lw_connected=false,
        fixed_inputs=["owner remembered targets","experience order","prior observations",
            "pointing and hearing receipts","group agreement priority"],
        body="Known symbol fragments only; annotations are observer text."),
        before_agreement=before,after_agreement=after)
end

if !isempty(ARGS)
    output_directory=abspath(ARGS[1]); mkpath(output_directory)
    demonstration=nothing
    @testset "demonstration keeps an outsider separate from three agreeing owners" begin
        global demonstration=sd_demo()
    end
    open(joinpath(output_directory,"symbol_diary_examples.json"),"w") do io
        JSON3.pretty(io,demonstration)
    end
    open(joinpath(output_directory,"symbol_diary_examples.md"),"w") do io
        println(io,"# 本人語彙だけの日記：局所例\n")
        println(io,"固定した本人経験・指し返し・聴取の局所検査。通常LWには未接続。本文は記号の断片で、以下の見出しと説明は観察者向けです。\n")
        for (label,diaries) in (("合意前",demonstration.before_agreement),("合意後",demonstration.after_agreement))
            println(io,"## ",label,"\n")
            for diary in diaries
                println(io,"### ",diary.owner,"\n\n```text\n",diary.text,"\n```\n")
                note=sd_note(diary)
                println(io,"観察者注記：`",note.scope,"`。本人の対象参照：`",note.ref,"`。\n")
                note.agreement===nothing || println(io,"集団文脈：`",note.agreement.context,
                    "`。本人が受け取った告知：`",note.agreement.announcement,"`。\n")
            end
        end
        println(io,"集団の合意記録は各本人の記憶にあります。outside-D へ語彙や合意は配布していません。JSONには使用語・候補意味・出典と日記本文を分離して保存しています。")
    end
    println("Diary examples: ",output_directory)
end
