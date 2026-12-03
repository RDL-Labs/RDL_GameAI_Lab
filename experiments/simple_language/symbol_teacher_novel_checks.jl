using Test, JSON3, Serialization
module SymbolTeacherNovelFixture
const D=Dict{String,Any}
include("../../src/lw/configured_paths/symbol_word_forms.jl")
include("../../src/lw/configured_paths/symbol_teacher_api.jl")
end
const STN=SymbolTeacherNovelFixture
const D=Dict{String,Any}
const TEACHER_NOVEL_CHECK_ROOT=isempty(ARGS) ? mktempdir() : abspath(ARGS[1])
mkpath(TEACHER_NOVEL_CHECK_ROOT)
const TEACHER_NOVEL_CASES=mktempdir(TEACHER_NOVEL_CHECK_ROOT;prefix="cases-")

# 暫定固定の公開教材。行為/段階の意味は本人側fixtureで既知として用意する。
# この教官境界検査は語形・公開slot契約を扱い、本人の意味確認の代わりにはしない。
stn_action(action="process_food")=D("type"=>"action","action"=>action)
stn_stage(stage="completed")=D("type"=>"stage","stage"=>stage)
stn_slot(descriptor,words)=D("descriptor"=>descriptor,"words"=>words)
function stn_topic(id="process";action="process_food",outcome="processed",
        action_words=["かこう"],stage="completed",stage_words=["おわり"])
    D("topic_id"=>id,"descriptor"=>D("type"=>"action_outcome","action"=>action,"outcome"=>outcome),
        "speakers"=>[D("actor"=>"npc_a","old_words"=>["ぴゅ"],"occurrence_days"=>[1])],
        "allowed_compositions"=>[D("components"=>[
            stn_slot(stn_action(action),action_words),stn_slot(stn_stage(stage),stage_words)])])
end
stn_fruit()=D("topic_id"=>"fruit","descriptor"=>D("type"=>"appearance","appearance"=>"red_round_fruit"),"speakers"=>Any[])
stn_row(id,word)=D("topic_id"=>id,"word"=>word)
stn_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
stn_input(payload)=JSON3.read(split(payload.input,'\n';limit=2)[2],Dict{String,Any})
function stn_response(rows)
    reply=JSON3.write(D("proposals"=>rows))
    (status=200,headers=[],body=JSON3.write(D("status"=>"completed",
        "usage"=>D("input_tokens"=>10,"output_tokens"=>2,"total_tokens"=>12),
        "output"=>[D("type"=>"message","content"=>[D("type"=>"output_text",
            "text"=>reply)])])))
end
function stn_run(label,send;topics=[stn_topic()],names=Any[],allow_new_combinations=true)
    STN.configured_symbol_teacher_propose(topics,names;profile="hiragana",
        output_dir=joinpath(TEACHER_NOVEL_CASES,label),allow_new_combinations,send,
        pause=delay->error("unexpected transport pause"))
end
stn_validate(word;topics=[stn_topic()],names=Any[],allow_new_combinations=true)=
    STN.configured_symbol_teacher_validate([stn_row(only(topics)["topic_id"],word)],topics,names,"hiragana";allow_new_combinations)

teacher_novel_summary=@testset "new expressions require published ordered known components" begin
    @testset "primitive explanations and public projection" begin
        for descriptor in (stn_action(),stn_action("fish"),stn_stage(),stn_stage("ongoing"))
            @test STN.configured_symbol_teacher_public_descriptor(descriptor)==D("type"=>"unknown")
            @test STN.configured_symbol_teacher_public_descriptor(descriptor;allow_new_combinations=true)==descriptor
            explanation=STN.configured_symbol_teacher_topic_explanation(descriptor;allow_new_combinations=true)
            @test explanation["explanation_status"]=="known"
            @test !isempty(explanation["known_limits"])
        end
        @test STN.configured_symbol_teacher_topic_explanation(stn_stage("invented");allow_new_combinations=true)["explanation_status"]=="unknown"
        @test occursin("成功",only(STN.configured_symbol_teacher_topic_explanation(stn_stage();allow_new_combinations=true)["known_limits"]))
        topic=stn_topic(action_words=["かこう","こしらえ","かこう"])
        topic["private_memory"]="DO_NOT_SEND"
        composition=only(topic["allowed_compositions"])
        composition["result_ref"]="DO_NOT_SEND"
        composition["components"][1]["owner_ref"]="DO_NOT_SEND"
        composition["components"][1]["descriptor"]["world_state"]="DO_NOT_SEND"
        before=stn_bytes(topic)
        public=STN.configured_symbol_teacher_public([topic],Any[];allow_new_combinations=true)
        @test stn_bytes(topic)==before
        @test !occursin("DO_NOT_SEND",JSON3.write(public))
        @test only(public.topics)["known_expressions"]==Any[]
        projected=only(only(public.topics)["allowed_compositions"])
        @test Set(keys(projected))==Set(["components"])
        @test all(Set(keys(component))==Set(["descriptor","words"]) for component in projected["components"])
        @test first(projected["components"])["words"]==["かこう","こしらえ"]
        @test !haskey(only(STN.configured_symbol_teacher_public([topic],Any[]).topics),"allowed_compositions")
        malformed=stn_topic();malformed["allowed_compositions"]="DO_NOT_SEND"
        @test !haskey(only(STN.configured_symbol_teacher_public([malformed],Any[]).topics),"allowed_compositions")
        @test_throws ErrorException STN.configured_symbol_teacher_public([malformed],Any[];allow_new_combinations=true)
        for bad_components in (Any[],[stn_slot(stn_action(),["かこう"])],
                [stn_slot(stn_action(),["かこう"]) for _ in 1:5],
                [stn_slot(stn_action(),String[]),stn_slot(stn_stage(),["おわり"])],
                [stn_slot(stn_action(),["かこう おわり"]),stn_slot(stn_stage(),["おわり"])],
                [stn_slot(stn_action(),["かこう\t"]),stn_slot(stn_stage(),["おわり"])])
            malformed=stn_topic();malformed["allowed_compositions"]=[D("components"=>bad_components)]
            @test_throws ErrorException STN.configured_symbol_teacher_public([malformed],Any[];allow_new_combinations=true)
        end
    end

    @testset "new phrase contract and ordinary single words" begin
        @test isempty(stn_validate("かこう おわり").errors)
        @test !isempty(stn_validate("かこう おわり";allow_new_combinations=false).errors)
        @test isempty(stn_validate("かこう").errors)
        for word in ("おわり かこう","かこう とちゅう","つり おわり","かこう おわり おわり",
                "かこう  おわり","かこう\tおわり","加工 おわり","かこう おわり!","かこう あいうえお")
            @test !isempty(stn_validate(word).errors)
        end
        topic=stn_topic(action_words=["かこう","こしらえ"])
        @test isempty(stn_validate("こしらえ おわり";topics=[topic]).errors)
        topic_without_slots=stn_topic();delete!(topic_without_slots,"allowed_compositions")
        @test !isempty(stn_validate("かこう おわり";topics=[topic_without_slots]).errors)
        fish=stn_topic("fish";action="fish",outcome="fishing",action_words=["つり"],stage="ongoing",stage_words=["とちゅう"])
        @test isempty(stn_validate("つり とちゅう";topics=[fish]).errors)
        @test !isempty(stn_validate("つり おわり";topics=[fish]).errors)
        mixed=STN.configured_symbol_teacher_validate([stn_row("process","つり とちゅう"),stn_row("fish","かこう おわり")],
            [stn_topic(),fish],Any[],"hiragana";allow_new_combinations=true)
        @test !isempty(mixed.errors)
        topic_with_alternatives=stn_topic()
        append!(topic_with_alternatives["allowed_compositions"],fish["allowed_compositions"])
        @test !isempty(stn_validate("かこう とちゅう";topics=[topic_with_alternatives]).errors)
        known=stn_topic();delete!(known,"allowed_compositions")
        known["known_expressions"]=[D("word"=>"かこう おわり","components"=>[
            D("word"=>"かこう","descriptor"=>stn_action()),D("word"=>"おわり","descriptor"=>stn_stage())])]
        @test isempty(stn_validate("かこう おわり";topics=[known]).errors)
        @test isempty(stn_validate("かこう おわり";topics=[known],allow_new_combinations=false).errors)
        fruit=stn_fruit();published=[D("descriptor"=>fruit["descriptor"],"word"=>"くだもの")]
        @test isempty(stn_validate("くだもの";topics=[fruit],names=published).errors)
        @test !isempty(stn_validate("くだもの";names=published).errors)
        reserved=[D("descriptor"=>fish["descriptor"],"word"=>"かこう おわり")]
        @test !isempty(stn_validate("かこう おわり";names=reserved).errors)
        @test length(STN.configured_symbol_teacher_valid_previous([stn_row("process","かこう おわり")],[stn_topic()],Any[],"hiragana";allow_new_combinations=true))==1
        @test isempty(STN.configured_symbol_teacher_valid_previous([stn_row("process","かこう おわり")],[stn_topic()],Any[],"hiragana"))
    end

    @testset "opt-in request identity, prompt, cache, and retries" begin
        # Golden captured from the unchanged v5 request before this extension.
        legacy_empty=STN.configured_symbol_teacher_propose(Any[],Any[];profile="hiragana",output_dir=TEACHER_NOVEL_CASES)
        @test legacy_empty["request_hash"]=="43acc4e90968cdb36959a8d670b94783f5b2b916a43b2e1d6af45dfe58470b81"
        enabled_empty=STN.configured_symbol_teacher_propose(Any[],Any[];profile="hiragana",output_dir=TEACHER_NOVEL_CASES,allow_new_combinations=true)
        @test enabled_empty["request_hash"]!=legacy_empty["request_hash"]
        packets=Any[]
        response=stn_run("novel",payload->begin push!(packets,payload);stn_response([stn_row("process","かこう おわり")]) end)
        @test response["status"]=="validated"
        @test response["attempts"]==length(packets)==1
        request=JSON3.read(read(joinpath(TEACHER_NOVEL_CASES,"novel","teacher-api",response["request_hash"],"public-request.json"),String),D)
        @test request["version"]==STN.CONFIGURED_SYMBOL_TEACHER_NOVEL_VERSION
        @test occursin("need not have been used before",request["word_form_rules"]["expression_rule"])
        @test !occursin("must exactly match an already published",request["word_form_rules"]["expression_rule"])
        @test occursin("NEW expression",only(packets).instructions)
        @test !occursin("only for a known_expressions combination",only(packets).instructions)
        prompt=stn_input(only(packets));prompt_topic=only(prompt["presentations"])
        @test !occursin("既存記号から選ぶ課題ではありません",prompt["task_ja"])
        @test prompt_topic["known_expressions"]==Any[]
        @test all(component["explanation"]["explanation_status"]=="known" for component in only(prompt_topic["allowed_compositions"])["components"])
        @test !occursin("かこう おわり",JSON3.write(prompt_topic)) # Whole phrase was chosen by the stub teacher.
        cached=stn_run("novel",payload->error("cache must prevent transport"))
        @test cached["cache_hit"] && cached["attempts"]==0
        @test cached["request_hash"]==response["request_hash"]
        reordered=stn_topic();first(only(reordered["allowed_compositions"])["components"])["words"]=["かこう","かこう"]
        same=stn_run("novel",payload->error("canonical slots must reuse cache");topics=[reordered])
        @test same["cache_hit"] && same["request_hash"]==response["request_hash"]
        changed=stn_topic(stage_words=["おわり","しまい"])
        changed_result=stn_run("novel",payload->stn_response([stn_row("process","かこう おわり")]);topics=[changed])
        @test changed_result["request_hash"]!=response["request_hash"]
        legacy_packets=Any[]
        legacy=stn_run("legacy",payload->begin push!(legacy_packets,payload);stn_response([stn_row("process","かこう")]) end;allow_new_combinations=false)
        @test legacy["status"]=="validated"
        @test !haskey(only(stn_input(only(legacy_packets))["presentations"]),"allowed_compositions")
        without_slots=stn_topic();delete!(without_slots,"allowed_compositions")
        legacy_cached=stn_run("legacy",payload->error("OFF must ignore slots in request identity");topics=[without_slots],allow_new_combinations=false)
        @test legacy_cached["cache_hit"] && legacy_cached["request_hash"]==legacy["request_hash"]
        retry_packets=Any[];retry_topics=[stn_topic(),stn_fruit()]
        retried=stn_run("retry",payload->begin
            push!(retry_packets,payload)
            length(retry_packets)==1 ? stn_response([stn_row("process","かこう おわり"),stn_row("fruit","果物")]) :
                length(retry_packets)==2 ? stn_response([stn_row("process","かこう"),stn_row("fruit","くだもの")]) :
                stn_response([stn_row("process","かこう おわり"),stn_row("fruit","くだもの")])
        end;topics=retry_topics)
        @test retried["status"]=="validated" && retried["attempts"]==3
        @test stn_input(retry_packets[2])["validated_proposals_to_keep"]==[stn_row("process","かこう おわり")]
        @test any(error->occursin("must remain unchanged",error),stn_input(retry_packets[3])["validation_errors"])
        cache_path=joinpath(TEACHER_NOVEL_CASES,"novel","teacher-api",response["request_hash"],"validated.json")
        damaged=JSON3.read(read(cache_path,String),D);damaged["proposals"]=[stn_row("process","おわり かこう")]
        write(cache_path,JSON3.write(damaged))
        rejected=stn_run("novel",payload->error("damaged cache must not call transport"))
        @test rejected["status"]=="unavailable" && rejected["reason"]=="invalid_cached_proposals"
    end
end
counts=Test.get_test_counts(teacher_novel_summary)
write(joinpath(TEACHER_NOVEL_CHECK_ROOT,"teacher_novel_checks.json"),JSON3.write((passed=counts.passes+counts.cumulative_passes,
    failed=counts.fails+counts.cumulative_fails,errors=counts.errors+counts.cumulative_errors,
    external_api_calls=0,normal_version=STN.CONFIGURED_SYMBOL_TEACHER_RULES.version,
    opt_in_version=STN.CONFIGURED_SYMBOL_TEACHER_NOVEL_VERSION,case_directory=TEACHER_NOVEL_CASES)))
println("Teacher novel expression checks saved: ",TEACHER_NOVEL_CHECK_ROOT)
