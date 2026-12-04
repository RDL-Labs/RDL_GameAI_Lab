using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

ws_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
ws_clone(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
ws_memory(state)=state["symbol_mb_language"]["memory"]
function ws_state(actor;known=true,seed=17)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    LW.configured_symbol_diary_combinations_setup!(state,true)
    if known
        for (index,outcome) in enumerate(("processing","processed"))
            ref=LW.configured_symbol_mb_bind!(state,"episode","own-work:$outcome",
                LW.D("actor"=>actor,"id"=>"own-work:$outcome","action"=>"process_food",
                    "outcome"=>outcome,"executed_us"=>index,"H"=>2.5))
            LW.configured_symbol_diary_combinations_sync!(state,[ref])
        end
    end
    state
end
function ws_fixture(;speaker_known=true,listener_known=true)
    speaker=ws_state("work-speaker";known=speaker_known)
    listener=ws_state("work-listener";known=listener_known)
    agreement="work-agreement"
    for state in (speaker,listener)
        LW.configured_camp_trade_state!(state)["meeting"]=LW.D(
            "peer"=>state===speaker ? listener["actor"] : speaker["actor"],
            "agreement_id"=>agreement,"preparation"=>LW.D("input"=>5,"output"=>7),
            "future"=>LW.D("id"=>agreement,"buyer"=>listener["actor"],
                "supplier"=>speaker["actor"],"start_us"=>10))
    end
    wait_memory=LW.peer_work_state!(listener)
    wait_memory["peers"][speaker["actor"]]=LW.D("cue"=>"processing","us"=>10,
        "duration"=>120.,"samples"=>0,"source"=>"promise")
    wait_memory["trial"]=LW.D("peer"=>speaker["actor"],"agreement_id"=>agreement,
        "meeting_expires"=>nothing,"start_us"=>10,"expected_seconds"=>120.,
        "phase_start_us"=>20,"phase_seconds"=>60.,"H"=>.75,
        "reported_H_base"=>.5,"benefit"=>1.,"next_us"=>16_000_000)
    (;speaker,listener,agreement)
end
function ws_emit!(fixture,outcome="processing";question="q:1",now=100)
    LW.configured_work_symbol_result!(fixture.speaker,"process_food",outcome,
        "work-operation:$now",now-1;input=5)
    LW.configured_work_symbol_emit!(fixture.speaker,fixture.agreement,question,now)
end
ws_trial(state)=state["peer_work"]["trial"]
ws_forecast(state)=Dict(key=>get(ws_trial(state),key,nothing) for key in
    ("H","start_us","expected_seconds","phase_start_us","phase_seconds","reported_H_base"))
ws_use_count(memory,role)=count(row->get(row,"event",nothing)=="name_used" &&
    get(row,"role",nothing)==role,memory["records"])

@testset "work reports use owner vocabulary and subjective waiting evidence" begin
    @testset "known components alone do not invent experience or new names" begin
        fixture=ws_fixture(;speaker_known=false)
        memory=ws_memory(fixture.speaker);before=ws_bytes(memory)
        @test ws_emit!(fixture)===nothing
        @test ws_bytes(memory)==before
        fixture=ws_fixture();state=fixture.speaker
        before=ws_bytes(state)
        @test LW.configured_work_symbol_emit!(state,fixture.agreement,"no-result",100)===nothing
        @test ws_bytes(state)==before
        LW.configured_work_symbol_result!(state,"walk","performed","not-work",100;input=5)
        LW.configured_work_symbol_result!(state,"process_food","processing","wrong-input",101;input=3)
        @test !haskey(state["camp_trade"]["meeting"]["future"],"work_result")
        LW.configured_work_symbol_result!(fixture.listener,"process_food","processing","not-supplier",102;input=5)
        @test !haskey(fixture.listener["camp_trade"]["meeting"]["future"],"work_result")
    end
    @testset "packet contains speech only; ongoing does not slide the forecast" begin
        fixture=ws_fixture();packet=ws_emit!(fixture)
        @test packet!==nothing
        @test Set(keys(packet))==Set((:id,:speaker,:text,:us))
        @test packet.text=="つくる とちゅう"
        @test !occursin("symbol-target",packet.text)
        speaker_memory=ws_memory(fixture.speaker)
        @test ws_use_count(speaker_memory,"spoken")==2
        forecast=ws_forecast(fixture.listener)
        listener_memory=ws_memory(fixture.listener)
        prior_targets=ws_bytes(listener_memory["targets"])
        result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,100)
        @test result.outcome=="processing" && result.updated
        @test ws_forecast(fixture.listener)==forecast
        @test ws_bytes(listener_memory["targets"])==prior_targets
        @test listener_memory["pending"]===nothing
        @test ws_use_count(listener_memory,"heard")==2
        @test all(link["outcome_samples"]==0 for node in values(listener_memory["words"]) for link in values(node["links"]))
        before=ws_bytes(fixture.listener)
        again=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,101)
        @test !again.updated
        @test ws_bytes(fixture.listener)==before
        packet2=ws_emit!(fixture;question="q:2",now=200)
        repeated=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet2,200)
        @test !repeated.updated
        @test ws_forecast(fixture.listener)==forecast
    end
    @testset "unknown expression never borrows the speaker's meaning" begin
        fixture=ws_fixture(;listener_known=false);packet=ws_emit!(fixture,"processed")
        forecast=ws_forecast(fixture.listener);memory=ws_memory(fixture.listener)
        prior_targets=ws_bytes(memory["targets"]);prior_words=ws_bytes(memory["words"])
        result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,100)
        @test result.outcome===nothing && !result.updated
        @test ws_forecast(fixture.listener)==forecast
        @test ws_bytes(memory["targets"])==prior_targets && ws_bytes(memory["words"])==prior_words
        @test ws_use_count(memory,"heard")==0
        @test !get(ws_trial(fixture.listener),"reported_complete",false)
    end
    @testset "listener's mistaken local relation is allowed without truth correction" begin
        fixture=ws_fixture();memory=ws_memory(fixture.listener)
        components=fixture.listener["symbol_mb_language"]["diary_combinations"]["component_refs"]
        memory["words"]["おわり"]["links"][components["completed"]]["active"]=false
        wrong_link=LW.symbol_link!(memory["words"]["おわり"],components["ongoing"])
        wrong_link["support"]=1.;wrong_link["active"]=true
        packet=ws_emit!(fixture,"processed")
        @test packet.text=="つくる おわり"
        forecast=ws_forecast(fixture.listener)
        result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,100)
        @test result.outcome=="processing" && result.updated
        @test !get(ws_trial(fixture.listener),"reported_complete",false)
        @test ws_forecast(fixture.listener)==forecast
        @test wrong_link["outcome_samples"]==0 && wrong_link["support"]==1.
    end
    @testset "completion is a heard expectation, not successful delivery" begin
        fixture=ws_fixture();packet=ws_emit!(fixture,"processed")
        forecast=ws_forecast(fixture.listener)
        peer=fixture.speaker["actor"]
        observed_before=deepcopy(fixture.listener["peer_work"]["peers"][peer])
        result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,100)
        @test result.outcome=="processed" && result.updated
        @test get(ws_trial(fixture.listener),"reported_complete",false)
        @test ws_forecast(fixture.listener)==forecast
        @test fixture.listener["peer_work"]["peers"][peer]==observed_before
        @test fixture.listener["camp_trade"]["meeting"]!==nothing
        @test !get(fixture.listener["camp_trade"]["meeting"]["future"],"settled",false)
        waiting=ws_clone(fixture.listener)
        LW.peer_work_wait_plan!(waiting,waiting["camp_trade"]["meeting"],
            LW.RDLBody.Body(10.,0.,100.,0.),110)
        @test last(waiting["peer_work"]["records"])["remaining_seconds"]==0.
        # A possibly mistaken report is not an observed end followed by a
        # fresh visual onset. These sightings must not invent a duration sample.
        cue(activity,us)=LW.D("peers"=>[LW.D("ref"=>peer,"activity"=>activity)],"capture_us"=>us)
        LW.peer_work_observe!(fixture.listener,cue("processing",120),120)
        newly_observed=ws_clone(fixture.listener)
        LW.peer_work_wait_plan!(newly_observed,newly_observed["camp_trade"]["meeting"],
            LW.RDLBody.Body(10.,0.,100.,0.),140)
        @test last(newly_observed["peer_work"]["records"])["remaining_seconds"]>0.
        LW.peer_work_observe!(fixture.listener,cue("not_processing",150),150)
        @test fixture.listener["peer_work"]["peers"][peer]["samples"]==0
        @test fixture.listener["peer_work"]["peers"][peer]["duration"]==observed_before["duration"]
    end
    @testset "a different later interpretation can correct heard completion" begin
        fixture=ws_fixture();forecast=ws_forecast(fixture.listener)
        for (index,outcome) in enumerate(("processing","processed","processing"))
            packet=ws_emit!(fixture,outcome;question="correction:$index",now=index*100)
            result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,index*100)
            @test result.outcome==outcome && result.updated
            @test ws_trial(fixture.listener)["reported_complete"]==(outcome=="processed")
            @test ws_forecast(fixture.listener)==forecast
        end
    end
    @testset "pending interpretation is preserved and restored states agree" begin
        fixture=ws_fixture();packet=ws_emit!(fixture)
        memory=ws_memory(fixture.listener)
        @test LW.symbol_begin!(memory,"つくる とちゅう","other-pending")!==nothing
        before=ws_bytes(fixture.listener)
        result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,100)
        @test !result.updated && result.outcome===nothing
        @test ws_bytes(fixture.listener)==before
        @test LW.symbol_feedback!(memory,"other-pending",nothing)
        restored=ws_clone(fixture.listener)
        original_result=LW.configured_work_symbol_hear!(fixture.listener,fixture.speaker["actor"],packet,101)
        restored_result=LW.configured_work_symbol_hear!(restored,fixture.speaker["actor"],packet,101)
        @test original_result==restored_result
        @test LW.symbol_snapshot(ws_memory(fixture.listener))==LW.symbol_snapshot(ws_memory(restored))
        @test fixture.listener["peer_work"]==restored["peer_work"]
    end
    @testset "disabled, mismatched, old, and failed executions cannot manufacture a reply" begin
        fixture=ws_fixture();state=fixture.speaker
        @test !LW.configured_work_symbol_result!(state,"process_food","processed","wrong-recipe",90;input=5,output=8)
        @test LW.configured_work_symbol_emit!(state,fixture.agreement,"wrong-recipe",100)===nothing
        @test LW.configured_work_symbol_result!(state,"process_food","processed","right-recipe",99;input=5,output=7)
        @test LW.configured_work_symbol_emit!(state,"other-agreement","other-agreement",100)===nothing
        packet=LW.configured_work_symbol_emit!(state,fixture.agreement,"valid",100)
        @test packet.text=="つくる おわり"
        before=ws_bytes(state)
        @test LW.configured_work_symbol_emit!(state,fixture.agreement,"valid",100)==packet
        @test ws_bytes(state)==before
        @test !LW.configured_work_symbol_result!(state,"process_food","processing","old-result",98;input=5,output=7)
        @test LW.configured_work_symbol_result!(state,"process_food","preparation_unavailable","failed",101;input=5,output=7)
        @test LW.configured_work_symbol_emit!(state,fixture.agreement,"after-failure",102)===nothing
        LW.configured_symbol_mb_setup!(state,false)
        before=ws_bytes(state)
        @test !LW.configured_work_symbol_result!(state,"process_food","processed","off-result",103;input=5,output=7)
        @test LW.configured_work_symbol_emit!(state,fixture.agreement,"off",104)===nothing
        @test ws_bytes(state)==before

        listener=fixture.listener
        ws_trial(listener)["start_us"]=packet.us+1
        before=ws_bytes(listener)
        @test LW.configured_work_symbol_hear!(listener,state["actor"],packet,105).status=="stale"
        @test ws_bytes(listener)==before
        @test LW.configured_work_symbol_hear!(listener,"wrong-speaker",packet,105).status=="invalid_packet"
        @test ws_bytes(listener)==before
        LW.configured_symbol_mb_setup!(listener,false)
        before=ws_bytes(listener)
        @test LW.configured_work_symbol_hear!(listener,state["actor"],packet,105).status=="language_disabled"
        @test ws_bytes(listener)==before
    end
end
