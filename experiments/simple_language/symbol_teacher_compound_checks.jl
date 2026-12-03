using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

stc_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
stc_clone(value)=begin io=IOBuffer();serialize(io,value);seekstart(io);deserialize(io) end

function stc_diary(state,ref,day)
    row=LW.configured_symbol_diary_json(LW.SymbolDiary.diary_readout(state,
        [(owner=state["actor"],source="meal-memory:$day",us=day*100-1,refs=[ref])];
        start_us=(day-1)*100,end_us=day*100))
    row["status"]="written";row["day"]=day
    row
end

function stc_fixture(;missing_composition=nothing,missing_component=nothing)
    states=LW.D();refs=LW.D();teacher=LW.D();daily=Any[LW.D("symbol_diary"=>LW.D()) for _ in 1:3]
    originals=LW.D()
    for (index,actor) in enumerate(LW.IDS)
        state=LW.incidental_item_state(actor,300+index)
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=300+index)
        states[actor]=state;memory=state["symbol_mb_language"]["memory"]
        owner_refs=LW.D()
        for (key,domain,payload) in (
                ("meal","object",LW.D("appearance"=>"brown_meal","H"=>3.25,"private_note"=>"owner-only")),
                ("acorn","object",LW.D("appearance"=>"brown_capped_ovoid","H"=>1.5)),
                ("processed","modifier",LW.D("modifier"=>"processed","H"=>2.0)))
            owner_refs[key]=LW.configured_symbol_mb_bind!(state,domain,key,payload)
            originals[owner_refs[key]]=stc_bytes(payload)
        end
        refs[actor]=owner_refs
        LW.symbol_observe!(memory,"known-acorn","どんぐり",Dict(owner_refs["acorn"]=>1.))
        actor==missing_component || LW.symbol_observe!(memory,"known-processing","かこう",Dict(owner_refs["processed"]=>1.))
        actor==missing_composition || LW.symbol_composition!(memory,owner_refs["meal"],[owner_refs["processed"],owner_refs["acorn"]])
        # The first diary has the earlier whole-object alias. Later diaries use
        # only the owner's existing composition once that alias is unavailable.
        LW.symbol_observe!(memory,"old-meal-name","ぱぴ",Dict(owner_refs["meal"]=>1.))
        daily[1]["symbol_diary"][actor]=stc_diary(state,owner_refs["meal"],1)
        memory["words"]["ぱぴ"]["links"][owner_refs["meal"]]["active"]=false
        for day in 2:3;daily[day]["symbol_diary"][actor]=stc_diary(state,owner_refs["meal"],day);end
    end
    LW.configured_symbol_diary_meeting_setup!(teacher,states,true)
    (;states,refs,teacher,daily,originals)
end

function stc_finish(fixture;word="かこう どんぐり",seen=Any[])
    LW.configured_symbol_diary_meeting_finish!(fixture.teacher,fixture.states,fixture.daily,3,100;
        propose=(presentations,published_names;profile)->begin
            push!(seen,deepcopy(presentations))
            LW.D("status"=>"validated","proposals"=>[
                LW.D("topic_id"=>topic["topic_id"],"word"=>word) for topic in presentations],
                "usage"=>LW.D("input_tokens"=>0,"output_tokens"=>0,"total_tokens"=>0),
                "cache_hit"=>false,"request_hash"=>"compound-fixture","attempts"=>0)
        end)
end

teacher_compound_evidence=LW.D()
teacher_compound_checks=@testset "teacher compounds keep owner meanings and existing composition" begin
    @testset "public combination is an actual diary expression, in known order" begin
        fixture=stc_fixture();owner=first(LW.IDS);state=fixture.states[owner]
        annotation=only(only(fixture.daily[2]["symbol_diary"][owner]["entries"])["annotations"])
        before=stc_bytes(fixture)
        expression=LW.configured_symbol_diary_known_expression(state,annotation)
        @test expression["word"]=="かこう どんぐり"
        @test [part["word"] for part in expression["components"]]==["かこう","どんぐり"]
        @test expression["components"][1]["descriptor"]==LW.D("type"=>"modifier","modifier"=>"processed")
        @test expression["components"][2]["descriptor"]==LW.D("type"=>"appearance","appearance"=>"brown_capped_ovoid")
        @test !occursin("symbol-target",JSON3.write(expression))
        @test !occursin("private_note",JSON3.write(expression))
        @test stc_bytes(fixture)==before
        changed=deepcopy(annotation);reverse!(changed["terms"])
        @test LW.configured_symbol_diary_known_expression(state,changed)===nothing
        changed=deepcopy(annotation);changed["expression"]="どんぐり かこう"
        @test LW.configured_symbol_diary_known_expression(state,changed)===nothing
        topic=only(LW.configured_symbol_diary_meeting_materials(state,fixture.daily,3,3))
        @test topic["known_expressions"]==[expression]
        @test stc_bytes(fixture)==before
    end
    @testset "known compound reaches own confirmation, adoption and diary revision" begin
        fixture=stc_fixture();seen=Any[];before_daily=stc_bytes(fixture.daily)
        result=stc_finish(fixture;seen);topic=only(result["topics"])
        @test topic["status"]=="agreed"
        @test Set(topic["adopted_by"])==Set(LW.IDS)
        @test only(only(seen))["known_expressions"][1]["word"]=="かこう どんぐり"
        @test stc_bytes(fixture.daily)==before_daily
        for actor in LW.IDS
            state=fixture.states[actor];memory=state["symbol_mb_language"]["memory"];refs=fixture.refs[actor]
            @test LW.configured_symbol_agreement_word(state,refs["meal"])=="かこう どんぐり"
            @test memory["pending"]===nothing
            @test !haskey(memory["words"],"かこう どんぐり")
            @test !haskey(memory["words"]["かこう"]["links"],refs["meal"])
            @test !haskey(memory["words"]["どんぐり"]["links"],refs["meal"])
            @test memory["compositions"][refs["meal"]]["components"]==[refs["processed"],refs["acorn"]]
            for ref in values(refs);@test stc_bytes(memory["targets"][ref])==fixture.originals[ref];end
            future=stc_diary(state,refs["meal"],4)
            @test future["text"]=="かこう どんぐり"
            @test only(only(future["entries"])["annotations"])["scope"]=="camp_shared"
        end
        before_states=stc_bytes(fixture.states)
        @test LW.configured_symbol_diary_revise!(fixture.daily,fixture.states,3)["revised_rows"]==length(LW.IDS)
        @test stc_bytes(fixture.states)==before_states
        for actor in LW.IDS
            old=fixture.daily[1]["symbol_diary"][actor]
            @test old["text"]=="ぱぴ"
            @test old["revised_text"]=="かこう どんぐり（ぱぴ）"
            @test fixture.daily[2]["symbol_diary"][actor]["text"]=="かこう どんぐり"
        end
        restored=stc_clone(fixture);before=stc_bytes(restored)
        @test stc_finish(restored)==result
        @test stc_bytes(restored)==before
        teacher_compound_evidence["known_compound"]=result
        teacher_compound_evidence["revised_first_day"]=fixture.daily[1]["symbol_diary"]
    end
    @testset "unknown structure or component defers without a supplied meaning" begin
        missing=last(LW.IDS)
        for mode in (:composition,:component)
            fixture=mode==:composition ? stc_fixture(;missing_composition=missing) : stc_fixture(;missing_component=missing)
            memory=fixture.states[missing]["symbol_mb_language"]["memory"];refs=fixture.refs[missing]
            composition_before=stc_bytes(get(memory,"compositions",LW.D()))
            words_before=stc_bytes(memory["words"])
            result=stc_finish(fixture);topic=only(result["topics"])
            @test topic["status"]=="deferred"
            @test topic["participants"][missing]=="uninterpretable"
            @test isempty(topic["adopted_by"])
            @test LW.configured_symbol_agreement_word(fixture.states[missing],refs["meal"])===nothing
            @test memory["pending"]===nothing
            @test stc_bytes(get(memory,"compositions",LW.D()))==composition_before
            @test stc_bytes(memory["words"])==words_before
            for ref in values(refs);@test stc_bytes(memory["targets"][ref])==fixture.originals[ref];end
            teacher_compound_evidence["unknown_$(mode)"]=result
        end
    end
end
if !isempty(ARGS)
    mkpath(ARGS[1]);write(joinpath(ARGS[1],"teacher_compound_checks.json"),JSON3.write(teacher_compound_evidence))
end
println("teacher compound tests: ",Test.get_test_counts(teacher_compound_checks))
