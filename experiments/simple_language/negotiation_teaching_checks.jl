using Test, Serialization, JSON3, Random

# Local authored contact/classroom only. These checks do not change the normal
# roster, saved run, checkpoint, planner goals, or production initial vocabulary.
module NegotiationTeachingChecks
using Test, Serialization, JSON3, Random
baremodule LW
using Base
function teaching_check_roster(expression)
    if expression isa Expr && expression.head==:const && length(expression.args)==1
        assignment=only(expression.args)
        if assignment isa Expr && assignment.head==:(=) && first(assignment.args)==:IDS
            return :(const IDS=("npc_a","npc_b","npc_c","npc_d","npc_e"))
        end
    end
    expression
end
include(path::AbstractString)=Base.include(teaching_check_roster,@__MODULE__,path)
include(joinpath(@__DIR__,"../../src/lw/simulation/integrated.jl"))
include(joinpath(@__DIR__,"../../src/lw/world/generation.jl"))
include(joinpath(@__DIR__,"../../src/lw/simulation/policies.jl"))
end
include("social_vocabulary_training_fixture.jl")

const NT_CHECK_RULES=(now=6*SVT_FIXTURE_RULES.day_us,step_us=1_000_000,stock=8,steps=12)
const NT_EVIDENCE=Dict{String,Any}()
nt_memory(state)=state["symbol_mb_language"]["memory"]
nt_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
nt_roundtrip(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
nt_known(state,concept)=begin
    ref=LW.configured_social_training_ref(state,concept)
    ref===nothing ? nothing : LW.configured_symbol_mb_known_expression(state,ref)
end
nt_assets(f)=(food=Dict(actor=>copy(stock) for (actor,stock) in f.foods.personal),
    inventory=copy(f.w.inventory),stores=copy(f.stores))

function nt_fixture(;seed=73,enabled=true,accept_word="いい",seed_exchange=true)
    terms=Tuple(merge(row,(text=row.concept=="accept" ? accept_word : row.text,))
        for row in LW.SOCIAL_VOCABULARY_TRAINING_TERMS)
    classroom=social_training_fixture(;seed,terms)
    social_training_run!(classroom)
    states=classroom.states;maps=classroom.maps;w=classroom.world
    for (index,actor) in enumerate(LW.IDS)
        if !haskey(states,actor)
            states[actor]=LW.incidental_item_state(actor,seed+index)
            maps[actor]=LW.mb_map_state(actor)
            LW.configured_alphabet_setup!(states[actor],true;symbol_mb=true,seed=seed+index)
            LW.configured_social_training_setup!(states[actor],true;days=5)
        end
        LW.configured_negotiation_observation_setup!(states[actor],true)
        LW.configured_negotiation_repair_setup!(states[actor],enabled)
        w.positions[actor]=(20.,20.);w.hearing[actor]=true
        w.inventory[actor]=0;w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
    end
    w.positions["npc_a"]=(0.,0.);w.positions["npc_e"]=(0.,-.75)
    empty!(w.obstacles)
    yaw=Dict(actor=>0. for actor in LW.IDS);yaw["npc_a"]=180.
    stocks=Dict(actor=>zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS)) for actor in LW.IDS)
    stocks["npc_a"][LW.RDLBody.FRUIT_FOOD]=NT_CHECK_RULES.stock
    stocks["npc_e"][LW.RDLBody.COOKED_FISH]=NT_CHECK_RULES.stock
    stores=Dict(actor=>sum(stock) for (actor,stock) in stocks)
    spec=(typed_food=true,configured_negotiation=true,portable_items=Any[],
        initial_personal_food_counts=Dict(Symbol(actor)=>stock for (actor,stock) in stocks))
    foods=LW.food_resources(spec,w,Any[],Int[],0,stores);items=LW.portable_items(spec,w)
    give=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS));want=copy(give)
    give[LW.RDLBody.FRUIT_FOOD]=1;want[LW.RDLBody.COOKED_FISH]=1
    fixture=(;states,maps,w,yaw,foods,items,stores,home=(0.,0.),give,want)
    if seed_exchange
        now=NT_CHECK_RULES.now-NT_CHECK_RULES.step_us
        packet=LW.configured_social_training_emit!(states["npc_a"],"exchange","fixture-exchange",now)
        demo=LW.configured_negotiation_demo(packet,"exchange")
        observed=LW.configured_negotiation_observe!(states["npc_e"],maps["npc_e"],w,yaw,packet,demo;illumination=1.)
        observed.learned || error("fixture exchange grounding failed")
    end
    fixture
end

nt_context(f;attending=actor->true,illumination=1.,visual_obstacles=f.w.obstacles,lighting=nothing)=
    (;states=f.states,maps=f.maps,yaw=f.yaw,attending,illumination,visual_obstacles,lighting)
nt_execute(f,actor,action,now;op="teaching:$actor:$action:$now",context=nt_context(f),kwargs...)=
    LW.configured_negotiation_execute!(f.items,f.foods,f.w,f.stores,f.home,f.states,
        actor,op,action,now;observation_context=context,kwargs...)
nt_offer(f,now;kwargs...)=nt_execute(f,"npc_a","item_offer",now;
    target="npc_e",give_food=f.give,want_food=f.want,kwargs...)

function nt_accept_pending(f;now=NT_CHECK_RULES.now)
    offered=nt_offer(f,now)
    offered["status"]=="offered" || error("fixture offer was not communicated")
    stamp=now+NT_CHECK_RULES.step_us
    receipt=nt_execute(f,"npc_e","item_accept",stamp;offer_id=offered["offer_id"])
    (;offered,stamp,receipt)
end

function nt_repair_steps!(f;start=NT_CHECK_RULES.now+2NT_CHECK_RULES.step_us,
        attending=actor->true,illumination=1.,visual_obstacles=f.w.obstacles,lighting=nothing,
        limit=NT_CHECK_RULES.steps)
    steps=Any[]
    for index in 0:limit-1
        now=start+index*NT_CHECK_RULES.step_us
        step=LW.configured_negotiation_repair_step!(f.states["npc_e"],f.states,f.maps,f.w,f.yaw,now;
            attending,illumination,visual_obstacles,lighting)
        push!(steps,(;now,status=step.status,plan=deepcopy(step.plan),learned=step.learned))
        if step.plan!==nothing
            plan=step.plan
            @test plan["action"]=="scan"
            @test plan["actor"] in LW.IDS
            f.yaw[plan["actor"]]=plan["yaw"]
        end
        step.learned && break
        step.status in ("deferred","no_known_word","blocked","idle") && break
    end
    steps
end

# Deterministic best-score selection is confined to contract fixtures. The real
# checkpoint replay retains the configured probabilistic teacher selection.
function nt_ranked_teacher!(f,actor="npc_a")
    f.states[actor]["negotiation_repair"]["loop"].probabilistic=false
    f
end

const NT_TEST_RESULT=@testset "negotiation unknown reaction and teaching contracts" begin
    @testset "public teaching grounds the teacher's own word; consent needs a fresh operation" begin
        f=nt_ranked_teacher!(nt_fixture(;accept_word="よい"))
        @test nt_known(f.states["npc_e"],"accept")===nothing
        before=nt_assets(f);failed=nt_accept_pending(f)
        @test failed.receipt["status"]=="unavailable"
        @test failed.receipt["reason"]=="language_unexpressed"
        @test nt_assets(f)==before
        cached=nt_bytes((f.states,f.maps))
        @test nt_execute(f,"npc_e","item_accept",failed.stamp;offer_id=failed.offered["offer_id"])==failed.receipt
        @test nt_bytes((f.states,f.maps))==cached
        steps=nt_repair_steps!(f)
        @test any(row->row.learned,steps)
        @test nt_known(f.states["npc_e"],"accept")=="よい"
        @test nt_assets(f)==before
        @test haskey(f.items["offers"],failed.offered["offer_id"])
        settled=nt_bytes((f.states,f.maps))
        cached_step=LW.configured_negotiation_repair_step!(f.states["npc_e"],f.states,f.maps,f.w,f.yaw,last(steps).now;
            attending=actor->true,illumination=1.)
        @test cached_step.learned
        @test nt_bytes((f.states,f.maps))==settled
        original=LW.configured_negotiation_message!(f.states["npc_e"],f.states["npc_a"],f.w,"accept",
            "negotiation:npc_e:teaching:npc_e:item_accept:$(failed.stamp)",failed.stamp;
            observation_context=nt_context(f))
        @test !original.understood && original.status=="unexpressed"
        next_time=last(steps).now+NT_CHECK_RULES.step_us
        accepted=nt_execute(f,"npc_e","item_accept",next_time;offer_id=failed.offered["offer_id"])
        @test accepted["status"]=="exchanged"
        @test nt_assets(f)!=before
        repeated=nt_bytes((f.states,f.maps));assets=nt_assets(f)
        @test nt_execute(f,"npc_e","item_accept",next_time;offer_id=failed.offered["offer_id"])==accepted
        @test nt_bytes((f.states,f.maps))==repeated && nt_assets(f)==assets
        @test LW.item_audit!(f.items,f.w)===nothing
        @test LW.food_audit!(f.foods,f.w,Int[],0,f.stores)===nothing
        NT_EVIDENCE["accept"]=Dict("failed"=>failed.receipt,"steps"=>steps,
            "learned_word"=>nt_known(f.states["npc_e"],"accept"),"fresh_retry"=>accepted)
    end

    @testset "heard unknown meaning requests a demonstration, not an oracle grant" begin
        f=nt_ranked_teacher!(nt_fixture(;seed_exchange=false))
        f.yaw["npc_e"]=180. # The initial voice is heard but its gesture is missed.
        before=nt_assets(f)
        receipt=nt_offer(f,NT_CHECK_RULES.now)
        @test receipt["status"]=="unavailable" && receipt["reason"]=="language_unknown"
        @test nt_known(f.states["npc_e"],"exchange")===nothing
        @test isempty(f.items["offers"]) && nt_assets(f)==before
        steps=nt_repair_steps!(f)
        @test any(row->row.learned,steps)
        @test nt_known(f.states["npc_e"],"exchange")=="かわり"
        @test isempty(f.items["offers"]) && nt_assets(f)==before
        # Reinterpreting an already failed operation is never retroactive consent.
        replayed=nt_offer(f,NT_CHECK_RULES.now)
        @test replayed==receipt && isempty(f.items["offers"])
        retry=nt_offer(f,last(steps).now+NT_CHECK_RULES.step_us)
        @test retry["status"]=="offered" && nt_assets(f)==before
        NT_EVIDENCE["unknown_meaning"]=Dict("initial"=>receipt,"steps"=>steps,"retry"=>retry)
    end

    @testset "disabled repair preserves failed communication and cannot teach" begin
        f=nt_fixture(;enabled=false);before=nt_assets(f);failed=nt_accept_pending(f)
        @test failed.receipt["reason"]=="language_unexpressed"
        state_before=nt_bytes((f.states,f.maps))
        steps=nt_repair_steps!(f)
        @test all(row->!row.learned,steps)
        @test nt_known(f.states["npc_e"],"accept")===nothing
        @test nt_assets(f)==before && nt_bytes((f.states,f.maps))==state_before
        NT_EVIDENCE["disabled"]=Dict("steps"=>steps,"unchanged"=>true)
    end

    @testset "ordinary sensory and attention barriers prevent teaching" begin
        for condition in ("learner_deaf","teacher_inattentive","learner_inattentive",
                "out_of_range","occluded","teacher_dead","learner_dead")
            f=nt_ranked_teacher!(nt_fixture());failed=nt_accept_pending(f);before=nt_assets(f)
            condition=="learner_deaf" && (f.w.hearing["npc_e"]=false)
            condition=="out_of_range" && (f.w.positions["npc_e"]=(100.,100.))
            condition=="teacher_dead" && (f.w.bodies["npc_a"]=LW.RDLBody.Body(10.,0.,0.,0.))
            condition=="learner_dead" && (f.w.bodies["npc_e"]=LW.RDLBody.Body(10.,0.,0.,0.))
            obstacles=condition=="occluded" ? [LW.RDLMigrationProbe.Circle(0.,-.375,.12)] : f.w.obstacles
            attending=actor->!((condition=="teacher_inattentive" && actor=="npc_a") ||
                (condition=="learner_inattentive" && actor=="npc_e"))
            steps=nt_repair_steps!(f;attending,visual_obstacles=obstacles)
            @test !any(row->row.learned,steps)
            @test nt_known(f.states["npc_e"],"accept")===nothing
            @test nt_assets(f)==before && haskey(f.items["offers"],failed.offered["offer_id"])
        end
    end

    @testset "an ignorant teacher cannot manufacture a word" begin
        f=nt_ranked_teacher!(nt_fixture(),"npc_d")
        f.w.positions["npc_d"]=(0.,0.);f.yaw["npc_d"]=180.
        response=LW.configured_negotiation_message!(f.states["npc_e"],f.states["npc_d"],f.w,
            "accept","ignorant-teacher",NT_CHECK_RULES.now;observation_context=nt_context(f))
        @test response.status=="unexpressed"
        steps=nt_repair_steps!(f)
        @test !any(row->row.learned,steps)
        @test nt_known(f.states["npc_e"],"accept")===nothing
        @test nt_known(f.states["npc_d"],"accept")===nothing
        NT_EVIDENCE["ignorant_teacher"]=steps
    end

    @testset "public pose determines the teaching concept; private intention is absent" begin
        f=nt_fixture();failed=nt_accept_pending(f)
        question=f.states["npc_e"]["negotiation_repair"]["pending"]["reaction"]
        @test !any(name->name in keys(question),(:intent,:concept,:ref))
        @test LW.configured_negotiation_teaching_concept(f.states["npc_a"],question)=="accept"
        @test LW.configured_negotiation_teaching_concept(f.states["npc_a"],merge(question,(motion=:shake,)))=="decline"
        @test LW.configured_negotiation_teaching_concept(f.states["npc_a"],merge(question,(motion=:unfamiliar,)))===nothing
        for motion in (:reach,:show,:point_place)
            # These authored classroom gestures are outside the four negotiation
            # meanings; the repair adapter must not emit a missing demo for them.
            @test LW.configured_negotiation_teaching_concept(f.states["npc_a"],merge(question,(;motion)))===nothing
        end
        # An echo without a matching teacher-owned previous message has no meaning evidence.
        fabricated_echo=merge(question,(form="meaning_question",motion=nothing,echo="いい",reference="not-a-real-message"))
        @test LW.configured_negotiation_teaching_concept(f.states["npc_a"],fabricated_echo)===nothing
    end

    @testset "holding is a real candidate and does not grant knowledge" begin
        f=nt_ranked_teacher!(nt_fixture());failed=nt_accept_pending(f);assets=nt_assets(f)
        teaching_loop=f.states["npc_a"]["negotiation_repair"]["loop"]
        teaching_loop.methods["teach"]=LW.MethodNode(32.,teaching_loop.threshold,0)
        steps=nt_repair_steps!(f)
        @test last(steps).status=="deferred" && !any(row->row.learned,steps)
        @test nt_known(f.states["npc_e"],"accept")===nothing
        @test nt_assets(f)==assets
        @test teaching_loop.methods["teach"].H==32.
        @test haskey(f.items["offers"],failed.offered["offer_id"])
        NT_EVIDENCE["hold"]=steps
    end

    @testset "saved pending repair resumes once without duplicate exposure" begin
        original=nt_ranked_teacher!(nt_fixture());failed=nt_accept_pending(original)
        resumed=nt_roundtrip(original)
        steps_original=nt_repair_steps!(original)
        steps_resumed=nt_repair_steps!(resumed)
        @test steps_original==steps_resumed
        @test any(row->row.learned,steps_original)
        @test nt_assets(original)==nt_assets(resumed)
        for actor in LW.IDS
            @test LW.symbol_snapshot(nt_memory(original.states[actor]))==LW.symbol_snapshot(nt_memory(resumed.states[actor]))
            @test rand(deepcopy(nt_memory(original.states[actor])["rng"]),UInt64)==rand(deepcopy(nt_memory(resumed.states[actor])["rng"]),UInt64)
            @test rand(deepcopy(original.states[actor]["negotiation_repair"]["loop"].rng),UInt64)==rand(deepcopy(resumed.states[actor]["negotiation_repair"]["loop"].rng),UInt64)
        end
        for fixture in (original,resumed)
            before=nt_bytes((fixture.states,fixture.maps));assets=nt_assets(fixture)
            @test nt_execute(fixture,"npc_e","item_accept",failed.stamp;offer_id=failed.offered["offer_id"])==failed.receipt
            @test nt_bytes((fixture.states,fixture.maps))==before && nt_assets(fixture)==assets
        end
        NT_EVIDENCE["save_restore"]="same teaching steps, vocabulary, assets and next RNG samples"
    end

    @testset "failed-response polling and evicted messages do not re-teach" begin
        f=nt_ranked_teacher!(nt_fixture());failed=nt_accept_pending(f)
        control=f.states["npc_e"]["negotiation_repair"]
        initial_question=nt_bytes(control)
        for offset in 1:5
            response=LW.configured_negotiation_message!(f.states["npc_e"],f.states["npc_a"],f.w,
                "accept","repeated-unexpressed:$offset",failed.stamp+offset*NT_CHECK_RULES.step_us;
                observation_context=nt_context(f))
            @test response.status=="unexpressed"
            @test nt_bytes(control)==initial_question
        end
        @test count(row->row["event"]=="question",control["records"])==1
        steps=nt_repair_steps!(f;start=failed.stamp+6NT_CHECK_RULES.step_us)
        @test any(row->row.learned,steps)
        for index in 1:LW.SOCIAL_VOCABULARY_TRAINING_RULES.records+1
            response=LW.configured_negotiation_message!(f.states["npc_e"],f.states["npc_a"],f.w,
                "exchange","cache-eviction:$index",last(steps).now+index*NT_CHECK_RULES.step_us;
                observation_context=nt_context(f))
            @test response.understood
        end
        original_source="negotiation:npc_e:teaching:npc_e:item_accept:$(failed.stamp)"
        @test !haskey(f.states["npc_e"]["negotiation_language"]["messages"],original_source*":npc_a")
        for fixture in (f,nt_roundtrip(f))
            before=nt_bytes((fixture.states,fixture.maps));assets=nt_assets(fixture)
            response=LW.configured_negotiation_message!(fixture.states["npc_e"],fixture.states["npc_a"],fixture.w,
                "accept",original_source,last(steps).now+(LW.SOCIAL_VOCABULARY_TRAINING_RULES.records+2)*NT_CHECK_RULES.step_us;
                observation_context=nt_context(fixture))
            @test response.status=="stale_message" && !response.understood
            @test nt_bytes((fixture.states,fixture.maps))==before && nt_assets(fixture)==assets
        end
        NT_EVIDENCE["polling_and_eviction"]="one held question across six failed ticks; evicted old attempt cannot re-teach after restore"
    end
end

if !isempty(ARGS)
    evidence_path=abspath(first(ARGS));mkpath(dirname(evidence_path))
    counts=Test.get_test_counts(NT_TEST_RESULT)
    NT_EVIDENCE["tests"]=Dict("passed"=>counts.passes+counts.cumulative_passes,
        "failed"=>counts.fails+counts.cumulative_fails,"errors"=>counts.errors+counts.cumulative_errors)
    NT_EVIDENCE["scope"]="authored five-person local contract fixtures; separate from actual checkpoint replay"
    NT_EVIDENCE["completed"]=true
    write(evidence_path,JSON3.write(NT_EVIDENCE))
end
end # module NegotiationTeachingChecks
