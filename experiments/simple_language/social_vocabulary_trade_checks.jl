using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_social_training_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/social_vocabulary_training.jl"))
isdefined(@__MODULE__,:social_training_fixture) || include("social_vocabulary_training_fixture.jl")
isdefined(@__MODULE__,:social_vocabulary_trade_probe) || include("social_vocabulary_trade_probe.jl")

@testset "taught social words gate a local physical trade" begin
    fixture=social_training_fixture();social_training_run!(fixture)
    proposer,responder,third=fixture.learners
    now=6*SVT_FIXTURE_RULES.day_us
    caller_before=svt_bytes((fixture.states,fixture.world,fixture.maps))
    reciprocal=social_vocabulary_trade_probe(fixture.states,fixture.world;proposer,responder,now,seed=1)
    @test reciprocal["status"]=="exchanged"
    @test reciprocal["choice"]=="accept"
    @test reciprocal["recipient_gradient"]["total"]>0
    @test 0<reciprocal["probabilities"]["accept"]<1
    @test isapprox(sum(values(reciprocal["probabilities"])),1)
    @test all(values(reciprocal["checks"]))
    @test reciprocal["pending_offers"]==0
    @test length(reciprocal["utterances"])==4
    for utterance in reciprocal["utterances"]
        @test utterance["status"]=="interpreted"
        @test utterance["interpreted_concept"]==utterance["intent"]
        @test utterance["interpreted_ref"]==LW.configured_social_training_ref(
            fixture.states[utterance["listener"]],utterance["intent"])
        @test utterance["interpreted_ref"]!=LW.configured_social_training_ref(
            fixture.states[utterance["speaker"]],utterance["intent"])
    end
    @test reciprocal["after"][third]==reciprocal["before"][third]
    @test svt_bytes((fixture.states,fixture.world,fixture.maps))==caller_before

    @testset "knowing acceptance is different from accepting an unfavorable offer" begin
        @test LW.configured_social_training_emit!(deepcopy(fixture.states[responder]),
            "accept","known-accept",now)!==nothing
        unfavorable=social_vocabulary_trade_probe(fixture.states,fixture.world;
            proposer,responder,now,scenario="unfavorable",seed=1)
        @test unfavorable["recipient_gradient"]["total"]<0
        @test unfavorable["probabilities"]["accept"]==0
        @test unfavorable["probabilities"]["decline"]>0
        @test unfavorable["probabilities"]["wait"]>0
        @test unfavorable["before"]==unfavorable["after"]
        @test all(values(unfavorable["checks"]))
        # Exercise the selected reply's learned word and world refusal. The
        # fixture does not command refusal or retry until an agreement occurs.
        declined=nothing
        for seed in 1:32
            attempted=social_vocabulary_trade_probe(fixture.states,fixture.world;
                proposer,responder,now,scenario="unfavorable",seed)
            if attempted["choice"]=="decline"
                declined=attempted;break
            end
        end
        @test declined!==nothing
        if declined!==nothing
            @test declined["status"]=="declined"
            @test last(declined["utterances"])["interpreted_concept"]=="decline"
            @test declined["before"]==declined["after"]
            @test declined["pending_offers"]==0
            @test all(values(declined["checks"]))
        end
        @test unfavorable["status"]=="waiting"
        @test last(unfavorable["utterances"])["interpreted_concept"]=="wait"
        @test unfavorable["pending_offers"]==1
    end

    @testset "owner availability and missing vocabulary stay distinct" begin
        unavailable=social_vocabulary_trade_probe(fixture.states,fixture.world;
            proposer,responder,now,scenario="unavailable",seed=1)
        @test unavailable["probabilities"]["accept"]==0
        @test unavailable["recipient_gradient"]===nothing
        @test unavailable["before"]==unavailable["after"]
        @test all(values(unavailable["checks"]))
        untaught=social_training_fixture()
        social_training_run!(untaught;attending=(actor,day)->actor!=third)
        @test isempty(svt_memory(untaught.states[third])["words"])
        unknown=social_vocabulary_trade_probe(untaught.states,untaught.world;
            proposer,responder=third,now)
        @test unknown["status"]=="blocked_request"
        @test only(unknown["utterances"])["status"]=="unknown"
        @test unknown["receipt"]===nothing
        @test unknown["before"]==unknown["after"]
        @test all(values(unknown["checks"]))
        @test isempty(svt_memory(untaught.states[third])["words"])
        unspoken=social_vocabulary_trade_probe(untaught.states,untaught.world;
            proposer=third,responder,now)
        @test unspoken["status"]=="blocked_request"
        @test only(unspoken["utterances"])["status"]=="unexpressed"
        @test unspoken["receipt"]===nothing
        @test unspoken["before"]==unspoken["after"]
        @test all(values(unspoken["checks"]))
    end
    @test svt_bytes((fixture.states,fixture.world,fixture.maps))==caller_before
end
