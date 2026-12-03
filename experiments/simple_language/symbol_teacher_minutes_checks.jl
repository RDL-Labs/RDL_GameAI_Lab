using Test, JSON3, Serialization
module SymbolMinutesFixture
const D=Dict{String,Any}
include("../../src/lw/configured_paths/symbol_word_forms.jl")
include("../../src/lw/configured_paths/symbol_teacher_minutes.jl")
end
const SM=SymbolMinutesFixture
const D=Dict{String,Any}
const MINUTES_CHECK_ROOT=isempty(ARGS) ? mktempdir() : abspath(ARGS[1])
mkpath(MINUTES_CHECK_ROOT)
const MINUTES_CHECK_OUTPUT=mktempdir(MINUTES_CHECK_ROOT;prefix="cases-")

function sm_record()
    D("meeting_id"=>"day-3","members"=>["npc_b","npc_a"],"day"=>3,"status"=>"completed",
        "topics"=>[D("topic_id"=>"food","descriptor"=>D("type"=>"action_outcome","action"=>"eat","outcome"=>"ate"),
            "word"=>"たべる","confirmed_by"=>["npc_b","npc_a"],"adopted_by"=>["npc_a","npc_b"])])
end
sm_bytes(value)=begin minute_io=IOBuffer();serialize(minute_io,value);take!(minute_io) end
sm_input(payload)=JSON3.read(split(payload.input,'\n';limit=2)[2],Dict{String,Any})
function sm_reply(public_record)
    D("summary"=>"公開された会議結果を記録しました。",
        "topics"=>[D("topic_id"=>topic["topic_id"],"word"=>topic["word"],"status"=>topic["status"],
            "confirmed_by"=>copy(topic["confirmed_by"]),"adopted_by"=>copy(topic["adopted_by"]),
            "note"=>"公開された確認・採用の記録を転記しました。") for topic in public_record["topics"]])
end
function sm_response(reply;status="completed")
    (status=200,headers=[],body=JSON3.write(D("status"=>status,
        "usage"=>D("input_tokens"=>10,"output_tokens"=>5,"total_tokens"=>15),
        "output"=>[D("type"=>"message","content"=>[D("type"=>"output_text","text"=>JSON3.write(reply))])])) )
end
sm_send(payload)=sm_response(sm_reply(sm_input(payload)["meeting"]))
sm_run(label;record=sm_record(),send=sm_send,kwargs...)=SM.configured_symbol_teacher_minutes(record;
    enabled=true,output_dir=joinpath(MINUTES_CHECK_OUTPUT,label),send,pause=_ -> error("unexpected pause"),kwargs...)

minutes_test_summary=@testset "observer minutes preserve public meeting facts" begin
    @test SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES.max_topics==SM.CONFIGURED_SYMBOL_TEACHER_RULES.max_topics
    @test SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES.max_attempts==SM.CONFIGURED_SYMBOL_TEACHER_RULES.max_attempts
    @test SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES.max_output_tokens==SM.CONFIGURED_SYMBOL_TEACHER_RULES.max_output_tokens
    @testset "disabled and empty meetings never call API" begin
        minute_off_directory=joinpath(MINUTES_CHECK_OUTPUT,"off")
        minute_off=SM.configured_symbol_teacher_minutes(nothing;output_dir=minute_off_directory,
            send=_ -> error("disabled called API"))
        @test minute_off["status"]=="disabled"
        @test minute_off["attempts"]==0
        @test !ispath(minute_off_directory)
        minute_empty=sm_record();minute_empty["topics"]=Any[];minute_empty["status"]="no_topics"
        minute_none=sm_run("empty";record=minute_empty,send=_ -> error("empty called API"))
        @test minute_none["status"]=="no_topics"
        @test isempty(minute_none["minutes"]["topics"])
        @test minute_none["attempts"]==0
    end
    @testset "allowlist, explanations and caller isolation" begin
        minute_private=sm_record()
        minute_private["private_ref"]="PRIVATE_SENTINEL";minute_private["H"]="PRIVATE_SENTINEL"
        minute_private["probabilities"]="PRIVATE_SENTINEL";minute_private["failure_reason"]="PRIVATE_SENTINEL"
        minute_private["topics"][1]["private_ref"]="PRIVATE_SENTINEL"
        minute_private["topics"][1]["explanation"]="PRIVATE_SENTINEL"
        minute_private["topics"][1]["reason"]="PRIVATE_SENTINEL"
        minute_private["topics"][1]["descriptor"]["hidden_world"]="PRIVATE_SENTINEL"
        minute_before=sm_bytes(minute_private)
        minute_public=SM.configured_symbol_teacher_minutes_public(minute_private)
        @test !occursin("PRIVATE_SENTINEL",JSON3.write(minute_public))
        @test minute_public["members"]==["npc_a","npc_b"]
        @test minute_public["topics"][1]["status"]=="agreed"
        @test minute_public["topics"][1]["reason"]===nothing
        @test occursin("食べ物を食べ",minute_public["topics"][1]["explanation"]["description_ja"])
        minute_packets=Any[]
        minute_result=sm_run("privacy";record=minute_private,send=payload->begin
            push!(minute_packets,payload);sm_send(payload)
        end)
        @test minute_result["status"]=="validated"
        @test sm_bytes(minute_private)==minute_before
        @test only(minute_packets).store===false
        @test only(minute_packets).text.format.type=="json_object"
        @test occursin("JSON",only(minute_packets).input)
        @test occursin("四拍制限はありません",only(minute_packets).instructions)
        @test !occursin("PRIVATE_SENTINEL",JSON3.write(only(minute_packets)))
        for minute_file in readdir(minute_result["output_dir"];join=true)
            @test !occursin("PRIVATE_SENTINEL",read(minute_file,String))
        end
        @test isfile(joinpath(minute_result["output_dir"],"public-request.json"))
        @test isfile(joinpath(minute_result["output_dir"],"request-1.json"))
        @test isfile(joinpath(minute_result["output_dir"],"response-1.json"))
        @test isfile(joinpath(minute_result["output_dir"],"validated.json"))
        minute_markdown=read(joinpath(minute_result["output_dir"],"minutes.md"),String)
        @test occursin("公開記録から作成した事実表",minute_markdown)
        @test occursin("API生成の要約・注記",minute_markdown)
        @test occursin("議題1（たべる）",minute_markdown)
        @test !occursin("| food |",minute_markdown)
        push!(minute_public["members"],"outside")
        minute_public["topics"][1]["descriptor"]["action"]="outside"
        @test sm_bytes(minute_private)==minute_before
    end
    @testset "derive outcomes without hidden causes or fabricated consensus" begin
        minute_record=sm_record()
        minute_record["topics"][1]["confirmed_by"]=["npc_a"]
        minute_record["topics"][1]["adopted_by"]=String[]
        minute_topic=only(SM.configured_symbol_teacher_minutes_public(minute_record)["topics"])
        @test minute_topic["status"]=="deferred"
        @test minute_topic["reason"]=="recorded_confirmations_incomplete"
        minute_record["topics"][1]["confirmed_by"]=["npc_a","npc_b"]
        minute_record["topics"][1]["adopted_by"]=["npc_a"]
        minute_topic=only(SM.configured_symbol_teacher_minutes_public(minute_record)["topics"])
        @test minute_topic["status"]=="deferred"
        @test minute_topic["reason"]=="announcement_incomplete"
        minute_missing=deepcopy(minute_record["topics"][1]);minute_missing["topic_id"]="missing"
        minute_missing["word"]=nothing;minute_missing["confirmed_by"]=String[];minute_missing["adopted_by"]=String[]
        minute_missing["descriptor"]=D("type"=>"action","action"=>"unregistered")
        push!(minute_record["topics"],minute_missing)
        minute_public=SM.configured_symbol_teacher_minutes_public(minute_record)
        @test minute_public["topics"][2]["status"]=="unavailable"
        @test minute_public["topics"][2]["reason"]=="proposal_unavailable"
        @test minute_public["topics"][2]["explanation"]["explanation_status"]=="unknown"
        minute_result=sm_run("unavailable-topic";record=minute_record)
        @test minute_result["status"]=="validated"
        @test length(minute_result["minutes"]["topics"])==2
        @test minute_result["minutes"]["topics"][2]["word"]===nothing
        @test minute_result["minutes"]["topics"][2]["status"]=="unavailable"
        for minute_descriptor in (D("type"=>"action","action"=>"process_food"),D("type"=>"stage","stage"=>"ongoing"))
            minute_record["topics"][1]["descriptor"]=minute_descriptor
            @test only(filter(topic->topic["topic_id"]=="food",SM.configured_symbol_teacher_minutes_public(minute_record)["topics"]))["explanation"]["explanation_status"]=="known"
        end
        minute_record["status"]="unavailable"
        @test sm_run("unavailable-meeting";record=minute_record)["status"]=="validated"
    end
    @testset "invalid public records fail before network" begin
        minute_bad_records=Any[nothing,D()]
        for (minute_key,minute_value) in [("members",Any[]),("members",["npc_a","npc_a"]),("members",[1]),
                ("meeting_id",1),("day",true),("day",0),("day",1.5),("status","unknown"),("topics",D())]
            minute_record=sm_record();minute_record[minute_key]=minute_value;push!(minute_bad_records,minute_record)
        end
        for (minute_key,minute_value) in [("topic_id",1),("word",1),("word",""),("confirmed_by",["outside"]),
                ("confirmed_by",["npc_a","npc_a"]),("adopted_by",["outside"]),("descriptor",nothing)]
            minute_record=sm_record();minute_record["topics"][1][minute_key]=minute_value;push!(minute_bad_records,minute_record)
        end
        minute_record=sm_record();minute_record["topics"][1]["confirmed_by"]=["npc_a"];push!(minute_bad_records,minute_record)
        minute_record=sm_record();minute_record["topics"][1]["word"]=nothing;minute_record["topics"][1]["adopted_by"]=String[];push!(minute_bad_records,minute_record)
        minute_record=sm_record();push!(minute_record["topics"],deepcopy(minute_record["topics"][1]));push!(minute_bad_records,minute_record)
        minute_record=sm_record();minute_record["topics"]=fill(minute_record["topics"][1],SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES.max_topics+1);push!(minute_bad_records,minute_record)
        minute_record=sm_record();minute_record["status"]="no_topics";push!(minute_bad_records,minute_record)
        for (minute_index,minute_record) in enumerate(minute_bad_records)
            @test_throws ErrorException SM.configured_symbol_teacher_minutes_public(minute_record)
            minute_result=sm_run("invalid-$minute_index";record=minute_record,send=_ -> error("invalid input reached API"))
            @test minute_result["status"]=="unavailable"
            @test minute_result["attempts"]==0
        end
        minute_record=sm_record();minute_record["day"]=nothing
        @test SM.configured_symbol_teacher_minutes_public(minute_record)["day"]===nothing
    end
    @testset "exact fact validation and bounded repairs" begin
        minute_public=SM.configured_symbol_teacher_minutes_public(sm_record())
        minute_valid=sm_reply(minute_public)
        @test isempty(SM.configured_symbol_teacher_minutes_validate(minute_valid,minute_public).errors)
        minute_invalid=Any[nothing,D("summary"=>"only"),D("summary"=>"text","topics"=>D())]
        for (minute_key,minute_value) in [("topic_id","invented"),("word","くう"),("word",nothing),
                ("status","deferred"),("confirmed_by",["npc_a"]),("adopted_by",["npc_b","npc_a"]),("note",nothing)]
            minute_reply=deepcopy(minute_valid);minute_reply["topics"][1][minute_key]=minute_value;push!(minute_invalid,minute_reply)
        end
        minute_reply=deepcopy(minute_valid);minute_reply["topics"][1]["extra"]="forbidden";push!(minute_invalid,minute_reply)
        minute_reply=deepcopy(minute_valid);minute_reply["extra"]="forbidden";push!(minute_invalid,minute_reply)
        minute_reply=deepcopy(minute_valid);minute_reply["summary"]=nothing;push!(minute_invalid,minute_reply)
        minute_reply=deepcopy(minute_valid);push!(minute_reply["topics"],deepcopy(minute_reply["topics"][1]));push!(minute_invalid,minute_reply)
        minute_reply=deepcopy(minute_valid);empty!(minute_reply["topics"]);push!(minute_invalid,minute_reply)
        for minute_reply in minute_invalid
            @test !isempty(SM.configured_symbol_teacher_minutes_validate(minute_reply,minute_public).errors)
        end
        minute_record=sm_record();minute_record["topics"][1]["adopted_by"]=["npc_a"]
        minute_attempts=Any[]
        minute_repaired=sm_run("repaired";record=minute_record,send=payload->begin
            push!(minute_attempts,payload);minute_reply=sm_reply(sm_input(payload)["meeting"])
            length(minute_attempts)==1 && (minute_reply["topics"][1]["status"]="agreed")
            sm_response(minute_reply)
        end)
        @test minute_repaired["status"]=="validated"
        @test minute_repaired["attempts"]==2
        @test minute_repaired["minutes"]["topics"][1]["status"]=="deferred"
        @test !isempty(sm_input(minute_attempts[2])["validation_errors"])
        @test minute_repaired["usage"]["total_tokens"]==30
        minute_exhausted=sm_run("exhausted";record=minute_record,send=payload->begin
            minute_reply=sm_reply(sm_input(payload)["meeting"]);minute_reply["topics"][1]["status"]="agreed";sm_response(minute_reply)
        end)
        @test minute_exhausted["status"]=="unavailable"
        @test minute_exhausted["attempts"]==SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES.max_attempts
        @test minute_exhausted["minutes"]===nothing
        @test sm_run("incomplete";send=payload->sm_response(sm_reply(sm_input(payload)["meeting"]);status="incomplete"))["status"]=="unavailable"
    end
    @testset "cache identity, damaged cache, transport and credential isolation" begin
        minute_first=sm_run("cache")
        minute_cached=sm_run("cache";send=_ -> error("cache called API"))
        @test minute_cached["cache_hit"]
        @test minute_cached["attempts"]==0
        @test minute_cached["minutes"]==minute_first["minutes"]
        minute_changed=sm_record();minute_changed["topics"][1]["adopted_by"]=["npc_a"]
        @test sm_run("cache";record=minute_changed)["request_hash"]!=minute_first["request_hash"]
        @test sm_run("cache";model="fake-other-model")["request_hash"]!=minute_first["request_hash"]
        minute_reordered=sm_record();reverse!(minute_reordered["members"]);reverse!(minute_reordered["topics"][1]["confirmed_by"])
        @test sm_run("cache";record=minute_reordered,send=_ -> error("canonical cache called API"))["cache_hit"]
        minute_cache_path=joinpath(minute_first["output_dir"],"validated.json")
        minute_bad_cache=JSON3.read(read(minute_cache_path,String),Dict{String,Any})
        minute_bad_cache["minutes"]["topics"][1]["status"]="deferred"
        write(minute_cache_path,JSON3.write(minute_bad_cache))
        minute_damaged=sm_run("cache";send=_ -> error("damaged cache called API"))
        @test minute_damaged["status"]=="unavailable"
        @test minute_damaged["reason"]=="invalid_cached_minutes"
        write(minute_cache_path,"{")
        @test sm_run("cache";send=_ -> error("broken JSON cache called API"))["status"]=="unavailable"
        minute_transport=sm_run("transport";send=_ -> error("SECRET_CREDENTIAL_SENTINEL"))
        @test minute_transport["status"]=="unavailable"
        @test minute_transport["reason"]=="transport_failure"
        for minute_file in readdir(minute_transport["output_dir"];join=true)
            @test !occursin("SECRET_CREDENTIAL_SENTINEL",read(minute_file,String))
        end
        minute_calls=Ref(0);minute_pauses=Float64[]
        minute_retry=SM.configured_symbol_teacher_minutes(sm_record();enabled=true,output_dir=joinpath(MINUTES_CHECK_OUTPUT,"rate-limit"),
            pause=delay->push!(minute_pauses,delay),send=payload->begin
                minute_calls[]+=1
                minute_calls[]==1 ? (status=429,headers=["retry-after"=>"0"],body=JSON3.write(D("error"=>D("code"=>"rate_limit_exceeded")))) : sm_send(payload)
            end)
        @test minute_retry["status"]=="validated"
        @test minute_calls[]==2
        @test minute_pauses==[1.0]
    end
end
minute_counts=Test.get_test_counts(minutes_test_summary)
write(joinpath(MINUTES_CHECK_ROOT,"teacher_minutes_checks.json"),JSON3.write((passed=minute_counts.passes+minute_counts.cumulative_passes,
    failed=minute_counts.fails+minute_counts.cumulative_fails,errors=minute_counts.errors+minute_counts.cumulative_errors,external_api_calls=0,
    model=SM.CONFIGURED_SYMBOL_TEACHER_MODEL,limits=SM.CONFIGURED_SYMBOL_TEACHER_MINUTES_RULES,case_directory=MINUTES_CHECK_OUTPUT)))
println("Teacher minutes checks saved: ",MINUTES_CHECK_ROOT)
