# Physical shared-tool contracts and the explicitly configured borrowing adapter.
# Actions below are test inputs, not evidence of autonomous tool learning.
module FishingRodChecks
using Test, Serialization, Random
include("../../src/lw/LW.jl")

const ROD_ID=91
const ROD_KIND=5 # Scene-local extension; do not alter the shared item-kind table.
const ACTOR_A=LW.IDS[1]
const ACTOR_B=LW.IDS[2]
const HOME=(0.,0.)
const SECOND_US=1_000_000

function fixture(;stock=20,seed=1)
    world=LW.world(true);empty!(world.obstacles)
    for actor in LW.IDS
        world.inventory[actor]=0;world.positions[actor]=(0.,0.)
        world.bodies[actor]=LW.RDLBody.Body(10.,0.,90.,0.)
    end
    food=[(x=0.,z=1.,stock=stock,food_kind=5,appearance="fishing_water",
        acquisition="fishing",renewable=false)]
    stores=Dict(actor=>0 for actor in LW.IDS);stock_counts=[stock]
    spec=(typed_food=true,home=HOME,fishing_rod_item_id=ROD_ID,
        portable_items=[(id=ROD_ID,kind=ROD_KIND,x=0.,z=.5)],
        item_kinds=[(id=ROD_KIND,label="fishing_rod",color="brown",size=.8,mass=.5)])
    foods=LW.food_resources(spec,world,food,stock_counts,0,stores)
    foods.game.fishing["seed"]=seed
    items=LW.portable_items(spec,world)
    cargo=Dict(actor=>Any[] for actor in LW.IDS)
    (;world,foods,items,food,stock=stock_counts,stores,cargo,spec)
end

function fish_tick(f,actor,t;required_rod=ROD_ID,op="fish:$actor:$t")
    LW.fishing_tick!(f.foods,f.world,f.cargo,f.food,f.stock,actor,1,t*SECOND_US,op;
        items=f.items,required_rod)
end
function item_action(f,actor,action,t;op="rod:$actor:$t",kwargs...)
    LW.item_execute!(f.items,f.foods,f.world,f.stores,HOME,actor,op,action,
        t*SECOND_US;item_id=ROD_ID,kwargs...)
end
function saved_copy(state)
    io=IOBuffer();serialize(io,state);seekstart(io);deserialize(io)
end
function check_resources(f)
    LW.item_audit!(f.items,f.world)
    LW.food_audit!(f.foods,f.world,f.stock,0,f.stores)
    nothing
end
rng_probe(f,actor)=rand(deepcopy(LW.fishing_state!(f.foods,actor)["rng"]),UInt64,16)
function world_result(f)
    (;fish=LW.fishing_snapshot(f.foods),items=LW.item_snapshot(f.items),
        food=LW.food_snapshot(f.foods),stock=f.stock,cargo=f.cargo,
        inventory=f.world.inventory,bodies=f.world.bodies,skills=f.foods.game.skills,
        receipts=Dict(actor=>deepcopy(state["receipt"]) for (actor,state) in f.foods.game.fishing
            if actor!="seed" && haskey(state,"receipt")))
end
item_observation(f,actor,t)=LW.item_visible(f.items,f.world,HOME,actor,0.,t*SECOND_US;foods=f.foods)
function tool_plan(f,map,actor,t;fishing=true,returning=false,at_home=true)
    LW.configured_fishing_tool_plan!(map,item_observation(f,actor,t),f.world.positions[actor],
        0.,Any[],t*SECOND_US;fishing,returning,at_home)
end
function execute_tool_plan!(f,map,actor,plan,t)
    receipt=item_action(f,actor,plan["action"],t)
    LW.configured_fishing_tool_result!(map,plan,receipt,t*SECOND_US)
    receipt
end

@testset "shared fishing rod contracts" begin
    @testset "explicit requirement and actor-held capability" begin
        f=fixture()
        @test LW.fishing_tool_validate(f.items,ROD_ID)===nothing
        @test LW.fishing_tool_validate(nothing)===nothing
        @test LW.fishing_tool_available(nothing,ACTOR_A)
        @test !LW.fishing_tool_available(nothing,ACTOR_A,ROD_ID)
        @test !LW.fishing_tool_available(f.items,ACTOR_A,ROD_ID)
        for invalid in (true,0,-1,1.0,"91",ROD_ID+1)
            @test_throws Exception LW.fishing_tool_validate(f.items,invalid)
            @test !LW.fishing_tool_available(f.items,ACTOR_A,invalid)
        end
        @test_throws Exception LW.fishing_tool_validate(nothing,ROD_ID)
        @test item_action(f,ACTOR_A,"item_pickup",0)["status"]=="picked_up"
        @test LW.fishing_tool_available(f.items,ACTOR_A,ROD_ID)
        @test !LW.fishing_tool_available(f.items,ACTOR_B,ROD_ID)
        @test item_action(f,ACTOR_A,"item_store",1)["status"]=="stored"
        @test !LW.fishing_tool_available(f.items,ACTOR_A,ROD_ID)
        @test item_action(f,ACTOR_A,"item_retrieve",2)["status"]=="retrieved"
        @test LW.fishing_tool_available(f.items,ACTOR_A,ROD_ID)
        @test check_resources(f)===nothing
        consumed=saved_copy(f.items)
        consumed["items"][ROD_ID]["location"]=LW.ITEM_CONSUMED
        @test_throws Exception LW.fishing_tool_validate(consumed,ROD_ID)
        @test !LW.fishing_tool_available(consumed,ACTOR_A,ROD_ID)
    end

    @testset "missing tool does not become a fishing attempt or training success" begin
        f=fixture();before_rng=rng_probe(f,ACTOR_A)
        before_food=LW.food_snapshot(f.foods);before_item=LW.item_snapshot(f.items)
        @test fish_tick(f,ACTOR_A,0)=="fishing_tool_missing"
        @test fish_tick(f,ACTOR_A,0)=="fishing_tool_missing"
        @test_throws ErrorException fish_tick(f,ACTOR_A,0;op="conflicting-operation")
        state=LW.fishing_state!(f.foods,ACTOR_A)
        @test state["active"]===nothing && state["attempts"]==0 && state["caught"]==0
        @test state["interrupted"]==0 && isempty(state["sites"]) && isempty(state["records"])
        @test isempty(f.foods.game.skills)
        @test rng_probe(f,ACTOR_A)==before_rng
        @test LW.food_snapshot(f.foods)==before_food && LW.item_snapshot(f.items)==before_item
        @test f.stock==[20] && all(isempty,values(f.cargo))
        training=LW.configured_fishing_training_state()
        LW.configured_fishing_training_result!(training,"eat","ate",LW.RDLBody.COOKED_FISH,true,0;liking=1.)
        @test training["stage"]=="trial"
        LW.configured_fishing_training_result!(training,"fish","fishing_tool_missing",0,true,1)
        @test training["stage"]=="trial"
        @test !any(row->row["kind"]=="attempt_completed",training["records"])
        @test check_resources(f)===nothing
    end

    @testset "simultaneous pickup, return and reuse preserve one object" begin
        f=fixture(;stock=0)
        first_receipt=item_action(f,ACTOR_A,"item_pickup",0)
        @test first_receipt["status"]=="picked_up"
        @test item_action(f,ACTOR_B,"item_pickup",0)["status"]=="unavailable"
        @test item_action(f,ACTOR_A,"item_pickup",0)==first_receipt
        @test f.items["counts"]["picked_up"]==1
        @test fish_tick(f,ACTOR_B,0)=="fishing_tool_missing"
        @test all(==("fishing"),[fish_tick(f,ACTOR_A,t) for t in 1:179])
        @test fish_tick(f,ACTOR_A,180)=="no_catch"
        @test f.items["items"][ROD_ID]["owner"]==ACTOR_A
        @test item_action(f,ACTOR_A,"item_drop",181)["status"]=="dropped"
        @test item_action(f,ACTOR_B,"item_pickup",181)["status"]=="picked_up"
        @test !LW.fishing_tool_available(f.items,ACTOR_A,ROD_ID)
        @test all(==("fishing"),[fish_tick(f,ACTOR_B,t) for t in 182:360])
        @test fish_tick(f,ACTOR_B,361)=="no_catch"
        @test item_action(f,ACTOR_B,"item_drop",362)["status"]=="dropped"
        @test f.items["initial_ids"]==[ROD_ID] && collect(keys(f.items["items"]))==[ROD_ID]
        @test LW.item_snapshot(f.items)["remaining_counts"]==f.items["initial_counts"]
        @test f.items["items"][ROD_ID]["location"]==LW.ITEM_GROUND
        @test all(actor->LW.fishing_state!(f.foods,actor)["attempts"]==1,(ACTOR_A,ACTOR_B))
        @test check_resources(f)===nothing
    end

    @testset "loss of the tool cancels partial work without advancing RNG" begin
        f=fixture();item_action(f,ACTOR_A,"item_pickup",0)
        for t in 0:89;fish_tick(f,ACTOR_A,t);end
        before_rng=rng_probe(f,ACTOR_A)
        @test item_action(f,ACTOR_A,"item_drop",90)["status"]=="dropped"
        @test fish_tick(f,ACTOR_A,90)=="fishing_tool_missing"
        state=LW.fishing_state!(f.foods,ACTOR_A)
        @test state["active"]===nothing && state["attempts"]==0 && state["interrupted"]==1
        @test only(state["records"])["reason"]=="tool_missing"
        @test only(state["records"])["ticks"]==90
        @test fish_tick(f,ACTOR_A,90)=="fishing_tool_missing" && state["interrupted"]==1
        @test rng_probe(f,ACTOR_A)==before_rng && isempty(f.foods.game.skills)
        @test f.stock==[20] && all(isempty,values(f.cargo))
        @test item_action(f,ACTOR_A,"item_pickup",91)["status"]=="picked_up"
        @test fish_tick(f,ACTOR_A,91)=="fishing"
        @test state["active"]["ticks"]==1
        @test check_resources(f)===nothing
    end

    @testset "completed catch and mid-trial save restore preserve identity and state" begin
        f=fixture(;stock=1);item_action(f,ACTOR_A,"item_pickup",0)
        for t in 0:89;fish_tick(f,ACTOR_A,t);end
        restored=saved_copy(f)
        @test LW.fishing_tool_validate(restored.items,ROD_ID)===nothing
        @test LW.fishing_tool_available(restored.items,ACTOR_A,ROD_ID)
        left=[fish_tick(f,ACTOR_A,t) for t in 90:3599]
        right=[fish_tick(restored,ACTOR_A,t) for t in 90:3599]
        @test left==right
        @test count(==("picked_up"),left)==1
        @test f.stock==[0] && f.world.inventory[ACTOR_A]==1
        @test f.items["items"][ROD_ID]["location"]==LW.ITEM_HELD
        @test f.items["items"][ROD_ID]["kind"]==ROD_KIND
        @test world_result(f)==world_result(restored)
        @test rng_probe(f,ACTOR_A)==rng_probe(restored,ACTOR_A)
        for instance in (f,restored)
            item_action(instance,ACTOR_A,"item_drop",3600)
            item_action(instance,ACTOR_B,"item_pickup",3600)
        end
        @test world_result(f)==world_result(restored)
        @test f.items["items"][ROD_ID]["owner"]==ACTOR_B
        @test check_resources(f)===nothing && check_resources(restored)===nothing
    end

    @testset "unset requirement retains old rod-free world behavior" begin
        legacy=fixture(;stock=1);explicit_off=saved_copy(legacy)
        old_status=[LW.fishing_tick!(legacy.foods,legacy.world,legacy.cargo,legacy.food,
            legacy.stock,ACTOR_A,1,t*SECOND_US,"fish:$ACTOR_A:$t") for t in 0:719]
        off_status=[fish_tick(explicit_off,ACTOR_A,t;required_rod=nothing) for t in 0:719]
        @test old_status==off_status
        @test world_result(legacy)==world_result(explicit_off)
        @test rng_probe(legacy,ACTOR_A)==rng_probe(explicit_off,ACTOR_A)
        @test legacy.items["items"][ROD_ID]["location"]==LW.ITEM_GROUND
        @test check_resources(legacy)===nothing && check_resources(explicit_off)===nothing
    end

    @testset "observation-driven configured loan executes ordinary item actions" begin
        f=fixture(;stock=0);map_a=LW.mb_map_state(ACTOR_A);map_b=LW.mb_map_state(ACTOR_B)
        for map in (map_a,map_b);LW.configured_fishing_tool_setup!(map,f.spec);end
        plan_a=tool_plan(f,map_a,ACTOR_A,0);plan_b=tool_plan(f,map_b,ACTOR_B,0)
        @test plan_a["action"]=="item_pickup" && plan_b["action"]=="item_pickup"
        @test plan_a["configured_rule"]=="shared_fishing_tool"
        @test !plan_a["food_acquisition_success"]
        @test execute_tool_plan!(f,map_a,ACTOR_A,plan_a,0)["status"]=="picked_up"
        @test execute_tool_plan!(f,map_b,ACTOR_B,plan_b,0)["status"]=="unavailable"
        @test tool_plan(f,map_a,ACTOR_A,1)===nothing # Held rod allows the original fish plan.
        @test tool_plan(f,map_b,ACTOR_B,1)===nothing
        @test LW.configured_fishing_tool_blocked(map_b)
        for t in 1:180;fish_tick(f,ACTOR_A,t);end
        LW.configured_fishing_tool_result!(map_a,LW.D("action"=>"fish"),"no_catch",180*SECOND_US)
        @test tool_plan(f,map_a,ACTOR_A,181;fishing=true,returning=false)===nothing
        return_plan=tool_plan(f,map_a,ACTOR_A,181;fishing=false,returning=true)
        @test return_plan["action"]=="item_drop" && return_plan["tool_role"]=="return"
        @test execute_tool_plan!(f,map_a,ACTOR_A,return_plan,181)["status"]=="dropped"
        plan_b=tool_plan(f,map_b,ACTOR_B,182)
        @test plan_b["action"]=="item_pickup" && !LW.configured_fishing_tool_blocked(map_b)
        @test execute_tool_plan!(f,map_b,ACTOR_B,plan_b,182)["status"]=="picked_up"
        @test fish_tick(f,ACTOR_B,183)=="fishing"
        @test check_resources(f)===nothing
        disabled_map=LW.mb_map_state(ACTOR_A)
        @test LW.configured_fishing_tool_setup!(disabled_map,(home=HOME,))===nothing
        @test tool_plan(f,disabled_map,ACTOR_A,184)===nothing
    end

    @testset "a failed pickup is not repeated from unchanged evidence" begin
        f=fixture();map=LW.mb_map_state(ACTOR_A)
        LW.configured_fishing_tool_setup!(map,f.spec)
        observation=item_observation(f,ACTOR_A,0)
        plan=tool_plan(f,map,ACTOR_A,0)
        push!(f.world.obstacles,LW.RDLMigrationProbe.Circle(0.,.25,.2))
        @test execute_tool_plan!(f,map,ACTOR_A,plan,0)["status"]=="unavailable"
        @test LW.configured_fishing_tool_plan!(map,observation,HOME,0.,Any[],SECOND_US;
            fishing=true,at_home=true)===nothing
        @test LW.configured_fishing_tool_blocked(map)
        @test !LW.configured_fishing_tool_state(map)["used"]
        # A stale belief that the tool is held cannot turn a failed cast into use.
        LW.configured_fishing_tool_state(map)["held"]=true
        LW.configured_fishing_tool_result!(map,LW.D("action"=>"fish"),"fishing_tool_missing",2*SECOND_US)
        @test !LW.configured_fishing_tool_state(map)["used"]
        @test check_resources(f)===nothing
    end

    @testset "changed observed load or capacity reopens a failed pickup" begin
        base=fixture()
        loaded_spec=merge(base.spec,(portable_items=Any[base.spec.portable_items...,
            (id=92,kind=2,x=0.,z=0.,owner=ACTOR_A,location="held",mass=4.8,size=.2)],))
        f=merge(base,(items=LW.portable_items(loaded_spec,base.world),))
        map=LW.mb_map_state(ACTOR_A);LW.configured_fishing_tool_setup!(map,f.spec)
        before_view=item_observation(f,ACTOR_A,0)
        plan=tool_plan(f,map,ACTOR_A,0)
        receipt=execute_tool_plan!(f,map,ACTOR_A,plan,0)
        @test receipt["status"]=="unavailable"
        @test LW.configured_fishing_tool_blocked(map)
        @test tool_plan(f,map,ACTOR_A,1)===nothing
        # The snapshot must not alias the caller's mutable observation.
        retained_signature=deepcopy(LW.configured_fishing_tool_state(map)["last_seen"])
        separate_view=item_observation(f,ACTOR_A,1)
        LW.configured_fishing_tool_observe!(map,separate_view,SECOND_US;at_home=true)
        separate_view["own_load"]["mass"]=999.
        @test LW.configured_fishing_tool_state(map)["last_seen"]==retained_signature
        dropped=LW.item_execute!(f.items,f.foods,f.world,f.stores,HOME,ACTOR_A,"unload:1",
            "item_drop",SECOND_US;item_id=92)
        @test dropped["status"]=="dropped"
        after_view=item_observation(f,ACTOR_A,2)
        @test only(filter(row->row["ref"]==ROD_ID,before_view["visible"]))==
            only(filter(row->row["ref"]==ROD_ID,after_view["visible"]))
        @test after_view["own_load"]["mass"]<before_view["own_load"]["mass"]
        plan=tool_plan(f,map,ACTOR_A,2)
        @test plan["action"]=="item_pickup" && !LW.configured_fishing_tool_blocked(map)
        @test execute_tool_plan!(f,map,ACTOR_A,plan,2)["status"]=="picked_up"
        @test check_resources(f)===nothing

        f=fixture();f.world.bodies[ACTOR_A]=LW.RDLBody.Body(10.,0.,90.,.95)
        map=LW.mb_map_state(ACTOR_A);LW.configured_fishing_tool_setup!(map,f.spec)
        plan=tool_plan(f,map,ACTOR_A,0)
        @test execute_tool_plan!(f,map,ACTOR_A,plan,0)["status"]=="unavailable"
        @test tool_plan(f,map,ACTOR_A,1)===nothing
        # External fixture change represents recovery; only the next owner-side
        # capacity observation lets the adapter reconsider the unchanged rod.
        f.world.bodies[ACTOR_A]=LW.RDLBody.Body(10.,0.,90.,0.)
        @test LW.configured_fishing_tool_blocked(map)
        plan=tool_plan(f,map,ACTOR_A,2)
        @test plan["action"]=="item_pickup" && !LW.configured_fishing_tool_blocked(map)
        @test execute_tool_plan!(f,map,ACTOR_A,plan,2)["status"]=="picked_up"
        @test check_resources(f)===nothing
    end

    @testset "borrowing and returning preserve other selected work" begin
        # These are emitted plan contracts from the existing task producers.
        # The rod adapter must not redirect a sleeping, talking or learning actor.
        protected_plans=Any[
            LW.configured_plan("rest","sleep_external_gate"),
            LW.configured_plan("rest","wait_before_trade_offer"),
            LW.configured_plan("rest","wait_for_trade_reply"),
            LW.D("action"=>"walk","symbol_meeting"=>true),
            LW.D("action"=>"scan","learning_parent"=>true),
            LW.D("action"=>"walk","trade_learning_parent"=>true),
            LW.D("action"=>"rest","social_vocabulary_training"=>true),
            LW.D("action"=>"scan","facial_communication_repair"=>true),
            LW.D("action"=>"walk","social_peer"=>ACTOR_B,"social_purpose"=>"trade"),
            LW.D("action"=>"run","safety"=>true),
            LW.configured_plan("scan","acorn_training_observe"),
            LW.D("action"=>"scan","configured_observation"=>true)]
        before_plans=deepcopy(protected_plans)
        for plan in protected_plans
            @test !LW.configured_fishing_tool_can_replace(plan)
            @test !LW.configured_fishing_tool_can_replace(plan;returning_tool=true)
        end
        @test protected_plans==before_plans
        @test all(action->!LW.configured_fishing_tool_can_replace(LW.D("action"=>action);
            returning_tool=true),("eat","process_food","deposit","item_accept","sleep"))
        @test all(action->LW.configured_fishing_tool_can_replace(LW.D("action"=>action)),
            ("walk","run","scan","fish"))
        @test !LW.configured_fishing_tool_can_replace(LW.D("action"=>"rest"))
        @test LW.configured_fishing_tool_can_replace(LW.D("action"=>"rest");returning_tool=true)

        lesson=LW.configured_fishing_training_state();lesson["stage"]="trial"
        trial_plan=LW.configured_fishing_training_plan(lesson,Int[],true,true,
            Any[LW.D("acquisition"=>"fishing","distance"=>1.,"ref"=>1)])
        @test LW.configured_fishing_tool_can_replace(trial_plan)
        lesson["stage"]="taste"
        taste_plan=LW.configured_fishing_training_plan(lesson,Int[],true,true,Any[])
        @test !LW.configured_fishing_tool_can_replace(taste_plan;returning_tool=true)

        idle=LW.configured_house_state()
        house_plan=LW.configured_house_plan!(idle,(x=0.,z=0.,radius=1.),HOME,0.,0,
            86_400*SECOND_US,Any[];eligible=true)
        @test house_plan["action"]=="rest"
        @test !LW.configured_fishing_tool_can_replace(house_plan)
        @test LW.configured_fishing_tool_can_replace(house_plan;returning_tool=true)
        @test all(rule->LW.configured_fishing_tool_can_replace(LW.configured_plan("rest",rule);
            returning_tool=true),("fire_rest","quiet_night"))
    end

    @testset "unavailable tool excludes visible and remembered fishing choices" begin
        visible=Any[LW.D("ref"=>1,"distance"=>1.,"appearance"=>"river_water",
            "acquisition"=>"fishing","acquisition_seconds"=>720.,"acquisition_uncertainty"=>.75),
            LW.D("ref"=>2,"distance"=>5.,"appearance"=>"red_round_fruit")]
        original_visible=deepcopy(visible)
        map=LW.mb_map_state(ACTOR_A;chunks=true)
        loop=LW.BasicLoop("rod-acquisition";probabilistic=true,seed=1)
        LW.acquisition_targets!(map,visible,loop,0;fishing_available=false)
        rows=last(map["acquisition"]["records"])["candidates"]
        @test all(row->row["technique"]!="fishing",rows)
        @test any(row->row["technique"]=="pickup",rows)
        @test any(row->row["technique"]=="explore",rows)
        @test map["acquisition"]["choice"]["technique"]!="fishing"
        @test haskey(map["acquisition"]["known_sources"],1)
        @test visible==original_visible

        remembered=LW.mb_map_state(ACTOR_A;chunks=true)
        state=get!(LW.acquisition_state,remembered,"acquisition")
        state["sites"]["fishing:7"]=LW.acquisition_episode(100.)
        remembered["chunks"]["river_route"]=LW.D("goal"=>"food","food_ref"=>7,
            "to"=>"river","successes"=>2,"reward"=>1.,"misses"=>0,"edges"=>String[])
        original_chunk=deepcopy(remembered["chunks"])
        @test only(LW.food_goal_sources(remembered,Any[]))["ref"]==7
        LW.acquisition_targets!(remembered,Any[],loop,0;fishing_available=false)
        @test all(row->row["technique"]!="fishing",last(state["records"])["candidates"])
        @test state["choice"]["technique"]=="explore"
        @test state["sites"]["fishing:7"]["H"]==0.
        @test remembered["chunks"]==original_chunk
    end

    @testset "tool loss ends a committed trial without adding place-failure H" begin
        map=LW.mb_map_state(ACTOR_A);loop=LW.BasicLoop("rod-loss";probabilistic=true,seed=1)
        state=get!(LW.acquisition_state,map,"acquisition")
        state["choice"]=LW.D("method"=>"fishing:1","technique"=>"fishing","ref"=>1,
            "seconds"=>100.,"acquire_seconds"=>100.,"uncertainty"=>.75,"selected_us"=>0,
            "execution"=>LW.execution_commitment("fishing:1",0,100.))
        LW.acquisition_result!(map,"fishing",1,100.,350.,false;now=0)
        before_site_H=state["sites"]["fishing:1"]["H"]
        before_method_H=state["methods"]["fishing"]["H"]
        before_elapsed=state["sites"]["fishing:1"]["elapsed"]
        @test before_site_H>0
        visible=Any[LW.D("ref"=>1,"distance"=>1.,"acquisition"=>"fishing"),
            LW.D("ref"=>2,"distance"=>2.,"appearance"=>"red_round_fruit")]
        LW.acquisition_targets!(map,visible,loop,SECOND_US;committed_ref=1,fishing_available=false)
        @test state["choice"]["technique"]!="fishing"
        @test state["active"]===nothing
        @test last(state["trials"])["status"]=="interrupted"
        @test last(state["trials"])["evidence"]=="tool_unavailable"
        @test state["sites"]["fishing:1"]["H"]==before_site_H
        @test state["methods"]["fishing"]["H"]==before_method_H
        @test state["sites"]["fishing:1"]["elapsed"]==before_elapsed
    end

    @testset "available/default acquisition paths retain selection and RNG" begin
        legacy=LW.mb_map_state(ACTOR_A);explicit=deepcopy(legacy)
        legacy_loop=LW.BasicLoop("rod-default";probabilistic=true,seed=8)
        explicit_loop=deepcopy(legacy_loop)
        visible=Any[LW.D("ref"=>1,"distance"=>1.,"acquisition"=>"fishing",
            "acquisition_seconds"=>720.,"acquisition_uncertainty"=>.75),
            LW.D("ref"=>2,"distance"=>3.,"appearance"=>"red_round_fruit")]
        @test LW.acquisition_targets!(legacy,visible,legacy_loop,0)==
            LW.acquisition_targets!(explicit,visible,explicit_loop,0;fishing_available=true)
        @test legacy["acquisition"]==explicit["acquisition"]
        @test any(row->row["technique"]=="fishing",last(legacy["acquisition"]["records"])["candidates"])
        @test rand(deepcopy(legacy_loop.rng),UInt64,16)==rand(deepcopy(explicit_loop.rng),UInt64,16)
    end
end
end # module
