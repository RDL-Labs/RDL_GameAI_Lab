using Test, JSON3
include("analyze_newcomer_observation_run.jl")
const NOA=NewcomerObservationAnalysis
const NOA_D=Dict{String,Any}

function noa_fixture()
    actor="npc_e";exchange=NOA.concept_ref(actor,"exchange");accept=NOA.concept_ref(actor,"accept")
    observation(source,peer,us,ref,text)=NOA_D("event"=>"learned","source"=>source,
        "peer"=>peer,"us"=>us,"ref"=>ref,"text"=>text,"motion"=>ref==exchange ? "alternate" : "nod")
    spoken(source,peer,us,concept,text)=NOA_D("event"=>"spoken","source"=>source,
        "peer"=>peer,"us"=>us,"intent"=>concept,"text"=>text,"status"=>"understood")
    first_observation=observation("negotiation:npc_a:1","npc_a",3010,exchange,"かわり")
    second_observation=observation("negotiation:npc_b:2","npc_b",3110,accept,"いい")
    first_speech=spoken("negotiation:npc_e:3","npc_b",3120,"exchange","かわり")
    received=NOA_D("event"=>"received","source"=>"negotiation:npc_a:4","peer"=>"npc_a",
        "us"=>3210,"interpreted_concept"=>"exchange","text"=>"かわり","status"=>"interpreted")
    association=NOA_D("event"=>"association_observed","source"=>"negotiation-observe:negotiation:npc_a:1",
        "origin"=>"observation","words"=>["かわり"],"active"=>NOA_D(exchange=>1.))
    daily=Any[]
    for day in 1:34
        snapshot=NOA_D("incidental_items"=>NOA_D("npc_a"=>NOA_D(),"npc_b"=>NOA_D()),
            "social_vocabulary_training"=>NOA_D(),
            "portable_items"=>NOA_D("counts"=>NOA_D("exchanged"=>day>=33 ? 1 : 0),
                "records"=>day>=33 ? [NOA_D("id"=>"offer:1","us"=>3220,"status"=>"exchanged",
                    "proposer"=>"npc_e","target"=>"npc_b")] : Any[]))
        if day>=31
            obs_records=day==31 ? [deepcopy(first_observation)] : [deepcopy(second_observation)]
            speech_records=day==31 ? Any[] : day==32 ? [deepcopy(first_speech)] : [deepcopy(received)]
            lexical=NOA_D("target_refs"=>day==31 ? [exchange] : [exchange,accept],
                "words"=>NOA_D("かわり"=>NOA_D("links"=>NOA_D(exchange=>NOA_D("support"=>day==34 ? 0. : 1.,"active"=>day<34)))),
                "records"=>[deepcopy(association)],"forgetting"=>NOA_D("reviews"=>day-31))
            snapshot["incidental_items"][actor]=NOA_D(
                "alphabet_language"=>NOA_D("symbol_mb"=>NOA_D("memory"=>lexical)),
                "negotiation_language"=>NOA_D("counts"=>NOA_D("spoken"=>day>=32 ? 1 : 0,"received"=>day>=33 ? 1 : 0),
                    "records"=>speech_records,"observational_learning"=>NOA_D("enabled"=>true,
                        "counts"=>NOA_D("learned"=>day==31 ? 1 : 2),"records"=>obs_records)))
            snapshot["social_vocabulary_training"][actor]=NOA_D("known_words"=>day==34 ? NOA_D("accept"=>"いい") :
                day==31 ? NOA_D("exchange"=>"かわり") : NOA_D("exchange"=>"かわり","accept"=>"いい"),
                "daily"=>NOA_D("accepted"=>NOA_D()))
            snapshot["incidental_items"]["npc_a"]["negotiation_language"]=NOA_D("records"=>[
                spoken("negotiation:npc_a:1","npc_b",3010,"exchange","かわり")])
            day>=32 && (snapshot["incidental_items"]["npc_b"]["negotiation_language"]=NOA_D("records"=>[
                spoken("negotiation:npc_b:2",actor,3110,"accept","いい")]))
        end
        push!(daily,snapshot)
    end
    result=deepcopy(last(daily));result["daily"]=daily
    input=NOA_D("clock"=>NOA_D("day_us"=>100))
    (;result,input,actor)
end

@testset "newcomer saved observation analysis" begin
    fixture=noa_fixture()
    # Exercise the actual JSON object types used by the standalone CLI too.
    report=NOA.analyze_document(JSON3.read(JSON3.write(fixture.result)),fixture.input)
    @test report["actor_present_days"]==collect(31:34)
    @test isempty(report["pre_join_actor_present_days"])
    @test report["daily"][30]["state"]=="actor_absent"
    @test report["daily"][30]["retention"]["exchange"]["nameable"]===nothing
    @test report["daily"][30]["observation_coverage"]["learned"]["cumulative"]===nothing
    @test report["daily"][31]["observation_count_delta"]["learned"]==1
    @test report["observation"]["record_coverage_complete"]
    @test length(report["observation"]["records"])==2
    @test report["observation"]["saved_unique_sources"]==2
    @test report["observation"]["saved_contexts_by_status"]["third_party_conversation"]["learned"]==1
    @test report["observation"]["saved_contexts_by_status"]["direct_conversation"]["learned"]==1
    @test report["concepts"]["exchange"]["first_nameable_day"]==31
    @test report["concepts"]["exchange"]["saved_learning_speakers"]==Dict("npc_a"=>1)
    @test report["concepts"]["exchange"]["saved_successful_observation_sources"]==["negotiation:npc_a:1"]
    @test report["concepts"]["exchange"]["saved_spoken_after_first_saved_observation"]==1
    @test report["concepts"]["exchange"]["saved_interpreted_after_first_saved_observation"]==1
    @test report["concepts"]["exchange"]["readout_loss_days"]==[34]
    @test report["concepts"]["exchange"]["days_since_last_saved_observation"]==3
    @test report["concepts"]["exchange"]["status"]=="no_longer_nameable"
    @test report["concepts"]["wait"]["status"]=="never_nameable_in_saved_readouts"
    @test report["speech"]["cumulative_counts"]["spoken"]==1
    @test !report["speech"]["concept_counts_are_lower_bounds"]
    @test report["trade"]["saved_exchanges_involving_actor"]==1
    @test report["trade"]["world_exchange_coverage_complete"]
    @test length(report["symbol_sources"]["records"])==1
    @test report["symbol_sources"]["counts_are_lower_bounds"]
    @test report["symbol_sources"]["records"][1]["first_saved_day"]==31
    @test report["sleep_followups"][1]["next_review_day"]==32

    # Native result.json has final memory but keeps known_words in daily only.
    native_layout=deepcopy(fixture.result)
    pop!(native_layout,"social_vocabulary_training")
    native_report=NOA.analyze_document(JSON3.read(JSON3.write(native_layout)),fixture.input)
    native_accept=native_report["concepts"]["accept"]["final_retention"]
    @test native_accept["nameable"]===true
    @test native_accept["expression"]=="いい"
    @test native_accept["readout_source"]=="last_saved_day_end"
    @test native_accept["readout_day"]==34
    @test native_accept["memory_source"]=="result_top_level"
    @test native_report["concepts"]["accept"]["status"]=="remains_nameable"
    @test native_report["concepts"]["exchange"]["final_retention"]["nameable"]===false
    @test native_report["concepts"]["exchange"]["status"]=="no_longer_nameable"

    explicit_empty=deepcopy(fixture.result)
    empty!(explicit_empty["social_vocabulary_training"][fixture.actor]["known_words"])
    empty_report=NOA.analyze_document(explicit_empty,fixture.input)
    @test empty_report["concepts"]["accept"]["final_retention"]["nameable"]===false
    @test empty_report["concepts"]["accept"]["final_retention"]["readout_source"]=="result_top_level"

    no_readout=deepcopy(native_layout)
    pop!(no_readout["daily"][end],"social_vocabulary_training")
    no_readout_report=NOA.analyze_document(no_readout,fixture.input)
    @test no_readout_report["concepts"]["accept"]["final_retention"]["nameable"]===nothing
    @test no_readout_report["concepts"]["accept"]["final_retention"]["readout_source"]===nothing
    @test no_readout_report["concepts"]["accept"]["status"]=="readout_unavailable"

    truncated=deepcopy(fixture.result)
    empty!(truncated["daily"][31]["incidental_items"][fixture.actor]["negotiation_language"]["observational_learning"]["records"])
    truncated_report=NOA.analyze_document(truncated,fixture.input)
    @test truncated_report["observation"]["cumulative_counts"]["learned"]==2
    @test truncated_report["observation"]["coverage"]["learned"]["missing_records"]==1
    @test truncated_report["concepts"]["exchange"]["observation_counts_are_lower_bounds"]
    @test truncated_report["concepts"]["exchange"]["first_saved_successful_observation_us"]===nothing
    @test truncated_report["concepts"]["exchange"]["first_nameable_day"]==31

    unmatched=deepcopy(fixture.result)
    for snapshot in Iterators.flatten((unmatched["daily"],(unmatched,)))
        pop!(snapshot["incidental_items"]["npc_a"],"negotiation_language",nothing)
    end
    unmatched_report=NOA.analyze_document(unmatched,fixture.input)
    @test unmatched_report["observation"]["records"][1]["context"]=="unknown_missing_or_ambiguous_receipt"

    absent=deepcopy(fixture.result)
    for snapshot in Iterators.flatten((absent["daily"],(absent,)))
        pop!(snapshot["incidental_items"],fixture.actor,nothing)
        pop!(snapshot["social_vocabulary_training"],fixture.actor,nothing)
    end
    absent_report=NOA.analyze_document(absent,fixture.input)
    @test absent_report["observation"]["cumulative_counts"]===nothing
    @test absent_report["speech"]["cumulative_counts"]===nothing
    @test absent_report["concepts"]["exchange"]["status"]=="readout_unavailable"
    @test !absent_report["observation"]["record_coverage_complete"]

    partial=deepcopy(fixture.result["daily"][31]);partial["daily"]=fixture.result["daily"][1:31]
    partial_report=NOA.analyze_document(partial,fixture.input)
    @test partial_report["days"]==31
    @test partial_report["observation"]["cumulative_counts"]["learned"]==1
    @test partial_report["observation"]["record_coverage_complete"]

    conflict=deepcopy(fixture.result)
    conflict["incidental_items"][fixture.actor]["negotiation_language"]["observational_learning"]["records"][1]["text"]="違う"
    @test_throws ErrorException NOA.analyze_document(conflict,fixture.input)
    decreasing=deepcopy(fixture.result)
    decreasing["daily"][33]["incidental_items"][fixture.actor]["negotiation_language"]["observational_learning"]["counts"]["learned"]=0
    @test_throws ErrorException NOA.analyze_document(decreasing,fixture.input)

    gap=deepcopy(fixture.result)
    pop!(gap["daily"][32]["incidental_items"][fixture.actor]["negotiation_language"],"observational_learning")
    @test NOA.analyze_document(gap,fixture.input)["daily"][33]["observation_count_delta"]===nothing
end
