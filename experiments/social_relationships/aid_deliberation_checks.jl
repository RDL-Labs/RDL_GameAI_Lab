using Test, Random, Serialization, JSON3
include("../../src/lw/LW.jl")

const AID_REVIEW_OWNER=first(LW.IDS)
const AID_REVIEW_PEER=LW.IDS[2]
const AID_REVIEW_DAY_US=17_280_000_000

function aid_review_fixture(;enabled=true,known=true,nutrition=1.5,required=1.,stock_count=1,seed=5)
    relation=LW.social_relations_state(AID_REVIEW_OWNER;relational=true)
    relation["aid_deliberation_enabled"]=enabled
    relation["visual_aid"]=LW.visual_aid_state(AID_REVIEW_OWNER;seed)
    map=LW.mb_map_state(AID_REVIEW_OWNER)
    if known
        LW.food_remember_taste!(map,1,2,.2,0)
        # Controlled owner's memory, not modification of the world's food table.
        map["food_taste_experiences"][LW.food_taste_key(1,2)]["composition"]=(nutrition,0.,0.)
    end
    security=LW.food_security_state()
    merge!(security,LW.D("required"=>required,"supplied"=>Float64(stock_count),"H"=>0.,
        "body_shortfall"=>0.,"estimate"=>LW.D("horizon_seconds"=>AID_REVIEW_DAY_US/1e6),
        "expiry"=>LW.D("capacity"=>1.,"risk"=>zeros(8))))
    security["stock_outlook"]=LW.D("needs"=>[required,0.,0.,0.],"units"=>ones(8),
        "survival"=>ones(8,4),"effort"=>zeros(8))
    relation["food_security"]=security;map["food_security"]=security
    view=LW.D("actor"=>AID_REVIEW_OWNER,"capture_us"=>0,"peers"=>Any[
        LW.D("ref"=>AID_REVIEW_PEER,"contact"=>true,
            "expression"=>(calm=0.,distress=1.,fear=0.))])
    relation["social_view"]=view
    stock=zeros(Int,8);stock[1]=stock_count
    (;relation,map,view,stock,body=LW.Body(10.,0.,95.,0.))
end

aid_review_bytes(value)=let io=IOBuffer();serialize(io,value);take!(io);end
aid_review_roundtrip(value)=deserialize(IOBuffer(aid_review_bytes(value)))
function aid_review_rows(;give_score=.4,coarse=0.,feasible=true)
    Any[LW.D("method"=>"hold","action"=>"continue","priority"=>0.,"question"=>"food_delivered"),
        LW.D("method"=>"give","action"=>"give","priority"=>give_score,"question"=>"food_delivered",
            "food_kind"=>1,"target"=>AID_REVIEW_PEER,"feasible"=>feasible,
            "aid_coarse_security"=>coarse,"context"=>LW.D("distress"=>1.))]
end
function aid_review_call(f,rows,tentative;loop=LW.BasicLoop("aid-review"),source="review:0",channel="fixture",stock=f.stock,kinds=Int[],at_home=true,draw=nothing)
    LW.configured_aid_deliberation!(f.relation,loop,rows,tentative,source,0;
        map=f.map,body=f.body,gut=nothing,stock,kinds,at_home,channel,day_us=AID_REVIEW_DAY_US,draw)
end
function aid_review_stable_record(record)
    out=deepcopy(record);pop!(out,"seconds",nothing);out
end
function aid_review_observation()
    LW.D("self_id"=>AID_REVIEW_OWNER,"inventory"=>1,
        "body"=>LW.D("body_demand"=>0.,"energy"=>95.),
        "messages"=>[LW.D("id"=>"request:0","sender"=>AID_REVIEW_PEER,"kind"=>"request")],
        "others"=>[LW.D("ref"=>AID_REVIEW_PEER,"holding_food"=>false)])
end
function aid_review_response(f;seed="review-response",available=true,pressure=nothing)
    pressure===nothing && (pressure=LW.social_aid_pressure(LW.social_aid_state(AID_REVIEW_OWNER)))
    LW.experienced_response(aid_review_observation(),LW.D(),pressure,AID_REVIEW_OWNER,seed;
        relation=f.relation,now=0,available_food=available,map=f.map,body=f.body,gut=nothing,
        stock=f.stock,kinds=Int[],at_home=true,food_kind=available ? 1 : 0,day_us=AID_REVIEW_DAY_US)
end

@testset "aid review replaces security without changing action H or registering a trial" begin
    f=aid_review_fixture();rows=aid_review_rows()
    loop=LW.BasicLoop("aid-review";probabilistic=true,seed=38)
    loop.H=9.;loop.methods["give"]=LW.MethodNode(.2,2.,4)
    before=aid_review_bytes(loop);stock_before=copy(f.stock);memory_before=aid_review_bytes(f.map)
    selected=aid_review_call(f,rows,rows[2];loop,draw=()->0.)
    @test selected["method"]=="hold"
    record=selected["aid_deliberation_trace"]
    @test record["reviewed"] && record["changed"]
    @test record["evaluation_changed"] && record["resampled"]
    @test record["probabilities"]≈LW.method_distribution(loop,
        LW.aid_deliberation_refine(f.relation,rows;map=f.map,body=f.body,gut=nothing,
            stock=f.stock,kinds=Int[],at_home=true).candidates)
    @test record["probability_scope"]=="conditional_on_refined_evaluation"
    @test record["observation"]=="owner_taste_recalled"
    @test record["cost"]>0 && f.relation["aid_deliberation"]["cost_total"]==record["cost"]
    @test only(record["evidence"])["recalled_units"]==1.5
    @test aid_review_bytes(loop)==before
    @test aid_review_bytes(f.map)==memory_before && f.stock==stock_before
    refinement=LW.aid_deliberation_refine(f.relation,rows;map=f.map,body=f.body,gut=nothing,
        stock=f.stock,kinds=Int[],at_home=true)
    given=only(filter(c->c["action"]=="give",refinement.candidates))
    @test given["priority"]≈rows[2]["priority"]+given["aid_security_revision"]["refined"]-given["aid_security_revision"]["coarse"]
    # Existing coarse penalty is replaced, not kept beside the refined penalty.
    coarse_rows=aid_review_rows(give_score=-.6,coarse=-1.)
    corrected=LW.aid_deliberation_refine(f.relation,coarse_rows;map=f.map,body=f.body,gut=nothing,
        stock=f.stock,kinds=Int[],at_home=true)
    @test corrected.candidates[2]["priority"]≈given["priority"]
    scalar=aid_review_fixture();scalar.relation["food_security"]["stock_outlook"]=nothing
    scalar_refined=LW.aid_deliberation_refine(scalar.relation,rows;map=scalar.map,body=scalar.body,gut=nothing,
        stock=scalar.stock,kinds=Int[],at_home=true)
    valuation=LW.trade_valuation_context(scalar.body,nothing,scalar.relation["food_security"],LW.D(),nothing)
    valuation["food_units"][1]=1.5
    scalar_expected=LW.trade_compound_gradient(scalar.stock,zeros(Int,8),0.,valuation)["security"]
    @test scalar_refined.candidates[2]["aid_security_revision"]["refined"]≈scalar_expected
    @test scalar.relation["food_security"]["stock_outlook"]===nothing
end

@testset "unobserved nutrition does not become zero, no wasted re-draw" begin
    rows=aid_review_rows(give_score=-.4)
    unknown=aid_review_fixture(known=false)
    selected=aid_review_call(unknown,rows,rows[2])
    @test selected["method"]=="give" # preserve the actual tentative sample
    @test selected["aid_deliberation_trace"]["observation"]=="no_new_material"
    @test unknown.relation["aid_deliberation"]["unobserved"]==1
    @test unknown.relation["aid_deliberation"]["changed"]==0
    @test !selected["aid_deliberation_trace"]["resampled"]
    @test isempty(get(unknown.map,"food_taste_experiences",LW.D()))
    identical=aid_review_fixture(nutrition=1.)
    same=aid_review_call(identical,rows,rows[2])
    @test same["method"]=="give" && !same["aid_deliberation_trace"]["changed"]
    # Different recalled units can still yield exactly the same marginal loss.
    # They must not become an excuse to replace a nonmaximal tentative sample.
    unchanged_rows=aid_review_rows(give_score=-.6,coarse=-1.)
    unchanged=aid_review_call(aid_review_fixture(),unchanged_rows,unchanged_rows[2])
    @test unchanged["method"]=="give"
    @test !unchanged["aid_deliberation_trace"]["changed"]
    @test !unchanged["aid_deliberation_trace"]["evaluation_changed"]
    @test !unchanged["aid_deliberation_trace"]["resampled"]
    disabled=aid_review_fixture(enabled=false)
    @test aid_review_call(disabled,rows,rows[2])===rows[2]
    @test !haskey(disabled.relation,"aid_deliberation")
    no_estimate=aid_review_fixture();no_estimate.relation["food_security"]["estimate"]=nothing
    held=aid_review_call(no_estimate,rows,rows[2])
    @test held["method"]=="give" && !held["aid_deliberation_trace"]["reviewed"]
    @test held["aid_deliberation_trace"]["cost"]==0.
end

@testset "owned visibility, hidden partner state and unavailable delivery" begin
    rows=aid_review_rows()
    first_fixture=aid_review_fixture();second_fixture=aid_review_fixture()
    second_fixture.relation["hidden_peer_stock"]=fill(999,8)
    second_fixture.relation["hidden_peer_body"]=LW.D("sugar"=>0.,"fat"=>0.)
    first=aid_review_call(first_fixture,rows,rows[2])
    second=aid_review_call(second_fixture,rows,rows[2])
    @test first["method"]==second["method"]
    @test aid_review_stable_record(first["aid_deliberation_trace"])==aid_review_stable_record(second["aid_deliberation_trace"])
    # An out-of-reach personal store is not silently counted as held food.
    away_empty=aid_review_call(aid_review_fixture(),rows,rows[2];stock=zeros(Int,8),kinds=[1],at_home=false)
    away_hidden=aid_review_call(aid_review_fixture(),rows,rows[2];stock=fill(999,8),kinds=[1],at_home=false)
    @test aid_review_stable_record(away_empty["aid_deliberation_trace"])==aid_review_stable_record(away_hidden["aid_deliberation_trace"])
    unavailable=aid_review_rows(give_score=100.,feasible=false)
    held=aid_review_call(aid_review_fixture(),unavailable,unavailable[1])
    @test held["method"]=="hold"
    wrong=aid_review_fixture();wrong.map["actor"]=AID_REVIEW_PEER
    @test_throws ErrorException aid_review_call(wrong,rows,rows[2])
end

@testset "same-source receipt, serialization, bounded audit and aggregate totals" begin
    f=aid_review_fixture();rows=aid_review_rows();draws=Ref(0)
    draw=()->(draws[]+=1;0.)
    first=aid_review_call(f,rows,rows[2];draw)
    state=f.relation["aid_deliberation"];before=aid_review_bytes(state)
    @test aid_review_call(f,rows,rows[2];draw)==first
    @test draws[]==1
    @test aid_review_bytes(state)==before
    restored=merge(f,(relation=aid_review_roundtrip(f.relation),))
    @test aid_review_call(restored,rows,rows[2];draw)==first
    @test draws[]==1
    @test aid_review_bytes(restored.relation["aid_deliberation"])==before
    for index in 1:40
        aid_review_call(f,rows,rows[2];source="review:$index",draw)
    end
    @test state["decisions"]==41 && state["reviewed"]==41
    @test state["changed"]==41 && state["held"]==41
    @test state["resampled"]==state["evaluation_changed"]==draws[]==41
    @test state["cost_total"]≈41first["aid_deliberation_trace"]["cost"]
    @test state["seconds_total"]>=sum(r["seconds"] for r in state["records"])
    @test length(state["records"])==LW.AID_DELIBERATION_RULES.history_limit
    @test length(state["receipts"])==1
end

@testset "requested aid uses one tentative hash and cannot give unavailable food" begin
    baseline=aid_review_fixture(enabled=false);unknown=aid_review_fixture(known=false)
    # Equal rough inputs yield the same initial probability/draw; unknown detail
    # leaves even a stochastic nonmaximal sample intact.
    for seed in ("review-response-1","review-response-2","review-response-3")
        before=aid_review_response(deepcopy(baseline);seed)
        after=aid_review_response(deepcopy(unknown);seed)
        @test before[1]==after[1]
        @test before[2]["draw"]==after[2]["draw"]
        @test before[2]["give_probability"]==after[2]["give_probability"]
    end
    pressure=LW.social_aid_pressure(LW.social_aid_state(AID_REVIEW_OWNER;seed=99))
    pressure.loop.H=32.;snapshot=aid_review_bytes(pressure.loop)
    unavailable=aid_review_response(aid_review_fixture();available=false,pressure)
    @test unavailable[1][1]=="refuse" && unavailable[2]["give_probability"]==0.
    @test aid_review_bytes(pressure.loop)==snapshot
    known=aid_review_response(aid_review_fixture();pressure)
    @test haskey(known[2],"deliberation")
    @test known[2]["give_probability_scope"]=="initial_tentative_draw"
    @test aid_review_bytes(pressure.loop)==snapshot
    draws=Float64[]
    for index in 1:12
        seed="response-refined:$index"
        first=aid_review_response(aid_review_fixture();seed)
        repeated=aid_review_response(aid_review_fixture();seed)
        record=first[2]["deliberation"]
        @test record["resampled"]
        @test record["draw"]==LW.response_choice_draw("aid_response:reconsider\0"*seed)
        @test record["draw"]!=first[2]["draw"]
        @test first[1]==repeated[1]
        @test record["draw"]==repeated[2]["deliberation"]["draw"]
        expected=record["draw"]<record["probabilities"][1] ? "refuse" : "give"
        @test first[1][1]==expected
        push!(draws,record["draw"])
    end
    @test length(unique(draws))==12 # no reset-to-identical per-owner draw
end

@testset "visual aid commits only the final method and draws again only on changed evaluation" begin
    changed_count=0
    for seed in 1:16
        baseline=aid_review_fixture(enabled=false,required=2.;seed)
        reviewed=aid_review_fixture(required=2.;seed)
        baseline_loop=baseline.relation["visual_aid"]["loop"]
        reviewed_loop=reviewed.relation["visual_aid"]["loop"]
        old=LW.visual_aid_plan!(baseline.relation,baseline.view,baseline.body,nothing,baseline.stock,Int[],0;
            at_home=true,map=baseline.map)
        plan=LW.visual_aid_plan!(reviewed.relation,reviewed.view,reviewed.body,nothing,reviewed.stock,Int[],0;
            at_home=true,map=reviewed.map)
        state=reviewed.relation["aid_deliberation"];record=only(state["records"])
        @test state["decisions"]==1
        expected_rng=copy(baseline_loop.rng)
        record["resampled"] && rand(expected_rng)
        @test rand(expected_rng,UInt64)==rand(copy(reviewed_loop.rng),UInt64)
        @test record["resampled"]==record["evaluation_changed"]
        @test reviewed_loop.H==0. && all(n.H==0. for n in values(reviewed_loop.methods))
        @test reviewed_loop.sequence==1
        @test reviewed_loop.last_method==record["final"]
        @test plan===nothing ? reviewed_loop.trial===nothing : reviewed_loop.trial.method==plan["method"]==record["final"]
        @test plan===nothing || plan["food_kind"]==1
        @test reviewed.stock==baseline.stock # selection never transfers ownership
        changed_count+=Int(record["changed"])
    end
    @test changed_count>0
end

@testset "short ordinary LW scene wires the opt-in flag and JSON snapshot" begin
    # Shortened clock belongs to this smoke test only, not the ten-day run.
    clock=merge(LW.native_clock(),(day_us=10_000_000,phase_boundaries_us=fill(10_000_000,4),
        quiet_night_us=10_000_000))
    scene=merge(LW.native_scene(19),(typed_food=true,social_relationships=true,aid_deliberation=true))
    result=LW.lw_day(scene,clock;basic_loop=true,landmark_routes=true,mb_simulation=true)
    @test result["ended_us"]==10_000_000
    @test Set(keys(result["social_relationships"]))==Set(LW.IDS)
    @test all(relation["aid_deliberation_enabled"] for relation in values(result["social_relationships"]))
    json=JSON3.read(JSON3.write(result["social_relationships"]))
    @test all(json[actor]["aid_deliberation_enabled"] for actor in LW.IDS)
end
