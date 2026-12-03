# Postprocess an already completed local naming meeting; never rerun naming.
# --checks uses fake replies only; --api explicitly requests observer minutes.
using Test, JSON3, Serialization
include("teacher_new_combination_local.jl")
isdefined(LW,:configured_symbol_minutes_local_record) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_minutes_records.jl"))

function cm_saved_record(input_dir)
    report=JSON3.read(read(joinpath(input_dir,"api-adoption.json"),String),D)
    request_hash=report["api"]["request_hash"]
    occursin(r"^[0-9a-f]{64}$",request_hash) || error("invalid naming request hash")
    public_path=joinpath(input_dir,"public-request.json")
    isfile(public_path) || (public_path=joinpath(input_dir,"teacher-api",request_hash,"public-request.json"))
    public_request=JSON3.read(read(public_path,String),D)
    # This saved experiment declared these three participants. Never infer
    # the full membership from only the people who happened to confirm.
    LW.configured_symbol_minutes_local_record(report,public_request["presentations"],CN_ACTORS;
        meeting_id="local-combinations:"*request_hash)
end

function cm_fake_response(payload)
    packet=JSON3.read(split(payload.input,'\n';limit=2)[2],D)
    record=packet["meeting"]
    minutes=D("summary"=>"保存された会議記録を要約します。", "topics"=>[
        D("topic_id"=>topic["topic_id"],"word"=>topic["word"],"status"=>topic["status"],
            "confirmed_by"=>topic["confirmed_by"],"adopted_by"=>topic["adopted_by"],
            "note"=>"記録された確認と合意の範囲を示します。") for topic in record["topics"]])
    (status=200,headers=Pair{String,String}[],body=JSON3.write(D("status"=>"completed",
        "output"=>[D("type"=>"message","content"=>[D("type"=>"output_text","text"=>JSON3.write(minutes))])],
        "usage"=>D("input_tokens"=>0,"output_tokens"=>0,"total_tokens"=>0))))
end

function cm_checks(output)
    checks=@testset "minutes reflect public outcomes without changing participants" begin
        fixture=cn_fixture();public=cn_public(fixture)
        rows=cn_apply!(fixture,public,cn_expected(public))
        report=D("api"=>D("status"=>"validated","proposals"=>cn_expected(public)),"adoption"=>rows)
        before=cn_bytes((fixture,public,report))
        record=LW.configured_symbol_minutes_local_record(report,public.topics,CN_ACTORS;meeting_id="checks:local")
        @test cn_bytes((fixture,public,report))==before
        @test all(length(topic["confirmed_by"])==3 && length(topic["adopted_by"])==3 for topic in record["topics"])
        @test !occursin("decision_ref",JSON3.write(record))
        @test !occursin("symbol-target",JSON3.write(record))
        @test !occursin("probability",JSON3.write(record))
        @test !occursin("private_note",JSON3.write(record))
        inconsistent=deepcopy(report);inconsistent["api"]["status"]="unavailable"
        @test_throws ErrorException LW.configured_symbol_minutes_local_record(inconsistent,public.topics,CN_ACTORS;meeting_id="bad:status")
        inconsistent=deepcopy(report);first(inconsistent["adoption"])["owners"][first(CN_ACTORS)]["word"]="ちがう"
        @test_throws ErrorException LW.configured_symbol_minutes_local_record(inconsistent,public.topics,CN_ACTORS;meeting_id="bad:confirmation")
        response=LW.configured_symbol_teacher_minutes(record;enabled=true,output_dir=mktempdir(output),send=cm_fake_response)
        @test response["status"]=="validated"
        @test cn_bytes((fixture,public,report))==before # Includes all own MBs/RNG.

        negative=cn_fixture(;missing_word=first(CN_ACTORS));public=cn_public(fixture)
        rows=cn_apply!(negative,public,cn_expected(public))
        report=D("api"=>D("status"=>"validated","proposals"=>cn_expected(public)),"adoption"=>rows)
        record=LW.configured_symbol_minutes_local_record(report,public.topics,CN_ACTORS;meeting_id="checks:partial")
        projected=LW.configured_symbol_teacher_minutes_public(record)
        completed=only(filter(t->get(t["descriptor"],"outcome",nothing)=="processed",projected["topics"]))
        @test completed["status"]=="deferred"
        @test Set(completed["confirmed_by"])==Set(["learner_b","learner_c"])
        @test isempty(completed["adopted_by"])
        @test !occursin("unknown_word_or_relation",JSON3.write(projected))

        normal=D("day"=>9,"members"=>collect(CN_ACTORS),"presentations"=>public.topics,
            "status"=>"unavailable","topics"=>Any[],"api"=>D("reason"=>"proposal_validation_exhausted"))
        record=LW.configured_symbol_minutes_diary_record(normal)
        @test length(record["topics"])==4
        @test all(topic["word"]===nothing for topic in record["topics"])
        response=LW.configured_symbol_teacher_minutes(record;enabled=true,output_dir=mktempdir(output),send=cm_fake_response)
        @test response["status"]=="validated"
        @test all(topic["status"]=="unavailable" for topic in response["minutes"]["topics"])
    end
    counts=Test.get_test_counts(checks)
    write(joinpath(output,"integration-checks.json"),JSON3.write(D("passed"=>counts.passes+counts.cumulative_passes,
        "failed"=>counts.fails+counts.cumulative_fails,"errors"=>counts.errors+counts.cumulative_errors,"external_api_calls"=>0)))
end

function cm_api(input_dir,output)
    record=cm_saved_record(input_dir)
    if isempty(get(ENV,"OPENAI_API_KEY",""))
        ENV["OPENAI_API_KEY"]=strip(read(`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String))
    end
    isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher credential unavailable")
    result=LW.configured_symbol_teacher_minutes(record;enabled=true,output_dir=output)
    write(joinpath(output,"minutes-result.json"),JSON3.write(result))
    println(JSON3.write(result))
end

if abspath(PROGRAM_FILE)==@__FILE__
    if length(ARGS)==2 && ARGS[1]=="--checks"
        output=abspath(ARGS[2]);mkpath(output);cm_checks(output)
    elseif length(ARGS)==3 && ARGS[1]=="--api"
        output=abspath(ARGS[3]);mkpath(output);cm_api(abspath(ARGS[2]),output)
    else
        error("--checks OUTPUT | --api SAVED_LOCAL_MEETING OUTPUT")
    end
end
