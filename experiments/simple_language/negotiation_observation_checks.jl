using Test, Serialization, JSON3, Random

# Isolated five-person local fixture. Map only the roster declaration while
# including the current production source; never edit the ordinary three-person
# IDS file, saved experiments, or their frozen sources.
module NegotiationObservationChecks
using Test, Serialization, JSON3, Random
baremodule LW
using Base
function observation_check_roster(expression)
    if expression isa Expr && expression.head==:const && length(expression.args)==1
        assignment=only(expression.args)
        if assignment isa Expr && assignment.head==:(=) && first(assignment.args)==:IDS
            return :(const IDS=("npc_a","npc_b","npc_c","npc_d","npc_e"))
        end
    end
    expression
end
include(path::AbstractString)=Base.include(observation_check_roster,@__MODULE__,path)
include(joinpath(@__DIR__,"../../src/lw/simulation/integrated.jl"))
include(joinpath(@__DIR__,"../../src/lw/world/generation.jl"))
include(joinpath(@__DIR__,"../../src/lw/simulation/policies.jl"))
end
include("social_vocabulary_training_fixture.jl")

# Authored local contact, stock and tasting conditions. A/B/C receive the
# existing classroom; D/E receive no lessons, words or communication refs.
# No production planner response is forced by this script.
const NO_CHECK_RULES=(now=6*SVT_FIXTURE_RULES.day_us,step_us=1_000_000,stock=8)
const NO_CONCEPTS=("exchange","accept","decline","wait")
const NO_EVIDENCE=Dict{String,Any}()
no_memory(state)=state["symbol_mb_language"]["memory"]
no_refs(state)=state["social_vocabulary_training"]["refs"]
no_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
no_roundtrip(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
no_assets(f)=(food=Dict(actor=>copy(stock) for (actor,stock) in f.foods.personal),
    inventory=copy(f.w.inventory),stores=copy(f.stores))

function no_fixture(;seed=73,enabled=true)
    classroom=social_training_fixture(;seed)
    social_training_run!(classroom)
    states=classroom.states;maps=classroom.maps;w=classroom.world
    for (index,actor) in enumerate(LW.IDS)
        if !haskey(states,actor)
            states[actor]=LW.incidental_item_state(actor,seed+index)
            maps[actor]=LW.mb_map_state(actor)
            LW.configured_alphabet_setup!(states[actor],true;symbol_mb=true,seed=seed+index)
            LW.configured_social_training_setup!(states[actor],true;days=5)
        end
        LW.configured_negotiation_observation_setup!(states[actor],enabled)
        w.positions[actor]=(20.,20.);w.hearing[actor]=true
        w.inventory[actor]=0;w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        for (kind,taste) in ((Int(LW.RDLBody.FRUIT_FOOD),actor=="npc_a" ? .2 : 1.),
                (Int(LW.RDLBody.COOKED_FISH),actor=="npc_a" ? 1. : .2))
            LW.food_remember_taste!(maps[actor],kind,2,taste,0)
        end
    end
    w.positions["npc_a"]=(-.25,0.);w.positions["npc_b"]=(.25,0.)
    w.positions["npc_e"]=(0.,-.75);empty!(w.obstacles)
    yaw=Dict(actor=>0. for actor in LW.IDS)
    stocks=Dict(actor=>zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS)) for actor in LW.IDS)
    stocks["npc_a"][LW.RDLBody.FRUIT_FOOD]=NO_CHECK_RULES.stock
    stocks["npc_b"][LW.RDLBody.COOKED_FISH]=NO_CHECK_RULES.stock
    stocks["npc_e"][LW.RDLBody.COOKED_FISH]=NO_CHECK_RULES.stock
    stores=Dict(actor=>sum(stock) for (actor,stock) in stocks)
    spec=(typed_food=true,configured_negotiation=true,portable_items=Any[],
        initial_personal_food_counts=Dict(Symbol(actor)=>stock for (actor,stock) in stocks))
    foods=LW.food_resources(spec,w,Any[],Int[],0,stores);items=LW.portable_items(spec,w)
    give=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS));want=copy(give)
    give[LW.RDLBody.FRUIT_FOOD]=1;want[LW.RDLBody.COOKED_FISH]=1
    (;states,maps,w,yaw,foods,items,stores,home=(0.,0.),give,want)
end
no_context(f;attending=actor->true,illumination=1.,visual_obstacles=f.w.obstacles,lighting=nothing)=
    (;states=f.states,maps=f.maps,yaw=f.yaw,attending,illumination,visual_obstacles,lighting)
no_execute(f,actor,action,now;op="observation:$actor:$action:$now",context=no_context(f),kwargs...)=
    LW.configured_negotiation_execute!(f.items,f.foods,f.w,f.stores,f.home,f.states,
        actor,op,action,now;observation_context=context,kwargs...)
no_offer(f,now;target="npc_b",kwargs...)=no_execute(f,"npc_a","item_offer",now;
    target,give_food=f.give,want_food=f.want,kwargs...)
function no_audit(f)
    LW.item_audit!(f.items,f.w)
    LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
end

function no_watch_negotiations!(f;now=NO_CHECK_RULES.now)
    step=NO_CHECK_RULES.step_us
    offered=no_offer(f,now)
    @test offered["status"]=="offered"
    accepted=no_execute(f,"npc_b","item_accept",now+step;offer_id=offered["offer_id"])
    @test accepted["status"]=="exchanged"
    offered_again=no_offer(f,now+2step)
    @test offered_again["status"]=="offered"
    declined=no_execute(f,"npc_b","item_decline",now+3step;offer_id=offered_again["offer_id"])
    @test declined["status"]=="declined"
    plan=LW.D("method"=>"camp_trade_wait","target"=>"npc_b","offer_id"=>"local-wait")
    waited=LW.configured_negotiation_wait!(f.states["npc_a"],f.states,f.w,plan,now+4step;
        observation_context=no_context(f))
    @test waited!==nothing && waited.understood
    (;offered,accepted,declined,waited)
end

const NO_TEST_RESULT=@testset "normal negotiation observational vocabulary" begin
    @testset "empty E observes actual A/B negotiations and speaks all four meanings" begin
        f=no_fixture();learner=f.states["npc_e"];now=NO_CHECK_RULES.now
        @test LW.IDS==("npc_a","npc_b","npc_c","npc_d","npc_e")
        @test isempty(no_memory(learner)["words"]) && isempty(no_refs(learner))
        @test isempty(no_memory(learner)["targets"])
        @test now>=learner["social_vocabulary_training"]["finish_us"]
        before_stock=copy(f.foods.personal["npc_e"])
        observed=no_watch_negotiations!(f)
        @test Set(keys(no_refs(learner)))==Set(NO_CONCEPTS)
        @test length(no_memory(learner)["words"])==4
        @test f.foods.personal["npc_e"]==before_stock
        @test isempty(no_memory(f.states["npc_d"])["words"])
        learned=Dict{String,Any}()
        for (index,concept) in enumerate(NO_CONCEPTS)
            message=LW.configured_negotiation_message!(learner,f.states["npc_a"],f.w,
                concept,"e-use:$concept",now+(10+index)*NO_CHECK_RULES.step_us)
            @test message.understood && message.concept==concept
            @test Set(keys(message.packet))==Set((:id,:speaker,:text,:us))
            @test message.packet.speaker=="npc_e"
            ref=LW.configured_social_training_ref(learner,concept)
            target=no_memory(learner)["targets"][ref]
            @test target["owner"]=="npc_e"
            @test ref!=LW.configured_social_training_ref(f.states["npc_a"],concept)
            @test all(row->row["peer"] in ("npc_a","npc_b"),target["evidence"])
            learned[concept]=Dict("text"=>message.packet.text,"ref"=>ref,
                "observations"=>length(target["evidence"]))
        end
        @test no_audit(f)===nothing
        NO_EVIDENCE["learned_and_used_by_empty_e"]=learned
        NO_EVIDENCE["observation_after_course_us"]=now

        # Authored operations exercise word production through the same executor;
        # unconstrained subjective selection is checked separately below.
        offered_by_e=no_execute(f,"npc_e","item_offer",now+20*NO_CHECK_RULES.step_us;
            target="npc_a",give_food=f.want,want_food=f.give)
        @test offered_by_e["status"]=="offered"
        @test no_execute(f,"npc_a","item_decline",now+21*NO_CHECK_RULES.step_us;
            offer_id=offered_by_e["offer_id"])["status"]=="declined"
        offered_to_e=no_offer(f,now+22*NO_CHECK_RULES.step_us;target="npc_e")
        @test offered_to_e["status"]=="offered"
        @test no_execute(f,"npc_e","item_decline",now+23*NO_CHECK_RULES.step_us;
            offer_id=offered_to_e["offer_id"])["status"]=="declined"
        plan=LW.D("method"=>"camp_trade_wait","target"=>"npc_a","offer_id"=>"e-waits")
        @test LW.configured_negotiation_wait!(learner,f.states,f.w,plan,now+24*NO_CHECK_RULES.step_us;
            observation_context=no_context(f)).understood
        @test f.foods.personal["npc_e"]==before_stock
        @test no_audit(f)===nothing
        NO_EVIDENCE["authored_e_executor_operations"]=["item_offer","item_decline","camp_trade_wait"]

        memory=no_memory(learner)
        before_targets=no_bytes(memory["targets"])
        before_loops=Dict(word=>LW.loop_snapshot(node["loop"]) for (word,node) in memory["words"])
        before_links=Dict(word=>Dict(ref=>(link["support"],link["outcome_sum"],link["outcome_samples"])
            for (ref,link) in node["links"]) for (word,node) in memory["words"])
        before_observations=length(memory["observations"])
        review=LW.symbol_sleep_forget!(memory,7)
        @test review.applied && review.retained==4 && review.decayed==0 && isempty(review.forgotten)
        @test no_bytes(memory["targets"])==before_targets
        @test Dict(word=>LW.loop_snapshot(node["loop"]) for (word,node) in memory["words"])==before_loops
        @test Dict(word=>Dict(ref=>(link["support"],link["outcome_sum"],link["outcome_samples"])
            for (ref,link) in node["links"]) for (word,node) in memory["words"])==before_links
        @test length(memory["observations"])==before_observations
        for concept in NO_CONCEPTS
            ref=LW.configured_social_training_ref(learner,concept)
            @test LW.configured_symbol_mb_known_expression(learner,ref)==learned[concept]["text"]
        end
        after_review=no_bytes(memory)
        @test !LW.symbol_sleep_forget!(memory,7).applied
        @test no_bytes(memory)==after_review
        NO_EVIDENCE["sleep_after_actual_use"]=Dict("retained"=>review.retained,
            "decayed"=>review.decayed,"new_observations"=>length(memory["observations"])-before_observations,
            "target_H_and_predictive_outcomes_unchanged"=>true,"all_four_still_nameable"=>true)
    end

    @testset "first unknown utterance learns for the next operation only" begin
        f=no_fixture();now=NO_CHECK_RULES.now;before=no_assets(f)
        first_offer=no_offer(f,now;target="npc_e")
        @test first_offer["status"]=="unavailable"
        @test first_offer["reason"]=="language_unknown"
        @test isempty(f.items["offers"]) && no_assets(f)==before
        @test LW.configured_social_training_ref(f.states["npc_e"],"exchange")!==nothing
        after=no_bytes(f.states)
        @test no_offer(f,now;target="npc_e")==first_offer
        @test no_bytes(f.states)==after
        next_offer=no_offer(f,now+NO_CHECK_RULES.step_us;target="npc_e")
        @test next_offer["status"]=="offered"
        @test no_assets(f)==before
        @test no_audit(f)===nothing
        NO_EVIDENCE["first_unknown_then_next_operation"]=[first_offer["status"],next_offer["status"]]
    end

    @testset "observation requires hearing, sight, attention and life" begin
        conditions=("unseen","deaf","not_attending","out_of_range","night","blocked","dead","off")
        for condition in conditions
            f=no_fixture(;enabled=condition!="off");learner=f.states["npc_e"]
            condition=="unseen" && (f.yaw["npc_e"]=180.)
            condition=="deaf" && (f.w.hearing["npc_e"]=false)
            condition=="out_of_range" && (f.w.positions["npc_e"]=(100.,100.))
            condition=="dead" && (f.w.bodies["npc_e"]=LW.RDLBody.Body(10.,0.,0.,0.))
            obstacles=condition=="blocked" ? [LW.RDLMigrationProbe.Circle(-.125,-.375,.12)] : f.w.obstacles
            context=no_context(f;attending=actor->!(condition=="not_attending" && actor=="npc_e"),
                illumination=condition=="night" ? 0. : 1.,visual_obstacles=obstacles)
            before=no_bytes(no_memory(learner))
            offer=no_offer(f,NO_CHECK_RULES.now;context)
            @test offer["status"]=="offered"
            @test isempty(no_memory(learner)["words"]) && isempty(no_refs(learner))
            @test no_bytes(no_memory(learner))==before
            @test no_audit(f)===nothing
        end
        NO_EVIDENCE["nonlearning_conditions"]=collect(conditions)
    end

    @testset "only public paired observations ground a receiver-owned meaning" begin
        for condition in ("no_gesture","wrong_speaker","wrong_time","unknown_motion")
            f=no_fixture();event=(id="public-only",speaker="npc_a",text="もり",us=NO_CHECK_RULES.now)
            demo=condition=="no_gesture" ? nothing :
                (speaker=condition=="wrong_speaker" ? "npc_b" : event.speaker,
                 us=condition=="wrong_time" ? event.us+1 : event.us,
                 motion=condition=="unknown_motion" ? :unknown : :alternate)
            learner=f.states["npc_e"];before=no_bytes(no_memory(learner))
            receipt=LW.configured_negotiation_observe!(learner,f.maps["npc_e"],f.w,0.,event,demo;illumination=1.)
            @test !receipt.learned && no_bytes(no_memory(learner))==before
            @test isempty(no_refs(learner))
        end
        f=no_fixture();learner=f.states["npc_e"]
        event=(id="arbitrary-public-word",speaker="npc_a",text="もり",us=NO_CHECK_RULES.now)
        demo=(speaker=event.speaker,us=event.us,motion=:alternate)
        @test Set(keys(event))==Set((:id,:speaker,:text,:us))
        @test Set(keys(demo))==Set((:speaker,:us,:motion))
        @test LW.configured_negotiation_observe!(learner,f.maps["npc_e"],f.w,0.,event,demo;illumination=1.).learned
        spoken=LW.configured_social_training_emit!(learner,"exchange","learned-arbitrary",event.us+1)
        @test spoken.text=="もり"
        @test LW.configured_social_training_ref(learner,"camp")===nothing
        before=no_bytes((learner,f.maps["npc_e"]))
        @test !LW.configured_negotiation_observe!(learner,f.maps["npc_e"],f.w,0.,event,demo;illumination=1.).learned
        @test no_bytes((learner,f.maps["npc_e"]))==before
    end

    @testset "save, resume and cached execution do not repeat learning or transfers" begin
        f=no_fixture();now=NO_CHECK_RULES.now
        offer=no_offer(f,now);restored=no_roundtrip(f)
        for fixture in (f,restored)
            before=no_bytes((fixture.states,fixture.maps));assets=no_assets(fixture)
            @test no_offer(fixture,now)==offer
            @test no_bytes((fixture.states,fixture.maps))==before && no_assets(fixture)==assets
        end
        original=no_execute(f,"npc_b","item_accept",now+NO_CHECK_RULES.step_us;offer_id=offer["offer_id"])
        resumed=no_execute(restored,"npc_b","item_accept",now+NO_CHECK_RULES.step_us;offer_id=offer["offer_id"])
        @test original==resumed && original["status"]=="exchanged"
        @test no_assets(f)==no_assets(restored)
        for actor in LW.IDS
            original_memory=no_memory(f.states[actor]);resumed_memory=no_memory(restored.states[actor])
            @test LW.symbol_snapshot(original_memory)==LW.symbol_snapshot(resumed_memory)
            @test no_refs(f.states[actor])==no_refs(restored.states[actor])
            for concept in NO_CONCEPTS
                ref=LW.configured_social_training_ref(f.states[actor],concept)
                ref===nothing || @test original_memory["targets"][ref]==resumed_memory["targets"][ref]
            end
            @test f.states[actor]["negotiation_observation"]==restored.states[actor]["negotiation_observation"]
            @test LW.configured_negotiation_snapshot(f.states[actor])==LW.configured_negotiation_snapshot(restored.states[actor])
            @test rand(deepcopy(original_memory["rng"]),UInt64)==rand(deepcopy(resumed_memory["rng"]),UInt64)
        end
        for fixture in (f,restored)
            before=no_bytes((fixture.states,fixture.maps));assets=no_assets(fixture)
            @test no_execute(fixture,"npc_b","item_accept",now+NO_CHECK_RULES.step_us;offer_id=offer["offer_id"])==original
            @test no_bytes((fixture.states,fixture.maps))==before && no_assets(fixture)==assets
            @test no_audit(fixture)===nothing
        end
        NO_EVIDENCE["duplicate_and_restore"]="unchanged learning and assets; same next receipt"
    end

    @testset "missed observations cannot be recovered by later positions or cache eviction" begin
        f=no_fixture();learner=f.states["npc_e"];now=NO_CHECK_RULES.now
        event=(id="missed-public-event",speaker="npc_a",text="もり",us=now)
        demo=(speaker=event.speaker,us=event.us,motion=:alternate)
        @test !LW.configured_negotiation_observe!(learner,f.maps["npc_e"],f.w,180.,event,demo;illumination=1.).learned
        resumed=no_roundtrip(f)
        for fixture in (f,resumed)
            observer=fixture.states["npc_e"];before=no_bytes(no_memory(observer))
            @test !LW.configured_negotiation_observe!(observer,fixture.maps["npc_e"],fixture.w,0.,event,demo;illumination=1.).learned
            later_event=merge(event,(id="next-missed",us=now+1,))
            later_demo=merge(demo,(us=now+1,))
            @test !LW.configured_negotiation_observe!(observer,fixture.maps["npc_e"],fixture.w,180.,later_event,later_demo;illumination=1.).learned
            @test !LW.configured_negotiation_observe!(observer,fixture.maps["npc_e"],fixture.w,0.,event,demo;illumination=1.).learned
            @test no_bytes(no_memory(observer))==before
        end
        f=no_fixture();learner=f.states["npc_e"]
        context=no_context(f;attending=actor->actor!="npc_e")
        message(source,stamp;observing=context)=LW.configured_negotiation_message!(f.states["npc_a"],
            f.states["npc_b"],f.w,"exchange",source,stamp;observation_context=observing)
        @test message("missed-before-eviction",now).understood
        for index in 1:(LW.SOCIAL_VOCABULARY_TRAINING_RULES.records+1)
            message("evicting:$index",now+index)
        end
        @test !haskey(f.states["npc_a"]["negotiation_language"]["messages"],"missed-before-eviction:npc_b")
        @test isempty(no_memory(learner)["words"])
        before=no_bytes(no_memory(learner))
        message("missed-before-eviction",now+LW.SOCIAL_VOCABULARY_TRAINING_RULES.records+2;observing=no_context(f))
        @test no_bytes(no_memory(learner))==before && isempty(no_refs(learner))
        NO_EVIDENCE["missed_observation_replay"]="not recovered after view change, restore, stale event or sender cache eviction"
    end

    @testset "E's ordinary subjective planner chooses and communicates a response" begin
        outcomes=Any[]
        for seed in 1:4
            f=no_fixture(;seed);no_watch_negotiations!(f)
            now=NO_CHECK_RULES.now+20*NO_CHECK_RULES.step_us
            offered=no_execute(f,"npc_a","item_offer",now;target="npc_e",give_food=4 .* f.give,want_food=f.want)
            @test offered["status"]=="offered"
            before=no_assets(f)
            raw=LW.item_visible(f.items,f.w,f.home,"npc_e",f.yaw["npc_e"],now+1;foods=f.foods,illumination=1.)
            interpreted=LW.configured_negotiation_view(f.states["npc_e"],raw)
            plan=LW.item_social_plan!(f.states["npc_e"],interpreted,f.w.bodies["npc_e"],nothing,
                f.foods.personal["npc_e"],now+1;map=f.maps["npc_e"],allow_start=false)
            @test plan!==nothing && no_assets(f)==before
            if plan!==nothing
                @test plan["action"] in ("item_accept","item_decline","item_counter")
                receipt=no_execute(f,"npc_e",plan["action"],now+NO_CHECK_RULES.step_us;
                    offer_id=plan["offer_id"],target=get(plan,"target",nothing),
                    give_items=get(plan,"give_items",Int[]),want_items=get(plan,"want_items",Int[]),
                    give_food=get(plan,"give_food",zeros(Int,length(f.give))),
                    want_food=get(plan,"want_food",zeros(Int,length(f.want))))
                @test receipt["status"] in ("exchanged","declined","offered")
                receipt["status"]=="exchanged" || @test no_assets(f)==before
                @test LW.item_social_executed!(f.states["npc_e"],plan,receipt)
                @test no_audit(f)===nothing
                push!(outcomes,Dict("seed"=>seed,"action"=>plan["action"],"status"=>receipt["status"]))
            end
        end
        @test any(row->row["status"]=="exchanged",outcomes)
        NO_EVIDENCE["ordinary_planner_responses"]=outcomes
        println("E ordinary planner responses: ",JSON3.write(outcomes))
    end
end

if !isempty(ARGS)
    evidence_path=abspath(first(ARGS));mkpath(dirname(evidence_path))
    test_counts=Test.get_test_counts(NO_TEST_RESULT)
    NO_EVIDENCE["tests"]=Dict("passed"=>test_counts.passes+test_counts.cumulative_passes,
        "failed"=>test_counts.fails+test_counts.cumulative_fails,
        "errors"=>test_counts.errors+test_counts.cumulative_errors,"duration"=>test_counts.duration)
    NO_EVIDENCE["scope"]="local five-person fixture using current production functions; no long run or old source changed"
    NO_EVIDENCE["completed"]=true
    open(evidence_path,"w") do stream;JSON3.write(stream,NO_EVIDENCE);end
    println("Observation evidence: ",evidence_path)
end
end # module NegotiationObservationChecks
