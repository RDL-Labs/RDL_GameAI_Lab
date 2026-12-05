using Test, Serialization
include(joinpath(@__DIR__,"../../src/lw/simulation/integrated.jl"))

@testset "explicit newcomer initial knowledge exclusion" begin
    owners=("npc_a","npc_e")
    teacher=D("actor"=>"teacher")
    learners=Dict(a=>D("actor"=>a) for a in owners)
    configured_alphabet_population_setup!(learners,teacher,owners,73;
        enabled=true,symbol_mb=true,starter_vocabulary=true,unseeded_actors=["npc_e"])
    for a in owners
        configured_symbol_diary_combinations_setup!(learners[a],a!="npc_e")
    end
    @test !isempty(learners["npc_a"]["symbol_mb_language"]["memory"]["words"])
    @test isempty(learners["npc_e"]["symbol_mb_language"]["memory"]["words"])
    @test isempty(learners["npc_e"]["symbol_mb_language"]["memory"]["targets"])
    @test !configured_symbol_diary_combinations_enabled(learners["npc_e"])
    @test configured_symbol_diary_combinations_project!(learners["npc_e"],D())===nothing
    # An acquired word is retained through repeated setup and serialization.
    memory=learners["npc_e"]["symbol_mb_language"]["memory"]
    symbol_node!(memory,"いい")
    buffer=IOBuffer();serialize(buffer,learners);seekstart(buffer);restored=deserialize(buffer)
    configured_alphabet_population_setup!(restored,teacher,owners,73;
        enabled=true,symbol_mb=true,starter_vocabulary=true,unseeded_actors=["npc_e"])
    @test Set(keys(restored["npc_e"]["symbol_mb_language"]["memory"]["words"]))==Set(["いい"])
    @test_throws ErrorException configured_alphabet_population_setup!(restored,teacher,owners,73;
        enabled=true,symbol_mb=true,starter_vocabulary=true,unseeded_actors=["npc_z"])
    @test_throws ErrorException configured_alphabet_population_setup!(restored,teacher,owners,73;
        enabled=true,symbol_mb=true,starter_vocabulary=true,unseeded_actors=["npc_e","npc_e"])
    # Omitted option preserves the pre-existing population initialization contract.
    ordinary=Dict(a=>D("actor"=>a) for a in owners)
    configured_alphabet_population_setup!(ordinary,teacher,owners,73;
        enabled=true,symbol_mb=true,starter_vocabulary=true)
    @test !isempty(ordinary["npc_e"]["symbol_mb_language"]["memory"]["words"])
end
