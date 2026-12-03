# Explicit local classroom, not normal LW. No API call unless --api is given.
# Action/stage concepts and words are configured initial materials; their natural
# acquisition is NOT tested here. Whole expressions are never seeded or spoken.
using Test, Serialization, JSON3
include("../../src/lw/LW.jl")
Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_combination_local.jl"))
isdefined(LW,:configured_symbol_minutes_local_record) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_minutes_records.jl"))
const D=Dict{String,Any}
cn_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
cn_clone(value)=begin io=IOBuffer();serialize(io,value);seekstart(io);deserialize(io) end
const CN_ACTORS=("learner_a","learner_b","learner_c")

function cn_fixture(;missing_word=nothing,missing_relation=nothing,ambiguous=false)
    states=D();refs=D();originals=D()
    for (index,actor) in enumerate(CN_ACTORS)
        state=LW.incidental_item_state(actor,60+index)
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=60+index)
        LW.configured_symbol_agreement_setup!(state,true;members=CN_ACTORS)
        memory=state["symbol_mb_language"]["memory"];own=D()
        specs=[("process","action",D("type"=>"action","action"=>"process_food"),"かこう"),
            ("fish","action",D("type"=>"action","action"=>"fish"),"つり"),
            ("ongoing","stage",D("type"=>"stage","stage"=>"ongoing"),"とちゅう"),
            ("completed","stage",D("type"=>"stage","stage"=>"completed"),"おわり"),
            ("fruit","object",D("type"=>"appearance","appearance"=>"red_round_fruit"),"くだもの"),
            ("process_ongoing","episode",D("type"=>"action_outcome","action"=>"process_food","outcome"=>"processing"),nothing),
            ("process_completed","episode",D("type"=>"action_outcome","action"=>"process_food","outcome"=>"processed"),nothing),
            ("fish_ongoing","episode",D("type"=>"action_outcome","action"=>"fish","outcome"=>"fishing"),nothing)]
        for (key,domain,descriptor,word) in specs
            # A separate owner-local payload per actor; nonlinguistic H remains.
            payload=D("public_descriptor"=>descriptor,"H"=>3.25,"owner"=>actor,"private_note"=>"not public")
            own[key]=LW.configured_symbol_mb_bind!(state,domain,key,payload)
            if word!==nothing && !(actor==missing_word && key=="completed")
                LW.symbol_observe!(memory,"initial-lesson:"*key,word,Dict(own[key]=>1.))
            end
        end
        for (target,action,stage) in (("process_ongoing","process","ongoing"),
                ("process_completed","process","completed"),("fish_ongoing","fish","ongoing"))
            actor==missing_relation && target=="process_completed" && continue
            LW.symbol_composition!(memory,own[target],[own[action],own[stage]])
        end
        if ambiguous
            own["alternative"]=LW.configured_symbol_mb_bind!(state,"episode","alternative",
                D("public_descriptor"=>D("type"=>"action_outcome","action"=>"process_food","outcome"=>"processed"),"H"=>2.))
            LW.symbol_composition!(memory,own["alternative"],[own["process"],own["completed"]])
        end
        states[actor]=state;refs[actor]=own;originals[actor]=cn_bytes(memory["targets"])
    end
    (;states,refs,originals)
end

function cn_public(fixture)
    actor=first(CN_ACTORS)
    LW.configured_symbol_combination_local_public(fixture.states[actor],
        [fixture.refs[actor][key] for key in ("fruit","process_ongoing","process_completed","fish_ongoing")];enabled=true)
end

function cn_topic_ref(fixture,actor,descriptor)
    memory=fixture.states[actor]["symbol_mb_language"]["memory"]
    only([ref for ref in values(fixture.refs[actor]) if memory["targets"][ref]["public_descriptor"]==descriptor])
end

function cn_apply!(fixture,public,proposals)
    rows=Any[]
    for (index,proposal) in enumerate(proposals)
        topic=only(filter(t->t["topic_id"]==proposal["topic_id"],public.topics))
        confirmations=Dict{String,String}();outcomes=D();source="local-meeting:"*topic["topic_id"]
        # Fixed presentation opportunity; the API never sees these owner refs.
        for actor in CN_ACTORS
            ref=cn_topic_ref(fixture,actor,topic["descriptor"])
            result=LW.configured_symbol_combination_local_confirm!(fixture.states[actor],source,
                proposal["word"],Dict(ref=>1.);enabled=true,now=index)
            outcomes[actor]=result
            result["status"]=="confirmed" && (confirmations[actor]=result["confirmation_id"])
        end
        adopted=String[]
        if length(confirmations)==length(CN_ACTORS)
            for actor in CN_ACTORS
                accepted=LW.configured_symbol_agreement_announce!(fixture.states[actor],"home",source,
                    proposal["word"],confirmations;source=source*":announce",now=index,
                    receipt=(id=source*":announce",observer=actor,heard=true,text=proposal["word"],
                        display=source*":demonstration",us=index))
                accepted && push!(adopted,actor)
            end
        end
        push!(rows,D("descriptor"=>topic["descriptor"],"word"=>proposal["word"],"owners"=>outcomes,"adopted_by"=>adopted))
    end
    rows
end

function cn_expected(public)
    [D("topic_id"=>topic["topic_id"],"word"=>topic["descriptor"]["type"]=="appearance" ? "くだもの" :
        topic["descriptor"]["action"]=="fish" ? "つり とちゅう" :
        topic["descriptor"]["outcome"]=="processed" ? "かこう おわり" : "かこう とちゅう") for topic in public.topics]
end

function cn_checks(output)
    evidence=D()
    checks=@testset "new combinations use preexisting owner relations" begin
        fixture=cn_fixture();before=cn_bytes(fixture)
        public=cn_public(fixture)
        @test cn_bytes(fixture)==before
        @test all(isempty(t["known_expressions"]) for t in public.topics)
        @test !occursin("symbol-target",JSON3.write(public))
        @test !occursin("private_note",JSON3.write(public))
        @test all(component["descriptor"]["type"] in ("action","stage")
            for topic in public.topics for relation in topic["allowed_compositions"] for component in relation["components"])
        @test all(LW.configured_symbol_teacher_topic_explanation(component["descriptor"];allow_new_combinations=true)["explanation_status"]=="known"
            for topic in public.topics for relation in topic["allowed_compositions"] for component in relation["components"])
        @test all(!occursin(' ',word) for state in values(fixture.states) for word in keys(state["symbol_mb_language"]["memory"]["words"]))
        @test LW.configured_symbol_combination_local_public(fixture.states[first(CN_ACTORS)],String[])===nothing
        @test LW.configured_symbol_combination_local_confirm!(fixture.states[first(CN_ACTORS)],"disabled","かこう おわり",nothing)["status"]=="disabled"
        @test cn_bytes(fixture)==before
        proposals=cn_expected(public)
        @test isempty(LW.configured_symbol_teacher_validate(proposals,public.topics,public.names,"hiragana";allow_new_combinations=true).errors)
        @test !isempty(LW.configured_symbol_teacher_validate(proposals,public.topics,public.names,"hiragana").errors)
        rows=cn_apply!(fixture,public,proposals)
        @test all(Set(row["adopted_by"])==Set(CN_ACTORS) for row in rows)
        for actor in CN_ACTORS
            state=fixture.states[actor];memory=state["symbol_mb_language"]["memory"]
            @test cn_bytes(memory["targets"])==fixture.originals[actor]
            @test memory["pending"]===nothing
            for row in rows
                ref=cn_topic_ref(fixture,actor,row["descriptor"])
                @test LW.configured_symbol_agreement_word(state,ref)==row["word"]
                if occursin(' ',row["word"])
                    @test !haskey(memory["words"],row["word"])
                    @test all(!haskey(node["links"],ref) for node in values(memory["words"]))
                    @test memory["compositions"][ref]["outcome_samples"]==1
                end
                diary=LW.SymbolDiary.diary_readout(state,[(owner=actor,source="later-experience",us=11,refs=[ref])];start_us=10,end_us=12)
                @test diary.text==row["word"]
            end
        end
        evidence["adoption"]=rows
        restored=cn_clone(fixture);before=cn_bytes(restored)
        actor=first(CN_ACTORS);row=first(rows);ref=cn_topic_ref(restored,actor,row["descriptor"])
        source="local-meeting:"*first(proposals)["topic_id"]
        LW.configured_symbol_combination_local_confirm!(restored.states[actor],source,row["word"],Dict(ref=>1.);enabled=true,now=1)
        @test cn_bytes(restored)==before
        @test_throws ErrorException LW.configured_symbol_combination_local_confirm!(restored.states[actor],source,"かこう おわり",nothing;enabled=true,now=1)
        for (label,fixture_kwargs,word) in (("unknown_word",(;missing_word=first(CN_ACTORS)),"かこう おわり"),
                ("unknown_relation",(;missing_relation=first(CN_ACTORS)),"かこう おわり"),
                ("reversed",NamedTuple(),"おわり かこう"),("invented_term",NamedTuple(),"かこう ふしぎ"))
            negative=cn_fixture(;fixture_kwargs...);state=negative.states[actor];memory=state["symbol_mb_language"]["memory"]
            targets=cn_bytes(memory["targets"]);relations=cn_bytes(memory["compositions"]);words=cn_bytes(memory["words"])
            ref=negative.refs[actor]["process_completed"]
            result=LW.configured_symbol_combination_local_confirm!(state,label,word,Dict(ref=>1.);enabled=true)
            @test result["status"]=="deferred"
            @test cn_bytes(memory["targets"])==targets
            @test cn_bytes(memory["compositions"])==relations
            @test cn_bytes(memory["words"])==words
            @test LW.configured_symbol_agreement_word(state,ref)===nothing
            evidence[label]=result
        end
        negative=cn_fixture();state=negative.states[actor];memory=state["symbol_mb_language"]["memory"]
        ref=negative.refs[actor]["process_completed"]
        result=LW.configured_symbol_combination_local_confirm!(state,"wrong-phase","かこう とちゅう",Dict(ref=>1.);enabled=true)
        @test result["status"]=="mismatch"
        @test result["decision_ref"]==negative.refs[actor]["process_ongoing"]
        @test only(LW.symbol_distribution(memory,"かこう とちゅう")).H>0
        @test cn_bytes(memory["targets"])==negative.originals[actor]
        @test LW.configured_symbol_agreement_word(state,ref)===nothing
        evidence["wrong_phase"]=result
        result=LW.configured_symbol_combination_local_confirm!(state,"no-evidence","かこう おわり",nothing;enabled=true)
        @test result["reason"]=="no_own_comparison"
        ambiguous=cn_fixture(;ambiguous=true);state=ambiguous.states[actor];memory=state["symbol_mb_language"]["memory"]
        candidates=LW.symbol_distribution(memory,"かこう おわり")
        @test length(candidates)==2
        @test all(0<row.probability<1 for row in candidates)
        result=LW.configured_symbol_combination_local_confirm!(state,"ambiguous","かこう おわり",
            Dict(ambiguous.refs[actor]["process_completed"]=>1.);enabled=true)
        @test count(row->get(row,"event",nothing)=="interpreted",memory["records"])==1
        @test cn_bytes(memory["targets"])==ambiguous.originals[actor]
        evidence["ambiguous"]=D("candidates"=>candidates,"result"=>result)
    end
    counts=Test.get_test_counts(checks)
    evidence["tests"]=D("passed"=>counts.passes,"failed"=>counts.fails,"errors"=>counts.errors,"api_calls"=>0)
    write(joinpath(output,"owner-checks.json"),JSON3.write(evidence))
    evidence
end

function cn_api(output;write_minutes=false)
    fixture=cn_fixture();public=cn_public(fixture)
    if isempty(get(ENV,"OPENAI_API_KEY",""))
        ENV["OPENAI_API_KEY"]=strip(read(`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String))
    end
    isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher credential unavailable")
    response=LW.configured_symbol_teacher_propose(public.topics,public.names;profile="hiragana",
        output_dir=output,allow_new_combinations=true)
    write(joinpath(output,"api-result.json"),JSON3.write(response))
    rows=response["status"]=="validated" ? cn_apply!(fixture,public,response["proposals"]) : Any[]
    report=D("api"=>response,"adoption"=>rows,"local_only"=>true,
        "configured_initial_materials"=>"Owned action/stage concepts, words and semantic compositions; no whole expression has been spoken or agreed.",
        "api_does_not_create_meanings"=>all(cn_bytes(fixture.states[actor]["symbol_mb_language"]["memory"]["targets"])==fixture.originals[actor] for actor in CN_ACTORS))
    write(joinpath(output,"api-adoption.json"),JSON3.write(report))
    if write_minutes
        # Observer-only post-meeting report; never supplied to participant MBs.
        record=LW.configured_symbol_minutes_local_record(report,public.topics,CN_ACTORS;
            meeting_id="local-combinations:"*response["request_hash"])
        minutes=LW.configured_symbol_teacher_minutes(record;enabled=true,output_dir=output)
        write(joinpath(output,"minutes-result.json"),JSON3.write(minutes))
        report["observer_minutes"]=minutes
    end
    println(JSON3.write(report))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 && ARGS[1] in ("--checks","--api","--api-with-minutes") || error("--checks OUTPUT | --api OUTPUT | --api-with-minutes OUTPUT")
    output=abspath(ARGS[2]);mkpath(output)
    ARGS[1]=="--checks" ? cn_checks(output) : cn_api(output;write_minutes=ARGS[1]=="--api-with-minutes")
end
