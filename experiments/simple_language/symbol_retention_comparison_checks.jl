using Test, Random
include("symbol_retention_comparison.jl")

# Controlled prior owner meanings/word observations, not a teaching simulator.
function retention_check_owner()
    state=incidental_item_state("retention-owner",713)
    configured_alphabet_setup!(state,true;symbol_mb=true,seed=713)
    configured_social_training_setup!(state,true;days=5)
    memory=retention_comparison_memory(state)
    for term in SOCIAL_VOCABULARY_TRAINING_TERMS
        payload=D("owner"=>state["actor"],"experienced"=>term.concept,"H"=>2.25)
        ref=configured_symbol_mb_bind!(state,"communication",term.concept,payload)
        state["social_vocabulary_training"]["refs"][term.concept]=ref
        symbol_observe!(memory,"prior:$(term.concept)",term.text,Dict(ref=>1.))
        node=memory["words"][term.text]
        node["links"][ref]["used_since_sleep"]=false
        node["loop"].H=.75
        node["loop"].methods[ref]=MethodNode(1.25,2.,0,.5,1,.75)
    end
    state
end

@testset "retention-only comparison contracts" begin
    @test SYMBOL_FORGETTING_RULES.retention==.95
    @test SYMBOL_FORGETTING_RULES.minimum_support==.1
    @testset "rates change lexical support but not targets, H, predictions or RNG" begin
        original=retention_check_owner();memory=retention_comparison_memory(original)
        wait_ref=configured_social_training_ref(original,"wait")
        memory["words"]["まつ"]["links"][wait_ref]["active"]=false
        memory["words"]["まつ"]["links"][wait_ref]["support"]=.05
        before=retention_comparison_bytes(original)
        for rate in RETENTION_COMPARISON_RATES
            no_use=retention_comparison_owner(original;retention=rate,start_day=0)
            occasional=retention_comparison_owner(original;retention=rate,start_day=0,use_every=5)
            @test no_use.applied_reviews==occasional.applied_reviews==25
            @test first(no_use.daily)["known_count"]==6
            @test last(no_use.daily)["known_count"]==(rate==.95 ? 6 : 0)
            @test last(occasional.daily)["known_count"]==(rate==.95 ? 6 : rate==.9 ? 2 : 0)
            @test no_use.invariants.original_unchanged && no_use.invariants.protected_unchanged
            @test occasional.invariants.original_unchanged && occasional.invariants.protected_unchanged
            @test !no_use.initial_known["wait"] && no_use.first_unknown_day["wait"]===nothing
            @test all(!row["concepts"]["wait"]["known"] for row in no_use.daily)
            @test all(!row["concepts"]["wait"]["known"] for row in occasional.daily)
            @test no_use.daily[2]["concepts"]["request"]["relations"][1].support≈rate
        end
        @test retention_comparison_bytes(original)==before
    end
    @testset "sleep idempotence, inactive names, OFF and checkpoint use flags" begin
        state=retention_check_owner();memory=retention_comparison_memory(state)
        target_refs=copy(memory["targets"]);protected=retention_comparison_protected(memory)
        request_ref=configured_social_training_ref(state,"request")
        @test symbol_mark_used!(memory,"ほしい",request_ref;source="actual-use-before-checkpoint",role="heard",now=0)
        @test symbol_sleep_forget!(memory,1;retention=.95).retained==1
        @test memory["words"]["ほしい"]["links"][request_ref]["support"]==1.
        before=retention_comparison_bytes(state)
        @test !symbol_sleep_forget!(memory,1;retention=.8).applied
        @test retention_comparison_bytes(state)==before
        @test_throws ErrorException symbol_sleep_forget!(memory,0;retention=.95)
        @test retention_comparison_protected(memory)==protected
        @test all(memory["targets"][ref]===payload for (ref,payload) in target_refs)
        before=retention_comparison_bytes(state)
        @test configured_symbol_mb_sleep!(state,2,2;enabled=false)===nothing
        @test retention_comparison_bytes(state)==before
        @test configured_symbol_mb_sleep!(state,2,2).applied
        @test memory["words"]["ほしい"]["links"][request_ref]["support"]≈.95
        link=memory["words"]["ほしい"]["links"][request_ref]
        link["active"]=false;link["support"]=.05
        @test !symbol_mark_used!(memory,"ほしい",request_ref;source="attempted-stale-use",role="spoken",now=3)
        symbol_sleep_forget!(memory,3;retention=.95)
        @test !symbol_link_active(link) && link["support"]==.05
        before=retention_comparison_bytes(state)
        @test retention_comparison_review!(state,4,4;retention=.95,enabled=false)===nothing
        @test retention_comparison_bytes(state)==before
        configured_symbol_mb_setup!(state,false)
        before=retention_comparison_bytes(state)
        @test retention_comparison_review!(state,4,4;retention=.95)===nothing
        @test retention_comparison_bytes(state)==before
    end
    @testset "parameterized replay synchronizes owner agreement retirement" begin
        state=retention_check_owner();memory=retention_comparison_memory(state)
        actor=state["actor"];ref=configured_social_training_ref(state,"request")
        configured_symbol_agreement_setup!(state,true;members=[actor])
        decision=symbol_begin!(memory,"ほしい","agreement-meaning")
        symbol_feedback!(memory,decision.source,Dict(ref=>1.))
        receipt=(id="point-request",actor=actor,text="ほしい",gesture="point",
            display="visible-request",status="performed",us=0)
        @test configured_symbol_agreement_confirm!(state,"home","request-name",decision;now=0,receipt)
        announcement=(id="all-confirmed",observer=actor,display="visible-request",heard=true,us=1)
        @test configured_symbol_agreement_announce!(state,"home","request-name","ほしい",Dict(actor=>receipt.id);
            source=announcement.id,now=1,receipt=announcement)
        link=memory["words"]["ほしい"]["links"][ref]
        link["support"]=.11;link["used_since_sleep"]=false
        @test configured_symbol_agreement_word(state,ref)=="ほしい"
        before=retention_comparison_bytes(state)
        report=retention_comparison_owner(state;retention=.8,start_day=0,reviews=1)
        @test report.daily[2]["review"].agreements_closed==1
        @test !report.daily[2]["concepts"]["request"]["known"]
        @test retention_comparison_bytes(state)==before
        protected=retention_comparison_protected(memory)
        review=retention_comparison_review!(state,1,100;retention=.8)
        @test review.agreements_closed==1
        @test configured_symbol_agreement_word(state,ref)===nothing
        group=configured_symbol_agreement_group(state,"home")
        @test group["relations"][ref]["status"]=="forgotten"
        @test "request-name" in group["closed_proposals"]
        @test retention_comparison_protected(memory)==protected
        before=retention_comparison_bytes(state)
        @test !retention_comparison_review!(state,1,101;retention=.95).applied
        @test retention_comparison_bytes(state)==before
    end
    @testset "pending interpretation and compound usage protect only their actual links" begin
        memory=symbol_memory("compound-retention";seed=101)
        for ref in ("act","food","whole","other");symbol_register!(memory,ref,D("H"=>3.,"source"=>ref));end
        symbol_observe!(memory,"prior:act","やき",Dict("act"=>1.))
        symbol_observe!(memory,"prior:food","さかな",Dict("food"=>1.))
        symbol_observe!(memory,"prior:other","いし",Dict("other"=>1.))
        symbol_composition!(memory,"whole",["act","food"])
        for node in values(memory["words"]),link in values(node["links"]);link["used_since_sleep"]=false;end
        protected=retention_comparison_protected(memory)
        @test symbol_mark_used!(memory,"やき さかな","whole";source="actual-compound",role="written",now=0)
        review=symbol_sleep_forget!(memory,1;retention=.95)
        @test review.retained==2 && review.decayed==1
        @test memory["words"]["やき"]["links"]["act"]["support"]==1.
        @test memory["words"]["さかな"]["links"]["food"]["support"]==1.
        @test memory["words"]["いし"]["links"]["other"]["support"]≈.95
        @test retention_comparison_protected(memory)==protected
        symbol_begin!(memory,"やき さかな","pending-meaning")
        before_act=deepcopy(memory["words"]["やき"]["links"])
        before_food=deepcopy(memory["words"]["さかな"]["links"])
        pending=deepcopy(memory["pending"])
        @test symbol_sleep_forget!(memory,2;retention=.95).pending==2
        @test memory["pending"]==pending
        @test memory["words"]["やき"]["links"]==before_act
        @test memory["words"]["さかな"]["links"]==before_food
        @test memory["words"]["いし"]["links"]["other"]["support"]≈.95^2
    end
end
