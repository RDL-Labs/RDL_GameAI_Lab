using Test, Serialization, Random, JSON3

# Authored normal-LW integration fixtures, distinct from the native ten-day run.
# Keep the previous local sensor/teaching suite as an executable regression and
# hide ARGS while including it so its evidence writer cannot replace this file.
module FacialCommunicationRuntimeChecks
using Test, Serialization, Random, JSON3
const FCR_OUTPUT_PATH=isempty(ARGS) ? nothing : abspath(last(ARGS))
let caller_arguments=copy(ARGS)
    empty!(ARGS)
    try
        include("facial_communication_checks.jl")
    finally
        append!(ARGS,caller_arguments)
    end
end
const FC=FacialCommunicationChecks
const NT=FC.NT
const LW=FC.LW
const FCR_EVIDENCE=Dict{String,Any}()
const FCR_CLOCK=merge(LW.native_clock(),(day_us=300_000_000,
    phase_boundaries_us=[0,180_000_000,240_000_000,300_000_000],
    quiet_night_us=270_000_000,sleep_rest_us=30_000_000))
const FCR_KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    configured_observation_enabled=true,choice_seed=97)
fcr_path(directory,day)=joinpath(directory,"day-"*lpad(day,3,'0')*".jls")
fcr_saved(directory,day)=deserialize(fcr_path(directory,day)).state

function fcr_scene(;enabled=nothing)
    actors=LW.IDS
    scene=merge(LW.native_scene(97),(
        name="facial_communication_short_clock_check",typed_food=true,food_desire=false,
        incidental_items=true,item_exchange=true,item_attention=true,portable_items=Any[],
        open_stores=false,camp_trade_calls=true,alphabet_trade_language=true,
        symbol_mb_language=true,symbol_starter_vocabulary=false,
        symbol_requested_meeting=false,symbol_meeting=false,symbol_consensus_meeting=false,
        symbol_diary=false,symbol_diary_teacher_api=false,
        configured_tasting_one_day=true,configured_processing_teaching=true,
        configured_camp_landmark=true,configured_camp_experience=true,
        food_processing=true,food_aroma=false,personal_house_idle=false,
        post_return_idle=false,sleep_external_gate=false,predictability_diagnostics=false,
        social_vocabulary_training=true,negotiation_observation_learning=true,
        social_teaching_course=false,social_vocabulary_training_days=1,
        social_vocabulary_camp_name="ひだまり",
        initial_inventory=fill(0,length(actors)),reserve=fill(100.,length(actors)),
        positions=[[.25*(index-2),4.] for index in eachindex(actors)],
        initial_personal_stock=fill(40,length(actors)),
        initial_personal_food_counts=NamedTuple{Tuple(Symbol.(actors))}(
            Tuple([40,0,0,0,0,0,0,0] for _ in actors)),
        food=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        obstacles=[(x=0.,z=8.,radius=.3,height=8.,color="ochre",solid=true)],
        food_facilities=[(id=1,x=0.,z=4.,work_radius=2.,height=1.,radius=.25,
            color="brown",processing_kinds=[3,5])]))
    enabled===nothing ? scene : merge(scene,(facial_communication_repair=enabled,))
end

function fcr_rng_probe(saved)
    probes=Dict{String,Any}()
    for actor in LW.IDS
        for (key,loop) in saved[:loops][actor]
            loop isa LW.BasicLoop || continue
            probes["loop:$actor:$key"]=rand(deepcopy(loop.rng),UInt64,4)
        end
        state=saved[:incidental_items][actor]
        probes["item:$actor"]=rand(deepcopy(state["loop"].rng),UInt64,4)
        probes["symbol:$actor"]=rand(deepcopy(NT.nt_memory(state)["rng"]),UInt64,4)
        for control_key in ("negotiation_repair","facial_communication")
            control=get(state,control_key,nothing)
            control===nothing || (probes["$control_key:$actor"]=rand(deepcopy(control["loop"].rng),UInt64,4))
        end
    end
    probes
end

function fcr_equivalent(left,right,left_state,right_state)
    for key in ("counts","events","daily","incidental_items")
        @test left[key]==right[key]
    end
    @test fcr_rng_probe(left_state)==fcr_rng_probe(right_state)
    for key in (:w,:foods,:stores,:stock,:cargo,:yaw)
        @test NT.nt_bytes(left_state[key])==NT.nt_bytes(right_state[key])
    end
    for actor in LW.IDS
        @test LW.symbol_snapshot(NT.nt_memory(left_state[:incidental_items][actor]))==
            LW.symbol_snapshot(NT.nt_memory(right_state[:incidental_items][actor]))
    end
end

const FCR_SPEC=(facial_communication_repair=true,social_vocabulary_training=true,
    negotiation_observation_learning=true)
fcr_control(fixture,actor="npc_e")=LW.configured_facial_runtime_state(fixture.states[actor])
fcr_episode(fixture)=LW.configured_facial_runtime_episode(fixture.states["npc_e"])
function fcr_fixture(;kwargs...)
    fixture=FC.fc_fixture(;kwargs...)
    LW.configured_facial_runtime_setup!(fixture.states,FCR_SPEC)
    fixture
end

# Protocol fixture: uses the scheduler's final plans and the same relative-yaw
# operation as the normal executor. The separate lw_day test below proves that
# the production executor, rather than this helper, also acknowledges scans.
function fcr_tick!(fixture,now;eligible=actor->true,occupied=(),overrides=Dict(),
        statuses=Dict(),illumination=1.,acknowledge=true)
    participants=LW.configured_facial_runtime_prepare!(fixture.states,fixture.w,fixture.yaw,now;
        eligible,occupied,illumination)
    prepared=NT.nt_bytes((fixture.states,fixture.maps))
    @test LW.configured_facial_runtime_prepare!(fixture.states,fixture.w,fixture.yaw,now;
        eligible,occupied,illumination)==participants
    @test NT.nt_bytes((fixture.states,fixture.maps))==prepared
    plans=LW.D()
    for actor in LW.IDS
        plan=LW.configured_facial_runtime_plan(fixture.states[actor],now)
        plans[actor]=plan===nothing ? LW.D("action"=>"rest","method"=>"fixture_available") : plan
    end
    for (actor,plan) in overrides
        plans[actor]=deepcopy(plan)
    end
    LW.configured_facial_runtime_execute!(fixture.states,fixture.maps,fixture.w,fixture.yaw,plans,now;illumination)
    executed=NT.nt_bytes((fixture.states,fixture.maps))
    @test LW.configured_facial_runtime_execute!(fixture.states,fixture.maps,fixture.w,
        fixture.yaw,plans,now;illumination)===nothing
    @test NT.nt_bytes((fixture.states,fixture.maps))==executed
    before_rho=Dict(actor=>fcr_control(fixture,actor)["rho"] for actor in LW.IDS)
    before_positions=copy(fixture.w.positions)
    if acknowledge
        for actor in LW.IDS
            plan=plans[actor];status=get(statuses,actor,"performed")
            get(plan,"facial_communication_repair",false) || continue
            if status=="performed" && plan["action"]=="scan"
                fixture.yaw[actor]=mod(fixture.yaw[actor]+get(plan,"scan_angle",60)+180,360)-180
            end
            LW.configured_facial_runtime_action_result!(fixture.states[actor],plan,status,now)
            acknowledged=NT.nt_bytes(fixture.states[actor])
            LW.configured_facial_runtime_action_result!(fixture.states[actor],plan,status,now)
            @test NT.nt_bytes(fixture.states[actor])==acknowledged
        end
        LW.configured_facial_runtime_after_actions!(fixture.states)
        after_actions=NT.nt_bytes(fixture.states)
        LW.configured_facial_runtime_after_actions!(fixture.states)
        @test NT.nt_bytes(fixture.states)==after_actions
    end
    @test fixture.w.positions==before_positions
    (;now,participants=sort!(collect(participants)),plans=deepcopy(plans),before_rho,
        after_rho=Dict(actor=>fcr_control(fixture,actor)["rho"] for actor in LW.IDS),
        episode=deepcopy(fcr_episode(fixture)))
end

function fcr_episode_steps!(fixture;start=NT.NT_CHECK_RULES.now+2FC.FC_RULES.step_us,limit=16)
    records=Any[]
    for index in 0:limit-1
        push!(records,fcr_tick!(fixture,start+index*FC.FC_RULES.step_us))
        fcr_episode(fixture)["finished_us"]!==nothing && break
    end
    records
end

function fcr_stage_day_checkpoint!(checkpoint)
    saved=checkpoint.state;states=saved[:incidental_items];maps=saved[:mb_maps]
    world=saved[:w];yaw=saved[:yaw];now=checkpoint.day*FCR_CLOCK.day_us-FC.FC_RULES.step_us
    # Test-authored contact geometry and public example only. Existing native
    # checkpoints, life-run sources and experiment settings are never modified.
    for actor in ("npc_a","npc_e")
        pending=states[actor]["facial_communication"]["pending"]
        if pending!==nothing
            LW.configured_facial_runtime_finish!(states[actor],now,"fixture_previous_contact_closed")
            LW.configured_facial_repair_clear!(states[actor])
        end
        states[actor]["negotiation_repair"]["pending"]=nothing
        @test !LW.configured_social_runtime_working(saved[:foods],maps[actor],actor)
    end
    world.positions["npc_a"]=(0.,4.);world.positions["npc_e"]=(0.,3.25)
    world.positions["npc_b"]=(0.,3.25);yaw["npc_a"]=180.;yaw["npc_e"]=0.
    event=(id="runtime-day-fixture:public-nod",speaker="npc_b",text="よい",us=now)
    observed=LW.configured_negotiation_observe!(states["npc_a"],maps["npc_a"],world,yaw,event,
        (speaker=event.speaker,us=event.us,motion=:nod);illumination=1.)
    @test observed.learned
    @test NT.nt_known(states["npc_e"],"accept")===nothing
    world.positions["npc_b"]=(20.,20.)
    states["npc_a"]["facial_communication"]["loop"].probabilistic=false
    states["npc_a"]["negotiation_repair"]["loop"].probabilistic=false
    # Missed initial meaning stays unknown: there is deliberately no simultaneous
    # teaching demonstration context on this first ordinary message.
    response=LW.configured_negotiation_message!(states["npc_a"],states["npc_e"],world,
        "accept","negotiation:runtime-day-fixture:unknown",now)
    @test !response.understood && response.status=="unknown"
    @test states["npc_e"]["facial_communication"]["pending"]!==nothing
    @test states["npc_e"]["negotiation_repair"]["pending"]===nothing
    response
end

const FCR_TEST_RESULT=@testset "facial communication normal runtime contracts" begin
    @testset "setup is opt in, dependency checked, and vocabulary neutral" begin
        fixture=NT.nt_fixture()
        before=NT.nt_bytes((fixture.states,fixture.maps))
        @test LW.configured_facial_runtime_setup!(fixture.states,(;))===nothing
        @test LW.configured_facial_runtime_setup!(fixture.states,(facial_communication_repair=false,))===nothing
        @test LW.configured_facial_runtime_setup!(nothing,(facial_communication_repair=false,))===nothing
        @test NT.nt_bytes((fixture.states,fixture.maps))==before
        @test LW.configured_facial_runtime_snapshot(fixture.states)===nothing
        for invalid in ((facial_communication_repair=true,),
                (facial_communication_repair=true,social_vocabulary_training=true,negotiation_observation_learning=false),
                (facial_communication_repair=1,))
            @test_throws ErrorException LW.configured_facial_runtime_setup!(fixture.states,invalid)
            @test NT.nt_bytes((fixture.states,fixture.maps))==before
        end
        words=Dict(actor=>LW.symbol_snapshot(NT.nt_memory(fixture.states[actor])) for actor in LW.IDS)
        LW.configured_facial_runtime_setup!(fixture.states,FCR_SPEC)
        @test all(LW.configured_facial_runtime_enabled(fixture.states[actor]) for actor in LW.IDS)
        @test Dict(actor=>LW.symbol_snapshot(NT.nt_memory(fixture.states[actor])) for actor in LW.IDS)==words
        enabled=NT.nt_bytes((fixture.states,fixture.maps))
        LW.configured_facial_runtime_setup!(fixture.states,FCR_SPEC)
        @test NT.nt_bytes((fixture.states,fixture.maps))==enabled
        LW.configured_facial_runtime_setup!(fixture.states,(facial_communication_repair=false,))
        @test all(!LW.configured_facial_runtime_enabled(fixture.states[actor]) for actor in LW.IDS)
        @test all(!LW.configured_facial_repair_enabled(fixture.states[actor]) for actor in LW.IDS)
    end

    @testset "actual scan acknowledgement precedes rho and teaching needs fresh consent" begin
        fixture=fcr_fixture(;accept_word="よい");before_assets=NT.nt_assets(fixture)
        failed=NT.nt_accept_pending(fixture)
        @test fcr_episode(fixture)["status"]=="pending"
        episode_id=fcr_episode(fixture)["id"]
        first_time=failed.stamp+FC.FC_RULES.step_us
        first_tick=fcr_tick!(fixture,first_time;acknowledge=false)
        teacher_plan=first_tick.plans["npc_a"]
        @test teacher_plan["action"]=="scan" && teacher_plan["facial_rho_after"]==1.
        @test teacher_plan["scan_angle"]==LW.wrap_angle(teacher_plan["yaw"]-fixture.yaw["npc_a"])
        @test LW.configured_facial_runtime_plan(fixture.states["npc_a"],first_time)==teacher_plan
        @test fcr_control(fixture,"npc_a")["rho"]==0.
        @test FC.fc_control(fixture)["pending"]["runtime_rho"]==0.
        @test FC.fc_questions(fixture)==0
        receipt_before=NT.nt_bytes(fixture.states["npc_a"])
        for invalid_time in (first_time-FC.FC_RULES.step_us,first_time+FC.FC_RULES.step_us)
            LW.configured_facial_runtime_action_result!(fixture.states["npc_a"],teacher_plan,"performed",invalid_time)
            @test NT.nt_bytes(fixture.states["npc_a"])==receipt_before
        end
        foreign_plan=deepcopy(teacher_plan);foreign_plan["facial_episode"]="another-episode"
        LW.configured_facial_runtime_action_result!(fixture.states["npc_a"],foreign_plan,"performed",first_time)
        @test NT.nt_bytes(fixture.states["npc_a"])==receipt_before
        # A failed scan cannot confirm attention or supply a fine observation.
        blocked=NT.nt_roundtrip(fixture)
        LW.configured_facial_runtime_action_result!(blocked.states["npc_a"],teacher_plan,"blocked",first_time)
        LW.configured_facial_runtime_after_actions!(blocked.states)
        @test fcr_control(blocked,"npc_a")["rho"]==0.
        @test FC.fc_control(blocked)["pending"]["runtime_rho"]==0.
        fixture.yaw["npc_a"]=mod(fixture.yaw["npc_a"]+teacher_plan["scan_angle"]+180,360)-180
        LW.configured_facial_runtime_action_result!(fixture.states["npc_a"],teacher_plan,"performed",first_time)
        LW.configured_facial_runtime_after_actions!(fixture.states)
        @test fcr_control(fixture,"npc_a")["rho"]==1.
        @test FC.fc_control(fixture)["pending"]["runtime_rho"]==1.
        second_tick=fcr_tick!(fixture,first_time+FC.FC_RULES.step_us)
        @test fcr_episode(fixture)["question_source"]!==nothing
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        steps=fcr_episode_steps!(fixture;start=first_time+2FC.FC_RULES.step_us)
        episode=fcr_episode(fixture)
        @test episode["status"]=="learned" && episode["learned_word"]=="よい"
        @test episode["first_fresh_use"]===nothing && episode["first_successful_use"]===nothing
        @test NT.nt_assets(fixture)==before_assets
        frozen=NT.nt_bytes((fixture.states,fixture.maps))
        @test NT.nt_execute(fixture,"npc_e","item_accept",failed.stamp;
            offer_id=failed.offered["offer_id"])==failed.receipt
        @test NT.nt_bytes((fixture.states,fixture.maps))==frozen
        @test episode["first_fresh_use"]===nothing && NT.nt_assets(fixture)==before_assets
        fresh_time=last(steps).now+FC.FC_RULES.step_us
        fresh=NT.nt_execute(fixture,"npc_e","item_accept",fresh_time;offer_id=failed.offered["offer_id"])
        @test fresh["status"]=="exchanged"
        @test episode["first_fresh_use"]["us"]==fresh_time
        @test episode["first_successful_use"]["understood"]
        @test episode["first_successful_use"]["text"]=="よい"
        @test fcr_control(fixture)["counts"]["fresh_use"]==1
        @test fcr_control(fixture)["counts"]["successful_use"]==1
        frozen=NT.nt_bytes((fixture.states,fixture.maps));after_assets=NT.nt_assets(fixture)
        @test NT.nt_execute(fixture,"npc_e","item_accept",fresh_time;
            offer_id=failed.offered["offer_id"])==fresh
        @test NT.nt_bytes((fixture.states,fixture.maps))==frozen && NT.nt_assets(fixture)==after_assets
        @test fcr_episode(fixture)["id"]==episode_id
        @test LW.item_audit!(fixture.items,fixture.w)===nothing
        @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
        FCR_EVIDENCE["normal_protocol"]=Dict("first"=>first_tick,"second"=>second_tick,
            "steps"=>steps,"episode"=>deepcopy(episode),"fresh_receipt"=>fresh)
    end

    @testset "sleep, real work, collapse, classroom and final overrides cannot be seized" begin
        records=Dict{String,Any}()
        for condition in ("sleeping","working","collapsed","classroom","final_plan")
            fixture=fcr_fixture();failed=NT.nt_accept_pending(fixture)
            before_assets=NT.nt_assets(fixture);before_yaw=copy(fixture.yaw)
            condition=="working" && (fixture.foods.progress["npc_e"]=(3,1))
            condition=="collapsed" && (fixture.w.bodies["npc_e"]=LW.RDLBody.Body(10.,0.,0.,0.))
            condition=="working" && @test LW.configured_social_runtime_working(fixture.foods,fixture.maps["npc_e"],"npc_e")
            eligible=actor->!(condition=="sleeping" && actor=="npc_e") &&
                !LW.configured_social_runtime_working(fixture.foods,fixture.maps[actor],actor)
            occupied=condition=="classroom" ? Set(["npc_e"]) : ()
            overrides=condition=="final_plan" ? Dict("npc_e"=>LW.D("action"=>"process_food","method"=>"actual_work")) : Dict()
            tick=fcr_tick!(fixture,failed.stamp+FC.FC_RULES.step_us;eligible,occupied,overrides)
            @test fcr_episode(fixture)["status"] in ("interrupted_unavailable","interrupted_occupied","interrupted_final_plan")
            @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
            @test FC.fc_questions(fixture)==0
            @test NT.nt_assets(fixture)==before_assets && fixture.yaw==before_yaw
            @test fcr_control(fixture,"npc_a")["rho"]==0.
            condition=="working" && @test fixture.foods.progress["npc_e"]==(3,1)
            records[condition]=tick
        end
        FCR_EVIDENCE["protected_activity"]=records
    end

    @testset "classroom temporarily suspends facial dispatch and restores switches" begin
        fixture=fcr_fixture();actors=("npc_a","npc_e")
        LW.configured_facial_repair_setup!(fixture.states["npc_a"],false)
        before=Dict(actor=>(repair=fixture.states[actor]["negotiation_repair"]["enabled"],
            face=fixture.states[actor]["facial_communication"]["enabled"]) for actor in actors)
        observed=LW.configured_teaching_runtime_scope!(fixture.states,actors) do
            @test all(LW.configured_negotiation_repair_enabled(fixture.states[actor]) for actor in actors)
            @test all(!LW.configured_facial_repair_enabled(fixture.states[actor]) for actor in actors)
            NT.nt_accept_pending(fixture)
        end
        @test observed.receipt["reason"]=="language_unexpressed"
        @test FC.fc_questions(fixture)==1 && FC.fc_control(fixture)["pending"]===nothing
        @test Dict(actor=>(repair=fixture.states[actor]["negotiation_repair"]["enabled"],
            face=fixture.states[actor]["facial_communication"]["enabled"]) for actor in actors)==before
        @test_throws ErrorException LW.configured_teaching_runtime_scope!(fixture.states,actors) do
            error("fixture interruption inside classroom scope")
        end
        @test Dict(actor=>(repair=fixture.states[actor]["negotiation_repair"]["enabled"],
            face=fixture.states[actor]["facial_communication"]["enabled"]) for actor in actors)==before
    end

    @testset "third-party commitments remain owned by their original conversation" begin
        commitment_records=Dict{String,Any}()
        for condition in ("camp_meeting","outgoing","item_pending","work_wait")
            fixture=fcr_fixture();failed=NT.nt_accept_pending(fixture)
            teacher=fixture.states["npc_a"];now=failed.stamp+FC.FC_RULES.step_us
            commitment=if condition=="camp_meeting"
                row=LW.D("peer"=>"npc_b")
                get!(() -> LW.D(),teacher,"camp_trade")["meeting"]=row;row
            elseif condition=="outgoing"
                row=LW.D("addressee"=>"npc_b","expires_us"=>now+FC.FC_RULES.step_us)
                get!(() -> LW.D(),teacher,"camp_trade")["outgoing"]=row;row
            elseif condition=="item_pending"
                row=LW.D("target"=>"npc_b")
                get!(() -> LW.D(),teacher,"social")["pending"]=row;row
            else
                row=LW.D("target"=>"npc_b");teacher["configured_work_wait"]=row;row
            end
            @test !LW.configured_facial_runtime_pair_free(teacher,"npc_e",now)
            before=NT.nt_bytes(commitment)
            tick=fcr_tick!(fixture,now)
            @test fcr_episode(fixture)["status"]=="participant_busy"
            @test isempty(tick.participants) && NT.nt_bytes(commitment)==before
            @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
            if condition=="camp_meeting"
                commitment["peer"]="npc_e"
            elseif condition=="outgoing"
                commitment["addressee"]="npc_e"
            else
                commitment["target"]="npc_e"
            end
            @test LW.configured_facial_runtime_pair_free(teacher,"npc_e",now)
            commitment_records[condition]=tick
        end
        fixture=fcr_fixture();failed=NT.nt_accept_pending(fixture);now=failed.stamp+FC.FC_RULES.step_us
        @test LW.configured_facial_runtime_pair_free(fixture.states["npc_a"],"npc_e",now;items=fixture.items)
        social=LW.D("pending"=>LW.D("target"=>"npc_e"))
        @test !LW.configured_facial_runtime_pair_free(fixture.states["npc_a"],"npc_e",now;social)
        other_items=deepcopy(fixture.items)
        other_offer=deepcopy(other_items["offers"][failed.offered["offer_id"]])
        other_offer["target"]="npc_b";other_items["offers"]["fixture-third-party"]=other_offer
        @test !LW.configured_facial_runtime_pair_free(fixture.states["npc_a"],"npc_e",now;items=other_items)
        participants=LW.configured_facial_runtime_prepare!(fixture.states,fixture.w,fixture.yaw,now;
            pair_available=(actor,peer)->LW.configured_facial_runtime_pair_free(fixture.states[actor],peer,now;items=other_items),
            illumination=1.)
        @test isempty(participants) && fcr_episode(fixture)["status"]=="participant_busy"
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        FCR_EVIDENCE["third_party_commitments"]=commitment_records
    end

    @testset "pending survives save, terminal polling does not restart, and owned expiry is isolated" begin
        original=fcr_fixture();failed=NT.nt_accept_pending(original)
        initial=fcr_tick!(original,failed.stamp+FC.FC_RULES.step_us)
        resumed=NT.nt_roundtrip(original)
        original_steps=fcr_episode_steps!(original;start=initial.now+FC.FC_RULES.step_us)
        resumed_steps=fcr_episode_steps!(resumed;start=initial.now+FC.FC_RULES.step_us)
        @test original_steps==resumed_steps
        @test LW.configured_facial_runtime_snapshot(original.states)==LW.configured_facial_runtime_snapshot(resumed.states)
        for actor in LW.IDS,control in ("negotiation_repair","facial_communication")
            @test rand(deepcopy(original.states[actor][control]["loop"].rng),UInt64)==
                rand(deepcopy(resumed.states[actor][control]["loop"].rng),UInt64)
        end
        completed_id=fcr_episode(original)["id"]
        next_contact=last(original_steps).now+FC.FC_RULES.step_us
        new_failure=LW.configured_negotiation_message!(original.states["npc_e"],original.states["npc_a"],
            original.w,"decline","negotiation:runtime-new-contact",next_contact;conversation="offer:fixture-second")
        @test new_failure.status=="unexpressed"
        @test fcr_episode(original)["id"]!=completed_id
        @test fcr_episode(original)["learned_ref"]===nothing && fcr_episode(original)["first_fresh_use"]===nothing
        @test fcr_control(original,"npc_a")["rho"]==1.
        LW.configured_facial_runtime_prepare!(original.states,original.w,original.yaw,
            next_contact+FC.FC_RULES.step_us;illumination=1.)
        @test fcr_control(original,"npc_a")["rho"]==0.
        @test FC.fc_control(original)["pending"]["runtime_rho"]==0.
        @test length(fcr_control(original)["episodes"])==2
        held=fcr_fixture();NT.nt_accept_pending(held)
        face_loop=held.states["npc_a"]["facial_communication"]["loop"]
        face_loop.methods["inspect"]=LW.MethodNode(32.,face_loop.threshold,0)
        steps=fcr_episode_steps!(held)
        @test fcr_episode(held)["status"]=="deferred"
        episode_id=fcr_episode(held)["id"]
        conversation=fcr_episode(held)["conversation_key"]
        for offset in 1:3
            LW.configured_negotiation_message!(held.states["npc_e"],held.states["npc_a"],held.w,
                "accept","runtime-held:$offset",last(steps).now+offset*FC.FC_RULES.step_us;conversation)
            @test fcr_episode(held)["id"]==episode_id
            @test length(fcr_control(held)["episodes"])==1
        end
        @test fcr_control(held)["counts"]["suppressed_failure"]==3
        expired=fcr_fixture();NT.nt_accept_pending(expired)
        question_steps=fcr_episode_steps!(expired;limit=2)
        owned=expired.states["npc_e"]["negotiation_repair"]["pending"]
        unrelated=deepcopy(owned)
        unrelated["reaction"]=merge(unrelated["reaction"],(id="unrelated-runtime-question",))
        expired.states["npc_b"]["negotiation_repair"]["pending"]=unrelated
        expiry=FC.fc_control(expired)["pending"]["display"].us+LW.FACIAL_COMMUNICATION_RUNTIME_RULES.lifetime_us
        fcr_tick!(expired,expiry)
        @test fcr_episode(expired)["status"]=="conversation_expired"
        @test owned["status"]=="conversation_expired" && unrelated["status"]=="pending"
        @test NT.nt_known(expired.states["npc_e"],"accept")===nothing
        FCR_EVIDENCE["save_dedup_expiry"]=Dict("restored_steps_equal"=>true,
            "held"=>LW.configured_facial_runtime_snapshot(held.states),
            "expired"=>LW.configured_facial_runtime_snapshot(expired.states))
    end

    @testset "omitted and explicit OFF preserve normal day outputs and RNG" begin
        mktempdir() do directory
            implicit_directory=joinpath(directory,"implicit")
            explicit_directory=joinpath(directory,"explicit")
            implicit=LW.lw_day(fcr_scene(),FCR_CLOCK;FCR_KWARGS...,days=1,checkpoint_dir=implicit_directory)
            explicit=LW.lw_day(fcr_scene(;enabled=false),FCR_CLOCK;FCR_KWARGS...,days=1,checkpoint_dir=explicit_directory)
            implicit_state=fcr_saved(implicit_directory,1);explicit_state=fcr_saved(explicit_directory,1)
            fcr_equivalent(implicit,explicit,implicit_state,explicit_state)
            @test LW.configured_facial_runtime_snapshot(explicit_state[:incidental_items])===nothing
            @test all(!haskey(state,"facial_communication") for state in values(explicit_state[:incidental_items]))
            FCR_EVIDENCE["default_off"]=Dict("day_us"=>FCR_CLOCK.day_us,
                "events_bodies_resources_vocabulary_rng_equal"=>true)
        end
    end

    @testset "normal day executor records scans, cumulative snapshots and deterministic resume" begin
        mktempdir() do directory
            scene=fcr_scene(;enabled=true);base_directory=joinpath(directory,"base")
            base=LW.lw_day(scene,FCR_CLOCK;FCR_KWARGS...,days=1,checkpoint_dir=base_directory)
            checkpoint=deserialize(fcr_path(base_directory,1))
            @test base["daily"][1]["facial_communication_repair"]==
                LW.configured_facial_runtime_snapshot(checkpoint.state[:incidental_items])
            original_failed=fcr_stage_day_checkpoint!(checkpoint)
            staged_episode=LW.configured_facial_runtime_episode(checkpoint.state[:incidental_items]["npc_e"])["id"]
            fixture_path=joinpath(directory,"authored-contact-day-001.jls")
            serialize(fixture_path,checkpoint)
            full_directory=joinpath(directory,"full");resume_directory=joinpath(directory,"resume")
            full=LW.lw_day(scene,FCR_CLOCK;FCR_KWARGS...,days=2,
                resume_from=fixture_path,checkpoint_dir=full_directory)
            full_state=fcr_saved(full_directory,2)
            runtime_snapshot=LW.configured_facial_runtime_snapshot(full_state[:incidental_items])
            @test full["daily"][2]["facial_communication_repair"]==runtime_snapshot
            scans=[event for event in full["events"] if event["us"]>=FCR_CLOCK.day_us &&
                event["action"]=="scan" && startswith(something(get(event,"method",nothing),""),"facial_repair:")]
            @test !isempty(scans)
            @test any(event->get(event,"status",nothing)=="performed",scans)
            teacher_runtime=LW.configured_facial_runtime_state(full_state[:incidental_items]["npc_a"])
            @test get(teacher_runtime["counts"],"action_scan_performed",0)>0
            @test teacher_runtime["rho"]==1.
            episode=LW.configured_facial_runtime_state(full_state[:incidental_items]["npc_e"])["episodes"][staged_episode]
            @test episode["status"]=="learned" && episode["learned_word"]=="よい"
            @test episode["learned_us"]>=FCR_CLOCK.day_us
            @test original_failed.status=="unknown" && !original_failed.understood
            for actor in LW.IDS
                previous_counts=base["daily"][1]["facial_communication_repair"]["actors"][actor]["counts"]
                current_counts=runtime_snapshot["actors"][actor]["counts"]
                @test all(get(current_counts,key,0)>=amount for (key,amount) in previous_counts)
            end
            resumed=LW.lw_day(scene,FCR_CLOCK;FCR_KWARGS...,days=2,
                resume_from=fixture_path,checkpoint_dir=resume_directory)
            resumed_state=fcr_saved(resume_directory,2)
            fcr_equivalent(full,resumed,full_state,resumed_state)
            @test runtime_snapshot==LW.configured_facial_runtime_snapshot(resumed_state[:incidental_items])
            FCR_EVIDENCE["normal_day"]=Dict("day_us"=>FCR_CLOCK.day_us,"days"=>2,
                "fixture"=>"day1 saved state plus authored close contact, A-only public word example and unknown first message",
                "initial_failed_message"=>original_failed,"executed_scans"=>scans,
                "episode"=>deepcopy(episode),"day1"=>base["daily"][1]["facial_communication_repair"],
                "day2"=>runtime_snapshot,"restored_day1_to_day2_equal"=>true)
        end
    end
end

if FCR_OUTPUT_PATH!==nothing
    counts=Test.get_test_counts(FCR_TEST_RESULT)
    FCR_EVIDENCE["tests"]=Dict("passed"=>counts.passes+counts.cumulative_passes,
        "failed"=>counts.fails+counts.cumulative_fails,"errors"=>counts.errors+counts.cumulative_errors)
    for (name,test_result) in (("local_regression_tests",FC.FC_TEST_RESULT),("baseline_tests",NT.NT_TEST_RESULT))
        totals=Test.get_test_counts(test_result)
        FCR_EVIDENCE[name]=Dict("passed"=>totals.passes+totals.cumulative_passes,
            "failed"=>totals.fails+totals.cumulative_fails,"errors"=>totals.errors+totals.cumulative_errors)
    end
    FCR_EVIDENCE["completed"]=true
    FCR_EVIDENCE["scope"]="authored runtime contracts and short-clock lw_day/executor/checkpoint integration, separate from native ten-day trial"
    mkpath(dirname(FCR_OUTPUT_PATH));write(FCR_OUTPUT_PATH,JSON3.write(FCR_EVIDENCE))
end

end # module FacialCommunicationRuntimeChecks
