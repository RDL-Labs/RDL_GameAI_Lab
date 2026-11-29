# Integration fixture: inject one already-selected visual-aid plan into a local
# checkpoint, then execute the ordinary LW tick. Planner competition is covered
# separately; these checks do not require a stochastic number of aid selections.
using Test, Serialization
include("../../src/lw/LW.jl")

const VAD_DONOR="npc_a"
const VAD_RECEIVER="npc_b"
const VAD_NOW=1_000_000
const VAD_KIND=LW.RDLBody.COOKED_FISH

function visual_aid_delivery_scene()
    merge(LW.native_scene(19),(name="visual-aid-selected-kind-delivery",
        hearing=false,positions=[[0.,0.],[0.,.5],[100.,100.]],home=[0.,0.],
        food=Any[],obstacles=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        initial_inventory=[0,0,0],initial_inventory_kinds=[Int[],Int[],Int[]],
        initial_personal_stock=[0,0,0],reserve=[100.,100.,100.],
        typed_food=true,food_batch_expiry=true,social_relationships=true,
        food_processing=false,food_desire=false,configured_routine_actions=false,
        task_focus=false,sleep_external_gate=false,assisted_feeding=false,
        gradient_logging=false,
        # Declared fixture: after the delivery/recheck, keep other actors still.
        configured_trade_living=true))
end

function visual_aid_delivery_seed!(saved,scene;available)
    state=saved.state;world=state[:w]
    held=available ? [LW.RDLBody.SPOILED_FOOD,VAD_KIND,LW.RDLBody.ACORN_MEAL] :
        [LW.RDLBody.SPOILED_FOOD,LW.RDLBody.ACORN_MEAL]
    seeded_scene=merge(scene,(initial_inventory=[length(held),0,0],
        initial_inventory_kinds=[held,Int[],Int[]]))
    empty!(world.receipts);empty!(world.answered)
    state[:pending]=Dict{String,Any}()
    world.consumed=0
    # The one-tick test day is a checkpoint convenience. Use the ordinary
    # 86400-second physiological day so this tick is one second of metabolism.
    state[:guts]=Dict(a=>LW.Digestion(;macronutrients=true,reserve=100.,day_seconds=86400.) for a in LW.IDS)
    for (index,actor) in enumerate(LW.IDS)
        world.positions[actor]=Tuple(scene.positions[index]);state[:yaw][actor]=0.
        world.inventory[actor]=actor==VAD_DONOR ? length(held) : 0
        state[:stores][actor]=0
        empty!(world.inbox[actor]);state[:states][actor]["pending"]=nothing
        state[:metabolism][actor]=0.
        gut=state[:guts][actor]
        # Visible distress is a fixture observation; no hunger or ingestion is
        # needed to test custody of the selected gift.
        world.bodies[actor]=LW.HumanBody(10.,0.,actor==VAD_RECEIVER ? .5 : 0.,
            gut.macro_body.body,gut.macro_body.hours_per_second,0.)
        state[:cargo][actor]=actor==VAD_DONOR ? Any["fixture:kind:$kind" for kind in held] : Any[]
        security=get!(LW.food_security_state,state[:relations][actor],"food_security")
        security["next_request_us"]=VAD_NOW+100_000_000
        state[:relations][actor]["visual_aid"]=LW.visual_aid_state(actor;seed=7)
        state[:relations][actor]["visual_aid"]["next_us"]=VAD_NOW+100_000_000
    end
    foods=LW.food_resources(seeded_scene,world,Any[],Int[],state[:shared],state[:stores])
    state[:foods]=foods;state[:initial]=length(held)
    foods.game.expiry_day=1
    for (index,kind) in enumerate(held)
        foods.game.age.inventory[VAD_DONOR][index]=kind==LW.RDLBody.SPOILED_FOOD ? typemax(Int) : kind==VAD_KIND ? 50 : 60
        kind==LW.RDLBody.SPOILED_FOOD && continue
        LW.food_quality_set!(foods,VAD_DONOR,index,kind==VAD_KIND ? 4 : 3)
        LW.food_fresh_inventory(foods,VAD_DONOR)[index]=kind==VAD_KIND ? 123 : 456
    end
    aid=state[:relations][VAD_DONOR]["visual_aid"]
    source="fixture:selected-visual-aid:$VAD_NOW"
    candidate=LW.D("method"=>"visual_give:$VAD_RECEIVER:kind:$VAD_KIND","action"=>"give",
        "target"=>VAD_RECEIVER,"food_kind"=>VAD_KIND,"priority"=>1.,
        "question"=>"food_delivered","expected"=>.5,"visual_aid"=>true,
        "visual_aid_source"=>source,"deadline_us"=>VAD_NOW+64_000_000,
        "expression"=>(calm=.5,distress=.5,fear=0.),
        "context"=>LW.D("need"=>0.,"distress"=>.5,"fear"=>0.))
    aid["pending"]=LW.choose_method!(aid["loop"],[candidate],source)
    aid["selected"]=1
    held
end

function visual_aid_delivery_trial(;available)
    mktempdir() do directory
        scene=visual_aid_delivery_scene()
        clock=merge(LW.native_clock(),(day_us=VAD_NOW,
            phase_boundaries_us=[0,VAD_NOW,VAD_NOW,VAD_NOW],quiet_night_us=VAD_NOW))
        seed_dir=joinpath(directory,"seed");result_dir=joinpath(directory,"result")
        LW.lw_day(scene,clock;days=1,basic_loop=true,checkpoint_dir=seed_dir)
        input_path=joinpath(seed_dir,"day-001.jls");saved=deserialize(input_path)
        held=visual_aid_delivery_seed!(saved,scene;available)
        serialize(input_path,saved)
        result=LW.lw_day(scene,clock;days=2,basic_loop=true,digestion_mode="ordinary",
            resume_from=input_path,checkpoint_dir=result_dir)
        final=deserialize(joinpath(result_dir,"day-002.jls")).state
        (;result,final,held)
    end
end

function visual_aid_delivery_conserved(trial)
    state=trial.final;world=state[:w];foods=state[:foods]
    @test all(length(state[:cargo][actor])==world.inventory[actor]==length(foods.inventory[actor]) for actor in LW.IDS)
    @test sum(values(world.inventory))==length(trial.held)
    @test world.consumed==0 && sum(foods.consumed)==0
    @test LW.food_remaining!(foods,state[:stock])==foods.initial
    @test LW.food_audit!(foods,world,state[:stock],state[:shared],state[:stores])===nothing
    for actor in LW.IDS
        gut=state[:guts][actor];physical=gut.macro_body.body
        @test world.bodies[actor] isa LW.HumanBody
        @test world.bodies[actor].nutrients===physical
        @test physical.ingested==0 && gut.eaten==0
        @test isapprox(gut.macro_body.initial_energy,
            LW.RDLBody.Macronutrients.nutrient_energy(physical)+physical.spent+
                physical.conversion_loss+physical.excreted;atol=1e-6)
        @test abs(trial.result["digestion"][actor]["energy_residual"])<1e-6
    end
end

@testset "normal LW gives the selected edible item after an inedible first item" begin
    trial=visual_aid_delivery_trial(;available=true)
    state=trial.final;world=state[:w];foods=state[:foods]
    @test Int.(foods.inventory[VAD_DONOR])==[LW.RDLBody.SPOILED_FOOD,LW.RDLBody.ACORN_MEAL]
    @test Int.(foods.inventory[VAD_RECEIVER])==[VAD_KIND]
    @test state[:cargo][VAD_DONOR]==["fixture:kind:6","fixture:kind:4"]
    @test state[:cargo][VAD_RECEIVER]==["fixture:kind:$VAD_KIND"]
    @test LW.food_quality(foods,VAD_RECEIVER,1)==4
    @test LW.food_inventory_deadline(foods,VAD_RECEIVER,1)==50
    @test LW.food_prepared_us(foods,VAD_RECEIVER,1)==123
    @test LW.food_quality(foods,VAD_DONOR,2)==3
    @test LW.food_inventory_deadline(foods,VAD_DONOR,2)==60
    @test LW.food_prepared_us(foods,VAD_DONOR,2)==456
    gifts=[row for row in world.inbox[VAD_RECEIVER] if row["kind"]=="given"]
    @test length(gifts)==1 && only(gifts)["food_kind"]==VAD_KIND
    aid=state[:relations][VAD_DONOR]["visual_aid"]
    @test aid["transferred"]==1 && aid["pending"]===nothing && aid["loop"].trial===nothing
    @test only(aid["records"])["status"]=="transferred"
    visual_aid_delivery_conserved(trial)
end

@testset "missing selected gift is abandoned without donating another edible item" begin
    trial=visual_aid_delivery_trial(;available=false)
    state=trial.final;world=state[:w];foods=state[:foods]
    @test Int.(foods.inventory[VAD_DONOR])==trial.held
    @test isempty(foods.inventory[VAD_RECEIVER]) && isempty(state[:cargo][VAD_RECEIVER])
    @test state[:cargo][VAD_DONOR]==["fixture:kind:6","fixture:kind:4"]
    @test all(row["kind"]!="given" for row in world.inbox[VAD_RECEIVER])
    @test !any(event->event["actor"]==VAD_DONOR && event["us"]==VAD_NOW &&
        event["action"]=="give" && event["status"]=="transferred",trial.result["events"])
    aid=state[:relations][VAD_DONOR]["visual_aid"]
    @test aid["transferred"]==0 && aid["abandoned"]==1 && aid["pending"]===nothing
    @test aid["loop"].trial===nothing
    visual_aid_delivery_conserved(trial)
end
