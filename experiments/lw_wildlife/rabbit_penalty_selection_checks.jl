using Test, Random, Serialization
include("../../src/ecology/motion-vision-cpu/Herbivores.jl")
const H=Herbivores

function rabbit_choice_fixture(seed=1)
    observations=[(cell=k,grass=Float64(9-k),distance=1.,direction=0.,vegetation=nothing) for k in 1:8]
    animals=(energy=[70.],heading=[0.],previous_cell=[0])
    memory=H.RabbitApproachMemory(seed)
    observations,animals,memory
end

@testset "rabbit selection: own cell penalty, no pressure temperature" begin
    observations,animals,memory=rabbit_choice_fixture()
    scores=H.configured_rabbit_candidate_scores(observations,animals,1,memory)
    before=H.relational_score_distribution(scores)
    memory.H[1]=4.
    penalized_scores=H.configured_rabbit_candidate_scores(observations,animals,1,memory)
    after=H.relational_score_distribution(penalized_scores)
    @test penalized_scores[1]==scores[1]-4.
    @test penalized_scores[2:end]==scores[2:end]
    @test after[1]<before[1]
    @test after[2]/after[3]≈before[2]/before[3]
    memory.H[1]=8.
    @test H.relational_score_distribution(H.configured_rabbit_candidate_scores(observations,animals,1,memory))[1]<after[1]
    @test H.configured_rabbit_candidate_count(0.,8)==1
    @test H.configured_rabbit_candidate_count(8.,8)==2
    @test H.configured_rabbit_candidate_count(20.,8)==8
    @test H.configured_food_search_radius(8.)>H.configured_food_search_radius(0.)

    # Once the same candidate set is open, unrelated pressure cannot flatten
    # it. Verify both the normal bounded path and the optional full set path.
    for bounded in (true,false), seed in 1:8
        observations,animals,first_memory=rabbit_choice_fixture(seed)
        second_memory=deepcopy(first_memory)
        zero_memory=deepcopy(first_memory)
        control_rng=copy(first_memory.rng)
        rand(control_rng) # Both nontrivial sampled paths consume exactly one draw.
        a=H.rabbit_approach_choice(observations,animals,1,first_memory,20.;bounded)
        b=H.rabbit_approach_choice(observations,animals,1,second_memory,32.;bounded)
        @test a==b
        if !bounded
            # No old zero-H argmax: zero and positive pressure use one rule.
            @test H.rabbit_approach_choice(observations,animals,1,zero_memory,0.;bounded=false)==a
            @test rand(copy(zero_memory.rng))==rand(copy(first_memory.rng))
        end
        @test rand(first_memory.rng)==rand(second_memory.rng)==rand(control_rng)
        @test isempty(first_memory.H) && isempty(second_memory.H)
    end
end

@testset "rabbit selection: fast paths and restored RNG" begin
    observations,animals,memory=rabbit_choice_fixture(12)
    control_rng=copy(memory.rng)
    @test H.rabbit_approach_choice(observations,animals,1,memory,0.;bounded=true)==1
    @test rand(memory.rng)==rand(control_rng)
    # Intentional change from the old fallback: zero pressure now samples a
    # multi-candidate set once, rather than switching to deterministic argmax.
    control_rng=copy(memory.rng);rand(control_rng)
    @test H.rabbit_approach_choice(observations,animals,1,memory,0.;bounded=false) in 1:8
    @test rand(memory.rng)==rand(control_rng)
    observations,animals,memory=rabbit_choice_fixture(13)
    # A bounded singleton uses no draw, even if parent pressure is high.
    control_rng=copy(memory.rng)
    @test H.rabbit_approach_choice(observations[1:1],animals,1,memory,32.)==1
    @test rand(memory.rng)==rand(control_rng)
    # Singleton selection consumes no RNG in either path (old fallback did).
    control_rng=copy(memory.rng)
    @test H.rabbit_approach_choice(observations[1:1],animals,1,memory,32.;bounded=false)==1
    @test rand(memory.rng)==rand(control_rng)

    memory.H[1]=5.
    buffer=IOBuffer();serialize(buffer,memory);seekstart(buffer)
    restored=deserialize(buffer)
    @test restored.H==memory.H
    @test H.rabbit_approach_choice(observations,animals,1,restored,32.)==
        H.rabbit_approach_choice(observations,animals,1,memory,32.)
    @test rand(restored.rng)==rand(memory.rng)
end
