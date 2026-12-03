using Test, Serialization, Random, JSON3

module PredictabilityActivityChecks
const D=Dict{String,Any}
include("../../src/lw/observation/predictability_activity.jl")
end
const PAC=PredictabilityActivityChecks

@testset "observer diagnostics do not confuse center crossings, camp or cognition" begin
    storage=PAC.D();positions=Dict("A"=>(0.,0.),"B"=>(.5,0.))
    home=(0.,0.);radius=2.;inventory=Dict("A"=>1,"B"=>0)
    state=PAC.predictability_activity_attach!(storage,positions,home,radius)
    @test PAC.predictability_activity_attach!(storage,positions,home,radius)===state
    plans=PAC.D("A"=>PAC.D("action"=>"walk"),"B"=>PAC.D("action"=>"rest"))
    positions["A"]=(1.5,0.)
    PAC.predictability_activity_tick!(state,positions,home,radius,inventory,plans,"day",0,4_000_000)
    @test isempty(state["events"]) # Left the deposit circle, still inside the camp.
    @test state["actors"]["A"]["departures"]==0
    @test isempty(state["night"]["A"]["counts"])
    positions["A"]=(3.,0.)
    PAC.predictability_activity_tick!(state,positions,home,radius,inventory,plans,"night",1_000_000,4_000_000;sleeping=("B",))
    @test only(state["events"])["kind"]=="departure"
    @test only(state["events"])["us"]==2_000_000
    @test only(state["events"])["load"]==1
    @test state["night"]["A"]["outside_ticks"]==1
    @test state["night"]["A"]["distance"]==1.5
    @test state["night"]["A"]["counts"]==PAC.D("walk"=>1)
    @test state["night"]["B"]["counts"]==PAC.D("sleep"=>1)
    @test state["night"]["B"]["cognition"]==PAC.D("sleep"=>1)
    positions["A"]=(2.,0.)
    PAC.predictability_activity_tick!(state,positions,home,radius,inventory,plans,"night",2_000_000,4_000_000;focused=("A",),house_paused=("B",))
    @test last(state["events"])["kind"]=="return"
    @test state["night"]["A"]["inside_ticks"]==1 # Boundary included.
    @test state["night"]["A"]["distance"]==2.5
    @test state["night"]["A"]["cognition"]==PAC.D("normal"=>1,"focused"=>1)
    @test state["night"]["B"]["counts"]["house_idle"]==1
    PAC.predictability_activity_tick!(state,positions,home,radius,inventory,plans,"night",3_000_000,4_000_000;collapsed=("A",),paused=("B",))
    @test state["night"]["A"]["cognition"]["collapsed"]==1
    @test state["night"]["B"]["cognition"]["post_return_idle"]==1
    @test sum(values(state["night"]["A"]["cognition"]))==3
    @test state["night"]["A"]["inside_ticks"]+state["night"]["A"]["outside_ticks"]==3
    PAC.predictability_activity_tick!(state,positions,home,radius,inventory,plans,"day",4_000_000,4_000_000)
    @test state["day"]==2 && isempty(state["events"])
    @test state["actors"]["A"]["departures"]==0
    @test state["night"]["A"]["distance"]==0.
    @test state["previous"]["A"]==(2.,0.)
    started=time_ns();before=Base.gc_num()
    allocated=Vector{UInt8}(undef,8192);fill!(allocated,1)
    performance=PAC.predictability_performance(started,before,0.)
    @test performance["total_seconds"]>=performance["gc_seconds"]>=0
    @test performance["simulation_seconds"]==performance["total_seconds"]
    @test performance["allocated_bytes"]>=8192
    @test performance["checkpoint_seconds"]==0.
end

include("../../src/lw/LW.jl")
const PD=LW.D
predictability_runtime_normalize(value)=JSON3.read(JSON3.write(value),Any)
function predictability_runtime_bytes(value)
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end

function predictability_runtime_fixture(actor="runtime-owner")
    map=LW.mb_map_state(actor)
    map["daily_plan"]=LW.mb_daily_plan_state(actor,9)
    map["acquisition"]=PD("choice"=>PD("technique"=>"gather","ref"=>"remembered-fruit",
        "seconds"=>400.,"acquire_seconds"=>40.))
    map["food_security"]=PD("required"=>3.,"supplied"=>1.,"H"=>2.,"meal_energy"=>10.,
        "estimate"=>PD("search_seconds"=>40.,"search_energy"=>4.))
    map
end

@testset "runtime forecasts use owned observations, frozen selection and censored losses" begin
    map=predictability_runtime_fixture();security=map["food_security"]
    before=predictability_runtime_bytes(map)
    @test LW.predictability_state!(map;enabled=false)===nothing
    @test LW.predictability_snapshot(map)===nothing
    LW.predictability_perceive!(map,nothing,false,"night",0,1_000_000_000,800_000_000)
    LW.predictability_result!(map,3.,1_000_000;collapsed=true)
    @test predictability_runtime_bytes(map)==before
    state=LW.predictability_state!(map)
    @test LW.predictability_state!(map)===state
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",0,1_000_000_000,800_000_000)
    baseline=LW.predictability_baseline(map,security)
    @test baseline.seconds==168. # Acquisition 40 + recalled/bootstrap return 128, not home distance zero.
    @test baseline.return_source=="bootstrap"
    candidates=LW.food_provision_candidates(security);prior=deepcopy(candidates)
    rng_before=deepcopy(map["daily_plan"]["rng"])
    selected=LW.predictability_start_adjust!(map,security,candidates,0,1_000_000_000)
    @test selected["condition"]=="daylight" && selected["night_loss"]==0.
    @test candidates[2]==prior[2]
    @test candidates[1]["priority"]≈prior[1]["priority"]
    @test rand(rng_before,UInt64,8)==rand(deepcopy(map["daily_plan"]["rng"]),UInt64,8)
    LW.predictability_selected!(map,selected,true,0)
    @test state["pending"]!==selected
    LW.predictability_result!(map,2.,1_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    LW.predictability_result!(map,999.,1_000_000) # Same result cannot be counted twice.
    LW.predictability_result!(map,-3.,2_000_000) # Nutrition gain is not negative expenditure.
    LW.predictability_perceive!(map,nothing,false,"day",3_000_000,1_000_000_000,800_000_000)
    @test state["active"]===nothing && state["departures"]==0
    map["home_distance"]=PD("known"=>true,"forward"=>100.,"right"=>0.,"uncertainty"=>200.)
    LW.predictability_perceive!(map,nothing,false,"day",4_000_000,1_000_000_000,800_000_000)
    @test state["active"]===nothing # Uncertain odometry is not evidence of leaving.
    LW.predictability_perceive!(map,PD("distance"=>2.),false,"day",5_000_000,1_000_000_000,800_000_000)
    active=state["active"];trial=state["mind"].trials[active["id"]]
    @test state["departures"]==1
    @test active["started_us"]==0 && active["departed_us"]==5_000_000
    @test active["confirmation_delay_seconds"]==5.
    @test active["energy"]==2.
    @test trial.frozen.seconds==selected["seconds"]
    @test trial.frozen.learning_rate==selected["learning_rate"]
    frozen=trial.frozen
    map["acquisition"]["choice"]["acquire_seconds"]=400.
    later=LW.predictability_forecast!(map,security,6_000_000,1_000_000_000)
    @test later["seconds"]>selected["seconds"]
    @test trial.frozen==frozen && active["forecast"]["seconds"]==selected["seconds"]
    LW.predictability_result!(map,3.,6_000_000)
    LW.predictability_perceive!(map,nothing,false,"night",7_000_000,1_000_000_000,800_000_000)
    model=state["mind"].contexts[active["context"]]
    @test model.completed==0 && model.loss_observations==0 && model.censored==0
    @test state["learning_updates"]==0
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",20_000_000,1_000_000_000,800_000_000)
    @test state["active"]===nothing && state["pending"]===nothing
    @test state["returns"]==state["learning_updates"]==1
    trip=only(state["trips"])
    @test trip["elapsed_seconds"]==20. # Selection-to-return, matching the selected prediction.
    @test trip["observed_effort"]==.5
    @test model.completed==model.loss_observations==1
    @test model.time_ratio≈(1-frozen.learning_rate)+frozen.learning_rate*20/168
    @test model.expected_loss≈(1-frozen.learning_rate)*.4+frozen.learning_rate*.5
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",21_000_000,1_000_000_000,800_000_000)
    @test state["learning_updates"]==1

    map["acquisition"]["choice"]["acquire_seconds"]=40.
    second=LW.predictability_forecast!(map,security,30_000_000,1_000_000_000)
    before_loss=model.expected_loss;before_ratio=model.time_ratio
    LW.predictability_selected!(map,second,true,30_000_000)
    LW.predictability_result!(map,0.,30_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    map["home_distance"]=PD("known"=>true,"forward"=>3.,"right"=>0.,"uncertainty"=>.5)
    LW.predictability_perceive!(map,nothing,false,"day",31_000_000,1_000_000_000,800_000_000)
    @test state["active"]["departure_evidence"]=="home_odometry_lower_bound"
    LW.predictability_result!(map,.1,35_000_000;collapsed=true)
    @test state["interruptions"]==1 && state["returns"]==1
    @test model.completed==model.loss_observations==1
    @test model.censored==1 && model.lower_bound_seconds==5.
    @test model.expected_loss≈before_loss && model.time_ratio==before_ratio
    @test last(state["trips"])["status"]=="interrupted"
    LW.predictability_result!(map,.1,35_000_000;collapsed=true)
    @test state["learning_updates"]==2
    @test JSON3.read(JSON3.write(LW.predictability_snapshot(map))).learning_updates==2
end

@testset "forecast learning reaches provision and daily decisions without another choice draw" begin
    map=predictability_runtime_fixture();security=map["food_security"]
    state=LW.predictability_state!(map)
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",0,1_000_000_000,800_000_000)
    morning=LW.predictability_forecast!(map,security,0,1_000_000_000)
    late=LW.predictability_forecast!(map,security,790_000_000,1_000_000_000)
    @test late["condition"]=="night_exposure" && late["night_loss"]>0
    @test late["fear"]>morning["fear"] && late["learning_rate"]>morning["learning_rate"]
    rows=LW.food_provision_candidates(security);prior=deepcopy(rows)
    forecast=LW.predictability_start_adjust!(map,security,rows,790_000_000,1_000_000_000)
    @test rows[1]["priority"]<prior[1]["priority"]
    @test rows[2]==prior[2]
    LW.predictability_selected!(map,forecast,false,790_000_000)
    @test state["pending"]===nothing
    # The real provision hook has one existing stochastic choice, not a new fear draw.
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",0,1_000_000_000,800_000_000)
    expected_rng=deepcopy(map["daily_plan"]["rng"]);rand(expected_rng)
    LW.food_provision_stay!(map,security,true,0,1_000_000_000)
    @test state["start_evaluations"]==2
    @test rand(expected_rng,UInt64,8)==rand(deepcopy(map["daily_plan"]["rng"]),UInt64,8)
    @test haskey(only(map["provision_choice"]["records"])["candidates"][1],"predictability")
    # A learned daylight delay changes the planned exposure before the next departure.
    state["mind"].contexts[morning["context"]].time_ratio=10.
    learned=LW.predictability_forecast!(map,security,0,1_000_000_000)
    @test learned["condition"]=="night_exposure"
    @test learned["seconds"]>=morning["seconds"]
    food=PD("seconds"=>40.,"energy"=>4.);back=PD("seconds"=>20.,"energy"=>2.)
    LW.predictability_perceive!(map,PD("distance"=>3.),false,"day",790_000_000,1_000_000_000,800_000_000)
    continuation=LW.predictability_daily_adjust!(map,food,back,false,790_000_000,1_000_000_000)
    @test continuation["continue_loss"]>continuation["return_loss"]
    @test continuation["return_loss"]==0. # Visible home supplies local coping evidence.
    @test state["continuation_evaluations"]==1
    @test state["learning_updates"]==0 # Estimates are not new experienced outcomes.

    expanded=predictability_runtime_fixture("expanded-forecast-owner")
    expanded_state=LW.predictability_state!(expanded)
    LW.predictability_perceive!(expanded,PD("distance"=>0.),true,"day",0,1_000_000_000,800_000_000)
    LW.predictability_forecast!(expanded,expanded["food_security"],0,1_000_000_000)
    expanded["acquisition"]["choice"]["acquire_seconds"]=400.
    expanded_forecast=LW.predictability_forecast!(expanded,expanded["food_security"],1_000_000,1_000_000_000)
    @test expanded_forecast["seconds"]==528. && expanded_forecast["model_seconds"]==168.
    LW.predictability_selected!(expanded,expanded_forecast,true,1_000_000)
    LW.predictability_result!(expanded,0.,1_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    LW.predictability_perceive!(expanded,PD("distance"=>2.),false,"day",4_000_000,1_000_000_000,800_000_000)
    expanded_trial=expanded_state["mind"].trials[expanded_state["active"]["id"]]
    @test expanded_trial.frozen.seconds==528. # Current demand overrides the shorter model when freezing.
    @test expanded_trial.lifecycle["forecast"]==528.
end

function predictability_pending_fixture(actor)
    map=predictability_runtime_fixture(actor)
    LW.predictability_state!(map)
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",0,1_000_000_000,800_000_000)
    forecast=LW.predictability_forecast!(map,map["food_security"],0,1_000_000_000)
    LW.predictability_selected!(map,forecast,true,0)
    map
end
function predictability_active_fixture(actor)
    map=predictability_pending_fixture(actor)
    LW.predictability_result!(map,1.,1_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    LW.predictability_perceive!(map,PD("distance"=>3.),false,"day",2_000_000,1_000_000_000,800_000_000)
    @test map["predictability"]["active"]!==nothing
    map
end

@testset "selected food forecast does not turn local home activity into an outing" begin
    map=predictability_pending_fixture("selection-only")
    LW.predictability_perceive!(map,PD("distance"=>3.),false,"night",1_000_000,1_000_000_000,800_000_000)
    @test map["predictability"]["active"]===nothing
    @test map["predictability"]["departures"]==0
    map["home_distance"]=PD("known"=>true,"forward"=>3.,"right"=>0.,"uncertainty"=>.5)
    LW.predictability_perceive!(map,nothing,false,"night",2_000_000,1_000_000_000,800_000_000)
    @test map["predictability"]["active"]===nothing
    for (case,plan) in enumerate((
            PD("purpose_family"=>"home","action"=>"walk"),
            PD("purpose_family"=>"home","action"=>"rest"),
            PD("purpose_family"=>"social","action"=>"walk"),
            PD("purpose_family"=>"food","action"=>"walk","house_target"=>PD("x"=>3.,"z"=>0.)),
            PD("purpose_family"=>"food","action"=>"walk","camp_trade_target"=>PD("x"=>3.,"z"=>0.)),
            PD("purpose_family"=>"food","action"=>"walk","configured_observation"=>true),
            PD("purpose_family"=>"food","action"=>"walk","safety"=>true),
            PD("purpose_family"=>"food","action"=>"walk","symbol_meeting"=>true),
            PD("purpose_family"=>"food","action"=>"walk","incidental_item"=>true)))
        map=predictability_pending_fixture("home-local-$case")
        LW.predictability_result!(map,2.,1_000_000;plan,status="performed")
        LW.predictability_perceive!(map,PD("distance"=>3.),false,"night",2_000_000,1_000_000_000,800_000_000)
        @test map["predictability"]["active"]===nothing
        @test map["predictability"]["departures"]==0
        @test map["predictability"]["learning_updates"]==0
    end
    map=predictability_pending_fixture("pending-home-sleep")
    LW.predictability_result!(map,1.,1_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    LW.predictability_pause!(map,2_000_000;home_evidence="known_home_sleep",reason="sleep")
    @test map["predictability"]["pending"]===nothing
    LW.predictability_perceive!(map,PD("distance"=>3.),false,"day",900_000_000,1_000_000_000,800_000_000)
    @test map["predictability"]["active"]===nothing
    @test map["predictability"]["departures"]==map["predictability"]["learning_updates"]==0
end

@testset "owned arrival receipts close the trip before cognitive pause and sleep" begin
    for (case,terminal) in enumerate((
            PD("purpose_family"=>"home","action"=>"deposit"),
            PD("purpose_family"=>"home","action"=>"rest","method"=>"personal_house_rest")))
        map=predictability_active_fixture("arrival-receipt-$case")
        state=map["predictability"];rng=deepcopy(map["daily_plan"]["rng"])
        LW.predictability_result!(map,2.,3_000_000;plan=terminal,status="performed")
        @test state["active"]===nothing && state["pending"]===nothing
        @test state["returns"]==state["learning_updates"]==1
        @test only(state["trips"])["elapsed_seconds"]==4.
        @test only(state["trips"])["observed_effort"]==.3
        LW.predictability_result!(map,2.,3_000_000;plan=terminal,status="performed")
        LW.predictability_pause!(map,4_000_000;home_evidence="known_home_sleep",reason="sleep")
        LW.predictability_pause!(map,900_000_000;home_evidence="known_home_sleep",reason="sleep")
        @test state["returns"]==state["learning_updates"]==1
        @test only(state["trips"])["elapsed_seconds"]==4.
        @test rand(rng,UInt64,8)==rand(deepcopy(map["daily_plan"]["rng"]),UInt64,8)
    end
    for (case,evidence) in enumerate(("known_home_sleep","known_house_arrival","performed_home_deposit"))
        map=predictability_active_fixture("arrival-pause-$case");state=map["predictability"]
        LW.predictability_pause!(map,3_000_000;home_evidence=evidence,reason="cognition_paused")
        @test state["active"]===nothing
        @test state["returns"]==state["learning_updates"]==1
        @test only(state["trips"])["elapsed_seconds"]==3.
    end
    map=predictability_active_fixture("outside-sleep");state=map["predictability"]
    LW.predictability_pause!(map,3_000_000;reason="outside_sleep")
    @test state["active"]!==nothing && state["returns"]==0
    @test state["learning_updates"]==0
    LW.predictability_perceive!(map,nothing,false,"night",500_000_000,1_000_000_000,800_000_000)
    @test state["returns"]==0 && state["learning_updates"]==0
    LW.predictability_perceive!(map,PD("distance"=>0.),true,"day",900_000_000,1_000_000_000,800_000_000)
    @test state["returns"]==1
    @test only(state["trips"])["elapsed_seconds"]==900. # This time really was outside the home.
end

@testset "execution evidence and arrival learning survive checkpoint serialization" begin
    original=predictability_pending_fixture("resume-arrival")
    LW.predictability_result!(original,1.,1_000_000;plan=PD("purpose_family"=>"food","action"=>"walk"),status="performed")
    resumed=deserialize(IOBuffer(predictability_runtime_bytes(original)))
    for map in (original,resumed)
        LW.predictability_perceive!(map,PD("distance"=>3.),false,"day",2_000_000,1_000_000_000,800_000_000)
        LW.predictability_result!(map,2.,3_000_000;plan=PD("purpose_family"=>"home","action"=>"deposit"),status="performed")
        LW.predictability_pause!(map,4_000_000;home_evidence="known_home_sleep",reason="sleep")
    end
    @test predictability_runtime_normalize(original)==predictability_runtime_normalize(resumed)
    @test rand(deepcopy(original["daily_plan"]["rng"]),UInt64,8)==rand(deepcopy(resumed["daily_plan"]["rng"]),UInt64,8)
    @test original["predictability"]["returns"]==original["predictability"]["learning_updates"]==1
    @test only(original["predictability"]["trips"])["elapsed_seconds"]==4.
end

const PREDICTABILITY_RUNTIME_CLOCK=merge(LW.native_clock(),(day_us=48_000_000,
    phase_boundaries_us=[0,0,32_000_000,48_000_000],quiet_night_us=40_000_000))
const PREDICTABILITY_RUNTIME_SCENE=merge(LW.native_scene(19),
    (positions=[[0.,0.],[.1,0.],[0.,.1]],home=[0.,0.],
     food=[(x=0.,z=3.,stock=30,food_kind=1)],obstacles=Any[],low_obstacles=Any[],
     ground_patches=Any[],hazards=Any[],initial_inventory=[0,0,0],reserve=[95.,95.,95.],
     typed_food=true,food_security_provision=true,food_desire=false,
     personal_houses=false,social_relationships=false))
const PREDICTABILITY_RUNTIME_CONFIG=(days=2,seed=33,learning="off",food="finite",hazards="off",
    mb_simulation="on",daily_delivery="on",night_fear="off")
predictability_runtime_input(scene)=JSON3.read(JSON3.write((scene=scene,
    clock=PREDICTABILITY_RUNTIME_CLOCK,config=PREDICTABILITY_RUNTIME_CONFIG)))
function predictability_without_performance(value)
    normalized=predictability_runtime_normalize(value)
    for day in normalized["daily"];pop!(day,"performance",nothing);end
    normalized
end

@testset "normal LW disabled compatibility and enabled checkpoint contract" begin
    mktempdir() do directory
        missing_input=predictability_runtime_input(PREDICTABILITY_RUNTIME_SCENE)
        off_input=predictability_runtime_input(merge(PREDICTABILITY_RUNTIME_SCENE,(predictability_forecast=false,)))
        missing,_=LW.run_integrated(missing_input;checkpoint_dir=joinpath(directory,"missing"))
        disabled,_=LW.run_integrated(off_input;checkpoint_dir=joinpath(directory,"off"))
        for key in ("events","counts","final_agents","daily","mb_map","home_activity")
            @test predictability_runtime_normalize(missing[key])==predictability_runtime_normalize(disabled[key])
        end
        missing_state=deserialize(joinpath(directory,"missing/day-002.jls")).state
        off_state=deserialize(joinpath(directory,"off/day-002.jls")).state
        for actor in LW.IDS
            @test !haskey(missing["mb_map"][actor],"predictability")
            for family in keys(missing_state[:loops][actor])
                @test rand(deepcopy(missing_state[:loops][actor][family].rng),UInt64,8)==
                      rand(deepcopy(off_state[:loops][actor][family].rng),UInt64,8)
            end
        end
        enabled_input=predictability_runtime_input(merge(PREDICTABILITY_RUNTIME_SCENE,
            (predictability_forecast=true,predictability_diagnostics=true)))
        full,_=LW.run_integrated(enabled_input;checkpoint_dir=joinpath(directory,"enabled"))
        resumed,_=LW.run_integrated(enabled_input;resume_from=joinpath(directory,"enabled/day-001.jls"))
        @test predictability_without_performance(full)==predictability_without_performance(resumed)
        @test length(full["daily"])==2
        @test full["ended_us"]==96_000_000
        @test isfile(joinpath(directory,"enabled/performance.jsonl"))
        timing=JSON3.read.(readlines(joinpath(directory,"enabled/performance.jsonl")))
        @test length(timing)==2
        for (day,record) in enumerate(full["daily"])
            @test haskey(record,"predictability")
            @test timing[day].day==day
            @test record["performance"]["checkpoint_seconds"]>=0.
            @test record["performance"]["total_seconds"]>=record["performance"]["checkpoint_seconds"]
            @test record["performance"]["allocated_bytes"]>=0
            for actor in LW.IDS
                night=record["night_activity"][actor]
                @test night["inside_ticks"]+night["outside_ticks"]==16
                @test sum(values(night["counts"]))==16
                @test sum(values(night["cognition"]))==16
                @test night["distance"]>=0
            end
        end
        @test Set(keys(full["mb_map"]))==Set(LW.IDS)
        @test all(haskey(full["mb_map"][actor],"predictability") for actor in LW.IDS)
        # The normal output must remain JSON-serializable despite internal model state.
        @test length(JSON3.write(full))>0
    end
end

