using Test, Serialization, JSON3, Random

# Local authored fixtures only. The existing teaching contracts run first with
# ARGS temporarily hidden, so their evidence writer cannot overwrite this run.
# Ranking replaces stochastic choice only in explicitly marked contract cases.
module FacialCommunicationChecks
using Test, Serialization, JSON3, Random
const FC_OUTPUT_PATH=isempty(ARGS) ? nothing : abspath(last(ARGS))
let caller_arguments=copy(ARGS)
    empty!(ARGS)
    try
        include("negotiation_teaching_checks.jl")
    finally
        append!(ARGS,caller_arguments)
    end
end
const NT=NegotiationTeachingChecks
const LW=NT.LW
const FC_RULES=(step_us=NT.NT_CHECK_RULES.step_us,steps=20,
    distances=(near=.75,mid=3.,far=8.),seeds=1:32)
const FC_EVIDENCE=Dict{String,Any}()
fc_control(f,actor="npc_e")=f.states[actor]["facial_communication"]
fc_questions(f)=count(row->row["event"]=="question",
    f.states["npc_e"]["negotiation_repair"]["records"])

function fc_fixture(;ranked=true,kwargs...)
    fixture=NT.nt_fixture(;kwargs...)
    for actor in LW.IDS
        LW.configured_facial_repair_setup!(fixture.states[actor],true)
    end
    if ranked
        NT.nt_ranked_teacher!(fixture)
        fc_control(fixture,"npc_a")["loop"].probabilistic=false
    end
    fixture
end

function fc_steps!(fixture;start=NT.NT_CHECK_RULES.now+2FC_RULES.step_us,rho=0.,
        attending=actor->true,illumination=1.,visual_obstacles=fixture.w.obstacles,
        lighting=nothing,limit=FC_RULES.steps,check_duplicates=true)
    records=Any[];local_rho=Float64(rho)
    initial_positions=copy(fixture.w.positions)
    for index in 0:limit-1
        now=start+index*FC_RULES.step_us
        response=LW.configured_facial_repair_step!(fixture.states["npc_e"],
            fixture.states,fixture.maps,fixture.w,fixture.yaw,now;
            rho=local_rho,attending,illumination,visual_obstacles,lighting)
        push!(records,(;now,rho=local_rho,status=response.status,
            plan=deepcopy(response.plan),learned=response.learned))
        if check_duplicates
            cached_state=NT.nt_bytes((fixture.states,fixture.maps))
            repeated=LW.configured_facial_repair_step!(fixture.states["npc_e"],
                fixture.states,fixture.maps,fixture.w,fixture.yaw,now;
                rho=local_rho,attending,illumination,visual_obstacles,lighting)
            @test repeated==response
            @test NT.nt_bytes((fixture.states,fixture.maps))==cached_state
        end
        if response.plan!==nothing
            plan=response.plan
            @test plan["action"]=="scan"
            @test plan["actor"] in LW.IDS
            fixture.yaw[plan["actor"]]=plan["yaw"]
            local_rho=Float64(get(plan,"rho",local_rho))
        end
        @test fixture.w.positions==initial_positions
        response.learned && break
        response.status in ("deferred","no_known_word","no_teacher",
            "no_meaning_evidence","idle","disabled") && break
    end
    records
end

# A visible public nod with no valid word creates an own communication ref,
# without copying a teacher ref or seeding a lexical association.
function fc_wordless_accept_ref!(fixture)
    event=(id="facial-fixture:wordless-nod",speaker="npc_a",text="",
        us=NT.NT_CHECK_RULES.now-FC_RULES.step_us)
    observed=LW.configured_negotiation_observe!(fixture.states["npc_e"],
        fixture.maps["npc_e"],fixture.w,fixture.yaw,event,
        (speaker=event.speaker,us=event.us,motion=:nod);illumination=1.)
    @test observed.status=="no_word" && !observed.learned
    @test observed.ref!==nothing
    @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
    observed.ref
end

const FC_TEST_RESULT=@testset "local facial communication and teaching contracts" begin
    @testset "numeric public face respects distance, rho and missing observations" begin
        fixture=fc_fixture();face=LW.configured_communication_face(:puzzled)
        @test keys(face)==(:brow_raise,:brow_knit,:eye_open,:mouth_curve,:mouth_open,:cheek_raise)
        @test all(feature->feature isa Real,values(face))
        @test !any(key->key in keys(face),(:style,:emotion,:concept,:intent,:ref))
        sensor_before=NT.nt_bytes((fixture.states,fixture.maps))
        records=Any[]
        for (distance,rho,status) in ((FC_RULES.distances.near,0.,"coarse"),
                (FC_RULES.distances.near,1.,"detail"),
                (FC_RULES.distances.mid,1.,"coarse"),
                (FC_RULES.distances.far,1.,"unresolved"))
            fixture.w.positions["npc_e"]=(0.,-distance)
            observed=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
                fixture.yaw,NT.NT_CHECK_RULES.now,face;rho,illumination=1.)
            @test observed["visible"] && observed["status"]==status
            @test !any(key->haskey(observed,key),("style","emotion","concept","intent","ref"))
            @test keys(observed["features"])==keys(face)
            if status=="detail"
                @test all(feature->feature!==nothing,values(observed["features"]))
            else
                @test all(isnothing,values(observed["features"]))
            end
            status=="unresolved" && @test observed["shape_deviation"]===nothing
            push!(records,Dict("distance"=>distance,"rho"=>rho,"observation"=>observed))
        end
        @test NT.nt_bytes((fixture.states,fixture.maps))==sensor_before
        fixture.w.positions["npc_e"]=(0.,-.75)
        obstacles=[LW.RDLMigrationProbe.Circle(0.,-.375,.12)]
        hidden=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            fixture.yaw,NT.NT_CHECK_RULES.now,face;rho=1.,illumination=1.,visual_obstacles=obstacles)
        @test !hidden["visible"] && hidden["status"]=="unseen"
        @test hidden["shape_deviation"]===nothing && hidden["effective_resolution"]===nothing
        @test all(isnothing,values(hidden["features"]))
        night=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            fixture.yaw,NT.NT_CHECK_RULES.now,face;rho=1.,illumination=0.)
        @test night["status"]!="detail" && all(isnothing,values(night["features"]))
        facing_records=Dict{String,Any}()
        for (facing,subject_heading) in (("back",180.),("profile",90.))
            fixture.yaw["npc_e"]=subject_heading
            observed=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
                fixture.yaw,NT.NT_CHECK_RULES.now,face;rho=1.,illumination=1.)
            @test observed["visible"] && observed["status"]=="unresolved"
            @test observed["shape_deviation"]===nothing
            @test all(isnothing,values(observed["features"]))
            facing_records[facing]=observed
        end
        fixture.yaw["npc_e"]=0.
        unknown_facing=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            180.,NT.NT_CHECK_RULES.now,face;rho=1.,illumination=1.)
        @test unknown_facing["shape_deviation"]===nothing
        @test all(isnothing,values(unknown_facing["features"]))
        scalar_front=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            180.,NT.NT_CHECK_RULES.now,face;rho=1.,illumination=1.,subject_yaw=0.)
        @test scalar_front["status"]=="detail"
        facing_records["unknown"]=unknown_facing
        facing_records["explicit_front"]=scalar_front
        for invalid_rho in (-.1,1.1,NaN,Inf,true)
            @test_throws ArgumentError LW.configured_communication_face_observe(fixture.w,
                "npc_a","npc_e",fixture.yaw,NT.NT_CHECK_RULES.now,face;rho=invalid_rho)
        end
        @test_throws ArgumentError LW.configured_communication_face(:not_a_public_face)
        @test_throws ArgumentError LW.configured_communication_face(:puzzled;intensity=NaN)
        @test_throws ArgumentError LW.configured_communication_face_observe(fixture.w,
            "npc_a","npc_e",fixture.yaw,NT.NT_CHECK_RULES.now,merge(face,(concept="accept",)))
        FC_EVIDENCE["sensor"]=Dict("distance_rho"=>records,"occluded"=>hidden,
            "night"=>night,"facing"=>facing_records)
    end

    @testset "near face is inspected before a question and fresh lexical consent" begin
        fixture=fc_fixture(;accept_word="よい")
        before_assets=NT.nt_assets(fixture);failed=NT.nt_accept_pending(fixture)
        @test failed.receipt["reason"]=="language_unexpressed"
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        @test LW.configured_social_training_ref(fixture.states["npc_e"],"accept")===nothing
        @test fc_questions(fixture)==0
        @test fixture.states["npc_e"]["negotiation_repair"]["pending"]===nothing
        pending=fc_control(fixture)["pending"]
        @test pending["phase"]=="face"
        @test keys(pending["display"])==(:id,:speaker,:us,:face)
        @test all(feature->feature isa Real,values(pending["display"].face))
        @test NT.nt_assets(fixture)==before_assets
        cached=NT.nt_bytes((fixture.states,fixture.maps))
        @test NT.nt_execute(fixture,"npc_e","item_accept",failed.stamp;
            offer_id=failed.offered["offer_id"])==failed.receipt
        @test NT.nt_bytes((fixture.states,fixture.maps))==cached
        first_steps=fc_steps!(fixture;limit=1)
        @test only(first_steps).status=="inspecting"
        @test only(first_steps).plan["rho"]==1.
        @test fc_questions(fixture)==0
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        next_time=last(first_steps).now+FC_RULES.step_us
        question_steps=fc_steps!(fixture;start=next_time,rho=1.,limit=1)
        @test only(question_steps).status=="questioned"
        @test fc_questions(fixture)==1
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        @test NT.nt_assets(fixture)==before_assets
        public_question=fixture.states["npc_e"]["negotiation_repair"]["pending"]["reaction"]
        @test !any(key->key in keys(public_question),(:concept,:intent,:ref,:style))
        teaching_steps=fc_steps!(fixture;start=last(question_steps).now+FC_RULES.step_us,rho=1.)
        @test any(row->row.learned,teaching_steps)
        @test NT.nt_known(fixture.states["npc_e"],"accept")=="よい"
        @test NT.nt_assets(fixture)==before_assets
        @test haskey(fixture.items["offers"],failed.offered["offer_id"])
        frozen=NT.nt_bytes((fixture.states,fixture.maps))
        @test NT.nt_execute(fixture,"npc_e","item_accept",failed.stamp;
            offer_id=failed.offered["offer_id"])==failed.receipt
        @test NT.nt_bytes((fixture.states,fixture.maps))==frozen
        fresh=NT.nt_execute(fixture,"npc_e","item_accept",last(teaching_steps).now+FC_RULES.step_us;
            offer_id=failed.offered["offer_id"])
        @test fresh["status"]=="exchanged"
        @test NT.nt_assets(fixture)!=before_assets
        @test LW.item_audit!(fixture.items,fixture.w)===nothing
        @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
        FC_EVIDENCE["near_flow"]=Dict("initial"=>failed.receipt,
            "steps"=>vcat(first_steps,question_steps,teaching_steps),"fresh_retry"=>fresh,
            "records"=>deepcopy(fc_control(fixture)["records"]))
    end

    @testset "own reference without a word and unknown meaning stay distinct" begin
        wordless=fc_fixture();own_ref=fc_wordless_accept_ref!(wordless)
        failed=NT.nt_accept_pending(wordless)
        @test fc_control(wordless)["pending"]["request"].form=="word_search"
        word_steps=fc_steps!(wordless)
        @test any(row->row.learned,word_steps)
        @test LW.configured_social_training_ref(wordless.states["npc_e"],"accept")==own_ref
        @test NT.nt_memory(wordless.states["npc_e"])["targets"][own_ref]["owner"]=="npc_e"
        @test NT.nt_known(wordless.states["npc_e"],"accept")=="いい"
        unknown=fc_fixture(;seed_exchange=false)
        unknown.yaw["npc_e"]=180.
        before_assets=NT.nt_assets(unknown)
        @test LW.configured_social_training_ref(unknown.states["npc_e"],"exchange")===nothing
        initial=NT.nt_offer(unknown,NT.NT_CHECK_RULES.now)
        @test initial["reason"]=="language_unknown"
        @test fc_control(unknown)["pending"]["request"].form=="meaning_question"
        @test fc_questions(unknown)==0
        # Authored local turn after the missed initial gesture: the current face
        # becomes visible; the old failed message/offer remains frozen.
        unknown.yaw["npc_e"]=0.
        meaning_steps=fc_steps!(unknown)
        @test any(row->row.learned,meaning_steps)
        @test NT.nt_known(unknown.states["npc_e"],"exchange")=="かわり"
        @test isempty(unknown.items["offers"]) && NT.nt_assets(unknown)==before_assets
        @test NT.nt_offer(unknown,NT.NT_CHECK_RULES.now)==initial
        retry=NT.nt_offer(unknown,last(meaning_steps).now+FC_RULES.step_us)
        @test retry["status"]=="offered" && NT.nt_assets(unknown)==before_assets
        FC_EVIDENCE["reference_cases"]=Dict("wordless_ref"=>own_ref,
            "word_search"=>word_steps,"meaning_question"=>meaning_steps,"fresh_offer"=>retry)
    end

    @testset "distance, occlusion, darkness and absent attention cannot grant teaching" begin
        barrier_records=Dict{String,Any}()
        for condition in ("far","mid_detail_unavailable","occluded","night","backface",
                "teacher_inattentive","learner_inattentive","learner_deaf")
            fixture=fc_fixture();failed=NT.nt_accept_pending(fixture)
            before_assets=NT.nt_assets(fixture)
            condition=="far" && (fixture.w.positions["npc_e"]=(0.,-FC_RULES.distances.far))
            condition=="mid_detail_unavailable" && (fixture.w.positions["npc_e"]=(0.,-FC_RULES.distances.mid))
            condition=="learner_deaf" && (fixture.w.hearing["npc_e"]=false)
            condition=="backface" && (fixture.yaw["npc_e"]=180.)
            obstacles=condition=="occluded" ? [LW.RDLMigrationProbe.Circle(0.,-.375,.12)] : fixture.w.obstacles
            illumination=condition=="night" ? 0. : 1.
            attending=actor->!((condition=="teacher_inattentive" && actor=="npc_a") ||
                (condition=="learner_inattentive" && actor=="npc_e"))
            steps=fc_steps!(fixture;attending,illumination,visual_obstacles=obstacles)
            @test !any(row->row.learned,steps)
            @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
            @test NT.nt_assets(fixture)==before_assets
            @test haskey(fixture.items["offers"],failed.offered["offer_id"])
            condition=="learner_deaf" || @test fc_questions(fixture)==0
            barrier_records[condition]=Dict("steps"=>steps,"questions"=>fc_questions(fixture))
        end
        FC_EVIDENCE["barriers"]=barrier_records
    end

    @testset "teacher may hold without receiving the learner's private meaning" begin
        fixture=fc_fixture();failed=NT.nt_accept_pending(fixture);assets=NT.nt_assets(fixture)
        display=fc_control(fixture)["pending"]["display"]
        observed=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            fixture.yaw,failed.stamp+FC_RULES.step_us,display.face;rho=1.,illumination=1.)
        candidates=LW.configured_facial_confirmation_candidates(fixture.states["npc_a"],
            observed,"npc_e",failed.stamp+FC_RULES.step_us)
        @test any(row->row["method"]=="hold",candidates.candidates)
        @test !any(key->haskey(observed,key),("intent","concept","ref","style"))
        # These pure candidates depend on the observer and public geometry only.
        request=fc_control(fixture)["pending"]["request"]
        fc_control(fixture)["pending"]["request"]=merge(request,(motion=:shake,))
        @test LW.configured_facial_confirmation_candidates(fixture.states["npc_a"],
            observed,"npc_e",failed.stamp+FC_RULES.step_us)==candidates
        fc_control(fixture)["pending"]["request"]=request
        face_loop=fc_control(fixture,"npc_a")["loop"]
        for candidate in candidates.candidates
            candidate["method"]=="hold" && continue
            face_loop.methods[candidate["method"]]=LW.MethodNode(32.,face_loop.threshold,0)
        end
        steps=fc_steps!(fixture;rho=1.)
        @test last(steps).status=="deferred"
        @test fc_questions(fixture)==0 && !any(row->row.learned,steps)
        @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
        @test NT.nt_assets(fixture)==assets
        control_before=NT.nt_bytes(fc_control(fixture))
        for offset in 1:3
            response=LW.configured_negotiation_message!(fixture.states["npc_e"],fixture.states["npc_a"],
                fixture.w,"accept","held-face:$offset",last(steps).now+offset*FC_RULES.step_us;
                observation_context=NT.nt_context(fixture))
            @test response.status=="unexpressed"
            @test NT.nt_bytes(fc_control(fixture))==control_before
        end
        FC_EVIDENCE["hold"]=Dict("steps"=>steps,"candidates"=>candidates,
            "repeated_failure_restarts"=>false)
        LW.configured_facial_repair_clear!(fixture.states["npc_e"])
        @test fc_control(fixture)["pending"]===nothing
        reopened=LW.configured_negotiation_message!(fixture.states["npc_e"],fixture.states["npc_a"],
            fixture.w,"accept","new-conversation-after-clear",last(steps).now+4FC_RULES.step_us;
            observation_context=NT.nt_context(fixture))
        @test reopened.status=="unexpressed"
        @test fc_control(fixture)["pending"]["phase"]=="face"
    end

    @testset "own hearing evidence excludes unheard text and ignores private outgoing status" begin
        fixture=fc_fixture();failed=NT.nt_accept_pending(fixture)
        teacher=deepcopy(fixture.states["npc_a"])
        public_face=fc_control(fixture)["pending"]["display"].face
        now=failed.stamp+FC_RULES.step_us
        observed=LW.configured_communication_face_observe(fixture.w,"npc_a","npc_e",
            fixture.yaw,now,public_face;rho=1.,illumination=1.)
        record=Dict{String,Any}("event"=>"received","peer"=>"npc_e",
            "us"=>failed.stamp,"text"=>"いい","status"=>"unheard")
        teacher["negotiation_language"]["records"]=Any[record]
        @test !LW.configured_facial_conversation_evidence(teacher,"npc_e",now)
        @test !LW.configured_facial_confirmation_candidates(teacher,observed,"npc_e",now).conversation
        record["status"]="unknown"
        @test LW.configured_facial_conversation_evidence(teacher,"npc_e",now)
        record["event"]="spoken";record["status"]="understood";record["intent"]="accept"
        before=LW.configured_facial_confirmation_candidates(teacher,observed,"npc_e",now)
        record["status"]="unheard";record["intent"]="decline"
        @test LW.configured_facial_confirmation_candidates(teacher,observed,"npc_e",now)==before
        @test before.conversation
        FC_EVIDENCE["conversation_boundary"]="unheard incoming text excluded; outgoing interpretation and private intent do not alter candidates"
    end

    @testset "active unrelated question blocks a face episode without consuming its choice RNG" begin
        fixture=fc_fixture();failed=NT.nt_accept_pending(fixture)
        @test_throws ErrorException LW.configured_facial_repair_clear!(fixture.states["npc_e"])
        unrelated=LW.configured_negotiation_repair_question!(fixture.states["npc_e"],"npc_a",
            "unrelated-local-question",failed.stamp+FC_RULES.step_us,"word_search";motion=:shake)
        @test unrelated!==nothing
        old_question=NT.nt_bytes(fixture.states["npc_e"]["negotiation_repair"])
        teacher_before=NT.nt_bytes(fc_control(fixture,"npc_a"))
        response=LW.configured_facial_repair_step!(fixture.states["npc_e"],fixture.states,
            fixture.maps,fixture.w,fixture.yaw,failed.stamp+2FC_RULES.step_us;rho=1.,illumination=1.)
        @test response.status=="repair_busy" && !response.learned
        @test NT.nt_bytes(fixture.states["npc_e"]["negotiation_repair"])==old_question
        @test NT.nt_bytes(fc_control(fixture,"npc_a"))==teacher_before
        @test fc_control(fixture)["pending"]["phase"]=="face"
        @test fc_questions(fixture)==1
        FC_EVIDENCE["busy_boundary"]="existing unrelated question retained; teacher face state and RNG unchanged; active clear rejected"
    end

    @testset "delegated teaching cannot consume a removed or substituted question" begin
        question_records=Dict{String,Any}()
        for condition in ("removed","substituted")
            fixture=fc_fixture();NT.nt_accept_pending(fixture)
            question_steps=fc_steps!(fixture;limit=2)
            @test last(question_steps).status=="questioned"
            @test fc_control(fixture)["pending"]["phase"]=="repair"
            repair_control=fixture.states["npc_e"]["negotiation_repair"]
            if condition=="removed"
                repair_control["pending"]=nothing
            else
                changed_question=deepcopy(repair_control["pending"])
                changed_question["reaction"]=merge(changed_question["reaction"],
                    (id="unrelated-replacement-question",motion=:shake,))
                repair_control["pending"]=changed_question
            end
            question_before=NT.nt_bytes(repair_control)
            teacher_before=NT.nt_bytes(fixture.states["npc_a"])
            assets_before=NT.nt_assets(fixture)
            response=LW.configured_facial_repair_step!(fixture.states["npc_e"],fixture.states,
                fixture.maps,fixture.w,fixture.yaw,last(question_steps).now+FC_RULES.step_us;
                rho=1.,illumination=1.)
            @test response.status==(condition=="removed" ? "repair_missing" : "repair_busy")
            @test !response.learned
            @test NT.nt_bytes(repair_control)==question_before
            @test NT.nt_bytes(fixture.states["npc_a"])==teacher_before
            @test NT.nt_assets(fixture)==assets_before
            @test NT.nt_known(fixture.states["npc_e"],"accept")===nothing
            question_records[condition]=response
        end
        FC_EVIDENCE["delegated_question_identity"]=question_records
    end

    @testset "disabled facial adapter preserves the original repair path" begin
        fixture=NT.nt_ranked_teacher!(NT.nt_fixture())
        @test !LW.configured_facial_repair_enabled(fixture.states["npc_e"])
        failed=NT.nt_accept_pending(fixture)
        @test fc_questions(fixture)==1
        before=NT.nt_bytes((fixture.states,fixture.maps))
        response=LW.configured_facial_repair_step!(fixture.states["npc_e"],fixture.states,
            fixture.maps,fixture.w,fixture.yaw,failed.stamp+FC_RULES.step_us;illumination=1.)
        @test response.status=="disabled" && !response.learned
        @test NT.nt_bytes((fixture.states,fixture.maps))==before
        @test any(row->row.learned,NT.nt_repair_steps!(fixture))
    end

    @testset "saved facial stage preserves steps, vocabulary, resources and RNG" begin
        original=fc_fixture();failed=NT.nt_accept_pending(original)
        resumed=NT.nt_roundtrip(original)
        original_steps=fc_steps!(original);resumed_steps=fc_steps!(resumed)
        @test original_steps==resumed_steps
        @test any(row->row.learned,original_steps)
        @test NT.nt_assets(original)==NT.nt_assets(resumed)
        for actor in LW.IDS
            @test LW.symbol_snapshot(NT.nt_memory(original.states[actor]))==
                LW.symbol_snapshot(NT.nt_memory(resumed.states[actor]))
            @test rand(deepcopy(NT.nt_memory(original.states[actor])["rng"]),UInt64)==
                rand(deepcopy(NT.nt_memory(resumed.states[actor])["rng"]),UInt64)
            for control_key in ("negotiation_repair","facial_communication")
                @test rand(deepcopy(original.states[actor][control_key]["loop"].rng),UInt64)==
                    rand(deepcopy(resumed.states[actor][control_key]["loop"].rng),UInt64)
            end
        end
        FC_EVIDENCE["save_restore"]="same steps, own vocabulary, resources and next RNG samples; each tick checked for duplicate mutation"
    end

    @testset "probabilistic seeds record outcomes without requiring teaching" begin
        seed_records=Any[]
        # Fixed before this run: one episode for every seed in 1:32, including
        # holds/failures. The restored copy verifies the same draw sequence;
        # it is not an independent trial or a retry until teaching succeeds.
        for seed in FC_RULES.seeds
            fixture=fc_fixture(;seed,ranked=false)
            before_assets=NT.nt_assets(fixture);failed=NT.nt_accept_pending(fixture)
            restored=NT.nt_roundtrip(fixture)
            steps=fc_steps!(fixture);restored_steps=fc_steps!(restored)
            @test steps==restored_steps
            @test NT.nt_assets(fixture)==before_assets
            @test NT.nt_assets(restored)==before_assets
            learned=any(row->row.learned,steps)
            old_state=NT.nt_bytes((fixture.states,fixture.maps))
            replayed=NT.nt_execute(fixture,"npc_e","item_accept",failed.stamp;
                offer_id=failed.offered["offer_id"])
            @test replayed==failed.receipt
            @test NT.nt_bytes((fixture.states,fixture.maps))==old_state
            @test NT.nt_assets(fixture)==before_assets
            fresh=nothing
            if learned
                fresh_time=last(steps).now+FC_RULES.step_us
                fresh=NT.nt_execute(fixture,"npc_e","item_accept",fresh_time;
                    offer_id=failed.offered["offer_id"])
                if fresh["status"]=="exchanged"
                    @test NT.nt_assets(fixture)!=before_assets
                else
                    @test NT.nt_assets(fixture)==before_assets
                end
                fresh_state=NT.nt_bytes((fixture.states,fixture.maps))
                fresh_assets=NT.nt_assets(fixture)
                @test NT.nt_execute(fixture,"npc_e","item_accept",fresh_time;
                    offer_id=failed.offered["offer_id"])==fresh
                @test NT.nt_bytes((fixture.states,fixture.maps))==fresh_state
                @test NT.nt_assets(fixture)==fresh_assets
                @test LW.item_audit!(fixture.items,fixture.w)===nothing
                @test LW.food_audit!(fixture.foods,fixture.w,Int[],0,fixture.stores)===nothing
            end
            push!(seed_records,Dict("seed"=>seed,"steps"=>steps,"terminal_status"=>last(steps).status,
                "learned"=>learned,"initial_receipt"=>failed.receipt,"replayed_old_receipt"=>replayed,
                "old_receipt_reapplied"=>false,"saved_replay_identical"=>true,
                "fresh_use_attempted"=>learned,"fresh_retry"=>fresh))
        end
        FC_EVIDENCE["probabilistic_seeds"]=seed_records
        FC_EVIDENCE["probabilistic_summary"]=Dict("seed_range"=>collect(FC_RULES.seeds),
            "independent_episodes"=>length(seed_records),"episodes_per_seed"=>1,
            "learned"=>count(row->row["learned"],seed_records),
            "terminal_statuses"=>Dict(status=>count(row->row["terminal_status"]==status,seed_records)
                for status in unique(row["terminal_status"] for row in seed_records)),
            "fresh_statuses"=>Dict(status=>count(row->row["fresh_retry"]!==nothing &&
                row["fresh_retry"]["status"]==status,seed_records)
                for status in unique(row["fresh_retry"]["status"] for row in seed_records if row["fresh_retry"]!==nothing)),
            "success_count_asserted"=>false)
    end
end

if FC_OUTPUT_PATH!==nothing
    counts=Test.get_test_counts(FC_TEST_RESULT)
    baseline_counts=Test.get_test_counts(NT.NT_TEST_RESULT)
    FC_EVIDENCE["tests"]=Dict("passed"=>counts.passes+counts.cumulative_passes,
        "failed"=>counts.fails+counts.cumulative_fails,"errors"=>counts.errors+counts.cumulative_errors)
    FC_EVIDENCE["baseline_tests"]=Dict("passed"=>baseline_counts.passes+baseline_counts.cumulative_passes,
        "failed"=>baseline_counts.fails+baseline_counts.cumulative_fails,
        "errors"=>baseline_counts.errors+baseline_counts.cumulative_errors)
    FC_EVIDENCE["scope"]="authored local distance/rho and facial-to-teaching contracts; no normal-loop or checkpoint connection"
    FC_EVIDENCE["completed"]=true
    mkpath(dirname(FC_OUTPUT_PATH));write(FC_OUTPUT_PATH,JSON3.write(FC_EVIDENCE))
end
end # module FacialCommunicationChecks
