# Local integration replay of actual disposal episodes. Frozen inputs/checkpoints
# remain untouched. Observer hooks run only in a copied source tree and stop after
# a complete tick, before any synthetic end-of-day consolidation can run.
using JSON3, Serialization, SHA, Test

length(ARGS)==3 || error("usage: disposal_loss_replay.jl BASE OUTPUT baseline|changed")
const replay_base=abspath(ARGS[1])
const replay_output=abspath(ARGS[2])
const replay_variant=ARGS[3]
replay_variant in ("baseline","changed") || error("unknown variant")
ispath(replay_output) && error("fresh output required")
mkpath(replay_output)
cp(joinpath(replay_base,"source"),joinpath(replay_output,"source"))
const replay_source=joinpath(replay_output,"source/src")
function replay_source_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names if endswith(name,".jl")])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
const replay_original_hash=replay_source_hash(replay_source)
const replay_overlays=["lw/learning/food_condition.jl","lw/simulation/day.jl"]
if replay_variant=="changed"
    for relative_path in replay_overlays
        cp(joinpath(@__DIR__,"../../src",relative_path),joinpath(replay_source,relative_path);force=true)
    end
end
const replay_behavior_hash=replay_source_hash(replay_source)
const REPLAY_END_SEC=Ref(0)
const REPLAY_START_US=Ref(0)
const REPLAY_DISPOSALS=Any[]
struct DisposalReplayFinished <: Exception
    snapshot::Any
end

function replay_food_resources(foods)
    snapshot=food_snapshot(foods)
    Dict(key=>snapshot[key] for key in ("expired_total","expired_by_kind","expired_fish","inventory","shared","personal","initial","added","consumed","salted_fish","processed_inputs","progress","work_ticks","meals","waste"))
end
function replay_actor_snapshot(state,actor)
    actor_map=state[:mb_maps][actor]
    physiology=digestion_snapshot(state[:guts][actor])
    Dict("food_conditions"=>deepcopy(get(actor_map,"food_conditions",nothing)),
        "food_desire"=>deepcopy(get(actor_map,"food_desire",nothing)),
        "fishing_method"=>deepcopy(get(get(get(actor_map,"acquisition",Dict()),"methods",Dict()),"fishing",nothing)),
        "position"=>collect(state[:w].positions[actor]),"body"=>bodydict(state[:w].bodies[actor]),
        "inventory"=>copy(state[:foods].inventory[actor]),"personal"=>copy(state[:foods].personal[actor]),
        "digestion"=>Dict(key=>physiology[key] for key in ("gut","eaten","absorbed","overflow","macronutrients","energy_residual")),
        "counts"=>deepcopy(state[:counts][actor]))
end
function replay_snapshot(state,now)
    Dict("us"=>now,"actors"=>Dict(actor=>replay_actor_snapshot(state,actor) for actor in IDS),
        "resources"=>replay_food_resources(state[:foods]),"ground"=>sum(state[:stock]),
        "consumed"=>state[:w].consumed,"initial"=>state[:initial],"replenished"=>state[:replenished],
        "events"=>[deepcopy(event) for event in state[:events] if event["us"]>=REPLAY_START_US[]])
end
function replay_disposal_observe!(stage,actor,now,plan,status,state)
    push!(REPLAY_DISPOSALS,Dict("stage"=>stage,"actor"=>actor,"us"=>now,"plan"=>deepcopy(plan),
        "status"=>status,"actor_state"=>replay_actor_snapshot(state,actor),
        "resources"=>replay_food_resources(state[:foods])))
end

function replay_insert_once(code,needle,insertion)
    length(findall(needle,code))==1 || error("observer hook anchor missing or ambiguous: $needle")
    replace(code,needle=>insertion)
end
const replay_day_path=joinpath(replay_source,"lw/simulation/day.jl")
replay_day_code=replace(read(replay_day_path,String),"\r\n"=>"\n")
replay_discard_anchor="            elseif action==\"discard_food\"\n"
replay_day_code=replay_insert_once(replay_day_code,replay_discard_anchor,replay_discard_anchor*
    "                Main.replay_disposal_observe!(\"before\",a,now,plan,nothing,@lw_capture())\n")
replay_after_anchor="            task_focus_record!(mb_maps[a][\"task_focus\"],plan,status"
replay_day_code=replay_insert_once(replay_day_code,replay_after_anchor,
    "            action==\"discard_food\" && Main.replay_disposal_observe!(\"after\",a,now,plan,status,@lw_capture())\n"*replay_after_anchor)
replay_tick_anchor="        items!==nothing && item_audit!(items,w)\n"
replay_day_code=replay_insert_once(replay_day_code,replay_tick_anchor,replay_tick_anchor*
    "        if sec+1==Main.REPLAY_END_SEC[]\n            throw(Main.DisposalReplayFinished(Main.replay_snapshot(@lw_capture(),(sec+1)*1_000_000)))\n        end\n")
write(replay_day_path,replay_day_code)
include(joinpath(replay_output,"source/integrations/lightweight_julia/native.jl"))
@assert Tuple(IDS)==("npc_a","npc_b","npc_c","npc_d")
const replay_instrumented_hash=checkpoint_code_hash()
write(joinpath(replay_output,"migration.json"),JSON3.write(Dict(
    "original_source"=>joinpath(replay_base,"source"),"original_code"=>replay_original_hash,
    "behavior_code"=>replay_behavior_hash,"instrumented_code"=>replay_instrumented_hash,
    "variant"=>replay_variant,"overlay_files"=>replay_variant=="changed" ? replay_overlays : String[],
    "observer_file"=>"lw/simulation/day.jl","ids"=>collect(IDS),
    "checkpoint_migration"=>"Validate original code and identity; serialize a new copy changing code hash only.",
    "stop"=>"After full tick physiology and resource/item audits; no final consolidation.")))

function replay_case(checkpoint_day,actor,seconds,expected_discard_offset)
    case_output=joinpath(replay_output,"day-"*lpad(string(checkpoint_day+1),3,'0'))
    mkpath(case_output)
    replay_input=JSON3.read(read(joinpath(replay_base,"input.json"),String),Dict{String,Any})
    replay_input["config"]["days"]=checkpoint_day+1
    identity=deepcopy(replay_input);delete!(identity["config"],"days")
    input_path=joinpath(case_output,"input.json")
    write(input_path,JSON3.write(replay_input))
    original_path=joinpath(replay_base,"checkpoints/day-"*lpad(string(checkpoint_day),3,'0')*".jls")
    original=checkpoint_load(original_path,identity,replay_original_hash,checkpoint_day+1)
    resume_path=joinpath(case_output,"resume.jls")
    serialize(resume_path,merge(original,(code=replay_instrumented_hash,)))
    REPLAY_START_US[]=checkpoint_day*Int(replay_input["clock"]["day_us"])
    REPLAY_END_SEC[]=div(REPLAY_START_US[],1_000_000)+seconds
    empty!(REPLAY_DISPOSALS)
    before=replay_snapshot(original.state,REPLAY_START_US[])
    after=nothing
    measured=@timed try
        native_main([joinpath(case_output,"run"),"--spec",input_path,"--resume-from",resume_path])
        error("replay did not stop at requested tick")
    catch exception
        exception isa DisposalReplayFinished || rethrow()
        after=exception.snapshot
    end
    observed_discards=filter(event->event["actor"]==actor && event["action"]=="discard_food" && event["status"]=="discarded",after["events"])
    @testset "day $(checkpoint_day+1) actual integration disposal" begin
        @test length(observed_discards)==1
        @test only(observed_discards)["us"]==REPLAY_START_US[]+expected_discard_offset*1_000_000
        @test after["us"]==REPLAY_END_SEC[]*1_000_000
        @test all(abs(row["digestion"]["energy_residual"])<1e-6 for row in values(after["actors"]))
        @test after["resources"]["waste"]["counts"][6]-before["resources"]["waste"]["counts"][6]==1
    end
    report=Dict("variant"=>replay_variant,"checkpoint_day"=>checkpoint_day,"actor"=>actor,
        "simulated_seconds"=>seconds,"elapsed_seconds"=>measured.time,"allocated_bytes"=>measured.bytes,
        "gc_seconds"=>measured.gctime,"compilation_included"=>true,
        "original_checkpoint_sha256"=>bytes2hex(sha256(read(original_path))),
        "before"=>before,"after"=>after,"disposals"=>copy(REPLAY_DISPOSALS))
    write(joinpath(case_output,"audit.json"),JSON3.write(report))
    summary=Dict("day"=>checkpoint_day+1,"actor"=>actor,"simulated_seconds"=>seconds,
        "elapsed_seconds"=>measured.time,"discard_count"=>length(observed_discards),
        "storage_before"=>before["actors"][actor]["food_conditions"]["storage"],
        "storage_after"=>after["actors"][actor]["food_conditions"]["storage"])
    println(JSON3.write(summary));flush(stdout)
    summary
end
const replay_summaries=Any[]
for replay_case_args in ((18,"npc_a",120,9),(22,"npc_b",1444,1434),(26,"npc_a",120,9))
    push!(replay_summaries,replay_case(replay_case_args...))
    GC.gc()
end
write(joinpath(replay_output,"completed.json"),JSON3.write(Dict("variant"=>replay_variant,"cases"=>replay_summaries)))
