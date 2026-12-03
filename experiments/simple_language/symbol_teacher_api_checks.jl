using Test, JSON3, Random, Serialization
module SymbolTeacherFixture
const D=Dict{String,Any}
include("../../src/lw/configured_paths/symbol_word_forms.jl")
include("../../src/lw/configured_paths/symbol_teacher_api.jl")
end
const ST=SymbolTeacherFixture
const D=Dict{String,Any}
const TEACHER_CHECK_ROOT=isempty(ARGS) ? mktempdir() : abspath(ARGS[1])
mkpath(TEACHER_CHECK_ROOT)
const TEACHER_CHECK_OUTPUT=mktempdir(TEACHER_CHECK_ROOT;prefix="cases-")
st_topic(id="food";descriptor=D("type"=>"action_outcome","action"=>"eat","outcome"=>"ate"))=
    D("topic_id"=>id,"descriptor"=>descriptor,"speakers"=>[
        D("actor"=>"npc_a","old_words"=>["ぴゅ"],"occurrence_days"=>[1,2,3])])
st_row(id,word)=D("topic_id"=>id,"word"=>word)
function st_response(proposals;status="completed",tokens=10,reply=nothing)
    text=reply===nothing ? JSON3.write(D("proposals"=>proposals)) : reply
    (status=200,headers=[],body=JSON3.write(D("status"=>status,
        "usage"=>D("input_tokens"=>tokens,"output_tokens"=>2,"total_tokens"=>tokens+2),
        "output"=>[D("type"=>"message","content"=>[D("type"=>"output_text","text"=>text)])])))
end
st_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
st_input(payload)=JSON3.read(split(payload.input,'\n';limit=2)[2],Dict{String,Any})
function st_run_case(label,send;topics=[st_topic()],names=Any[],profile="hiragana",pause=x->error("unexpected pause"))
    ST.configured_symbol_teacher_propose(topics,names;profile,output_dir=joinpath(TEACHER_CHECK_OUTPUT,label),send,pause)
end

teacher_test_summary=@testset "teacher proposals use shared forms without deciding meaning" begin
    hiragana=ST.configured_symbol_teacher_rules("hiragana")
    @test hiragana["ordinary_units"]==collect(ST.SYMBOL_WORD_ORDINARY_MORAS)
    @test hiragana["sokuon_following_units"]==collect(ST.SYMBOL_WORD_SOKUON_FOLLOWING)
    @test hiragana["max_units"]==4
    english=ST.configured_symbol_teacher_rules(:english)
    @test english["onsets"]==collect(ST.SYMBOL_WORD_ENGLISH_ONSETS)
    @test english["nuclei"]==collect(ST.SYMBOL_WORD_ENGLISH_NUCLEI)
    @test english["codas"]==collect(ST.SYMBOL_WORD_ENGLISH_CODAS)
    @test english["max_units"]==ST.SYMBOL_WORD_ENGLISH_FORM_RULES.max_syllables
    @test_throws ArgumentError ST.configured_symbol_teacher_rules("English")
    for (word,valid) in [("どんぐり",true),("きゃく",true),("きっぷ",true),("たべる",true),
            ("あいうえお",false),("んあ",false),("あんん",false),("っか",false),("あっ",false),
            ("あっが",false),("あっん",false),("きゃっ",false),("ぁ",false),("ゔ",false),
            ("を",false),("カナ",false),("食べる",false),("あー",false),(" たべる",false),
            ("たべる ",false),("たべる!",false),("かこう どんぐり",false),("A",false),("fish",false)]
        validation=ST.configured_symbol_teacher_validate([st_row("food",word)],[st_topic()],Any[],"hiragana")
        @test isempty(validation.errors)==valid
    end
    @test ST.configured_symbol_valid_word("A") # Older memory remains compatible.
    @test ST.configured_symbol_valid_word("fish")
    @test isempty(ST.configured_symbol_teacher_validate([st_row("food","fish")],[st_topic()],Any[],"english").errors)
    @test !isempty(ST.configured_symbol_teacher_validate([st_row("food","Fish")],[st_topic()],Any[],"english").errors)
    @test !isempty(ST.configured_symbol_teacher_validate([st_row("food","たべる")],[st_topic()],Any[],"english").errors)

    for malformed in (nothing,D(),[st_row("missing","たべる")],Any[],
            [st_row("food","たべる"),st_row("food","くう")],
            [D("topic_id"=>"food","word"=>"たべる","meaning"=>"secret")],
            [st_row("food",12)])
        @test !isempty(ST.configured_symbol_teacher_validate(malformed,[st_topic()],Any[],"hiragana").errors)
    end
    other=st_topic("move";descriptor=D("type"=>"action_outcome","action"=>"walk","outcome"=>"performed"))
    @test !isempty(ST.configured_symbol_teacher_validate([st_row("food","たべる"),st_row("move","たべる")],
        [st_topic(),other],Any[],"hiragana").errors)
    published=[D("descriptor"=>st_topic()["descriptor"],"word"=>"たべる")]
    @test isempty(ST.configured_symbol_teacher_validate([st_row("food","たべる")],[st_topic()],published,"hiragana").errors)
    @test !isempty(ST.configured_symbol_teacher_validate([st_row("move","たべる")],[other],published,"hiragana").errors)

    topics=[st_topic()];topics[1]["private_world_state"]="NOT_PUBLIC"
    topics[1]["speakers"][1]["private_mb"]="NOT_PUBLIC"
    before=st_bytes(topics);calls=Ref(0);payloads=Any[]
    send=payload->begin
        calls[]+=1;push!(payloads,payload)
        # Emulate the real JSON-mode protocol gate independently of instructions.
        if !occursin("json",lowercase(payload.input))
            return (status=400,headers=[],body="{\"error\":{\"code\":\"invalid_request_error\",\"param\":\"input\"}}")
        end
        st_response([st_row("food",calls[]==1 ? "食べる" : "たべる")])
    end
    rng_before=copy(Random.default_rng())
    corrected=st_run_case("correction",send;topics)
    rng_after=copy(Random.default_rng())
    @test corrected["status"]=="validated"
    @test corrected["attempts"]==calls[]==2
    @test corrected["proposals"]==[st_row("food","たべる")]
    @test corrected["usage"]["total_tokens"]==24
    @test st_bytes(topics)==before
    @test rand(rng_before,UInt64,4)==rand(rng_after,UInt64,4)
    @test payloads[1].store===false
    @test payloads[1].model==ST.CONFIGURED_SYMBOL_TEACHER_MODEL
    @test payloads[1].max_output_tokens==ST.CONFIGURED_SYMBOL_TEACHER_RULES.max_output_tokens
    @test all(payload->occursin("json",lowercase(payload.input)),payloads)
    @test startswith(payloads[1].input,"Return JSON matching the required proposals schema.\n")
    @test !occursin("NOT_PUBLIC",payloads[1].input)
    @test all(st_input(payloads[1])["word_form_rules"][key]==value for (key,value) in hiragana)
    @test !isempty(st_input(payloads[2])["validation_errors"])
    cached=st_run_case("correction",payload->error("cache must avoid transport");topics)
    @test cached["cache_hit"]===true
    @test cached["attempts"]==0
    @test cached["proposals"]==corrected["proposals"]
    @test cached["usage"]==corrected["usage"]
    reordered=[D("speakers"=>topics[1]["speakers"],"descriptor"=>D("outcome"=>"ate","action"=>"eat","type"=>"action_outcome"),"topic_id"=>"food")]
    cached_reordered=st_run_case("correction",payload->error("canonical cache missed");topics=reordered)
    @test cached_reordered["cache_hit"]===true
    @test cached_reordered["request_hash"]==corrected["request_hash"]

    english_payloads=Any[]
    english_result=st_run_case("english",payload->begin
        push!(english_payloads,payload);st_response([st_row("food","fish")])
    end;profile="english")
    @test english_result["status"]=="validated"
    @test english_result["proposals"]==[st_row("food","fish")]
    @test all(st_input(only(english_payloads))["word_form_rules"][key]==value for (key,value) in english)

    cache_path=joinpath(TEACHER_CHECK_OUTPUT,"correction/teacher-api",corrected["request_hash"],"validated.json")
    corrupted=deepcopy(corrected);corrupted["proposals"][1]["word"]="INVALID"
    write(cache_path,JSON3.write(corrupted))
    bad_cache=st_run_case("correction",payload->error("damaged cache must be explicit");topics)
    @test bad_cache["status"]=="unavailable"
    @test bad_cache["reason"]=="invalid_cached_proposals"
    @test isempty(bad_cache["proposals"])

    attempts=Ref(0)
    exhausted=st_run_case("exhaustion",payload->begin attempts[]+=1;st_response([st_row("food","NOT_ALLOWED")]) end)
    @test exhausted["status"]=="unavailable"
    @test exhausted["attempts"]==attempts[]==3
    @test exhausted["reason"]=="proposal_validation_exhausted"
    @test isempty(exhausted["proposals"])
    @test exhausted["usage"]["total_tokens"]==36

    incomplete_calls=Ref(0)
    recovered=st_run_case("incomplete",payload->begin
        incomplete_calls[]+=1
        st_response([st_row("food","たべる")];status=incomplete_calls[]==1 ? "incomplete" : "completed",tokens=7)
    end)
    @test recovered["status"]=="validated"
    @test recovered["usage"]["total_tokens"]==18
    @test recovered["usage"]["input_tokens"]==14

    for (label,raw) in (("broken","{"),("wrongshape","{\"status\":\"completed\",\"output\":null,\"usage\":null}"))
        failed=st_run_case(label,payload->(status=200,headers=[],body=raw))
        @test failed["status"]=="unavailable"
        @test failed["attempts"]==3
    end
    wrong_reply=st_run_case("extra-key",payload->st_response(Any[];reply="{\"proposals\":[],\"note\":\"new rule\"}"))
    @test wrong_reply["status"]=="unavailable"

    rate_calls=Ref(0);pauses=Float64[]
    rate=st_run_case("rate",payload->begin
        rate_calls[]+=1
        rate_calls[]==1 ? (status=429,headers=["Retry-After"=>"0"],body="{\"error\":{\"code\":\"rate_limit_exceeded\"}}") :
            st_response([st_row("food","たべる")])
    end;pause=x->push!(pauses,x))
    @test rate["status"]=="validated"
    @test rate_calls[]==2
    @test pauses==[1.]
    @test isfile(joinpath(TEACHER_CHECK_OUTPUT,"rate/teacher-api",rate["request_hash"],"api-retries.jsonl"))
    for (label,status,code) in (("quota",429,"insufficient_quota"),("auth",401,"invalid_api_key"))
        failed=st_run_case(label,payload->(status=status,headers=[],body=JSON3.write(D("error"=>D("code"=>code)))))
        @test failed["status"]=="unavailable"
        @test failed["reason"]=="transport_failure"
        @test failed["attempts"]==1
    end
    sanitized=st_run_case("exception",payload->error("do not disclose PRIVATE_EXCEPTION"))
    @test !occursin("PRIVATE_EXCEPTION",JSON3.write(sanitized))
    @test sanitized["reason"]=="transport_failure"
    @test_throws InterruptException st_run_case("interrupt",payload->throw(InterruptException()))
    empty_result=st_run_case("empty",payload->error("empty meeting called transport");topics=Any[])
    @test empty_result["status"]=="validated" && empty_result["attempts"]==0
    @test_throws ErrorException st_run_case("duplicate-input",payload->error("no transport");topics=[st_topic(),st_topic()])
    @test_throws ErrorException st_run_case("too-many",payload->error("no transport");topics=[st_topic(string(i)) for i in 1:9])
    @testset "public Japanese explanations and known combinations" begin
        compound=st_topic("meal";descriptor=D("type"=>"appearance","appearance"=>"brown_meal","private"=>"NOT_PUBLIC"))
        compound["known_expressions"]=[D("word"=>"かこう どんぐり","private_ref"=>"NOT_PUBLIC",
            "components"=>[D("word"=>"かこう","descriptor"=>D("type"=>"modifier","modifier"=>"processed")),
                D("word"=>"どんぐり","descriptor"=>D("type"=>"appearance","appearance"=>"brown_capped_ovoid"))])]
        public=ST.configured_symbol_teacher_public([compound],Any[])
        @test !occursin("NOT_PUBLIC",JSON3.write(public))
        @test public.topics[1]["explanation"]["kind"]=="object_appearance"
        @test !occursin("どんぐり",public.topics[1]["explanation"]["description_ja"])
        @test isempty(ST.configured_symbol_teacher_validate([st_row("meal","かこう どんぐり")],public.topics,Any[],"hiragana").errors)
        @test ST.configured_symbol_teacher_expression_valid("かこう どんぐり","hiragana")
        @test !ST.configured_symbol_teacher_expression_valid("かこう  どんぐり","hiragana")
        @test !ST.configured_symbol_teacher_expression_valid("かこう\tどんぐり","hiragana")
        @test !ST.configured_symbol_teacher_expression_valid("かこうどんぐり","hiragana")
        @test !ST.configured_symbol_teacher_expression_valid("あ あ あ あ あ","hiragana")
        @test !ST.configured_symbol_teacher_expression_valid("あいうえお どんぐり","hiragana")
        @test !isempty(ST.configured_symbol_teacher_validate([st_row("meal","やき どんぐり")],public.topics,Any[],"hiragana").errors)
        without=deepcopy(compound);delete!(without,"known_expressions")
        @test !isempty(ST.configured_symbol_teacher_validate([st_row("meal","かこう どんぐり")],[without],Any[],"hiragana").errors)
        malformed=deepcopy(compound);reverse!(malformed["known_expressions"][1]["components"])
        @test_throws ErrorException ST.configured_symbol_teacher_public([malformed],Any[])
        frames=Any[]
        response=st_run_case("compound",payload->begin
            push!(frames,payload);st_response([st_row("meal","かこう どんぐり")])
        end;topics=[compound])
        @test response["status"]=="validated"
        @test response["proposals"]==[st_row("meal","かこう どんぐり")]
        @test occursin("ordinary, recognizable Japanese",only(frames).instructions)
        @test occursin("do not replace a known composition",only(frames).instructions)
        @test st_input(only(frames))["word_form_rules"]["max_expression_terms"]==ST.SYMBOL_EXPRESSION_RULES.max_terms
        @test ST.configured_symbol_teacher_expression_valid("prep fish","english")
        @test !ST.configured_symbol_teacher_expression_valid("かこう どんぐり","english")
        action_public=ST.configured_symbol_teacher_public([st_topic()],Any[])
        context=ST.configured_symbol_teacher_prompt_context(action_public)
        @test !haskey(context["presentations"][1]["speakers"][1],"old_words")
        @test haskey(action_public.topics[1]["speakers"][1],"old_words")
        @test context["presentations"][1]["explanation"]["description_ja"]==action_public.topics[1]["explanation"]["description_ja"]
        unknown=st_topic("unknown";descriptor=D("type"=>"action_outcome","action"=>"unknown","outcome"=>"unknown"))
        @test haskey(ST.configured_symbol_teacher_prompt_context(ST.configured_symbol_teacher_public([unknown],Any[]))["presentations"][1]["speakers"][1],"old_words")
        agreed_name=D("descriptor"=>st_topic()["descriptor"],"word"=>"たべる","source"=>"group_agreement")
        reused=ST.configured_symbol_teacher_prompt_context(ST.configured_symbol_teacher_public([st_topic()],[agreed_name]))
        @test only(reused["published_reusable_names"])["word"]=="たべる"
        @test !("たべる" in only(reused["presentations"])["names_reserved_for_other_topics"])
    end
    @testset "repair only invalid names and keep prior valid words" begin
        move=st_topic("move";descriptor=D("type"=>"action_outcome","action"=>"walk","outcome"=>"performed"))
        packets=Any[]
        repaired=st_run_case("keep-valid",payload->begin
            push!(packets,payload)
            if length(packets)==1
                st_response([st_row("food","たべる"),st_row("move","あるきまわる")])
            elseif length(packets)==2
                st_response([st_row("food","くう"),st_row("move","あるく")])
            else
                st_response([st_row("food","たべる"),st_row("move","あるく")])
            end
        end;topics=[st_topic(),move])
        @test repaired["status"]=="validated"
        @test repaired["attempts"]==3
        @test st_input(packets[2])["validated_proposals_to_keep"]==[st_row("food","たべる")]
        @test any(error->occursin("must remain unchanged",error),st_input(packets[3])["validation_errors"])
        @test occursin("あるきまわる",only(st_input(packets[2])["validation_errors"]))
        @test isempty(ST.configured_symbol_teacher_valid_previous([st_row("food","たべる"),st_row("move","たべる")],[st_topic(),move],Any[],"hiragana"))
        collision_packets=Any[]
        collision_repaired=st_run_case("keep-fixed-reservation",payload->begin
            push!(collision_packets,payload)
            if length(collision_packets)==1
                st_response([st_row("food","たべる"),st_row("move","あるきまわる")])
            elseif length(collision_packets)==2
                st_response([st_row("food","くう"),st_row("move","たべる")])
            else
                st_response([st_row("food","たべる"),st_row("move","あるく")])
            end
        end;topics=[st_topic(),move])
        @test collision_repaired["status"]=="validated"
        @test collision_repaired["attempts"]==3
        @test st_input(collision_packets[3])["validated_proposals_to_keep"]==[st_row("food","たべる")]
        @test any(error->occursin("remains reserved",error),st_input(collision_packets[3])["validation_errors"])
        @test collision_repaired["proposals"]==[st_row("food","たべる"),st_row("move","あるく")]
    end
end
counts=Test.get_test_counts(teacher_test_summary)
write(joinpath(TEACHER_CHECK_ROOT,"teacher_api_checks.json"),JSON3.write((passed=counts.passes,failed=counts.fails,errors=counts.errors,
    external_api_calls=0,model=ST.CONFIGURED_SYMBOL_TEACHER_MODEL,limits=ST.CONFIGURED_SYMBOL_TEACHER_RULES,
    case_directory=TEACHER_CHECK_OUTPUT)))
println("Teacher API checks saved: ",TEACHER_CHECK_ROOT)
