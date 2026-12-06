# Reproduce the actual day-40 E acceptance attempt from the original day-39
# checkpoint. Instrumentation belongs only to a fresh source copy; no initial
# vocabulary, inventory, positions, decisions, or RNG are changed. Stop before
# the selected executor call and before day-end API meetings.
using JSON3, Serialization, SHA, Test

const ACCEPT_CAPTURE_US=674313000000
const ACCEPT_CAPTURE_CONTEXT=Ref{Any}(nothing)
struct AcceptAttemptCaptured <: Exception
    fixture::Any
end

function accept_source_hash(root)
    files=sort([joinpath(dir,file) for (dir,_,names) in walkdir(root) for file in names if endswith(file,".jl")])
    bytes2hex(sha256(join([relpath(file,root)*":"*bytes2hex(sha256(read(file))) for file in files],"\n")))
end
accept_file_hash(path)=bytes2hex(sha256(read(path)))

function newcomer_load_checkpoint(path,identity,code,days,fresh;kwargs...)
    capture=ACCEPT_CAPTURE_CONTEXT[]
    abspath(path)==capture.checkpoint || error("unexpected source checkpoint")
    accept_file_hash(path)==capture.checkpoint_hash || error("original checkpoint changed")
    code==capture.instrumented_hash || error("instrumented source changed")
    checkpoint_load(path,identity,capture.original_hash,days)
end
newcomer_preflight_stop!(args...)=nothing

function accept_capture_fixture(actor,op,action,now,plan,items,foods,w,stores,home,states,maps,relations,
        yaw,illumination,lighting,obstacles,thinking_ids,sleeping_ids,collapsed_ids,clock)
    now==ACCEPT_CAPTURE_US && actor=="npc_e" || return nothing
    action=="item_accept" || error("actual E choice no longer matches recorded acceptance")
    throw(AcceptAttemptCaptured((;actor,op,action,now,plan,items,foods,w,stores,home,states,maps,relations,
        yaw,illumination,lighting,obstacles,thinking_ids,sleeping_ids,collapsed_ids,clock)))
end

function accept_capture(base,output)
    ispath(output) && error("fresh output required")
    checkpoint=joinpath(base,"checkpoints/day-039.jls")
    isfile(checkpoint) || error("original day-39 checkpoint missing")
    source=joinpath(base,"source");original_hash=accept_source_hash(joinpath(source,"src"))
    checkpoint_hash=accept_file_hash(checkpoint)
    mkpath(output);cp(source,joinpath(output,"source"))
    input=JSON3.read(read(joinpath(base,"input.json"),String),Dict{String,Any})
    input["config"]["days"]=40
    write(joinpath(output,"input.json"),JSON3.write(input))
    path=joinpath(output,"source/src/lw/simulation/day.jl")
    code=replace(read(path,String),"\r\n"=>"\n")
    anchor="            elseif action in ITEM_ACTIONS\n"
    length(findall(anchor,code))==1 || error("executor hook anchor missing/ambiguous")
    code=replace(code,anchor=>anchor*"                Main.accept_capture_fixture(a,op,action,now,plan,items,shared_stores ? nothing : foods,w,stores,spec.home,incidental_items,mb_maps,relations,yaw,visual_illumination,local_lighting,high,thinking_ids,sleeping_ids,collapsed_ids,clock)\n")
    tick_anchor="        now=sec*1_000_000;w.seconds=sec\n"
    length(findall(tick_anchor,code))==1 || error("time guard anchor missing/ambiguous")
    code=replace(code,tick_anchor=>tick_anchor*"        now>Main.ACCEPT_CAPTURE_US && error(\"expected acceptance attempt was not captured\")\n")
    write(path,code)
    instrumented_hash=accept_source_hash(joinpath(output,"source/src"))
    ACCEPT_CAPTURE_CONTEXT[]=(;checkpoint=abspath(checkpoint),checkpoint_hash,original_hash,instrumented_hash)
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    fixture=nothing
    measured=@timed try
        Base.invokelatest(Base.invokelatest(getglobal,Main,:native_main),[joinpath(output,"run"),"--spec",joinpath(output,"input.json"),"--resume-from",checkpoint])
        error("capture did not stop")
    catch exception
        exception isa AcceptAttemptCaptured || rethrow()
        fixture=exception.fixture
    end
    fixture===nothing && error("missing fixture")
    fixture_path=joinpath(output,"accept-before.jls")
    serialize(fixture_path,fixture) # Preserve all aliases in one graph.
    baseline=Base.invokelatest(Base.invokelatest(getglobal,Main,:configured_negotiation_execute!),fixture.items,fixture.foods,fixture.w,
        fixture.stores,fixture.home,fixture.states,fixture.actor,fixture.op,fixture.action,fixture.now;
        attending=peer->!(peer in fixture.sleeping_ids || peer in fixture.collapsed_ids),
        observation_context=(;states=fixture.states,maps=fixture.maps,yaw=fixture.yaw,
            attending=peer->peer in fixture.thinking_ids,illumination=fixture.illumination,
            lighting=fixture.lighting,visual_obstacles=fixture.obstacles),
        future_agreement_id=get(fixture.plan,"future_agreement_id",nothing),
        item_id=get(fixture.plan,"item_id",0),target=get(fixture.plan,"target",nothing),
        offer_id=get(fixture.plan,"offer_id",nothing),
        give_items=get(fixture.plan,"give_items",Int[]),want_items=get(fixture.plan,"want_items",Int[]),
        give_food=get(fixture.plan,"give_food",[0,0,0,0]),want_food=get(fixture.plan,"want_food",[0,0,0,0]))
    @test baseline["reason"]=="language_unexpressed"
    @test baseline["status"]=="unavailable"
    @test fixture.now==ACCEPT_CAPTURE_US
    @test accept_file_hash(checkpoint)==checkpoint_hash
    @test accept_source_hash(joinpath(source,"src"))==original_hash
    offer=fixture.items["offers"][fixture.plan["offer_id"]]
    speech=fixture.states["npc_e"]["negotiation_language"]["records"]
    received=filter(row->row["event"]=="received" && row["us"]==ACCEPT_CAPTURE_US-1_000_000,speech)
    @test length(received)==1
    @test only(received)["peer"]=="npc_c" && only(received)["text"]=="かわり"
    @test only(received)["status"]=="interpreted"
    report=Dict("base"=>base,"checkpoint"=>checkpoint,"checkpoint_sha256"=>checkpoint_hash,
        "original_source_hash"=>original_hash,"instrumented_source_hash"=>instrumented_hash,
        "capture_us"=>fixture.now,"day"=>40,"day_second"=>393,"actor"=>fixture.actor,
        "fixture"=>fixture_path,"fixture_sha256"=>accept_file_hash(fixture_path),
        "seconds_including_compilation"=>measured.time,"allocated_bytes"=>measured.bytes,"gc_seconds"=>measured.gctime,
        "selected_plan"=>fixture.plan,"received_offer_speech"=>only(received),"offer"=>offer,
        "positions"=>fixture.w.positions,"yaw"=>fixture.yaw,"thinking_ids"=>fixture.thinking_ids,
        "sleeping_ids"=>fixture.sleeping_ids,"collapsed_ids"=>fixture.collapsed_ids,
        "baseline_receipt"=>baseline,"checkpoint_input_code_version_validated"=>true,
        "note"=>"Exact original checkpoint read once. No reserialization before replay. Captured before actual chosen E executor call; original source/input/checkpoint unchanged; no API call or day-end consolidation.")
    write(joinpath(output,"capture.json"),JSON3.write(report))
    println(JSON3.write(Dict("captured"=>true,"us"=>fixture.now,"reason"=>baseline["reason"],"seconds"=>measured.time,"output"=>output)))
end

accept_latest(name,args...;kwargs...)=Base.invokelatest(Base.invokelatest(getglobal,Main,name),args...;kwargs...)
function accept_known(state,concept)
    ref=accept_latest(:configured_social_training_ref,state,concept)
    ref===nothing ? nothing : accept_latest(:configured_symbol_mb_known_expression,state,ref)
end
function accept_assets(fixture)
    (items=deepcopy(fixture.items),personal=deepcopy(fixture.foods.personal),
        held=deepcopy(fixture.foods.inventory),inventory=copy(fixture.w.inventory),stores=copy(fixture.stores))
end
function accept_execute_fixture!(fixture,now;op=fixture.op)
    accept_latest(:configured_negotiation_execute!,fixture.items,fixture.foods,fixture.w,
        fixture.stores,fixture.home,fixture.states,fixture.actor,op,fixture.action,now;
        attending=peer->!(peer in fixture.sleeping_ids || peer in fixture.collapsed_ids),
        observation_context=(;states=fixture.states,maps=fixture.maps,yaw=fixture.yaw,
            attending=peer->peer in fixture.thinking_ids,illumination=fixture.illumination,
            lighting=fixture.lighting,visual_obstacles=fixture.obstacles),
        future_agreement_id=get(fixture.plan,"future_agreement_id",nothing),
        item_id=get(fixture.plan,"item_id",0),target=get(fixture.plan,"target",nothing),
        offer_id=get(fixture.plan,"offer_id",nothing),
        give_items=get(fixture.plan,"give_items",Int[]),want_items=get(fixture.plan,"want_items",Int[]),
        give_food=get(fixture.plan,"give_food",[0,0,0,0]),want_food=get(fixture.plan,"want_food",[0,0,0,0]))
end

function accept_compare(capture,output)
    ispath(output) && error("fresh comparison output required")
    metadata=JSON3.read(read(joinpath(capture,"capture.json"),String),Dict{String,Any})
    fixture_path=joinpath(capture,"accept-before.jls")
    accept_file_hash(fixture_path)==metadata["fixture_sha256"] || error("capture fixture changed")
    accept_source_hash(joinpath(capture,"source/src"))==metadata["instrumented_source_hash"] || error("capture source changed")
    mkpath(output);cp(joinpath(capture,"source"),joinpath(output,"source"))
    repo=normpath(joinpath(@__DIR__,"../.."))
    overlays=("src/lw/configured_paths/negotiation_language.jl","src/lw/configured_paths/negotiation_teaching.jl",
        "src/lw/configured_paths/communication_expression.jl","src/lw/configured_paths/facial_communication_repair.jl")
    for file in overlays
        cp(joinpath(repo,file),joinpath(output,"source",file);force=true)
    end
    include(joinpath(output,"source/integrations/lightweight_julia/native.jl"))
    baseline=Base.invokelatest(deserialize,fixture_path)
    baseline_assets=accept_assets(baseline)
    baseline_receipt=accept_execute_fixture!(baseline,baseline.now)
    @test baseline_receipt==metadata["baseline_receipt"]
    @test accept_assets(baseline)==baseline_assets
    @test accept_known(baseline.states["npc_e"],"accept")===nothing
    fixture=Base.invokelatest(deserialize,fixture_path)
    original_positions=copy(fixture.w.positions)
    original_yaw=copy(fixture.yaw)
    original_assets=accept_assets(fixture)
    for actor in ("npc_c","npc_e")
        accept_latest(:configured_negotiation_repair_setup!,fixture.states[actor],true)
    end
    @test accept_known(fixture.states["npc_e"],"accept")===nothing
    teacher_word=accept_known(fixture.states["npc_c"],"accept")
    @test teacher_word!==nothing
    failed=accept_execute_fixture!(fixture,fixture.now)
    @test failed==baseline_receipt
    @test fixture.states["npc_e"]["negotiation_repair"]["pending"]!==nothing
    reaction=deepcopy(fixture.states["npc_e"]["negotiation_repair"]["pending"]["reaction"])
    @test reaction.form=="word_search" && reaction.motion==:nod
    @test !hasproperty(reaction,:intent) && !hasproperty(reaction,:ref)
    steps=Any[];learned=false;final_us=fixture.now
    # A local, bounded contact experiment: only the staged scans and teaching
    # steps run. Other life/physiology is held. Attention is the captured actual
    # thinking roster, not all-true; positions, inventory and teacher seed stay.
    for index in 1:12
        final_us=fixture.now+index*1_000_000
        step=accept_latest(:configured_negotiation_repair_step!,fixture.states["npc_e"],fixture.states,
            fixture.maps,fixture.w,fixture.yaw,final_us;
            attending=actor->actor in fixture.thinking_ids,illumination=fixture.illumination,
            visual_obstacles=fixture.obstacles,lighting=fixture.lighting,relations=fixture.relations)
        if step.plan!==nothing
            step.plan["action"]=="scan" || error("unexpected teaching local action")
            fixture.yaw[step.plan["actor"]]=step.plan["yaw"]
        end
        push!(steps,Dict("us"=>final_us,"status"=>step.status,"plan"=>step.plan,
            "learned"=>step.learned,"yaw"=>copy(fixture.yaw)))
        learned=step.learned
        step.status in ("orienting","teaching_selected","pending") || break
    end
    @test accept_assets(fixture)==original_assets # Teaching never transfers anything.
    @test fixture.w.positions==original_positions
    failed_source="negotiation:"*fixture.actor*":"*fixture.op
    cached_message=fixture.states["npc_e"]["negotiation_language"]["messages"][failed_source*":npc_c"]
    @test !cached_message["result"].understood && cached_message["result"].status=="unexpressed"
    new_receipt=nothing
    if learned
        @test accept_known(fixture.states["npc_e"],"accept")==teacher_word
        retry_us=final_us+1_000_000
        @test retry_us<fixture.items["offers"][fixture.plan["offer_id"]]["expires_us"]
        # This is an explicit local retry of the response actually selected in
        # the captured run, not a claim of new autonomous planner selection.
        new_receipt=accept_execute_fixture!(fixture,retry_us;op="local-expression-retry:$retry_us:npc_e")
        @test new_receipt["status"]=="exchanged"
        @test accept_latest(:item_audit!,fixture.items,fixture.w)===nothing
        @test !cached_message["result"].understood && cached_message["result"].status=="unexpressed"
    end
    report=Dict("capture"=>capture,"fixture_sha256"=>metadata["fixture_sha256"],
        "overlay_hashes"=>Dict(file=>accept_file_hash(joinpath(output,"source",file)) for file in overlays),
        "baseline_receipt"=>baseline_receipt,"first_repair_enabled_receipt"=>failed,
        "public_reaction"=>reaction,"steps"=>steps,"learned"=>learned,"teacher_word"=>teacher_word,
        "learner_word"=>accept_known(fixture.states["npc_e"],"accept"),"positions"=>original_positions,
        "original_yaw"=>original_yaw,"thinking_ids"=>fixture.thinking_ids,
        "learner_repair"=>fixture.states["npc_e"]["negotiation_repair"]["records"],
        "teacher_repair"=>fixture.states["npc_c"]["negotiation_repair"]["records"],
        "learner_speech"=>[row for row in fixture.states["npc_e"]["negotiation_language"]["records"] if row["us"]>=fixture.now],
        "learner_observation"=>[row for row in fixture.states["npc_e"]["negotiation_observation"]["records"] if row["us"]>=fixture.now],
        "new_response_receipt"=>new_receipt,"original_failure_unchanged"=>true,
        "teaching_assets_unchanged"=>true,"positions_unchanged"=>true,
        "assets_before"=>Dict("personal"=>original_assets.personal,"held"=>original_assets.held),
        "assets_after"=>Dict("personal"=>fixture.foods.personal,"held"=>fixture.foods.inventory),
        "limitations"=>["Captured full LW up to E's actually selected response; after capture only local contact steps, not all-world or physiology ticks.",
            "Joint-attention scans and held question posture are declared provisional scaffolds, not autonomous attentional planning.",
            "Captured teacher seed and relationship are used once; no forced teach choice or seed search.",
            "New acceptance is an explicit retry of the response selected in the original scene; not a long-run behavioral result."])
    write(joinpath(output,"comparison.json"),JSON3.write(report))
    println(JSON3.write(Dict("learned"=>learned,"word"=>report["learner_word"],
        "steps"=>[row["status"] for row in steps],"new_status"=>new_receipt===nothing ? nothing : new_receipt["status"],"output"=>output)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("usage: newcomer_accept_teaching_local.jl --capture ORIGINAL_RUN FRESH_OUTPUT | --compare CAPTURE FRESH_OUTPUT")
    if ARGS[1]=="--capture"
        accept_capture(abspath(ARGS[2]),abspath(ARGS[3]))
    elseif ARGS[1]=="--compare"
        accept_compare(abspath(ARGS[2]),abspath(ARGS[3]))
    else
        error("unknown mode")
    end
end
