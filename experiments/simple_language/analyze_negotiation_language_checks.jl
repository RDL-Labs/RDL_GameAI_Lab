using Test
include("analyze_negotiation_language_run.jl")
const NLA=NegotiationLanguageAnalysis
const NLA_D=Dict{String,Any}

function nla_fixture()
    actor="npc_a";ref=NLA.concept_ref(actor,"exchange")
    record(index)=NLA_D("event"=>"spoken","us"=>100(index-1)+10,
        "source"=>"negotiation:npc_a:$index","peer"=>"npc_b",
        "intent"=>"exchange","text"=>"かわり","status"=>"understood")
    usage=NLA_D("event"=>"name_used","source"=>"negotiation:npc_a:1",
        "role"=>"spoken","word"=>"かわり","ref"=>ref,"us"=>10)
    daily=Any[]
    for day in 1:3
        memory=NLA_D("target_refs"=>[ref],"words"=>NLA_D("かわり"=>NLA_D(
            "links"=>NLA_D(ref=>NLA_D("support"=>day==3 ? 0. : 2.,
                "active"=>day<3,"used_since_sleep"=>false)))),
            "records"=>[deepcopy(usage)],"forgetting"=>NLA_D("reviews"=>day-1))
        counts=NLA_D("spoken"=>day)
        # The final bounded window lost earlier events, but day snapshots retain them.
        records=day==3 ? [record(3)] : [record(index) for index in 1:day]
        snapshot=NLA_D("incidental_items"=>NLA_D(actor=>NLA_D(
            "negotiation_language"=>NLA_D("counts"=>counts,"records"=>records),
            "alphabet_language"=>NLA_D("symbol_mb"=>NLA_D("memory"=>memory)))),
            "social_vocabulary_training"=>NLA_D(actor=>NLA_D(
                "known_words"=>day==3 ? NLA_D() : NLA_D("exchange"=>"かわり"),
                "daily"=>NLA_D("accepted"=>day==1 ? NLA_D("exchange"=>2) : NLA_D()))),
            "portable_items"=>NLA_D("counts"=>NLA_D("exchanged"=>0),"records"=>Any[]))
        push!(daily,snapshot)
    end
    final=deepcopy(daily[end]);final["daily"]=daily
    input=NLA_D("clock"=>NLA_D("day_us"=>100),"scene"=>NLA_D("social_vocabulary_training_days"=>1))
    (;result=final,input,actor,ref)
end

@testset "saved negotiation analysis preserves coverage and owner meaning" begin
    f=nla_fixture();report=NLA.analyze_document(f.result,f.input)
    actor=report["actors"][f.actor];concept=actor["concepts"]["exchange"]
    @test report["totals"]["spoken"]==3
    @test report["all_record_coverage_complete"]
    @test !report["concept_counts_are_lower_bounds"]
    @test concept["saved_spoken"]==3
    @test concept["post_training_spoken"]==2
    @test concept["nameable_at_training_end"]
    @test !concept["nameable_at_final_day"]
    @test concept["readout_loss_days"]==[3]
    @test concept["retention_status"]=="no_longer_nameable"
    @test actor["concepts"]["wait"]["retention_status"]=="never_nameable_in_saved_readouts"
    @test actor["concepts"]["wait"]["taught_on_days"]==Int[]
    @test [row["count_delta"]["spoken"] for row in actor["daily"]]==[1,1,1]
    @test length(actor["normal_symbol_usage_receipts"])==1
    @test concept["symbol_receipt_matches_spoken"]==1
    @test only(actor["sleep_followups"])["next_review_day"]==2
    @test only(actor["sleep_followups"])["active_at_next_review_day_end"]
    @test actor["daily"][1]["retention"]["exchange"]["ref"]==f.ref

    classroom=deepcopy(f.result)
    lesson=NLA_D("event"=>"spoken","us"=>20,"source"=>"initial-teaching-runtime:1:exchange:pair:1:prompt",
        "peer"=>"npc_b","intent"=>"exchange","text"=>"かわり","status"=>"unknown")
    for snapshot in Iterators.flatten((classroom["daily"],(classroom,)))
        comm=snapshot["incidental_items"][f.actor]["negotiation_language"]
        comm["counts"]["spoken"]+=1;push!(comm["records"],deepcopy(lesson))
    end
    separated=NLA.analyze_document(classroom,f.input)
    @test separated["totals"]["spoken"]==4
    @test separated["normal_totals_from_saved_records"]["spoken"]==3
    @test separated["concept_totals_from_saved_records"]["exchange"]["saved_spoken"]==3
    @test length(separated["actors"][f.actor]["excluded_non_negotiation_records"])==1
    @test separated["all_record_coverage_complete"]
    @test separated["actors"][f.actor]["daily"][1]["normal_saved_records"]["events"]["spoken"]==1

    truncated=deepcopy(f.result)
    empty!(truncated["daily"][2]["incidental_items"][f.actor]["negotiation_language"]["records"])
    incomplete=NLA.analyze_document(truncated,f.input)
    @test incomplete["totals"]["spoken"]==3
    @test incomplete["concept_totals_from_saved_records"]["exchange"]["saved_spoken"]==2
    @test incomplete["concept_counts_are_lower_bounds"]
    @test incomplete["actors"][f.actor]["coverage"]["spoken"]["missing_records"]==1
    @test !incomplete["actors"][f.actor]["daily"][2]["coverage"]["spoken"]["complete"]

    confused=deepcopy(f.result)
    heard=NLA_D("event"=>"received","us"=>12,"source"=>"negotiation:npc_b:1",
        "peer"=>"npc_b","text"=>"かわり","status"=>"interpreted",
        "interpreted_concept"=>"wait","interpreted_ref"=>NLA.concept_ref(f.actor,"wait"))
    for snapshot in Iterators.flatten((confused["daily"],(confused,)))
        comm=snapshot["incidental_items"][f.actor]["negotiation_language"]
        comm["counts"]["received"]=1;push!(comm["records"],deepcopy(heard))
    end
    mistaken=NLA.analyze_document(confused,f.input)
    @test mistaken["concept_totals_from_saved_records"]["wait"]["saved_interpreted_as_concept"]==1
    @test mistaken["concept_totals_from_saved_records"]["exchange"]["saved_interpreted_as_concept"]==0
    @test mistaken["all_record_coverage_complete"]

    legacy=deepcopy(f.result)
    for snapshot in Iterators.flatten((legacy["daily"],(legacy,)))
        pop!(snapshot["incidental_items"][f.actor],"negotiation_language")
    end
    absent=NLA.analyze_document(legacy,f.input)
    @test isempty(absent["actors_with_negotiation_channel"])
    @test !absent["actors"][f.actor]["channel_present"]

    conflict=deepcopy(f.result)
    conflict["daily"][2]["incidental_items"][f.actor]["negotiation_language"]["records"][1]["text"]="different"
    @test_throws ErrorException NLA.analyze_document(conflict,f.input)

    decreasing=deepcopy(f.result)
    decreasing["daily"][2]["incidental_items"][f.actor]["negotiation_language"]["counts"]["spoken"]=0
    @test_throws ErrorException NLA.analyze_document(decreasing,f.input)
end
