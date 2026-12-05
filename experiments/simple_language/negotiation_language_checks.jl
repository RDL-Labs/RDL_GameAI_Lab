using Test, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(@__MODULE__,:social_training_fixture) || include("social_vocabulary_training_fixture.jl")

# Authored contact and property conditions only. Words come from the existing
# classroom's observed gestures; no production vocabulary is inserted here.
const NL_CHECK_RULES=(now=6*SVT_FIXTURE_RULES.day_us,step_us=1_000_000,stock=8)
nl_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
nl_memory(state)=state["symbol_mb_language"]["memory"]
nl_words(state)=Dict(word=>Dict(ref=>(link["support"],link["outcome_sum"],link["outcome_samples"])
    for (ref,link) in node["links"]) for (word,node) in nl_memory(state)["words"])
nl_use_count(state)=count(row->get(row,"event",nothing)=="name_used",nl_memory(state)["records"])

function nl_fixture(;enabled=true,unknown=nothing,swapped=false,seed=73)
    classroom=social_training_fixture(;seed)
    social_training_run!(classroom;attending=(actor,day)->actor!=unknown)
    states=classroom.states;w=classroom.world;maps=classroom.maps
    a,b,c=classroom.learners
    if swapped
        exchange_text=only(term.text for term in LW.SOCIAL_VOCABULARY_TRAINING_TERMS if term.concept=="exchange")
        wait_text=only(term.text for term in LW.SOCIAL_VOCABULARY_TRAINING_TERMS if term.concept=="wait")
        terms=map(LW.SOCIAL_VOCABULARY_TRAINING_TERMS) do term
            term.concept=="exchange" ? merge(term,(text=wait_text,)) :
                term.concept=="wait" ? merge(term,(text=exchange_text,)) : term
        end
        different=social_training_fixture(;seed,terms);social_training_run!(different)
        states[b]=different.states[b]
    end
    for (index,actor) in enumerate(LW.IDS)
        w.positions[actor]=((index-1)*.5,0.);w.hearing[actor]=true
        w.inventory[actor]=0;w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        enabled || LW.configured_social_training_setup!(states[actor],false)
        for (kind,taste) in ((Int(LW.RDLBody.FRUIT_FOOD),actor==b ? 1. : .2),
                (Int(LW.RDLBody.COOKED_FISH),actor==a ? 1. : .2))
            LW.food_remember_taste!(maps[actor],kind,2,taste,0)
        end
    end
    empty!(w.obstacles)
    food_kind_count=length(LW.RDLBody.FOOD_KIND_IDS)
    stocks=Dict(actor=>zeros(Int,food_kind_count) for actor in LW.IDS)
    stocks[a][LW.RDLBody.FRUIT_FOOD]=NL_CHECK_RULES.stock
    stocks[b][LW.RDLBody.COOKED_FISH]=NL_CHECK_RULES.stock
    stores=Dict(actor=>sum(stocks[actor]) for actor in LW.IDS)
    objects=[LW.D("id"=>101,"kind"=>1,"owner"=>a,"location"=>"held","x"=>0.,"z"=>0.),
        LW.D("id"=>102,"kind"=>2,"owner"=>b,"location"=>"held","x"=>.5,"z"=>0.)]
    spec=(typed_food=true,configured_negotiation=true,portable_items=objects,
        initial_personal_food_counts=Dict(Symbol(actor)=>stocks[actor] for actor in LW.IDS))
    foods=LW.food_resources(spec,w,Any[],Int[],0,stores)
    items=LW.portable_items(spec,w)
    give=zeros(Int,food_kind_count);want=zeros(Int,food_kind_count)
    give[LW.RDLBody.FRUIT_FOOD]=1;want[LW.RDLBody.COOKED_FISH]=1
    (;states,w,maps,foods,items,stores,home=(0.,0.),ids=(a,b,c),give,want)
end

nl_assets(f)=(food=Dict(actor=>copy(stock) for (actor,stock) in f.foods.personal),
    inventory=copy(f.w.inventory),stores=copy(f.stores),
    items=Dict(ref=>(item["owner"],item["location"]) for (ref,item) in f.items["items"]))
function nl_audit(f)
    LW.item_audit!(f.items,f.w)
    LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
end
nl_execute(f,actor,action,now;op="nl:$actor:$action:$now",kwargs...)=
    LW.configured_negotiation_execute!(f.items,f.foods,f.w,f.stores,f.home,
        f.states,actor,op,action,now;kwargs...)
nl_raw(f,actor,action,now;op="nl-raw:$actor:$action:$now",kwargs...)=
    LW.item_execute!(f.items,f.foods,f.w,f.stores,f.home,actor,op,action,now;kwargs...)
nl_view(f,actor,now)=LW.item_visible(f.items,f.w,f.home,actor,0.,now;foods=f.foods,illumination=1.)
nl_offer(f,now;kwargs...)=nl_execute(f,first(f.ids),"item_offer",now;target=f.ids[2],
    give_items=[101],want_items=[102],give_food=f.give,want_food=f.want,kwargs...)
function nl_camp_meeting!(f,now)
    a,b,_=f.ids
    event=LW.D("id"=>"nl-camp-opportunity","created_us"=>now)
    for (actor,peer) in ((a,b),(b,a))
        LW.configured_camp_trade_state!(f.states[actor])["meeting"]=LW.D(
            "peer"=>peer,"initiator"=>actor==a,"created_us"=>now,
            "call_event"=>event["id"],"alphabet_language"=>true)
        LW.configured_trade_opportunity_enable!(f.states[actor])
        LW.configured_trade_opportunity_begin!(f.states[actor],"nl-opportunity",1.,event)
    end
end

@testset "normal negotiations use owner social vocabulary" begin
    @testset "known messages do not create consent, rewards or speaker-private meanings" begin
        f=nl_fixture();a,b,c=f.ids
        before_assets=nl_assets(f)
        for (index,concept) in enumerate(("exchange","accept","decline","wait"))
            speaker=f.states[a];listener=f.states[b]
            supports=(nl_words(speaker),nl_words(listener))
            targets=nl_bytes((nl_memory(speaker)["targets"],nl_memory(listener)["targets"]))
            uses=(nl_use_count(speaker),nl_use_count(listener))
            now=NL_CHECK_RULES.now+index*NL_CHECK_RULES.step_us
            source="nl-message:$concept"
            message=LW.configured_negotiation_message!(speaker,listener,f.w,concept,source,now)
            @test message.enabled && message.understood
            @test message.concept==concept
            @test message.packet!==nothing
            @test Set(keys(message.packet))==Set((:id,:speaker,:text,:us))
            @test !occursin("symbol-target",message.packet.text)
            @test (nl_words(speaker),nl_words(listener))==supports
            @test nl_bytes((nl_memory(speaker)["targets"],nl_memory(listener)["targets"]))==targets
            @test nl_use_count(speaker)==uses[1]+1 && nl_use_count(listener)==uses[2]+1
            after=nl_bytes((speaker,listener))
            again=LW.configured_negotiation_message!(speaker,listener,f.w,concept,source,now)
            @test again.understood
            @test nl_bytes((speaker,listener))==after
            @test nl_assets(f)==before_assets
        end
    end

    @testset "unknown, unheard and differently learned words do not silently agree" begin
        f=nl_fixture(;unknown=LW.IDS[2]);a,b,c=f.ids
        before=nl_assets(f);targets=nl_bytes(nl_memory(f.states[b])["targets"])
        outcome=nl_offer(f,NL_CHECK_RULES.now)
        @test outcome["status"]=="unavailable"
        @test startswith(outcome["reason"],"language_")
        @test isempty(f.items["offers"])
        @test nl_assets(f)==before
        @test nl_bytes(nl_memory(f.states[b])["targets"])==targets
        @test isempty(nl_memory(f.states[b])["words"])
        @test nl_audit(f)===nothing

        f=nl_fixture(;swapped=true);a,b,c=f.ids
        before=nl_assets(f)
        message=LW.configured_negotiation_message!(f.states[a],f.states[b],f.w,
            "exchange","wrong-meaning",NL_CHECK_RULES.now)
        @test message.concept=="wait"
        @test !message.understood
        @test nl_offer(f,NL_CHECK_RULES.now+NL_CHECK_RULES.step_us)["status"]=="unavailable"
        @test nl_assets(f)==before && isempty(f.items["offers"])

        f=nl_fixture();a,b,c=f.ids;before=nl_assets(f)
        f.w.hearing[b]=false
        @test nl_offer(f,NL_CHECK_RULES.now)["status"]=="unavailable"
        @test nl_assets(f)==before && isempty(f.items["offers"])
        f.w.hearing[b]=true
        message=LW.configured_negotiation_message!(f.states[a],f.states[b],f.w,
            "exchange","not-attending",NL_CHECK_RULES.now+NL_CHECK_RULES.step_us;attending=false)
        @test !message.understood
    end

    @testset "offer does not transfer property; accepted terms transfer once" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now
        before=nl_assets(f);offered=nl_offer(f,now)
        @test offered["status"]=="offered"
        id=offered["offer_id"];terms=deepcopy(f.items["offers"][id])
        @test nl_assets(f)==before
        raw=nl_view(f,b,now+1)
        interpreted=LW.configured_negotiation_view(f.states[b],raw)
        @test length(interpreted["incoming"])==1
        @test only(interpreted["incoming"])==terms
        @test only(raw["incoming"])==terms
        @test terms["give_food"]==f.give && terms["want_food"]==f.want
        @test terms["give_items"]==[101] && terms["want_items"]==[102]
        @test nl_execute(f,b,"item_accept",now+NL_CHECK_RULES.step_us;offer_id=id)["status"]=="exchanged"
        @test f.foods.personal[a]==before.food[a].-f.give.+f.want
        @test f.foods.personal[b]==before.food[b].-f.want.+f.give
        @test f.foods.personal[c]==before.food[c]
        @test f.items["items"][101]["owner"]==b && f.items["items"][102]["owner"]==a
        @test f.items["counts"]["exchanged"]==1 && isempty(f.items["offers"])
        after=nl_bytes((f.items,f.foods,f.stores,f.states))
        @test nl_execute(f,b,"item_accept",now+NL_CHECK_RULES.step_us;offer_id=id)["status"]=="exchanged"
        @test nl_bytes((f.items,f.foods,f.stores,f.states))==after
        @test nl_audit(f)===nothing
    end

    @testset "raw transport cannot expose an unrecognized exchange to the planner" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now
        before=nl_assets(f)
        offered=nl_raw(f,a,"item_offer",now;target=b,give_food=f.give,want_food=f.want)
        raw=nl_view(f,b,now+1);raw_before=nl_bytes(raw)
        @test length(raw["incoming"])==1
        interpreted=LW.configured_negotiation_view(f.states[b],raw)
        @test isempty(interpreted["incoming"])
        @test nl_bytes(raw)==raw_before
        @test LW.item_social_plan!(f.states[b],interpreted,f.w.bodies[b],nothing,
            f.foods.personal[b],now+1;allow_start=false,map=f.maps[b])===nothing
        response=nl_execute(f,b,"item_accept",now+NL_CHECK_RULES.step_us;offer_id=offered["offer_id"])
        @test response["status"]=="unavailable"
        @test startswith(response["reason"],"language_")
        @test nl_assets(f)==before
    end

    @testset "an unexpressed response leaves the contract pending" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now
        offered=nl_offer(f,now);before=nl_assets(f)
        for concept in ("accept","decline")
            ref=LW.configured_social_training_ref(f.states[b],concept)
            for node in values(nl_memory(f.states[b])["words"])
                link=get(node["links"],ref,nothing)
                link===nothing || (link["active"]=false)
            end
        end
        for (index,action) in enumerate(("item_accept","item_decline"))
            receipt=nl_execute(f,b,action,now+index*NL_CHECK_RULES.step_us;offer_id=offered["offer_id"])
            @test receipt["status"]=="unavailable" && receipt["reason"]=="language_unexpressed"
            @test nl_assets(f)==before
            @test haskey(f.items["offers"],offered["offer_id"])
            @test f.items["counts"]["declined"]==f.items["counts"]["exchanged"]==0
        end
    end

    @testset "replaying a blocked response after expiry does not execute a new world operation" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now
        offered=nl_offer(f,now)
        f.w.hearing[a]=false
        reply_us=now+NL_CHECK_RULES.step_us
        receipt=nl_execute(f,b,"item_accept",reply_us;offer_id=offered["offer_id"])
        @test receipt["reason"]=="language_unheard"
        LW.item_expire!(f.items,now+LW.ITEM_OFFER_TTL_US)
        @test isempty(f.items["offers"])
        before=nl_bytes((f.items,f.foods,f.stores,f.states))
        @test nl_execute(f,b,"item_accept",reply_us;offer_id=offered["offer_id"])==receipt
        @test nl_bytes((f.items,f.foods,f.stores,f.states))==before
        @test nl_audit(f)===nothing
    end

    @testset "counteroffers require an exchange word and refusal changes no property" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now;before=nl_assets(f)
        original=nl_offer(f,now)
        counter=nl_execute(f,b,"item_counter",now+NL_CHECK_RULES.step_us;target=a,
            offer_id=original["offer_id"],give_food=f.want,want_food=2 .* f.give,
            give_items=[102],want_items=[101])
        @test counter["status"]=="offered"
        id=counter["offer_id"];terms=f.items["offers"][id]
        @test terms["counter_of"]==original["offer_id"] && terms["round"]==1
        @test terms["want_food"]==2 .* f.give
        @test only(LW.configured_negotiation_view(f.states[a],nl_view(f,a,now+2*NL_CHECK_RULES.step_us))["incoming"])["id"]==id
        @test nl_assets(f)==before
        result=nl_execute(f,a,"item_decline",now+2*NL_CHECK_RULES.step_us;offer_id=id)
        @test result["status"]=="declined"
        @test nl_assets(f)==before && isempty(f.items["offers"])
        @test f.items["counts"]["exchanged"]==0
        @test nl_audit(f)===nothing
    end

    @testset "ordinary subjective planner still selects its own response" begin
        outcomes=String[]
        for seed in 1:4
            f=nl_fixture(;seed);a,b,c=f.ids;now=NL_CHECK_RULES.now
            offered=nl_execute(f,a,"item_offer",now;target=b,give_food=4 .* f.give,want_food=f.want)
            @test offered["status"]=="offered"
            before=nl_assets(f)
            interpreted=LW.configured_negotiation_view(f.states[b],nl_view(f,b,now+1))
            plan=LW.item_social_plan!(f.states[b],interpreted,f.w.bodies[b],nothing,
                f.foods.personal[b],now+1;map=f.maps[b],allow_start=false)
            @test plan!==nothing
            @test nl_assets(f)==before
            if plan!==nothing
                @test plan["action"] in ("item_accept","item_decline","item_counter")
                outcome=nl_execute(f,b,plan["action"],now+NL_CHECK_RULES.step_us;
                    offer_id=plan["offer_id"],target=get(plan,"target",nothing),
                    give_items=get(plan,"give_items",Int[]),want_items=get(plan,"want_items",Int[]),
                    give_food=get(plan,"give_food",zeros(Int,length(f.give))),
                    want_food=get(plan,"want_food",zeros(Int,length(f.want))))
                push!(outcomes,outcome["status"])
                @test outcome["status"] in ("exchanged","declined","offered")
                @test nl_audit(f)===nothing
                outcome["status"]=="exchanged" || @test nl_assets(f)==before
            end
        end
        @test "exchanged" in outcomes
        println("ordinary planner local outcomes: ",join(outcomes,", "))
    end

    @testset "unheard response is not a material refusal or rewarded success" begin
        f=nl_fixture(;seed=1);a,b,c=f.ids;now=NL_CHECK_RULES.now
        nl_camp_meeting!(f,now)
        offered=nl_execute(f,a,"item_offer",now;target=b,give_food=4 .* f.give,want_food=f.want)
        LW.configured_camp_trade_result!(f.states,a,offered,now;items=f.items)
        view=LW.configured_negotiation_view(f.states[b],nl_view(f,b,now+1))
        plan=LW.item_social_plan!(f.states[b],view,f.w.bodies[b],nothing,
            f.foods.personal[b],now+1;map=f.maps[b],allow_start=false)
        @test plan!==nothing && plan["action"]=="item_accept"
        mind=f.states[b]["social"];loop=mind["response"]
        forecast=(loop.H,nl_bytes(loop.methods));before=nl_assets(f)
        exchange_memory=nl_bytes(f.states[b]["exchange_relations"])
        opportunities=nl_bytes([(f.states[actor]["trade_opportunity"],f.states[actor]["camp_trade"])
            for actor in (a,b)])
        f.w.hearing[a]=false
        receipt=nl_execute(f,b,plan["action"],now+NL_CHECK_RULES.step_us;offer_id=plan["offer_id"])
        @test receipt["reason"]=="language_unheard"
        @test LW.item_social_executed!(f.states[b],plan,receipt)
        @test loop.trial===nothing
        @test (loop.H,nl_bytes(loop.methods))==forecast
        @test mind["accepted"]==mind["declined"]==0
        @test nl_bytes(f.states[b]["exchange_relations"])==exchange_memory
        @test last(mind["records"])["status"]=="communication_unresolved"
        @test nl_assets(f)==before && haskey(f.items["offers"],offered["offer_id"])
        LW.configured_camp_trade_result!(f.states,b,receipt,now+NL_CHECK_RULES.step_us;items=f.items)
        @test nl_bytes([(f.states[actor]["trade_opportunity"],f.states[actor]["camp_trade"])
            for actor in (a,b)])==opportunities
    end

    @testset "uncommunicated camp proposal cancels without rejection learning" begin
        f=nl_fixture(;unknown=LW.IDS[2]);a,b,c=f.ids;now=NL_CHECK_RULES.now
        nl_camp_meeting!(f,now)
        before=nl_assets(f)
        evidence=nl_bytes([f.states[actor]["trade_opportunity"]["evidence"] for actor in (a,b)])
        receipt=nl_offer(f,now)
        @test startswith(receipt["reason"],"language_")
        LW.configured_camp_trade_result!(f.states,a,receipt,now;items=f.items)
        for actor in (a,b)
            @test f.states[actor]["camp_trade"]["meeting"]===nothing
            @test f.states[actor]["trade_opportunity"]["pending"]===nothing
            @test !any(row->get(row,"event",nothing)=="opportunity_result",f.states[actor]["camp_trade"]["records"])
            @test get(f.states[actor]["alphabet_language"]["counters"],"trade_outcome_declined",0)==0
        end
        @test nl_bytes([f.states[actor]["trade_opportunity"]["evidence"] for actor in (a,b)])==evidence
        @test nl_assets(f)==before && isempty(f.items["offers"])
        after=nl_bytes(f.states)
        LW.configured_camp_trade_result!(f.states,a,receipt,now+1;items=f.items)
        @test nl_bytes(f.states)==after
    end

    @testset "waiting words do not extend work predictions or become delivery" begin
        f=nl_fixture();a,b,c=f.ids;state=f.states[a];now=NL_CHECK_RULES.now
        meeting=LW.D("peer"=>b,"agreement_id"=>"learned-wait:1",
            "future"=>LW.D("id"=>"learned-wait:1","buyer"=>a,"supplier"=>b,
                "start_us"=>now-10_000_000,"sent"=>false))
        LW.configured_camp_trade_state!(state)["meeting"]=meeting
        memory=LW.peer_work_state!(state)
        memory["peers"][b]=LW.D("cue"=>"processing","us"=>now-10_000_000,
            "duration"=>120.,"samples"=>0)
        trial=LW.D("peer"=>b,"start_us"=>now-10_000_000,"expected_seconds"=>120.,
            "phase_start_us"=>now-5_000_000,"phase_seconds"=>60.,"H"=>.75,
            "reported_H_base"=>.5,"next_us"=>now+10_000_000)
        memory["trial"]=trial
        plan=LW.D("action"=>"scan","method"=>"observe_peer_work","target"=>b)
        before=nl_bytes((plan,meeting,memory));assets=nl_assets(f)
        sent=LW.configured_negotiation_wait!(state,f.states,f.w,plan,now)
        @test sent!==nothing && sent.understood && sent.concept=="wait"
        @test nl_bytes((plan,meeting,memory))==before
        @test !haskey(trial,"reported_complete") && !meeting["future"]["sent"]
        @test nl_assets(f)==assets
        after=nl_bytes(f.states)
        repeated=LW.configured_negotiation_wait!(state,f.states,f.w,plan,now+1_000_000)
        @test repeated!==nothing && repeated.understood
        @test nl_bytes(f.states)==after
        meeting["agreement_id"]="learned-wait:2"
        uses=nl_use_count(state)
        @test LW.configured_negotiation_wait!(state,f.states,f.w,plan,now+2_000_000).understood
        @test nl_use_count(state)==uses+1
        @test nl_assets(f)==assets

        f=nl_fixture();a,b,c=f.ids;state=f.states[a]
        waiting=LW.configured_trade_wait_state(state)
        waiting["target"]=b;waiting["day"]=6;waiting["entries"]=1
        plan=LW.configured_trade_wait_rest!(waiting)
        before=nl_bytes((plan,waiting))
        emitted=LW.configured_negotiation_wait!(state,f.states,f.w,plan,now)
        @test emitted!==nothing && emitted.understood
        @test nl_bytes((plan,waiting))==before
        after=nl_bytes(f.states)
        @test LW.configured_negotiation_wait!(state,f.states,f.w,plan,now+1).understood
        @test nl_bytes(f.states)==after
    end

    @testset "a new offer to the same peer is a new reply-wait episode" begin
        f=nl_fixture();a,b,c=f.ids;now=NL_CHECK_RULES.now
        original=nl_offer(f,now)
        waitplan=LW.configured_trade_reply_wait(f.states[a],f.items,f.w,f.home,a,now+1)
        @test waitplan["offer_id"]==original["offer_id"]
        first_wait=LW.configured_negotiation_wait!(f.states[a],f.states,f.w,waitplan,now+1)
        @test first_wait!==nothing && first_wait.understood
        uses=nl_use_count(f.states[a]);after=nl_bytes(f.states)
        @test LW.configured_negotiation_wait!(f.states[a],f.states,f.w,waitplan,now+2).understood
        @test nl_bytes(f.states)==after
        @test nl_execute(f,b,"item_decline",now+NL_CHECK_RULES.step_us;offer_id=original["offer_id"])["status"]=="declined"
        next_offer=nl_offer(f,now+2*NL_CHECK_RULES.step_us)
        @test next_offer["status"]=="offered"
        waitplan=LW.configured_trade_reply_wait(f.states[a],f.items,f.w,f.home,a,now+2*NL_CHECK_RULES.step_us+1)
        @test waitplan["offer_id"]==next_offer["offer_id"]
        uses_before_wait=nl_use_count(f.states[a])
        next_wait=LW.configured_negotiation_wait!(f.states[a],f.states,f.w,waitplan,now+2*NL_CHECK_RULES.step_us+1)
        @test next_wait!==nothing && next_wait.understood
        @test next_wait.packet.id!=first_wait.packet.id
        @test nl_use_count(f.states[a])==uses_before_wait+1
    end

    @testset "OFF preserves legacy transfer and mixed configuration has no fallback" begin
        f=nl_fixture(;enabled=false);legacy=deepcopy(f)
        a,b,c=f.ids;now=NL_CHECK_RULES.now
        words_before=nl_bytes(f.states)
        message=LW.configured_negotiation_message!(f.states[a],f.states[b],f.w,
            "exchange","disabled",now)
        @test !message.enabled && message.understood
        @test nl_bytes(f.states)==words_before
        wrapped=nl_offer(f,now;op="same-offer")
        direct=nl_raw(legacy,a,"item_offer",now;op="same-offer",target=b,
            give_food=f.give,want_food=f.want,give_items=[101],want_items=[102])
        @test wrapped==direct
        @test LW.configured_negotiation_view(f.states[b],nl_view(f,b,now+1))==nl_view(legacy,b,now+1)
        @test nl_execute(f,b,"item_accept",now+NL_CHECK_RULES.step_us;op="same-accept",offer_id=wrapped["offer_id"])==
            nl_raw(legacy,b,"item_accept",now+NL_CHECK_RULES.step_us;op="same-accept",offer_id=direct["offer_id"])
        # deepcopy changes Dict's serialized sharing before execution; compare
        # the entire transport dictionary structurally and other state by bytes.
        @test f.items==legacy.items
        @test nl_bytes((f.foods,f.stores,f.w))==nl_bytes((legacy.foods,legacy.stores,legacy.w))
        @test nl_bytes(f.states)==words_before

        f=nl_fixture();a,b,c=f.ids;before=nl_assets(f)
        LW.configured_social_training_setup!(f.states[b],false)
        @test nl_offer(f,now)["status"]=="unavailable"
        @test nl_assets(f)==before && isempty(f.items["offers"])
    end
end
