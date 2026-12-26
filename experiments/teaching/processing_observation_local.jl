using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")
for (name,path) in ((:processing_observe!,"learning/processing_observation.jl"),
                    (:observed_processing_candidates,"decision/observed_processing.jl"),
                    (:configured_processing_sample!,"configured_paths/processing_demonstration.jl"))
    isdefined(LW,name) || Base.include(LW,joinpath(@__DIR__,"../../src/lw",path))
end

# 暫定固定の局所授業。教官/学習者/教材と配置、注視、目標の指示はfixture。
# 材料→完成品の関係と時間は与えない。通常LW/既存の全レシピ初期知識は呼ばない。
const TEACHING_LOCAL_RULES=(day_seconds=17_280.,goal_benefit=1.,seeds=32,max_work_ticks=600)
function teaching_fixture(kind)
    world=LW.world(true);teacher,learner=LW.IDS[1:2]
    for actor in LW.IDS
        world.inventory[actor]=0;world.positions[actor]=(20.,20.)
    end
    world.positions[teacher]=(0.,0.);world.positions[learner]=(0.,.75)
    stores=Dict(actor=>0 for actor in LW.IDS)
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),world,Any[],Int[],0,stores)
    cargo=Dict(actor=>Any[] for actor in LW.IDS);ledger=Any[]
    guts=Dict(actor=>LW.RDLBody.Digestion(;macronutrients=true,reserve=100.,day_seconds=TEACHING_LOCAL_RULES.day_seconds) for actor in LW.IDS)
    for actor in LW.IDS
        world.bodies[actor]=LW.RDLBody.HumanBody(guts[actor].macro_body.body,guts[actor].macro_body.hours_per_second)
    end
    facilities=LW.food_facilities((food_facilities=[(id=1,x=.25,z=0.,height=1.,radius=.2,
        work_radius=2.,color="brown",processing_kinds=[3,5])],))
    map=LW.mb_map_state(learner)
    LW.configured_processing_sample!(foods,world,cargo,ledger,teacher,kind,0;lesson="demonstration")
    LW.configured_processing_sample!(foods,world,cargo,ledger,learner,kind,0;lesson="practice")
    (;world,foods,cargo,ledger,stores,guts,facilities,map,teacher,learner,kind)
end
function teaching_view(f,now,status;yaw=180.)
    activities=Dict(f.teacher=>(nothing,nothing,"process_food",nothing,status))
    LW.configured_processing_demonstration_view(f.world,f.foods,f.learner,f.teacher,yaw,now,f.facilities;
        activities,visual_obstacles=[],illumination=1.)
end
function teaching_tick!(f,actor,kind,now)
    before=LW.body_energy(f.world.bodies[actor])
    receipt=LW.configured_processing_work_tick!(f.foods,f.world,actor,kind,f.facilities,now)
    f.world.bodies[actor]=LW.digest!(f.guts[actor],f.world.bodies[actor],1.;action="process_food")
    (status=receipt.status,energy=max(0.,before-LW.body_energy(f.world.bodies[actor])))
end
function teaching_demonstration!(f;hidden=false,lose_at=nothing)
    initial=teaching_view(f,0,"not_processing";yaw=hidden ? 0. : 180.)
    LW.processing_observe!(f.map,initial,0)
    final_packet=nothing;elapsed=0
    for second in 1:TEACHING_LOCAL_RULES.max_work_ticks
        now=second*1_000_000
        receipt=teaching_tick!(f,f.teacher,f.kind,now)
        packet=teaching_view(f,now,receipt.status;yaw=hidden ? 0. : 180.)
        second==lose_at && (packet=nothing)
        LW.processing_observe!(f.map,packet,now)
        if receipt.status=="processed"
            final_packet=packet;elapsed=second;break
        end
        receipt.status=="processing" || error("teacher work interrupted: $(receipt.status)")
    end
    @test elapsed>0
    (;final_packet,elapsed)
end
teaching_owned(f)=[(kind=Int(k),appearance=LW.RDLBody.FOOD_APPEARANCE[k]) for k in f.foods.inventory[f.learner]]
function teaching_practice!(f,place,goal,seed;delay=0,hide_result=false,wrong_result=false)
    loop=LW.BasicLoop("teaching:make-observed-product";probabilistic=true,seed)
    candidates=LW.observed_processing_candidates(f.map,teaching_owned(f),place,goal;benefit=TEACHING_LOCAL_RULES.goal_benefit)
    probabilities=LW.method_distribution(loop,candidates)
    source="practice:$seed"
    plan=LW.choose_method!(loop,candidates,source)
    if plan["action"]=="rest"
        LW.resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        return (;plan,probabilities,candidates,status="deferred",loop)
    end
    trial=LW.observed_processing_begin!(f.map,loop,plan,source,200_000_000)
    receipt=nothing;now=200_000_000
    for second in 1:TEACHING_LOCAL_RULES.max_work_ticks
        now=(200+second)*1_000_000
        if second<=delay
            # Injected interruption/time-cost probe, not a normal demonstration.
            LW.action_trial_step!(trial,1.,0.;now)
            continue
        end
        receipt=teaching_tick!(f,f.learner,plan["food_kind"],now)
        LW.action_trial_step!(trial,1.,receipt.energy;now)
        receipt.status=="processed" && break
        receipt.status=="processing" || error("learner work interrupted: $(receipt.status)")
    end
    @test receipt!==nothing && receipt.status=="processed"
    own_output=hide_result ? nothing : wrong_result ? "unexpected_product" : LW.RDLBody.FOOD_APPEARANCE[only(f.foods.inventory[f.learner])]
    @test LW.observed_processing_finish!(f.map,loop,receipt.status,own_output,now)
    @test !LW.observed_processing_finish!(f.map,loop,receipt.status,own_output,now)
    @test loop.H==0 && all(node.reward==0 for node in values(loop.methods))
    @test !haskey(f.map,"food_taste_experiences")
    @test LW.food_audit!(f.foods,f.world,Int[],0,f.stores)===nothing
    @test LW.food_age_audit!(f.foods)===nothing
    (;plan,probabilities,candidates,status=last(f.map["processing_mb"]["records"])["status"],loop)
end

const TEACHING_RESULTS=LW.D()
@testset "actual demonstrated processing creates a provisional MB" begin
    for kind in (3,5)
        f=teaching_fixture(kind)
        @test isempty(LW.processing_observation_state!(f.map)["relations"])
        # The task target is instructed in this fixture, not obtained from a
        # language parser. Merely knowing its appearance grants no recipe.
        goal=LW.RDLBody.FOOD_APPEARANCE[kind==3 ? 4 : 7]
        before=LW.observed_processing_candidates(f.map,teaching_owned(f),"visible_facility:brown",goal)
        @test length(before)==1 && only(before)["action"]=="rest"
        demo=teaching_demonstration!(f)
        @test demo.elapsed==120
        @test demo.final_packet!==nothing
        key,relation=only(collect(f.map["processing_mb"]["relations"]))
        @test relation["demonstrations"]==1 && relation["self_successes"]==0 && relation["self_failures"]==0
        @test relation["teachers"]==LW.D(f.teacher=>1)
        @test relation["input"]==LW.RDLBody.FOOD_APPEARANCE[kind] && relation["output"]==goal
        @test LW.processing_relation_forecast(relation).seconds==120
        @test LW.processing_relation_forecast(relation).probability==.5
        @test !haskey(f.map,"food_taste_experiences")
        @test !haskey(f.foods.game.skills,f.learner)
        @test isempty(f.map["edges"]) && f.map["parent_mb"]==LW.mb_parent_state()
        copies=IOBuffer();serialize(copies,f);seekstart(copies);restored=deserialize(copies)
        @test restored.map==f.map
        @test LW.observed_processing_candidates(restored.map,teaching_owned(restored),demo.final_packet["place"],goal)==
              LW.observed_processing_candidates(f.map,teaching_owned(f),demo.final_packet["place"],goal)
        @test length(LW.observed_processing_candidates(f.map,teaching_owned(f),nothing,goal))==1
        @test length(LW.observed_processing_candidates(f.map,teaching_owned(f),"different-place",goal))==1
        @test length(LW.observed_processing_candidates(f.map,NamedTuple[],demo.final_packet["place"],goal))==1
        trials=Any[];representative=nothing
        for seed in 1:TEACHING_LOCAL_RULES.seeds
            trial_fixture=deepcopy(restored)
            attempt=teaching_practice!(trial_fixture,demo.final_packet["place"],goal,seed)
            push!(trials,LW.D("seed"=>seed,"choice"=>attempt.plan["action"],"status"=>attempt.status))
            if representative===nothing && attempt.status=="achieved"
                own_relation=trial_fixture.map["processing_mb"]["relations"][key]
                @test own_relation["demonstrations"]==1 && own_relation["self_successes"]==1
                @test LW.processing_relation_forecast(own_relation).probability≈2/3
                @test own_relation["outcome_balance"]["H"]==0
                @test trial_fixture.foods.processed[kind]==2
                @test haskey(trial_fixture.foods.game.skills,f.learner)
                after=LW.observed_processing_candidates(trial_fixture.map,teaching_owned(restored),demo.final_packet["place"],goal)
                @test after[2]["priority"]>attempt.candidates[2]["priority"]
                representative=LW.D("seed"=>seed,"before_candidates"=>before,"after_observation_candidates"=>attempt.candidates,
                    "probabilities"=>attempt.probabilities,"after_own_success_candidate"=>after[2],
                    "memory"=>deepcopy(trial_fixture.map["processing_mb"]),"supplied"=>trial_fixture.ledger,
                    "processed"=>trial_fixture.foods.processed,"learner_skill"=>trial_fixture.foods.game.skills[f.learner])
            end
        end
        @test any(r->r["status"]=="achieved",trials)
        @test any(r->r["status"]=="deferred",trials)
        TEACHING_RESULTS[string(kind)]=LW.D("trials"=>trials,"representative"=>representative,
            "demo_seconds"=>demo.elapsed,"goal"=>goal,"trained"=>count(r->r["status"]=="achieved",trials))
        # A wrong/missing outcome or unexpectedly slow execution is not erased
        # by the world's successful work status. Diagnostic perturbations only.
        seed=representative["seed"]
        for mode in (:wrong,:unseen,:slow)
            probe=deepcopy(restored)
            attempt=teaching_practice!(probe,demo.final_packet["place"],goal,seed;
                wrong_result=mode==:wrong,hide_result=mode==:unseen,delay=mode==:slow ? 240 : 0)
            r=probe.map["processing_mb"]["relations"][key]
            if mode==:wrong
                @test attempt.status=="failed" && r["self_successes"]==0 && r["self_failures"]==1
                @test r["outcome_balance"]["H"]≈.5
                failed_candidates=LW.observed_processing_candidates(probe.map,teaching_owned(restored),demo.final_packet["place"],goal)
                @test failed_candidates[2]["forecast_H"]≈.5
                @test LW.method_distribution(attempt.loop,failed_candidates)[2]<attempt.probabilities[2]
            elseif mode==:unseen
                @test attempt.status=="interrupted" && r["self_successes"]==0 && r["self_failures"]==0
                @test r["outcome_balance"]["H"]==0
            else
                @test attempt.status=="achieved" && last(probe.map["processing_mb"]["records"])["elapsed"]==360.
                # The frozen demonstration time includes a margin. Only the
                # excess above its upper end contributes to the trial's H.
                work_trial=last(probe.map["processing_mb"]["records"])["trial"]
                duration=LW.time_forecast(demo.elapsed)
                @test work_trial["time_forecast"]==duration
                @test 0. < work_trial["H"] ≈ (work_trial["elapsed"] - duration["upper_seconds"])/demo.elapsed
            end
        end
    end
end
@testset "observation cannot invent unobserved transformations" begin
    for (hidden,lose_at) in ((true,nothing),(false,60))
        f=teaching_fixture(3);teaching_demonstration!(f;hidden,lose_at)
        @test isempty(f.map["processing_mb"]["relations"])
    end
    f=teaching_fixture(3);packet=teaching_view(f,0,"not_processing")
    LW.processing_observe!(f.map,packet,0)
    untouched=deepcopy(f.map)
    invalid=merge(packet,LW.D("observer"=>f.teacher,"capture_us"=>1_000_000))
    @test_throws ErrorException LW.processing_observe!(f.map,invalid,1_000_000)
    @test f.map==untouched
    bad_source=merge(packet,LW.D("source"=>"invented-source"))
    @test_throws ErrorException LW.processing_observe!(f.map,bad_source,0)
    @test f.map==untouched
    @test_throws ErrorException LW.processing_observe!(f.map,packet,1_000_000)
    @test f.map==untouched
    LW.processing_observe!(f.map,packet,0)
    @test f.map==untouched
    # Same before/after images without any observed work cannot form a recipe.
    final=merge(packet,LW.D("capture_us"=>1_000_000,"source"=>"ob:1000000:$(f.learner)","appearance"=>"brown_meal"))
    LW.processing_observe!(f.map,final,1_000_000)
    @test isempty(f.map["processing_mb"]["relations"])
end
@testset "observation episode boundaries and replay" begin
    fixture=teaching_fixture(3);base=teaching_view(fixture,0,"not_processing")
    packet_at(t;kwargs...)=merge(base,LW.D("capture_us"=>t,"source"=>"ob:$t:$(fixture.learner)",
        (string(k)=>v for (k,v) in kwargs)...))
    for condition in (:continuous,:gap,:peer,:place,:material,:missing_onset)
        map=LW.mb_map_state(fixture.learner)
        condition==:missing_onset || LW.processing_observe!(map,packet_at(0),0)
        start=condition==:gap ? LW.PROCESSING_OBSERVATION_RULES.max_gap_us+1 : LW.PROCESSING_OBSERVATION_RULES.max_gap_us
        work=packet_at(start;activity="processing")
        condition==:peer && (work["peer"]="other_teacher")
        condition==:place && (work["place"]="other_place")
        condition==:material && (work["appearance"]="other_material")
        LW.processing_observe!(map,work,start)
        final=packet_at(start+1_000_000;appearance="brown_meal")
        LW.processing_observe!(map,final,start+1_000_000)
        @test length(map["processing_mb"]["relations"])==(condition==:continuous ? 1 : 0)
        if condition==:continuous
            before=deepcopy(map)
            LW.processing_observe!(map,final,start+1_000_000)
            @test map==before
            LW.processing_observe!(map,packet_at(start+2_000_000;appearance="brown_meal"),start+2_000_000)
            @test only(values(map["processing_mb"]["relations"]))["demonstrations"]==1
        end
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    output=isempty(ARGS) ? joinpath(tempdir(),"processing-observation-local.json") : ARGS[1]
    write(output,JSON3.write(LW.D("scope"=>"local demonstration and practice, not ordinary LW",
        "conditions"=>TEACHING_LOCAL_RULES,"results"=>TEACHING_RESULTS)))
    println(JSON3.write(LW.D("output"=>output,"tried"=>Dict(k=>v["trained"] for (k,v) in TEACHING_RESULTS))))
end
