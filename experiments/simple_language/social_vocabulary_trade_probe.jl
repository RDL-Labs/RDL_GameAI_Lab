# Local-only probe. The caller supplies states taught through the social training
# adapter and their physical world. No vocabulary is inserted or repaired here.
# 暫定固定: two awake stationary people, their request/offer/exchange opportunity,
# the displayed fruit/fish quantities, and the semantic-to-executor dispatch are
# authored fixtures. The words do not encode goods/quantities in this experiment.
# Default taste examples and stocks are explicit comparison inputs, not language
# learning. Acceptance uses the ordinary compound valuation and BasicLoop; knowing
# an acceptance word does not imply consent. No normal-LW policy is changed.
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

const SOCIAL_VOCABULARY_TRADE_PROBE_RULES=(stock_units=8,offered_units=1,
    preferred_liking=1.,other_liking=.2,step_us=1_000_000,
    # Match the existing item_social.jl valuation admissibility band; this is
    # a local subset of that planner, not a new normal-LW rejection criterion.
    admissibility=-.01,wait_cost=.002)

function social_vocabulary_trade_probe_stock(foods)
    Dict(actor=>copy(foods.personal[actor]) for actor in LW.IDS)
end

function social_vocabulary_trade_probe_audit!(fixture,before,proposer,responder,give,want,status)
    LW.item_audit!(fixture.items,fixture.world)
    LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)
    after=social_vocabulary_trade_probe_stock(fixture.foods)
    conserved=sum(values(before))==sum(values(after))
    nonnegative=all(all(>=(0),stock) for stock in values(after))
    ownership=all(LW.IDS) do actor
        expected=if status=="exchanged" && actor==proposer
            before[actor].-give.+want
        elseif status=="exchanged" && actor==responder
            before[actor].-want.+give
        else
            before[actor]
        end
        after[actor]==expected
    end
    conserved && nonnegative && ownership || error("social vocabulary trade resource mismatch")
    (food_conserved=conserved,nonnegative=nonnegative,owner_changes_match=ownership)
end

"""Use taught words in one scripted encounter; preserve all caller-owned inputs.

`scenario="reciprocal"` gives each person one abundant food. `"unfavorable"`
gives the recipient abundant fruit and its last fish. `"unavailable"` gives it
no fish. These scenarios affect resources only, never words or interpretations.
Supply `maps` to use existing personal taste memories instead of fixture tastes.
"""
function social_vocabulary_trade_probe(states,world;
        proposer=first(LW.IDS),responder=LW.IDS[2],seed=1,now=1_000_000_000,
        scenario="reciprocal",maps=nothing)
    scenario in ("reciprocal","unfavorable","unavailable") || error("unknown social trade probe scenario")
    proposer in LW.IDS && responder in LW.IDS && proposer!=responder || error("social trade probe roster")
    all(haskey(states,actor) for actor in (proposer,responder)) || error("missing taught participant")
    now isa Integer && now>=0 || error("invalid social trade probe time")
    copied=deepcopy((states=states,world=world,maps=maps))
    probe_states=copied.states;probe_world=copied.world
    # Authored contact opportunity only. Bodies and learned symbol MBs are not
    # overwritten, and world transfer still validates both actors' capability.
    probe_world.positions[proposer]=(0.,0.);probe_world.positions[responder]=(.5,0.)
    probe_world.hearing[proposer]=true;probe_world.hearing[responder]=true
    empty!(probe_world.obstacles)
    for actor in LW.IDS;probe_world.inventory[actor]=0;end
    food_count=length(LW.RDLBody.FOOD_KIND_IDS)
    fruit=Int(LW.RDLBody.FRUIT_FOOD);fish=Int(LW.RDLBody.COOKED_FISH)
    stocks=Dict(actor=>zeros(Int,food_count) for actor in LW.IDS)
    stocks[proposer][fruit]=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.stock_units
    stocks[responder][fish]=scenario=="reciprocal" ? SOCIAL_VOCABULARY_TRADE_PROBE_RULES.stock_units :
        scenario=="unfavorable" ? 1 : 0
    scenario=="unfavorable" && (stocks[responder][fruit]=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.stock_units)
    stores=Dict(actor=>sum(stocks[actor]) for actor in LW.IDS)
    spec=(typed_food=true,game_proficiency=false,portable_items=Any[],
        initial_personal_food_counts=Dict(Symbol(actor)=>stocks[actor] for actor in LW.IDS))
    foods=LW.food_resources(spec,probe_world,Any[],Int[],0,stores)
    items=LW.portable_items(spec,probe_world)
    probe_maps=copied.maps===nothing ? Dict(actor=>LW.D("actor"=>actor) for actor in LW.IDS) : copied.maps
    if copied.maps===nothing
        for actor in (proposer,responder)
            for (kind,liking) in ((fruit,actor==proposer ? SOCIAL_VOCABULARY_TRADE_PROBE_RULES.other_liking : SOCIAL_VOCABULARY_TRADE_PROBE_RULES.preferred_liking),
                    (fish,actor==proposer ? SOCIAL_VOCABULARY_TRADE_PROBE_RULES.preferred_liking : SOCIAL_VOCABULARY_TRADE_PROBE_RULES.other_liking))
                LW.food_remember_taste!(probe_maps[actor],kind,2,liking,now)
            end
        end
    end
    fixture=(world=probe_world,foods=foods,items=items,stores=stores)
    before=social_vocabulary_trade_probe_stock(foods)
    give=zeros(Int,food_count);want=zeros(Int,food_count)
    give[fruit]=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.offered_units
    want[fish]=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.offered_units
    trace=Any[];probabilities=LW.D();gradient=nothing;choice=nothing;receipt=nothing
    status="not_started";time_us=Int(now)
    function say_and_hear(speaker,listener,concept)
        time_us+=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.step_us
        source="social-trade-probe:$scenario:$seed:$speaker:$concept:$time_us"
        packet=LW.configured_social_training_emit!(probe_states[speaker],concept,source,time_us)
        interpretation=packet===nothing ? nothing : LW.configured_social_training_hear!(
            probe_states[listener],probe_world,packet;attending=true)
        interpreted=interpretation===nothing ? nothing : interpretation.concept
        push!(trace,LW.D("speaker"=>speaker,"listener"=>listener,"intent"=>concept,
            "text"=>packet===nothing ? nothing : packet.text,"us"=>time_us,
            "status"=>interpretation===nothing ? "unexpressed" : interpretation.status,
            "interpreted_concept"=>interpreted,
            "interpreted_ref"=>interpretation===nothing ? nothing : interpretation.ref))
        interpreted
    end
    # Public-role interpretation gates each next step. A semantic mismatch is
    # retained as such; no fallback to the fixture's intended concept is used.
    expected_steps=((proposer,responder,"request"),(responder,proposer,"offer"),
        (proposer,responder,"exchange"))
    for (speaker,listener,concept) in expected_steps
        if say_and_hear(speaker,listener,concept)!=concept
            status="blocked_$concept";break
        end
        status="understood_$concept"
    end
    if status=="understood_exchange"
        time_us+=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.step_us
        receipt=LW.item_execute!(items,foods,probe_world,stores,(0.,0.),proposer,
            "social-trade-offer:$seed:$time_us","item_offer",time_us;
            target=responder,give_food=give,want_food=want)
        status=receipt["status"]
        if status=="offered"
            body=probe_world.bodies[responder];stock=foods.personal[responder]
            weights=LW.food_trade_weights(body,nothing;map=probe_maps[responder])
            feasible=all(stock.>=want)
            if feasible
                after=stock.-want.+give
                material=sum(weights[k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
                valuation=LW.trade_valuation_context(body,nothing,nothing,LW.D(),nothing)
                gradient=LW.trade_compound_gradient(stock,after,material,valuation)
            end
            candidates=Any[LW.D("method"=>"decline","priority"=>0.,"question"=>"communication_opportunity"),
                LW.D("method"=>"wait","priority"=>-SOCIAL_VOCABULARY_TRADE_PROBE_RULES.wait_cost,"question"=>"communication_opportunity")]
            if feasible && gradient["total"]>=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.admissibility
                push!(candidates,LW.D("method"=>"accept","priority"=>gradient["total"],"question"=>"communication_opportunity"))
            end
            decision_loop=LW.BasicLoop(responder*":social-trade-probe";probabilistic=true,seed)
            distribution=LW.method_distribution(decision_loop,candidates)
            probabilities=LW.D(candidate["method"]=>p for (candidate,p) in zip(candidates,distribution))
            get!(probabilities,"accept",0.)
            decision_source="social-trade-choice:$seed:$time_us"
            choice=LW.choose_method!(decision_loop,candidates,decision_source)["method"]
            LW.resolve_method!(decision_loop,decision_source,nothing,nothing;creditable=false,goal_H_increment=0.)
            heard=say_and_hear(responder,proposer,choice)
            if heard!=choice
                status="response_ununderstood"
            elseif choice=="wait"
                status="waiting"
            else
                time_us+=SOCIAL_VOCABULARY_TRADE_PROBE_RULES.step_us
                receipt=LW.item_execute!(items,foods,probe_world,stores,(0.,0.),responder,
                    "social-trade-response:$seed:$time_us",choice=="accept" ? "item_accept" : "item_decline",time_us;
                    offer_id=receipt["offer_id"])
                status=receipt["status"]
            end
        end
    end
    checks=social_vocabulary_trade_probe_audit!(fixture,before,proposer,responder,give,want,status)
    LW.D("scenario"=>scenario,"seed"=>seed,"status"=>status,"choice"=>choice,
        "probabilities"=>probabilities,"recipient_gradient"=>gradient,"utterances"=>trace,
        "before"=>before,"after"=>social_vocabulary_trade_probe_stock(foods),"receipt"=>receipt,
        "checks"=>checks,"pending_offers"=>length(items["offers"]),
        "fixed_fixture"=>"contact,opportunity,displayed_goods,role_dispatch; optional_taste_examples",
        "normal_lw_connected"=>false,"caller_state_unchanged"=>true)
end
