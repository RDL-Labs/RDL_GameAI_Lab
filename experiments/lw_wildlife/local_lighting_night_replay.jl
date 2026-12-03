# Same daily checkpoint, current source, area illumination OFF/ON. Diagnostic
# hooks exist only in a fresh frozen copy; original state/source stay untouched.
# Usage: julia --project=. THIS_FILE BASE_RUN FRESH_OUTPUT [DAY=9]
using JSON3, Serialization, SHA, Random
length(ARGS) in (2,3) || error("BASE_RUN FRESH_OUTPUT [DAY=9]")
const experiment_base=abspath(ARGS[1])
const experiment_out=abspath(ARGS[2])
const experiment_day=length(ARGS)==3 ? parse(Int,ARGS[3]) : 9
const experiment_repo=normpath(joinpath(@__DIR__,"../.."))
ispath(experiment_out) && error("fresh output required")
experiment_day>1 || error("need preceding daily checkpoint")
mkpath(experiment_out)
const experiment_input=JSON3.read(read(joinpath(experiment_base,"input.json"),String),Dict{String,Any})
const experiment_roster=String.(experiment_input["scene"]["experimental_actor_ids"])
length(unique(experiment_roster))==length(experiment_roster)==4 || error("expected four actors")
for key in ("positions","reserve","initial_inventory","initial_inventory_kinds","initial_personal_stock")
    length(experiment_input["scene"][key])==4 || error("actor input: $key")
end
get(experiment_input["scene"]["wildlife"],"enabled",false) && error("human-only fixture expected")
write(joinpath(experiment_out,"input.json"),JSON3.write(experiment_input))
cp(@__FILE__,joinpath(experiment_out,"runner.jl"))
const experiment_source=joinpath(experiment_out,"source")
mkpath(joinpath(experiment_source,"integrations"))
cp(joinpath(experiment_repo,"src"),joinpath(experiment_source,"src"))
cp(joinpath(experiment_repo,"integrations/lightweight_julia"),joinpath(experiment_source,"integrations/lightweight_julia"))
write(joinpath(experiment_source,"src/data/lw_actor_ids.jl"),"# Frozen experimental roster.\nconst IDS="*repr(Tuple(experiment_roster))*"\n")
function experiment_source_hash(root)
    files=sort([joinpath(dir,f) for (dir,_,names) in walkdir(root) for f in names if endswith(f,".jl")])
    bytes2hex(sha256(join([relpath(f,root)*":"*bytes2hex(sha256(read(f))) for f in files],"\n")))
end
const experiment_old_hash=experiment_source_hash(joinpath(experiment_base,"source/src"))
const experiment_current_hash=experiment_source_hash(joinpath(experiment_source,"src"))
const experiment_code_path=joinpath(experiment_source,"src/lw/simulation/day.jl")
function experiment_insert(code,needle,insertion)
    length(findall(needle,code))==1 || error("nonunique observer anchor: $needle")
    replace(code,needle=>needle*insertion;count=1)
end
const NIGHT_OUTPUT=Ref("")
const NIGHT_START_US=Ref(0)
const NIGHT_POSITION_IO=Ref{IO}()
const NIGHT_ACTION_IO=Ref{IO}()
const NIGHT_OBSERVATION_IO=Ref{IO}()
const NIGHT_PREFIX_IO=Ref{IO}()
const NIGHT_STARTED_NS=Ref(UInt64(0))
const NIGHT_FINISHED_NS=Ref(UInt64(0))
const NIGHT_START_STATE=Ref{Any}()
function experiment_rng_probes(state)
    probes=Dict{String,Any}(); seen=IdDict{Any,Bool}()
    function visit(value,path)
        value isa Union{Nothing,Number,AbstractString,Symbol,Function,Module,Type} && return
        if ismutabletype(typeof(value))
            haskey(seen,value) && return
            seen[value]=true
        end
        if value isa AbstractRNG
            probes[path]=string.(rand(copy(value),UInt64,8)); return
        elseif value isa AbstractDict
            for key in sort(collect(keys(value));by=string);visit(value[key],path*"/"*string(key));end
        elseif value isa Union{AbstractArray,Tuple,NamedTuple}
            for (key,item) in pairs(value);visit(item,path*"/"*string(key));end
        else
            for key in fieldnames(typeof(value));visit(getfield(value,key),path*"/"*string(key));end
        end
    end
    visit(state,"");probes
end
function night_begin!(now,state,yaw,spec,houses,torches,physical)
    now==NIGHT_START_US[] || return
    snapshot=Dict("us"=>now,"positions"=>copy(state[:w].positions),"yaw"=>copy(yaw),
        "body"=>physical,"counts"=>deepcopy(state[:counts]),"home"=>spec.home,
        "houses"=>houses,"torches"=>torches,"rng_probes"=>experiment_rng_probes(state),
        "daylight_positions_sha256"=>bytes2hex(sha256(take!(NIGHT_PREFIX_IO[]))))
    NIGHT_START_STATE[]=snapshot
    write(joinpath(NIGHT_OUTPUT[],"night_start.json"),JSON3.write(snapshot))
    for actor in IDS
        p=state[:w].positions[actor];h=only(filter(h->h.owner==actor,houses))
        JSON3.write(NIGHT_POSITION_IO[],(us=now,actor,position=p,yaw=yaw[actor],gate="initial",
            house_inside=hypot(p[1]-h.x,p[2]-h.z)<=h.radius,camp_distance=hypot(p[1]-spec.home[1],p[2]-spec.home[2])))
        write(NIGHT_POSITION_IO[],'\n')
    end
    println("NIGHT START: ",basename(NIGHT_OUTPUT[])," positions=",JSON3.write(snapshot["positions"]))
    flush(stdout)
    NIGHT_STARTED_NS[]=time_ns()
end
function night_position!(now,actor,position,yaw,gate,house,home)
    if now<=NIGHT_START_US[]
        serialize(NIGHT_PREFIX_IO[],(now,actor,position,yaw,gate));return
    end
    JSON3.write(NIGHT_POSITION_IO[],(us=now,actor,position,yaw,gate,
        house_inside=hypot(position[1]-house.x,position[2]-house.z)<=house.radius,
        camp_distance=hypot(position[1]-home[1],position[2]-home[2])))
    write(NIGHT_POSITION_IO[],'\n')
end
function night_action!(now,actor,before,after,action,status,plan)
    now<NIGHT_START_US[] && return
    JSON3.write(NIGHT_ACTION_IO[],(us=now,actor,before,after,action,status,
        distance=hypot(after[1]-before[1],after[2]-before[2]),purpose=get(plan,"purpose_family",nothing),
        method=get(plan,"method",nothing),configured_rule=get(plan,"configured_rule",nothing),
        target=get(plan,"goal_arrival_target",get(plan,"target",nothing))))
    write(NIGHT_ACTION_IO[],'\n')
end
function night_observation!(now,actor,home,landmark,skyline,move,lateral,rho)
    now<NIGHT_START_US[] && return
    JSON3.write(NIGHT_OBSERVATION_IO[],(us=now,actor,home_visible=home!==nothing,
        shape_features=landmark===nothing ? 0 : length(get(landmark,"features",())),
        lights=landmark===nothing ? 0 : length(get(landmark,"lights",())),
        skyline_features=skyline===nothing ? 0 : length(get(skyline,"features",())),
        food_visible=length(get(move,"visible",())),obstacle_hits=lateral===nothing ? 0 : length(lateral["items"]),
        sampled_range=lateral===nothing ? nothing : get(lateral,"sampled_range",nothing),rho))
    write(NIGHT_OBSERVATION_IO[],'\n')
end
experiment_code=replace(read(experiment_code_path,String),"\r\n"=>"\n")
experiment_code=experiment_insert(experiment_code,"        now=sec*1_000_000;w.seconds=sec",
    "\n        now==NIGHT_START_US[] && night_begin!(now,@lw_capture(),yaw,spec,houses,camp_torch_objects,physical())")
experiment_code=experiment_insert(experiment_code,"        # Every actor plans from observations acquired before any actor acts.",
    "\n        for night_actor in thinking_ids\n            night_observation!(now,night_actor,homes[night_actor],landmarks===nothing ? nothing : landmarks[night_actor],skyline_views===nothing ? nothing : skyline_views[night_actor],moves[night_actor],lateral_views===nothing ? nothing : lateral_views[night_actor],get(rho_baselines,night_actor,nothing))\n        end")
experiment_code=experiment_insert(experiment_code,"            counts[a][action]=get(counts[a],action,0)+1",
    "\n            night_action!(now,a,p,w.positions[a],action,status,plan)")
experiment_code=experiment_insert(experiment_code,"        for observer_actor in IDS\n",
    "            night_position!(now+1_000_000,observer_actor,w.positions[observer_actor],yaw[observer_actor],observer_actor in capacity_sleep_ids ? \"capacity_sleep\" : observer_actor in collapsed_ids ? \"collapsed\" : observer_actor in sleeping_ids ? \"sleeping\" : observer_actor in paused_ids ? \"paused\" : observer_actor in house_paused_ids ? \"house_idle\" : \"normal\",house_by_actor[observer_actor],spec.home)\n")
experiment_code=experiment_insert(experiment_code,"        if mod(now+1_000_000,clock.day_us)==0\n",
    "            NIGHT_FINISHED_NS[]=time_ns()\n")
write(experiment_code_path,experiment_code)
include(joinpath(experiment_source,"integrations/lightweight_julia/native.jl"))
Tuple(experiment_roster)==IDS || error("actor roster not connected")
const experiment_hash=checkpoint_code_hash()
const experiment_checkpoint=joinpath(experiment_base,"checkpoints/day-"*lpad(experiment_day-1,3,'0')*".jls")
const experiment_original_identity=deepcopy(experiment_input)
delete!(experiment_original_identity["config"],"days")
function experiment_repository_head(repo)
    gitdir=joinpath(repo,".git")
    isfile(gitdir) && (gitdir=normpath(joinpath(repo,strip(replace(read(gitdir,String),"gitdir:"=>"")))))
    head=strip(read(joinpath(gitdir,"HEAD"),String))
    startswith(head,"ref: ") || return head
    ref=head[6:end];refpath=joinpath(gitdir,ref)
    isfile(refpath) && return strip(read(refpath,String))
    for row in eachline(joinpath(gitdir,"packed-refs"))
        parts=split(row);length(parts)==2 && parts[2]==ref && return parts[1]
    end
    error("cannot resolve source HEAD")
end
const experiment_conditions=(base=experiment_base,day=experiment_day,source_head=experiment_repository_head(experiment_repo),
    checkpoint_sha256=bytes2hex(sha256(read(experiment_checkpoint))),old_code_hash=experiment_old_hash,
    current_code_hash=experiment_current_hash,instrumented_code_hash=experiment_hash,actors=IDS,
    changed_scene_keys=["camp_torches=true (both)","local_lighting=off/on"],
    timing="OFF then ON, same process; one run each; observation IO included; night timer excludes start diagnostics and day-end consolidation/save",
    checkpoint_migration="Verify original input/code metadata, retain serialized state; only copy metadata is rebound to current source and explicit input changes")
write(joinpath(experiment_out,"conditions.json"),JSON3.write(experiment_conditions))
for mode in ("off","on")
    mode_out=joinpath(experiment_out,mode);mkpath(mode_out);NIGHT_OUTPUT[]=mode_out
    mode_input=deepcopy(experiment_input);mode_input["config"]["days"]=experiment_day
    mode_input["scene"]["camp_torches"]=true;mode_input["scene"]["local_lighting"]=mode=="on"
    write(joinpath(mode_out,"input.json"),JSON3.write(mode_input))
    mode_identity=deepcopy(mode_input);delete!(mode_identity["config"],"days")
    original=checkpoint_load(experiment_checkpoint,experiment_original_identity,experiment_old_hash,experiment_day)
    Set(keys(original.state[:w].positions))==Set(IDS) || error("saved roster mismatch")
    resume=joinpath(mode_out,"resume.jls")
    serialize(resume,merge(original,(code=experiment_hash,identity=mode_identity,)))
    NIGHT_START_US[]=(experiment_day-1)*mode_input["clock"]["day_us"]+mode_input["clock"]["phase_boundaries_us"][3]
    NIGHT_PREFIX_IO[]=IOBuffer();NIGHT_STARTED_NS[]=0;NIGHT_FINISHED_NS[]=0
    NIGHT_POSITION_IO[]=open(joinpath(mode_out,"positions.jsonl"),"w")
    NIGHT_ACTION_IO[]=open(joinpath(mode_out,"actions.jsonl"),"w")
    NIGHT_OBSERVATION_IO[]=open(joinpath(mode_out,"observations.jsonl"),"w")
    println("RUN ",mode," day=",experiment_day);flush(stdout)
    GC.gc()
    mode_timed=try
        @timed run_integrated(JSON3.read(JSON3.write(mode_input));resume_from=resume,checkpoint_dir=joinpath(mode_out,"checkpoints"))
    finally
        close(NIGHT_POSITION_IO[]);close(NIGHT_ACTION_IO[]);close(NIGHT_OBSERVATION_IO[])
    end
    r,summary=mode_timed.value
    mkpath(joinpath(mode_out,"run"))
    for (name,data) in (("result.json",r),("summary.json",summary))
        open(io->JSON3.write(io,data),joinpath(mode_out,"run",name),"w")
    end
    metrics=(finished=true,mode,day=experiment_day,night_start_us=NIGHT_START_US[],night_end_us=r["ended_us"],
        night_seconds=(NIGHT_FINISHED_NS[]-NIGHT_STARTED_NS[])/1e9,call_seconds=mode_timed.time,
        call_allocated_bytes=mode_timed.bytes,call_gc_seconds=mode_timed.gctime,
        end_counts=r["counts"],final_agents=r["final_agents"],
        note=experiment_conditions.timing)
    write(joinpath(mode_out,"metrics.json"),JSON3.write(metrics))
    write(joinpath(mode_out,"completed.json"),JSON3.write((finished=true,mode,day=experiment_day,night_seconds=metrics.night_seconds,call_seconds=metrics.call_seconds)))
    println("DONE ",mode," night_seconds=",metrics.night_seconds," call_seconds=",metrics.call_seconds);flush(stdout)
end
off_start=JSON3.read(read(joinpath(experiment_out,"off/night_start.json"),String))
on_start=JSON3.read(read(joinpath(experiment_out,"on/night_start.json"),String))
checks=Dict(key=>off_start[key]==on_start[key] for key in ("us","positions","yaw","body","counts","rng_probes","daylight_positions_sha256","houses","torches"))
write(joinpath(experiment_out,"completed.json"),JSON3.write((finished=true,start_checks=checks,same_night_start=all(values(checks)),
    scope="Compared listed night-start fields and all reachable RNG probes, not all internal cognitive-state keys")))
println(JSON3.write((same_night_start=all(values(checks)),checks)))
