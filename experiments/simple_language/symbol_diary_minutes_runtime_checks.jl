# Exercise the normal meeting result -> observer diagnostic boundary with fake
# transport. No real API request or simulated long run is needed for this check.
include("symbol_diary_meeting_checks.jl")

function sdmr_response(payload)
    minute_input=JSON3.read(split(payload.input,'\n';limit=2)[2],LW.D)["meeting"]
    minute_reply=LW.D("summary"=>"公開会議の記録です。","topics"=>[
        LW.D("topic_id"=>topic["topic_id"],"word"=>topic["word"],"status"=>topic["status"],
            "confirmed_by"=>topic["confirmed_by"],"adopted_by"=>topic["adopted_by"],
            "note"=>"公開された確認と採用だけを記録しました。") for topic in minute_input["topics"]])
    (status=200,headers=Pair{String,String}[],body=JSON3.write(LW.D("status"=>"completed",
        "usage"=>LW.D("input_tokens"=>5,"output_tokens"=>7,"total_tokens"=>12),
        "output"=>[LW.D("type"=>"message","content"=>[
            LW.D("type"=>"output_text","text"=>JSON3.write(minute_reply))])])) )
end
sdmr_owner_bytes(fixture)=sdm_bytes((fixture.states,fixture.teacher,fixture.originals))

const SDMR_OUTPUT=mktempdir(isempty(ARGS) ? tempdir() : abspath(ARGS[1]);prefix="minutes-runtime-")
sdmr_tests=@testset "normal LW observer minutes boundary" begin
    @testset "OFF neither inspects nor appends observer output" begin
        minute_raw=LW.D("private"=>true);minute_before=sdm_bytes(minute_raw)
        minute_output=joinpath(SDMR_OUTPUT,"off")
        @test LW.configured_symbol_minutes_diary_attach!(minute_raw;output_dir=minute_output,
            send=_ -> error("OFF called transport"))===nothing
        @test sdm_bytes(minute_raw)==minute_before
        @test !haskey(minute_raw,"teacher_minutes")
        @test !ispath(minute_output)
        @test LW.configured_symbol_minutes_diary_attach!(nothing;enabled=true,output_dir=minute_output,
            send=_ -> error("nonmeeting called transport"))===nothing
        @test !ispath(minute_output)
    end
    @testset "completed meeting is saved before observer output; resume uses cache" begin
        minute_fixture=sdm_fixture();minute_row=sdm_finish(minute_fixture)
        minute_fixture.daily[3]["symbol_diary_meeting"]=minute_row
        minute_before=sdmr_owner_bytes(minute_fixture)
        minute_calls=Ref(0)
        minute_result=LW.configured_symbol_minutes_diary_attach!(minute_row;enabled=true,output_dir=SDMR_OUTPUT,
            send=payload->begin
                minute_calls[]+=1
                @test sdmr_owner_bytes(minute_fixture)==minute_before
                @test minute_fixture.teacher["symbol_diary_meeting"]["meetings"]["3"]==minute_row
                @test !occursin("private_story",JSON3.write(payload))
                @test !occursin("symbol-target",JSON3.write(payload))
                sdmr_response(payload)
            end)
        @test minute_calls[]==1
        @test minute_result["status"]=="validated"
        @test minute_result["attempts"]==1
        @test minute_result["usage"]["total_tokens"]==12
        @test minute_fixture.daily[3]["symbol_diary_meeting"]["teacher_minutes"]===minute_result
        @test !haskey(minute_fixture.teacher["symbol_diary_meeting"]["meetings"]["3"],"teacher_minutes")
        @test sdmr_owner_bytes(minute_fixture)==minute_before # Includes learner RNGs.
        @test LW.configured_symbol_minutes_diary_attach!(minute_row;enabled=true,output_dir=SDMR_OUTPUT,
            send=_ -> error("repeated diagnostic called transport"))===minute_result

        minute_restored=sdm_clone(minute_fixture)
        minute_repeated=sdm_finish(minute_restored)
        @test !haskey(minute_repeated,"teacher_minutes")
        minute_resume_before=sdmr_owner_bytes(minute_restored)
        minute_cached=LW.configured_symbol_minutes_diary_attach!(minute_repeated;enabled=true,output_dir=SDMR_OUTPUT,
            send=_ -> error("restored meeting called transport"))
        @test minute_cached["cache_hit"]
        @test minute_cached["attempts"]==0
        @test minute_cached["request_hash"]==minute_result["request_hash"]
        @test minute_cached["minutes"]==minute_result["minutes"]
        @test sdmr_owner_bytes(minute_restored)==minute_resume_before
    end
    @testset "no agenda, failed proposals and partial confirmations survive" begin
        minute_fixture=sdm_fixture();minute_empty=sdm_finish(minute_fixture;eligible=_ -> false)
        minute_before=sdmr_owner_bytes(minute_fixture)
        minute_result=LW.configured_symbol_minutes_diary_attach!(minute_empty;enabled=true,output_dir=SDMR_OUTPUT,
            send=_ -> error("no topics called transport"))
        @test minute_result["status"]=="no_topics"
        @test minute_result["attempts"]==0
        @test sdmr_owner_bytes(minute_fixture)==minute_before

        minute_fixture=sdm_fixture()
        minute_failed=LW.configured_symbol_diary_meeting_finish!(minute_fixture.teacher,minute_fixture.states,
            minute_fixture.daily,3,100;propose=(presentations,published;profile)->
                LW.D("status"=>"unavailable","proposals"=>Any[],"reason"=>"proposal_validation_exhausted"))
        minute_before=sdmr_owner_bytes(minute_fixture)
        minute_result=LW.configured_symbol_minutes_diary_attach!(minute_failed;enabled=true,output_dir=SDMR_OUTPUT,send=sdmr_response)
        @test minute_result["status"]=="validated"
        @test length(minute_result["minutes"]["topics"])==length(minute_failed["presentations"])
        @test all(topic["word"]===nothing && topic["status"]=="unavailable" for topic in minute_result["minutes"]["topics"])
        @test sdmr_owner_bytes(minute_fixture)==minute_before

        minute_fixture=sdm_fixture(;missing=first(LW.IDS));minute_partial=sdm_finish(minute_fixture)
        minute_before=sdmr_owner_bytes(minute_fixture)
        minute_result=LW.configured_symbol_minutes_diary_attach!(minute_partial;enabled=true,output_dir=SDMR_OUTPUT,send=sdmr_response)
        @test only(minute_result["minutes"]["topics"])["status"]=="deferred"
        @test isempty(only(minute_result["minutes"]["topics"])["adopted_by"])
        @test sdmr_owner_bytes(minute_fixture)==minute_before
    end
    @testset "minutes transport failure cannot change an already decided meeting" begin
        minute_fixture=sdm_fixture();minute_row=sdm_finish(minute_fixture)
        minute_before=sdmr_owner_bytes(minute_fixture)
        minute_result=LW.configured_symbol_minutes_diary_attach!(minute_row;enabled=true,
            output_dir=joinpath(SDMR_OUTPUT,"failed-transport"),send=_ -> error("injected failure"))
        @test minute_result["status"]=="unavailable"
        @test minute_result["reason"]=="transport_failure"
        @test minute_row["status"]=="completed"
        @test only(minute_row["topics"])["status"]=="agreed"
        @test sdmr_owner_bytes(minute_fixture)==minute_before
    end
end
sdmr_counts=Test.get_test_counts(sdmr_tests)
write(joinpath(SDMR_OUTPUT,"checks.json"),JSON3.write(LW.D(
    "passed"=>sdmr_counts.passes+sdmr_counts.cumulative_passes,
    "failed"=>sdmr_counts.fails+sdmr_counts.cumulative_fails,
    "errors"=>sdmr_counts.errors+sdmr_counts.cumulative_errors,"external_api_calls"=>0)))
println("normal LW minutes output: ",SDMR_OUTPUT)
