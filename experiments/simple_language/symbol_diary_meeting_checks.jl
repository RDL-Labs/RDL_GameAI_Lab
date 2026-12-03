using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_symbol_diary_meeting_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_diary_meeting.jl"))

sdm_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
sdm_clone(value)=begin io=IOBuffer();serialize(io,value);seekstart(io);deserialize(io) end
function sdm_fixture(;missing=nothing,actions=("walk",),days=3)
    states=LW.D();teacher=LW.D("actor"=>"teacher")
    daily=Any[LW.D("symbol_diary"=>LW.D()) for day in 1:days]
    originals=LW.D()
    for (actor_index,actor) in enumerate(LW.IDS)
        state=LW.incidental_item_state(actor,71+actor_index)
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=71+actor_index)
        states[actor]=state
        for day in 1:days
            entries=Any[]
            if actor!=missing
                for action in actions
                    payload=LW.D("actor"=>actor,"id"=>"op:$day:$actor:$action","action"=>action,
                        "outcome"=>"performed","executed_us"=>day*100,"H"=>2.75,
                        "context"=>LW.D("private_story"=>"never disclose","reward"=>-2))
                    ref=LW.configured_symbol_mb_bind!(state,"episode",payload["id"],payload)
                    old=string(Char(Int('A')+actor_index-1))
                    LW.symbol_observe!(state["symbol_mb_language"]["memory"],payload["id"]*":name",old,Dict(ref=>1.))
                    originals[ref]=sdm_bytes(payload)
                    push!(entries,LW.D("source"=>payload["id"],"us"=>day*100,"text"=>old,
                        "annotations"=>Any[LW.D("ref"=>ref,"expression"=>old,
                            "terms"=>Any[LW.D("word"=>old,"ref"=>ref)])],"unexpressed"=>Any[]))
                end
            end
            daily[day]["symbol_diary"][actor]=LW.D("owner"=>actor,"entries"=>entries,
                "text"=>join((entry["text"] for entry in entries),"\n"))
        end
    end
    LW.configured_symbol_diary_meeting_setup!(teacher,states,true)
    (;states,teacher,daily,originals)
end
function sdm_propose(presentations,published_names;profile)
    @test profile=="hiragana"
    @test !occursin("private_story",JSON3.write(presentations))
    @test !occursin("symbol-target",JSON3.write(presentations))
    @test all(speaker isa AbstractDict && haskey(speaker,"actor") for row in presentations for speaker in row["speakers"])
    LW.D("status"=>"validated","proposals"=>Any[LW.D("topic_id"=>row["topic_id"],
        "word"=>get(row["descriptor"],"action","")=="rest" ? "やすむ" : "あるく") for row in presentations],
        "usage"=>LW.D("input_tokens"=>0,"output_tokens"=>0),"request_hash"=>"fake",
        "cache_hit"=>false,"attempts"=>1)
end
sdm_finish(fixture,day=3;kwargs...)=LW.configured_symbol_diary_meeting_finish!(
    fixture.teacher,fixture.states,fixture.daily,day,100;propose=sdm_propose,kwargs...)

evidence=LW.D()
checks=@testset "diary presentation and owner consensus" begin
    @testset "disabled and periodic scheduling" begin
        fixture=sdm_fixture();raw=LW.D();before=sdm_bytes(raw)
        @test LW.configured_symbol_diary_meeting_setup!(raw,nothing,false)===nothing
        @test sdm_bytes(raw)==before
        @test LW.configured_symbol_diary_meeting_finish!(raw,nothing,nothing,3,100)===nothing
        before=sdm_bytes(fixture)
        @test sdm_finish(fixture,1)===nothing
        @test sdm_finish(fixture,2)===nothing
        @test sdm_bytes(fixture)==before
        @test_throws ErrorException LW.configured_symbol_diary_meeting_setup!(fixture.teacher,fixture.states,true;period_days=0)
    end
    @testset "independent own evidence supports a public all-member agreement" begin
        fixture=sdm_fixture();diaries_before=sdm_bytes(fixture.daily)
        result=sdm_finish(fixture);evidence["all_confirmed"]=result
        @test result["status"]=="completed"
        @test length(result["topics"])==1
        @test only(result["topics"])["status"]=="agreed"
        @test Set(only(result["topics"])["adopted_by"])==Set(LW.IDS)
        @test sdm_bytes(fixture.daily)==diaries_before
        refs=String[]
        for actor in LW.IDS
            state=fixture.states[actor];memory=state["symbol_mb_language"]["memory"]
            own=only(values(state["symbol_mb_language"]["diary_topics"]["topics"]))
            push!(refs,own["ref"])
            @test length(own["evidence_refs"])==3
            @test LW.configured_symbol_agreement_word(state,own["ref"])=="あるく"
            @test memory["pending"]===nothing
            for ref in own["evidence_refs"]
                @test sdm_bytes(memory["targets"][ref])==fixture.originals[ref]
                @test LW.configured_symbol_diary_topic_ref(state,ref)==own["ref"]
            end
            payload=LW.D("actor"=>actor,"id"=>"future:$actor","action"=>"walk","outcome"=>"performed","H"=>9.)
            future_ref=LW.configured_symbol_mb_bind!(state,"episode",payload["id"],payload)
            @test LW.configured_symbol_diary_topic_ref(state,future_ref)==own["ref"]
            blocked=LW.configured_symbol_mb_bind!(state,"episode","blocked:$actor",LW.D("actor"=>actor,"action"=>"walk","outcome"=>"blocked"))
            @test LW.configured_symbol_diary_topic_ref(state,blocked)==blocked
        end
        @test length(unique(refs))==length(LW.IDS)
        before=sdm_bytes(fixture)
        @test sdm_finish(fixture)==result
        @test sdm_bytes(fixture)==before
        restored=sdm_clone(fixture)
        @test sdm_finish(restored)==result
        @test_throws ErrorException LW.configured_symbol_diary_meeting_setup!(fixture.teacher,fixture.states,true;period_days=2)
    end
    @testset "one ungrounded or incapacitated owner prevents false whole-group agreement" begin
        for mode in ("unknown","incapacitated")
            missing=last(LW.IDS)
            fixture=sdm_fixture(;missing=mode=="unknown" ? missing : nothing)
            result=sdm_finish(fixture;eligible=a->mode!="incapacitated" || a!=missing)
            topic=only(result["topics"])
            @test topic["status"]=="deferred"
            @test isempty(topic["adopted_by"])
            @test topic["participants"][missing]==(mode=="unknown" ? "no_own_evidence" : "incapacitated")
            for actor in LW.IDS,entry in fixture.daily[1]["symbol_diary"][actor]["entries"]
                ref=only(entry["annotations"])["ref"]
                @test LW.configured_symbol_diary_topic_ref(fixture.states[actor],ref)==ref
            end
            evidence[mode]=result
        end
    end
    @testset "multiple meanings remain separate and unused agreement can close" begin
        fixture=sdm_fixture(;actions=("walk","rest"))
        result=sdm_finish(fixture)
        @test length(result["topics"])==2
        @test all(topic->topic["status"]=="agreed",result["topics"])
        for actor in LW.IDS
            state=fixture.states[actor]
            @test length(state["symbol_mb_language"]["diary_topics"]["topics"])==2
            oldref=only(first(fixture.daily[1]["symbol_diary"][actor]["entries"])["annotations"])["ref"]
            effective=LW.configured_symbol_diary_topic_ref(state,oldref)
            @test LW.configured_symbol_agreement_withdraw!(state,effective;source="local-close:$actor",now=301,reason="test")
            @test LW.configured_symbol_diary_topic_ref(state,oldref)==oldref
        end
    end
    @testset "live participants reaffirm without semantic rehearsal" begin
        fixture=sdm_fixture(;days=6)
        @test only(sdm_finish(fixture)["topics"])["status"]=="agreed"
        missing=last(LW.IDS)
        missing_topic=only(values(fixture.states[missing]["symbol_mb_language"]["diary_topics"]["topics"]))
        @test LW.configured_symbol_agreement_withdraw!(fixture.states[missing],missing_topic["ref"];
            source="lost-context",now=301,reason="test")
        prior_support=Dict(actor=>deepcopy(fixture.states[actor]["symbol_mb_language"]["memory"]["words"]["あるく"]["links"])
            for actor in LW.IDS if actor!=missing)
        result=sdm_finish(fixture,6)
        @test only(result["topics"])["status"]=="agreed"
        for (actor,links) in prior_support
            @test fixture.states[actor]["symbol_mb_language"]["memory"]["words"]["あるく"]["links"]==links
        end
    end
    @testset "real API adapter contract with fake network transport" begin
        fixture=sdm_fixture();sent=Any[]
        temporary=mktempdir(isempty(ARGS) ? tempdir() : mkpath(ARGS[1]);prefix="meeting-adapter-")
        callback=(presentations,published_names;profile)->LW.configured_symbol_teacher_propose(
            presentations,published_names;profile,output_dir=temporary,send=payload->begin
                push!(sent,payload)
                @test startswith(payload.input,"Return JSON matching the required proposals schema.\n")
                request=JSON3.read(split(payload.input,'\n';limit=2)[2],Dict{String,Any})
                @test request["word_form_rules"]["max_units"]==4
                @test all(speaker->haskey(speaker,"actor"),first(request["presentations"])["speakers"])
                @test !occursin("private_story",payload.input)
                @test !occursin("symbol-target",payload.input)
                proposal_text=JSON3.write(LW.D("proposals"=>[
                    LW.D("topic_id"=>topic["topic_id"],"word"=>"あるく") for topic in request["presentations"]]))
                (status=200,headers=[],body=JSON3.write(LW.D("status"=>"completed",
                    "usage"=>LW.D("input_tokens"=>20,"output_tokens"=>10,"total_tokens"=>30),
                    "output"=>[LW.D("type"=>"message","content"=>[
                        LW.D("type"=>"output_text","text"=>proposal_text)])])))
            end)
        result=LW.configured_symbol_diary_meeting_finish!(fixture.teacher,fixture.states,fixture.daily,3,100;propose=callback)
        @test length(sent)==1
        @test result["api"]["status"]=="validated"
        @test result["api"]["usage"]["total_tokens"]==30
        @test only(result["topics"])["status"]=="agreed"
        @test Set(only(result["topics"])["adopted_by"])==Set(LW.IDS)
        evidence["fake_transport_contract"]=result
    end
    @testset "published diary modifier vocabulary is not private/global vocabulary" begin
        fixture=sdm_fixture()
        for actor in LW.IDS
            state=fixture.states[actor]
            ref=LW.configured_symbol_mb_bind!(state,"modifier","seen-processing",LW.D("modifier"=>"processed"))
            entry=first(fixture.daily[1]["symbol_diary"][actor]["entries"])
            push!(entry["annotations"][1]["terms"],LW.D("word"=>"かこう","ref"=>ref))
            LW.configured_symbol_mb_bind!(state,"modifier","private-unseen",LW.D("modifier"=>"secret"))
        end
        glossary=LW.configured_symbol_diary_meeting_glossary(fixture.states,fixture.daily,3,3,collect(LW.IDS))
        @test any(row->row["word"]=="かこう" && row["descriptor"]==LW.D("type"=>"modifier","modifier"=>"processed"),glossary)
        @test !occursin("secret",JSON3.write(glossary))
    end
end
if !isempty(ARGS)
    mkpath(ARGS[1]);write(joinpath(ARGS[1],"meeting_checks.json"),JSON3.write(evidence))
end
println("diary meeting tests: ",Test.get_test_counts(checks))
