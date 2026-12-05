# Local authored opportunity/food conditions; consent remains the actual
# compound-gradient choice. The real five-day fixture teaches the words.
include("../social_relationships/future_product_integration_checks.jl")
include("social_vocabulary_training_fixture.jl")

function future_language_fixture(taught,seed=1;language=true)
    f=processing_fixture(seed);caller,peer,_=f.ids
    if language
        for actor in (caller,peer),key in ("alphabet_language","symbol_mb_language","social_vocabulary_training")
            f.states[actor][key]=deepcopy(taught.states[actor][key])
        end
    end
    now=6*SVT_FIXTURE_RULES.day_us
    interest=LW.configured_camp_trade_interest(f.event,f.states[peer],f.maps[peer],
        f.w.bodies[peer],nothing,f.foods.personal[peer],now;
        kitchen=f.kitchen(peer),processing_requests=true,items=f.items)
    interest===nothing && error("fixture needs a viable processing proposal")
    reply=D("peer"=>peer,"wanted"=>interest.wanted,"offered"=>Dict{Int,Int}(),
        "gradient"=>deepcopy(interest.gradient),"supply"=>deepcopy(interest.supply),
        "delivered"=>interest.supply["output"])
    for actor in (caller,peer)
        other=actor==caller ? peer : caller
        channel=LW.configured_camp_trade_state!(f.states[actor]);channel["outgoing"]=nothing
        channel["meeting"]=D("peer"=>other,"initiator"=>actor==caller,
            "kind"=>actor==caller ? reply["delivered"] : reply["wanted"],
            "announced"=>Dict{Int,Int}(),"created_us"=>now,"evaluated"=>false,
            "call_event"=>"fixture-language-future","call_owner"=>caller)
    end
    f.states[peer]["camp_trade"]["meeting"]["preparation"]=copy(reply["supply"])
    (;f...,reply,now)
end

future_language_begin!(f;kwargs...)=LW.configured_future_begin!(f.states,f.maps,f.w,f.foods,
    nothing,nothing,f.ids[1],f.ids[2],f.reply,f.now;kitchen_for=f.kitchen,kwargs...)
future_language_has_agreement(f)=all(haskey(f.states[a]["camp_trade"]["meeting"],"future") for a in f.ids[1:2])
future_language_food(f)=svt_bytes((f.foods.personal,f.foods.inventory,f.stores,f.items["items"]))
future_language_spoken(state,word)=any(r->get(r,"event",nothing)=="name_used" &&
    get(r,"role",nothing)=="spoken" && get(r,"word",nothing)==word,
    state["symbol_mb_language"]["memory"]["records"])

function future_language_repeat_checks(f,expected;kwargs...)
    saved=svt_bytes(f.states) # Includes owner RNGs, trials, receipts and messages.
    food=future_language_food(f)
    @test future_language_begin!(f;kwargs...)==expected
    @test svt_bytes(f.states)==saved
    @test future_language_food(f)==food
    restored=merge(f,(states=svt_roundtrip(f.states),))
    restored_before=svt_bytes(restored.states)
    @test future_language_begin!(restored;kwargs...)==expected
    @test svt_bytes(restored.states)==restored_before
    for state in values(restored.states)
        haskey(state,"future_agree_loop") && @test state["future_agree_loop"].trial===nothing
    end
    changed=deepcopy(f.reply);changed["supply"]["ticks"]+=1
    @test_throws ErrorException future_language_begin!(merge(f,(reply=changed,));kwargs...)
    @test svt_bytes(f.states)==saved
end

@testset "future processing agreement uses learned negotiation words" begin
    taught=social_training_fixture();social_training_run!(taught)
    winner=nothing;winner_seed=nothing
    for seed in 1:16
        f=future_language_fixture(taught,seed);before=future_language_food(f)
        agreed=future_language_begin!(f)
        @test future_language_food(f)==before # Promises never transfer food.
        @test agreed==future_language_has_agreement(f)
        if agreed
            winner=f;winner_seed=seed;break
        end
    end
    @test winner!==nothing
    if winner!==nothing
        @testset "fresh observer learns public future proposal and consent" begin
            for agreed in (true,false)
                observed=future_language_fixture(taught,winner_seed)
                caller,peer,observer=observed.ids
                learner=observed.states[observer]
                LW.configured_alphabet_setup!(learner,true;symbol_mb=true,seed=winner_seed)
                LW.configured_social_training_setup!(learner,true)
                LW.configured_negotiation_observation_setup!(learner,true)
                observed.maps[observer]=LW.mb_map_state(observer)
                @test isempty(svt_memory(learner)["words"])
                @test isempty(svt_memory(learner)["targets"])
                @test isempty(learner["social_vocabulary_training"]["refs"])
                @test all(!LW.configured_negotiation_observation_enabled(observed.states[a])
                    for a in (caller,peer))
                # Authored nearby view only; the existing consent draw remains
                # unchanged. Reuse the unfavorable supplier case for refusal.
                observed.w.positions[caller]=(-.25,0.)
                observed.w.positions[peer]=(.25,0.)
                observed.w.positions[observer]=(0.,-.75)
                for actor in observed.ids;observed.w.hearing[actor]=true;end
                agreed || (observed.reply["gradient"]["total"]=-100.)
                observation_context=(;states=observed.states,maps=observed.maps,
                    yaw=Dict(actor=>0. for actor in observed.ids),attending=actor->true,
                    illumination=1.,lighting=nothing,visual_obstacles=[])
                food_before=future_language_food(observed)
                inventory_before=copy(observed.w.inventory)
                offers_before=svt_bytes(observed.items["offers"])
                @test future_language_begin!(observed;observation_context)==agreed
                @test future_language_has_agreement(observed)==agreed
                @test future_language_food(observed)==food_before
                @test observed.w.inventory==inventory_before
                @test svt_bytes(observed.items["offers"])==offers_before
                concepts=agreed ? ("exchange","accept") : ("exchange","accept","decline")
                @test Set(keys(learner["social_vocabulary_training"]["refs"]))==Set(concepts)
                @test length(svt_memory(learner)["words"])==length(concepts)
                @test learner["negotiation_observation"]["counts"]["learned"]==3
                for concept in concepts
                    ref=LW.configured_social_training_ref(learner,concept)
                    target=svt_memory(learner)["targets"][ref]
                    @test target["owner"]==observer
                    @test ref!=LW.configured_social_training_ref(observed.states[caller],concept)
                    @test length(target["evidence"])==(agreed && concept=="accept" ? 2 : 1)
                    @test all(row->row["peer"] in (caller,peer) &&
                        (startswith(row["source"],"future-proposal:") ||
                         startswith(row["source"],"future-consent:")),target["evidence"])
                end
                # Rebuild ephemeral contexts around restored owner state. A
                # replay must not add even one observer evidence/support sample.
                for saved in ((states=observed.states,maps=observed.maps),
                        svt_roundtrip((states=observed.states,maps=observed.maps)))
                    replay=merge(observed,saved)
                    replay_context=merge(observation_context,saved)
                    before=svt_bytes(saved)
                    @test future_language_begin!(replay;observation_context=replay_context)==agreed
                    @test svt_bytes(saved)==before
                    @test future_language_food(replay)==food_before
                    @test replay.w.inventory==inventory_before
                    @test svt_bytes(replay.items["offers"])==offers_before
                end
            end
        end
        f=winner;caller,peer,_=f.ids
        @test future_language_spoken(f.states[caller],"かわり")
        @test future_language_spoken(f.states[caller],"いい")
        @test future_language_spoken(f.states[peer],"いい")
        future_language_repeat_checks(f,true)
        @test f.states[caller]["peer_work"]["peers"][peer]["source"]=="promise"
        @test !haskey(f.states[caller]["peer_work"]["peers"][peer],"complete_onset")
        # A prospective offer remains retryable until the world offered receipt.
        meeting=f.states[caller]["camp_trade"]["meeting"]
        meeting["announced"][7]=1
        view=D("trade_partners"=>[peer],"incoming"=>Any[])
        plan=LW.configured_future_plan!(f.states[caller],meeting,view,f.w.bodies[caller],f.now+1)
        @test plan["action"]=="item_offer"
        @test plan["future_agreement_id"]==meeting["future"]["id"]
        @test !get(meeting["future"],"sent",false)
        @test LW.configured_future_plan!(f.states[caller],meeting,view,f.w.bodies[caller],f.now+1)==plan
        restored=svt_roundtrip(f.states)
        @test restored[caller]["camp_trade"]["meeting"]==meeting
        offered=LW.configured_negotiation_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),
            f.states,caller,"future-language-offer","item_offer",f.now+1;
            target=peer,give_food=plan["give_food"],want_food=plan["want_food"],
            future_agreement_id=plan["future_agreement_id"])
        @test offered["status"]=="offered"
        @test get(meeting["future"],"sent",false)
        LW.configured_camp_trade_result!(f.states,caller,offered,f.now+1;items=f.items)
        @test meeting["future"]["sent"]
        @test meeting["future"]["offer_id"]==offered["offer_id"]
        @test f.foods.personal[caller][7]==0

        for blocked in ("speaker_exchange","listener_exchange","speaker_accept","listener_accept","mixed","unattending","deaf","distant")
            candidate=future_language_fixture(taught,winner_seed);a,b,_=candidate.ids
            if blocked in ("speaker_exchange","listener_exchange","speaker_accept","listener_accept")
                actor=startswith(blocked,"speaker") ? a : b
                concept=endswith(blocked,"exchange") ? "exchange" : "accept"
                ref=LW.configured_social_training_ref(candidate.states[actor],concept)
                for node in values(svt_memory(candidate.states[actor])["words"])
                    haskey(node["links"],ref) && (node["links"][ref]["active"]=false)
                end
            elseif blocked=="mixed"
                LW.configured_social_training_setup!(candidate.states[b],false)
            elseif blocked=="deaf"
                candidate.w.hearing[b]=false
            elseif blocked=="distant"
                candidate.w.positions[b]=(100.,100.)
            end
            before=future_language_food(candidate)
            @test !future_language_begin!(candidate;attending=blocked!="unattending")
            @test !future_language_has_agreement(candidate)
            @test future_language_food(candidate)==before
            future_language_repeat_checks(candidate,false;attending=blocked!="unattending")
        end

        # Negative supplier evaluation still refuses despite knowing 'accept'.
        refused=future_language_fixture(taught,winner_seed);a,b,_=refused.ids
        refused.reply["gradient"]["total"]=-100. # Authored unfavorable local case.
        before=future_language_food(refused)
        @test !future_language_begin!(refused)
        @test future_language_spoken(refused.states[b],"いや")
        @test !future_language_has_agreement(refused)
        @test future_language_food(refused)==before
        future_language_repeat_checks(refused,false)

        @testset "bounded receipts preserve no-redraw after eviction" begin
            bounded=future_language_fixture(taught,winner_seed)
            a,b,c=bounded.ids;start=bounded.now
            @test future_language_begin!(bounded)
            before=svt_bytes(bounded.states)
            @test !future_language_begin!(merge(bounded,(now=start-1,)))
            @test svt_bytes(bounded.states)==before
            cap=LW.SOCIAL_VOCABULARY_TRAINING_RULES.records
            no_payment=deepcopy(bounded.reply);no_payment["wanted"]=nothing
            results=Bool[]
            for index in 1:cap+2
                push!(results,future_language_begin!(merge(bounded,
                    (now=start+2index,reply=no_payment))))
            end
            owner=bounded.states[a]
            @test !any(results)
            @test length(owner["future_negotiation_attempts"])==cap
            @test !haskey(owner["future_negotiation_attempts"],"$a:$b:$start")
            @test owner["future_negotiation_evicted_through_us"]==start+4
            @test owner["future_negotiation_latest_us"]==start+2(cap+2)
            # An old successful opportunity cannot be redrawn, even after load.
            for states in (bounded.states,svt_roundtrip(bounded.states))
                old=merge(bounded,(states=states,));snapshot=svt_bytes(states)
                food=future_language_food(old)
                @test !future_language_begin!(old)
                @test !future_language_begin!(merge(old,(now=start+1,)))
                @test svt_bytes(states)==snapshot
                @test future_language_food(old)==food
                @test all(!haskey(s,"future_agree_loop") || s["future_agree_loop"].trial===nothing
                    for s in values(states))
                # Retained receipts precede the clock gate and remain replayable.
                retained=merge(old,(now=start+6,reply=no_payment))
                @test !future_language_begin!(retained)
                @test svt_bytes(states)==snapshot
            end
            # A saved state from before the watermark fields were introduced
            # derives the latest time without changing anything on a stale call.
            migrated=svt_roundtrip(bounded.states)
            delete!(migrated[a],"future_negotiation_latest_us")
            delete!(migrated[a],"future_negotiation_evicted_through_us")
            snapshot=svt_bytes(migrated)
            @test !future_language_begin!(merge(bounded,(states=migrated,)))
            @test svt_bytes(migrated)==snapshot

            # If equal-time receipts are partially evicted, unknown IDs at that
            # time fail closed while retained equal-time IDs still match first.
            tied=future_language_fixture(taught,winner_seed)
            for peer in (b,c)
                @test !LW.configured_future_begin!(tied.states,tied.maps,tied.w,tied.foods,
                    nothing,nothing,a,peer,no_payment,start;kitchen_for=tied.kitchen)
            end
            for index in 1:cap-1
                future_language_begin!(merge(tied,(now=start+index,reply=no_payment)))
            end
            @test length(tied.states[a]["future_negotiation_attempts"])==cap
            @test tied.states[a]["future_negotiation_evicted_through_us"]==start
            snapshot=svt_bytes(tied.states)
            for peer in (a,b,c)
                @test !LW.configured_future_begin!(tied.states,tied.maps,tied.w,tied.foods,
                    nothing,nothing,a,peer,no_payment,start;kitchen_for=tied.kitchen)
            end
            @test svt_bytes(tied.states)==snapshot

            # At a full equal-time cache the newest receipt must survive, even
            # when its ID sorts before all earlier IDs.
            same_time=future_language_fixture(taught,winner_seed)
            for index in 1:cap
                LW.configured_future_begin!(same_time.states,same_time.maps,same_time.w,
                    same_time.foods,nothing,nothing,a,"z_receipt_$index",no_payment,start;
                    kitchen_for=same_time.kitchen)
            end
            @test future_language_begin!(same_time)
            @test length(same_time.states[a]["future_negotiation_attempts"])==cap
            @test haskey(same_time.states[a]["future_negotiation_attempts"],"$a:$b:$start")
            snapshot=svt_bytes(same_time.states)
            @test future_language_begin!(same_time)
            @test svt_bytes(same_time.states)==snapshot
        end
    end
end
