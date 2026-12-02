using Test, JSON3, Random, Serialization, Statistics
include("../../src/lw/LW.jl")
isdefined(LW, :symbol_memory) ||
    Base.include(LW, normpath(joinpath(@__DIR__, "../../src/lw/learning/symbol_relations.jl")))
include("symbol_mb_fixture.jl")

# Contract probes use explicit private MBs and observed activations. These are
# experimental inputs, not a shared dictionary or the speaker's intended ref.
const SYMBOL_MB_CHECK_RULES=(seeds=32,teaching_rounds=4,benchmark_repeats=40,
    normal_lw=false,shared_dictionary=false)
const SYMBOL_MB_FEEDBACK_AUDIT=Ref{Any}(nothing)
symbol_row(memory,word,ref)=only(filter(row->row.ref==ref,LW.symbol_distribution(memory,word)))
function symbol_check_memory(owner="owner";seed=1)
    memory=LW.symbol_memory(owner;seed)
    first_ref=owner*":remembered-place"
    second_ref=owner*":remembered-action"
    first_payload=LW.D("signature"=>"red:near:0|brown:mid:2","home"=>true,"food"=>false,"H"=>3.)
    second_payload=LW.MethodNode(2.,2.,0)
    LW.symbol_register!(memory,first_ref,first_payload)
    LW.symbol_register!(memory,second_ref,second_payload)
    (memory=memory,refs=(first_ref,second_ref),payloads=(first_payload,second_payload))
end
function symbol_check_teach!(memory,word,ref;rounds=4,prefix="lesson")
    for round in 1:rounds
        LW.symbol_observe!(memory,"$prefix:$word:$ref:$round",word,Dict(ref=>1.))
    end
end
symbol_check_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end

@testset "private MB references; arbitrary target types; no semantic table" begin
    f=symbol_check_memory();m=f.memory;place,action=f.refs
    before=symbol_check_bytes(f.payloads)
    @test isempty(LW.symbol_distribution(m,"Q"))
    @test LW.symbol_begin!(m,"Q","unknown")===nothing
    @test LW.symbol_observe!(m,"clear-observation","Q",Dict(place=>1.))
    distribution=LW.symbol_distribution(m,"Q")
    @test length(distribution)==1 && only(distribution).ref==place
    @test only(distribution).support>0
    @test only(distribution).probability≈1.
    @test 0<only(distribution).expected<=1
    @test !LW.symbol_observe!(m,"clear-observation","Q",Dict(place=>1.))
    @test LW.symbol_distribution(m,"Q")==distribution
    @test LW.symbol_name!(m,place)=="Q"
    word=LW.symbol_name!(m,action)
    @test LW.configured_symbol_mora_count(word) in 1:4
    @test !LW.configured_symbol_legacy_word(word)
    @test any(row->row.ref==action,LW.symbol_distribution(m,word))
    @test symbol_check_bytes(f.payloads)==before
    # Same character can activate entirely different local memory in another owner.
    other=symbol_check_memory("other")
    symbol_check_teach!(other.memory,"Q",other.refs[2])
    @test only(LW.symbol_distribution(other.memory,"Q")).ref==other.refs[2]
    @test isempty(intersect(Set(row.ref for row in LW.symbol_distribution(m,"Q")),
        Set(row.ref for row in LW.symbol_distribution(other.memory,"Q"))))
    @test symbol_check_bytes(f.payloads)==before
    # No food appearance vocabulary or permitted-MB-domain catalogue is needed.
    arbitrary=LW.D("new-domain"=>[3,8,13],"nested"=>LW.D("an-experience"=>true))
    LW.symbol_register!(m,"own:new-domain",arbitrary)
    arbitrary_word=LW.symbol_name!(m,"own:new-domain")
    @test any(row->row.ref=="own:new-domain",LW.symbol_distribution(m,arbitrary_word))
    @test arbitrary==LW.D("new-domain"=>[3,8,13],"nested"=>LW.D("an-experience"=>true))
    # Foreign refs cannot bypass the receiver's own memory even if the character
    # was heard. Invalid evidence must fail without silently constructing a MB.
    target_refs=Set(keys(m["targets"]))
    @test !LW.symbol_observe!(m,"foreign-reference","X",Dict("foreign:private"=>1.))
    @test Set(keys(m["targets"]))==target_refs
    @test isempty(LW.symbol_distribution(m,"X"))
    @test_throws ErrorException LW.symbol_name!(m,"foreign:private")
    @test_throws ErrorException LW.symbol_observe!(m,"bad-weight","X",Dict(place=>NaN))
    @test_throws ErrorException LW.symbol_observe!(m,"clear-observation","Q",Dict(action=>1.))
end

@testset "ambiguity and current owner context change a distribution" begin
    f=symbol_check_memory();m=f.memory;a,b=f.refs
    for round in 1:4
        @test LW.symbol_observe!(m,"ambiguous:$round","M",Dict(a=>1.,b=>1.))
    end
    rows=LW.symbol_distribution(m,"M")
    @test length(rows)==2
    @test all(row->0<row.probability<1,rows)
    @test sum(row.probability for row in rows)≈1.
    @test symbol_row(m,"M",a).probability≈symbol_row(m,"M",b).probability
    focused=LW.symbol_distribution(m,"M";context=Dict(a=>1.,b=>0.))
    @test only(filter(row->row.ref==a,focused)).probability>symbol_row(m,"M",a).probability
    @test only(filter(row->row.ref==b,focused)).probability>0
    # Additional observed evidence may favor one relationship, without deleting the other.
    symbol_check_teach!(m,"M",a;prefix="later")
    @test symbol_row(m,"M",a).probability>symbol_row(m,"M",b).probability
end

@testset "forecast residual belongs to one symbol relationship" begin
    f=symbol_check_memory();m=f.memory;a,b=f.refs
    symbol_check_teach!(m,"Q",a)
    symbol_check_teach!(m,"R",a)
    payload_before=symbol_check_bytes(f.payloads)
    other_before=LW.symbol_distribution(m,"R")
    decision=LW.symbol_begin!(m,"Q","misunderstanding")
    @test decision.ref==a && 0<decision.expected<=1
    before=symbol_row(m,"Q",a)
    # Learning while a trial is open must not rewrite its already fixed forecast.
    symbol_check_teach!(m,"Q",a;prefix="during-trial")
    @test m["pending"].expected==decision.expected
    before_feedback=LW.symbol_distribution(m,"Q")
    @test LW.symbol_feedback!(m,"misunderstanding",Dict(b=>1.))
    after=symbol_row(m,"Q",a)
    @test after.H≈before.H+decision.expected
    @test LW.symbol_distribution(m,"R")==other_before
    @test symbol_check_bytes(f.payloads)==payload_before
    @test m["words"]["Q"]["loop"].H==0
    @test symbol_row(m,"Q",b).H==0
    SYMBOL_MB_FEEDBACK_AUDIT[]=LW.D("word"=>"Q","selected_ref"=>decision.ref,
        "fixed_expected"=>decision.expected,"followup_observed"=>Dict(b=>1.),
        "before"=>before_feedback,"after"=>LW.symbol_distribution(m,"Q"),
        "parent_H"=>m["words"]["Q"]["loop"].H,
        "other_symbol_unchanged"=>LW.symbol_distribution(m,"R")==other_before,
        "target_payloads_unchanged"=>symbol_check_bytes(f.payloads)==payload_before,
        "scope"=>"comparable follow-up points to another own MB; reduced probability combines relation H and newly observed alternative support")
    resolved=LW.symbol_snapshot(m)
    @test !LW.symbol_feedback!(m,"misunderstanding",Dict(b=>1.))
    @test LW.symbol_snapshot(m)==resolved
    @test_throws ErrorException LW.symbol_feedback!(m,"misunderstanding",Dict(a=>1.))
    # A silent/hidden outcome is not a failed interpretation.
    next_decision=LW.symbol_begin!(m,"Q","unobserved")
    H_before=Dict(row.ref=>row.H for row in LW.symbol_distribution(m,"Q"))
    @test LW.symbol_feedback!(m,"unobserved",nothing)
    @test Dict(row.ref=>row.H for row in LW.symbol_distribution(m,"Q"))==H_before
    @test symbol_check_bytes(f.payloads)==payload_before
    @test !LW.symbol_feedback!(m,"unobserved",nothing)
    LW.symbol_begin!(m,"Q","empty-observation")
    @test LW.symbol_feedback!(m,"empty-observation",Dict{String,Float64}())
    @test Dict(row.ref=>row.H for row in LW.symbol_distribution(m,"Q"))==H_before
    @test m["pending"]===nothing
    # A normal observation can have the same textual ID as an internally
    # recorded feedback observation. Separate namespaces must prevent a partial
    # H update followed by an exception.
    LW.symbol_observe!(m,"feedback:namespace","R",Dict(b=>1.))
    namespace_trial=LW.symbol_begin!(m,"Q","namespace")
    namespace_H=symbol_row(m,"Q",namespace_trial.ref).H
    different_ref=namespace_trial.ref==a ? b : a
    @test LW.symbol_feedback!(m,"namespace",Dict(different_ref=>1.))
    @test m["pending"]===nothing
    @test symbol_row(m,"Q",namespace_trial.ref).H≈namespace_H+namespace_trial.expected
    @test !LW.symbol_feedback!(m,"namespace",Dict(different_ref=>1.))
end

@testset "serialization keeps private associations, pending forecast and RNG" begin
    f=symbol_check_memory("persist";seed=73);m=f.memory;a,b=f.refs
    for round in 1:4
        LW.symbol_observe!(m,"both:$round","P",Dict(a=>1.,b=>1.))
    end
    first_decision=LW.symbol_begin!(m,"P","pending")
    restored=deserialize(IOBuffer(symbol_check_bytes(m)))
    @test LW.symbol_snapshot(restored)==LW.symbol_snapshot(m)
    for memory in (m,restored)
        @test LW.symbol_feedback!(memory,"pending",Dict(first_decision.ref=>1.))
    end
    @test LW.symbol_snapshot(restored)==LW.symbol_snapshot(m)
    for round in 1:8
        source="continued:$round"
        @test LW.symbol_begin!(restored,"P",source)==LW.symbol_begin!(m,"P",source)
        LW.symbol_feedback!(restored,source,nothing);LW.symbol_feedback!(m,source,nothing)
    end
    LW.symbol_register!(m,"new-memory",LW.D("value"=>1))
    LW.symbol_register!(restored,"new-memory",LW.D("value"=>1))
    @test LW.symbol_name!(m,"new-memory")==LW.symbol_name!(restored,"new-memory")
    @test LW.symbol_snapshot(restored)==LW.symbol_snapshot(m)
end

@testset "actual MB records: perception, word-only recall and learned reuse" begin
    f=symbol_mb_fixture(81)
    payload_before=symbol_check_bytes(f.payloads)
    @test all(f.refs[f.a][topic]!=f.refs[f.b][topic]!=f.refs[f.c][topic]
        for topic in ("object","place","action","episode"))
    for actor in (f.a,f.b,f.c), (ref,payload) in f.payloads[actor]
        @test f.minds[actor]["targets"][ref]===payload
    end
    lessons=symbol_mb_teach!(f;rounds=SYMBOL_MB_CHECK_RULES.teaching_rounds)
    @test all(obs->obs.observation.heard,lessons.observations)
    @test all(obs->obs.learned,lessons.observations)
    # Public packets have no meaning label or teacher-private MB reference.
    @test all(event->Set(keys(event))==Set((:id,:speaker,:text,:us)),lessons.events)
    for topic in ("object","place","action","episode")
        word=lessons.words[topic]
        heard=configured_symbol_mb_observe(f,f.b,symbol_mb_event("recall:$topic",f.a,word),nothing)
        @test heard.heard && isempty(heard.activations)
        @test !isempty(LW.symbol_distribution(f.minds[f.b],heard.text))
        @test all(row->haskey(f.payloads[f.b],row.ref),LW.symbol_distribution(f.minds[f.b],word))
        @test LW.symbol_name!(f.minds[f.b],f.refs[f.b][topic])==word
    end
    # B reuses learned forms; C has its own experiences but no earlier words.
    @test isempty(f.minds[f.c]["words"])
    retelling=symbol_mb_teach!(f;teacher=f.b,learners=(f.c,),rounds=4)
    @test retelling.words==lessons.words
    @test all(obs->obs.learned,retelling.observations)
    for topic in keys(lessons.words)
        rows=LW.symbol_distribution(f.minds[f.c],retelling.words[topic])
        @test any(row->row.ref==f.refs[f.c][topic],rows)
        @test all(row->haskey(f.payloads[f.c],row.ref),rows)
    end
    @test symbol_check_bytes(f.payloads)==payload_before
end

@testset "unheard, unattended, unknown and ambiguous local observations" begin
    f=symbol_mb_fixture(82)
    m=f.minds[f.c]
    event=symbol_mb_event("hidden",f.a,"Z")
    presentation=symbol_mb_presentation(f,"object")
    before=LW.symbol_snapshot(m)
    unattending=configured_symbol_mb_observe(f,f.c,event,presentation;attending=false)
    @test !unattending.heard && isempty(unattending.activations)
    unattending.heard && LW.symbol_observe!(m,event.id,unattending.text,unattending.activations)
    @test LW.symbol_snapshot(m)==before
    original=f.w.positions[f.c];f.w.positions[f.c]=(40.,0.)
    distant=configured_symbol_mb_observe(f,f.c,event,presentation)
    @test !distant.heard
    distant.heard && LW.symbol_observe!(m,event.id,distant.text,distant.activations)
    @test LW.symbol_snapshot(m)==before
    f.w.positions[f.c]=original
    unknown=configured_symbol_mb_observe(f,f.c,event,nothing)
    @test unknown.heard && isempty(unknown.activations)
    @test LW.symbol_begin!(m,unknown.text,event.id)===nothing
    @test isempty(m["words"])
    mixed=merge(presentation,(look_place=true,))
    ambiguous=configured_symbol_mb_observe(f,f.c,event,mixed)
    @test ambiguous.heard && length(ambiguous.activations)==2
    @test Set(keys(ambiguous.activations))==Set((f.refs[f.c]["object"],f.refs[f.c]["place"]))
    @test LW.symbol_observe!(m,event.id,ambiguous.text,ambiguous.activations)
    @test length(LW.symbol_distribution(m,"Z"))==2
    @test all(row->0<row.probability<1,LW.symbol_distribution(m,"Z"))
    # Another observer may bind the same form to a different witnessed episode.
    other_event=symbol_mb_event("other-context",f.a,"Z")
    other=configured_symbol_mb_observe(f,f.b,other_event,symbol_mb_presentation(f,"episode"))
    @test LW.symbol_observe!(f.minds[f.b],other_event.id,other.text,other.activations)
    @test only(LW.symbol_distribution(f.minds[f.b],"Z")).ref==f.refs[f.b]["episode"]
end

# These rates are measurements for this scripted scene. No assertion demands
# perfect interpretation or a particular random seed outcome.
function symbol_mb_seed_measurement(seed)
    f=symbol_mb_fixture(seed)
    first_stage=symbol_mb_teach!(f;rounds=SYMBOL_MB_CHECK_RULES.teaching_rounds)
    second_stage=symbol_mb_teach!(f;rounds=SYMBOL_MB_CHECK_RULES.teaching_rounds,
        teacher=f.b,learners=(f.c,))
    recalls=Any[]
    for (actor,words) in ((f.b,first_stage.words),(f.c,second_stage.words)),
            topic in ("object","place","action","episode")
        word=words[topic]
        result=LW.symbol_begin!(f.minds[actor],word,"seed:$seed:$actor:$topic")
        push!(recalls,(actor=actor,topic=topic,word=word,
            expected_ref=f.refs[actor][topic],selected_ref=result===nothing ? nothing : result.ref,
            probability=result===nothing ? nothing : result.probability,
            matches_local_episode=result!==nothing && result.ref==f.refs[actor][topic]))
        result===nothing || LW.symbol_feedback!(f.minds[actor],result.source,nothing)
    end
    # An equally salient object and place are observed together. No intended
    # label or correction is supplied during the following word-only recall.
    ambiguous=LW.symbol_memory("ambiguous:$seed";seed)
    object_ref=f.refs[f.b]["object"];place_ref=f.refs[f.b]["place"]
    for ref in (object_ref,place_ref)
        LW.symbol_register!(ambiguous,ref,f.payloads[f.b][ref])
    end
    observed=configured_symbol_mb_observe(f,f.b,symbol_mb_event("ambiguous",f.a,"Z"),
        merge(symbol_mb_presentation(f,"object"),(look_place=true,)))
    LW.symbol_observe!(ambiguous,"ambiguous","Z",observed.activations)
    choice=LW.symbol_begin!(ambiguous,"Z","choose")
    (seed=seed,recalls=recalls,ambiguity=(selected_ref=choice.ref,
        selected_topic=choice.ref==object_ref ? "object" : "place",
        distribution=LW.symbol_distribution(ambiguous,"Z")))
end

@testset "hiragana forms extend beyond the legacy alphabet without a target cap" begin
    memory=LW.symbol_memory("many";seed=25)
    words=String[]
    for index in 1:30
        ref="local:$index"
        LW.symbol_register!(memory,ref,LW.D("observed_value"=>index))
        push!(words,LW.symbol_name!(memory,ref))
        @test any(row->row.ref==ref,LW.symbol_distribution(memory,last(words)))
    end
    @test length(unique(words))>26
    @test all(word->LW.configured_symbol_mora_count(word) in 1:4,words)
    @test all(word->!LW.configured_symbol_legacy_word(word),words)
end

seed_results=[symbol_mb_seed_measurement(seed) for seed in 1:SYMBOL_MB_CHECK_RULES.seeds]
summary_by_topic=Dict(topic=>LW.D("matched"=>sum(r.matches_local_episode for seed in seed_results
        for r in seed.recalls if r.topic==topic),"trials"=>2*SYMBOL_MB_CHECK_RULES.seeds)
    for topic in ("object","place","action","episode"))
ambiguity_counts=Dict(topic=>count(seed->seed.ambiguity.selected_topic==topic,seed_results)
    for topic in ("object","place"))

# Warm, isolated interpretation timing excludes world sensing, teaching, JSON
# output and full LW execution. It is a cost probe, not a speedup comparison.
bench=LW.symbol_memory("cost";seed=1)
for ref in ("local:1","local:2")
    LW.symbol_register!(bench,ref,LW.D("ref"=>ref))
end
LW.symbol_observe!(bench,"lesson","A",Dict("local:1"=>1.,"local:2"=>1.))
LW.symbol_distribution(bench,"A")
timings=[@timed(LW.symbol_distribution(bench,"A")) for _ in 1:SYMBOL_MB_CHECK_RULES.benchmark_repeats]
result=LW.D("scope"=>"local symbol-MB prototype; normal LW unchanged", "rules"=>SYMBOL_MB_CHECK_RULES,
    "fixture"=>"scripted joint attention; sensed nonfood item/place; supplied own action/episode experiences",
    "contract_tests_passed"=>true,"seed_results"=>seed_results,"recall_by_topic"=>summary_by_topic,
    "misinterpretation_feedback"=>SYMBOL_MB_FEEDBACK_AUDIT[],
    "ambiguity_choice_counts"=>ambiguity_counts,
    "distribution_cost"=>LW.D("samples"=>length(timings),"median_seconds"=>median(t.time for t in timings),
        "median_allocated_bytes"=>median(t.bytes for t in timings),
        "minimum_seconds"=>minimum(t.time for t in timings),"maximum_seconds"=>maximum(t.time for t in timings)))
open(joinpath(@__DIR__,"symbol_mb_result.json"),"w") do io
    JSON3.pretty(io,result)
end
println(JSON3.write(LW.D("recall_by_topic"=>summary_by_topic,"ambiguity_choice_counts"=>ambiguity_counts,
    "distribution_cost"=>result["distribution_cost"])))
