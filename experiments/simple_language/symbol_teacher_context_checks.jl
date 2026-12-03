using Test, JSON3, Serialization, Random
module TeacherPublicContextFixture
const D=Dict{String,Any}
include("../../src/lw/configured_paths/symbol_teacher_context.jl")
end
const TC=TeacherPublicContextFixture
const D=Dict{String,Any}
context_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
const context_report=D()
checks=@testset "teacher explanation is public, bounded and pure" begin
    meetings=JSON3.read(read(joinpath(@__DIR__,"evidence/diary-teacher-lw-10d-meetings-20261203.json"),String),Vector{Any})
    descriptors=[topic["descriptor"] for meeting in meetings for topic in meeting["topics"]]
    @test length(descriptors)==14
    before=context_bytes(descriptors);rng_before=copy(Random.default_rng())
    explanations=[TC.configured_symbol_teacher_topic_explanation(descriptor) for descriptor in descriptors]
    @test context_bytes(descriptors)==before
    @test Random.default_rng()==rng_before
    @test all(row->row["explanation_status"]=="known",explanations)
    @test all(row->!haskey(row,"word") && !haskey(row,"proposal"),explanations)
    @test count(row->row["kind"]=="object_appearance",explanations)==3
    @test count(row->row["kind"]=="ongoing_action",explanations)==2
    context_report["real_public_topic_explanations"]=[D("descriptor"=>descriptor,"explanation"=>explanation)
        for (descriptor,explanation) in zip(descriptors,explanations)]

    ongoing=TC.configured_symbol_teacher_topic_explanation(D("type"=>"process_food","action"=>"process_food","outcome"=>"processing"))
    @test ongoing["explanation_status"]=="unknown" # Type is not inferred from arbitrary fields.
    fishing=TC.configured_symbol_teacher_topic_explanation(D("type"=>"action_outcome","action"=>"fish","outcome"=>"fishing"))
    @test fishing["kind"]=="ongoing_action"
    @test occursin("途中",fishing["description_ja"])
    @test occursin("釣り上げた結果",only(fishing["known_limits"]))
    processing=TC.configured_symbol_teacher_topic_explanation(D("type"=>"action_outcome","action"=>"process_food","outcome"=>"processing"))
    processed=TC.configured_symbol_teacher_topic_explanation(D("type"=>"action_outcome","action"=>"process_food","outcome"=>"processed"))
    @test processing["kind"]!=processed["kind"]
    @test occursin("完了",processed["description_ja"])
    walking=TC.configured_symbol_teacher_topic_explanation(D("type"=>"action_outcome","action"=>"walk","outcome"=>"performed"))
    @test occursin("到着",only(walking["known_limits"]))

    appearance=D("type"=>"appearance","appearance"=>"brown_meal","private_story"=>"PRIVATE", "kind_id"=>123,
        "nutrition"=>D("private"=>"SECRET"),"world_answer"=>"どんぐり")
    original=context_bytes(appearance)
    public=TC.configured_symbol_teacher_public_descriptor(appearance)
    explained=TC.configured_symbol_teacher_topic_explanation(appearance)
    @test public==D("type"=>"appearance","appearance"=>"brown_meal")
    @test !occursin("どんぐり",JSON3.write(explained))
    @test !occursin("PRIVATE",JSON3.write(explained))
    @test !occursin("SECRET",JSON3.write(public))
    @test context_bytes(appearance)==original
    public["appearance"]="changed"
    push!(explained["known_limits"],"mutation")
    @test TC.configured_symbol_teacher_public_descriptor(appearance)["appearance"]=="brown_meal"
    @test !occursin("mutation",JSON3.write(TC.configured_symbol_teacher_topic_explanation(appearance)))

    for descriptor in (D("type"=>"action_outcome","action"=>"invented","outcome"=>"performed"),
            D("type"=>"action_outcome","action"=>"eat","outcome"=>"invented"),
            D("type"=>"appearance","appearance"=>"invented"),
            D("type"=>"modifier","modifier"=>"invented"),D("private"=>"PRIVATE"),
            D("type"=>"PRIVATE","appearance"=>"red_round_fruit"))
        row=TC.configured_symbol_teacher_topic_explanation(descriptor)
        @test row["explanation_status"]=="unknown"
        @test !occursin("PRIVATE",JSON3.write(row))
    end
    for modifier in ("processed","roasted","salted")
        row=TC.configured_symbol_teacher_topic_explanation(D("type"=>"modifier","modifier"=>modifier))
        @test row["kind"]=="modifier"
        @test row["explanation_status"]=="known"
    end
    @test_throws ErrorException TC.configured_symbol_teacher_public_descriptor(nothing)
    @test_throws ErrorException TC.configured_symbol_teacher_public_descriptor(D("type"=>"appearance","appearance"=>D("PRIVATE"=>1)))
    @test_throws ErrorException TC.configured_symbol_teacher_public_descriptor(D("type"=>"action_outcome","action"=>"walk"))
    @test_throws ErrorException TC.configured_symbol_teacher_public_descriptor(D("type"=>"modifier","modifier"=>""))
end
counts=Test.get_test_counts(checks)
context_report["tests"]=D("passed"=>counts.passes+counts.cumulative_passes,
    "failed"=>counts.fails+counts.cumulative_fails,"errors"=>counts.errors+counts.cumulative_errors,"external_api_calls"=>0)
if !isempty(ARGS)
    mkpath(ARGS[1]);write(joinpath(ARGS[1],"teacher_context_checks.json"),JSON3.write(context_report))
end
println(JSON3.write(context_report["tests"]))
