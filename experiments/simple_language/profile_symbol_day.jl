# Diagnostic replay only. Existing frozen source/checkpoint remain untouched.
# Usage: julia --project=. profile_symbol_day.jl BASE DAY FRESH_OUTPUT
using JSON3, Serialization, Profile
length(ARGS)==3 || error("usage: BASE DAY FRESH_OUTPUT")
const SP_BASE=abspath(ARGS[1]);const SP_DAY=parse(Int,ARGS[2]);const SP_OUT=abspath(ARGS[3])
SP_DAY>1 || error("a preceding daily checkpoint is required")
ispath(SP_OUT) && error("fresh output required")
mkpath(SP_OUT);cp(@__FILE__,joinpath(SP_OUT,"runner.jl"))
include(joinpath(SP_BASE,"source/integrations/lightweight_julia/native.jl"))

# High-level entry points plus the suspected repeated lookup. Inclusive labels
# overlap; union_seconds counts outermost instrumented calls only. Timers do not
# change any simulation object or consume RNG. This is a one-thread diagnostic.
Threads.nthreads()==1 || error("nested diagnostic timers require one thread")
const SP_NAMES=[
    :configured_symbol_requested_runtime_prepare!,:configured_symbol_requested_runtime_frame,
    :configured_symbol_requested_runtime_finish!,:configured_symbol_requested_runtime_plan!,
    :configured_symbol_mb_sync_food!,:configured_symbol_mb_word!,:configured_symbol_mb_kind!,
    :configured_symbol_mb_observation!,:configured_symbol_mb_sleep!,:configured_symbol_mb_snapshot,
    :configured_symbol_requested_runtime_snapshot,:configured_symbol_requested_runtime_actor_snapshot,
    :configured_symbol_requested_runtime_repair_snapshot,
    :symbol_name!,:symbol_distribution,:symbol_expression_distribution,:symbol_snapshot,
    :configured_alphabet_encode_call!,:configured_alphabet_decode_call,
    :configured_alphabet_reply_projection!,:configured_alphabet_sell_reply!,
    :configured_alphabet_teacher_emit!,:configured_alphabet_teacher_observe!,
    :configured_alphabet_snapshot]
const SP_CALLS=zeros(Int,length(SP_NAMES));const SP_NS=zeros(UInt64,length(SP_NAMES))
const SP_DEPTH=Ref(0);const SP_UNION_NS=Ref(UInt64(0));const SP_PHASE=Ref(1)
const SP_PHASE_NAMES=("setup_and_restore","ticks","daily_snapshot","terminal_summary")
const SP_PHASE_UNION_NS=zeros(UInt64,4)
const SP_TIMES=Dict{String,Float64}();const SP_TICKS=Ref(0);const SP_START=Ref(UInt64(0))
const SP_GATE_COUNTS=Dict{String,Int}()
function symbol_profile_enter(index)
    SP_CALLS[index]+=1;SP_DEPTH[]+=1
    (time_ns(),SP_PHASE[])
end
function symbol_profile_leave(index,stamp)
    elapsed=time_ns()-stamp[1];SP_NS[index]+=elapsed;SP_DEPTH[]-=1
    if SP_DEPTH[]==0
        SP_UNION_NS[]+=elapsed;SP_PHASE_UNION_NS[stamp[2]]+=elapsed
    end
    nothing
end
function symbol_profile_tick!(thinking,sleeping,paused,house_paused,focused,collapsed)
    SP_TICKS[]+=1
    SP_TICKS[]==1 && (SP_START[]=time_ns())
    SP_PHASE[]=2
    for (label,ids) in (("thinking",thinking),("sleeping",sleeping),("paused",paused),
            ("house_paused",house_paused),("focused",focused),("collapsed",collapsed))
        for actor in ids
            key=label*":"*actor;SP_GATE_COUNTS[key]=get(SP_GATE_COUNTS,key,0)+1
        end
    end
    nothing
end
function symbol_profile_day_end!()
    SP_TIMES["tick_loop_through_daily_snapshot_seconds"]=(time_ns()-SP_START[])/1e9
    SP_PHASE[]=4
    nothing
end
function symbol_profile_signature_name(signature)
    signature isa Expr || return nothing
    signature.head in (:where,:(::)) && return symbol_profile_signature_name(signature.args[1])
    signature.head==:call || return nothing
    signature.args[1] isa Symbol ? signature.args[1] : nothing
end
const SP_INSTALLED=Dict{String,Int}()
for (dir,_,files) in walkdir(joinpath(SP_BASE,"source/src/lw")),file in files
    endswith(file,".jl") || continue
    file_path=joinpath(dir,file)
    occursin(r"(symbol|alphabet)",file) || continue
    parsed=Meta.parseall(read(file_path,String);filename=file_path)
    for expression in parsed.args
        expression isa Expr && expression.head==:function || continue
        function_name=symbol_profile_signature_name(expression.args[1])
        index=findfirst(==(function_name),SP_NAMES);index===nothing && continue
        original_body=expression.args[2];stamp=gensym(:symbol_profile_stamp)
        expression.args[2]=quote
            local $stamp=Main.symbol_profile_enter($index)
            try
                $original_body
            finally
                Main.symbol_profile_leave($index,$stamp)
            end
        end
        Core.eval(Main,expression)
        SP_INSTALLED[string(function_name)]=get(SP_INSTALLED,string(function_name),0)+1
    end
end
all(name->haskey(SP_INSTALLED,string(name)),SP_NAMES) || error("missing instrumentation: "*
    join(string.(filter(name->!haskey(SP_INSTALLED,string(name)),SP_NAMES)),","))

function symbol_profile_once(source,before,after)
    count(before,source)==1 || error("anchor mismatch: "*before)
    replace(source,before=>after)
end
const SP_DAY_FILE=joinpath(SP_BASE,"source/src/lw/simulation/day.jl")
profile_source=replace(replace(read(SP_DAY_FILE,String),"\r\n"=>"\n"),r"(?m)^include.*\n"=>"")
gate_anchor="thinking_ids=Tuple(a for a in IDS if !(a in paused_ids) && !(a in house_paused_ids) && !(a in sleeping_ids) && !(a in collapsed_ids) && !(a in focused_ids))"
profile_source=symbol_profile_once(profile_source,gate_anchor,gate_anchor*
    ";Main.symbol_profile_tick!(thinking_ids,sleeping_ids,paused_ids,house_paused_ids,focused_ids,collapsed_ids)")
daily_anchor="if mod(now+1_000_000,clock.day_us)==0"
profile_source=symbol_profile_once(profile_source,daily_anchor,daily_anchor*
    "\n Main.SP_PHASE[]=3;symbol_profile_daily_start=time_ns()")
save_anchor="checkpoint_dir!==nothing && checkpoint_save(checkpoint_dir,length(daily),@lw_capture(),checkpoint_identity,checkpoint_code)"
profile_source=symbol_profile_once(profile_source,save_anchor,save_anchor*
    ";Main.SP_TIMES[\"daily_snapshot_seconds\"]=(time_ns()-symbol_profile_daily_start)/1e9;Main.symbol_profile_day_end!()")
write(joinpath(SP_OUT,"instrumented_day.jl"),profile_source)
Base.include_string(Main,profile_source,SP_DAY_FILE)
profile_input=JSON3.read(read(joinpath(SP_BASE,"input.json"),String),Dict{String,Any})
profile_input["config"]["days"]=SP_DAY
const SP_INPUT=JSON3.read(JSON3.write(profile_input))
const SP_CHECKPOINT=joinpath(SP_BASE,"checkpoints/day-"*lpad(SP_DAY-1,3,'0')*".jls")
write(joinpath(SP_OUT,"input.json"),JSON3.write(SP_INPUT))
write(joinpath(SP_OUT,"instrumentation.json"),JSON3.write((functions=SP_INSTALLED,
    phase_names=SP_PHASE_NAMES,note="Nested inclusive timers, union of outermost calls; no checkpoint/JSON output inside timed replay. Frozen files unchanged.")))

println("full-day warmup from checkpoint day ",SP_DAY-1);flush(stdout)
profile_warm=@timed run_integrated(SP_INPUT;resume_from=SP_CHECKPOINT)
write(joinpath(SP_OUT,"warmup.json"),JSON3.write((seconds=profile_warm.time,bytes=profile_warm.bytes,
    gc_seconds=profile_warm.gctime,compile_seconds=profile_warm.compile_time,ticks=SP_TICKS[])))
profile_warm=nothing
fill!(SP_CALLS,0);fill!(SP_NS,0);fill!(SP_PHASE_UNION_NS,0);SP_UNION_NS[]=0
SP_DEPTH[]=0;SP_PHASE[]=1;SP_TICKS[]=0;empty!(SP_TIMES);empty!(SP_GATE_COUNTS)
GC.gc();Profile.init(n=20_000_000,delay=.005);Profile.clear()
println("measuring same restored day ",SP_DAY);flush(stdout)
Profile.start_timer()
profile_measurement=@timed try
    run_integrated(SP_INPUT;resume_from=SP_CHECKPOINT)
finally
    Profile.stop_timer()
end
profile_result,profile_summary=profile_measurement.value
serialize(joinpath(SP_OUT,"cpu-profile.jls"),Profile.retrieve())
for format in (:flat,:tree)
    open(joinpath(SP_OUT,"cpu-"*string(format)*".txt"),"w") do io
        Profile.print(IOContext(io,:displaysize=>(10000,500));format,sortedby=:count,mincount=5)
    end
end
profile_metrics=(day=SP_DAY,checkpoint_day=SP_DAY-1,julia=string(VERSION),threads=Threads.nthreads(),
    call_seconds=profile_measurement.time,allocated_bytes=profile_measurement.bytes,
    gc_seconds=profile_measurement.gctime,compile_seconds=profile_measurement.compile_time,
    times=copy(SP_TIMES),ticks=SP_TICKS[],gate_actor_ticks=copy(SP_GATE_COUNTS),
    symbol_union_seconds=SP_UNION_NS[]/1e9,
    symbol_union_by_phase=Dict(SP_PHASE_NAMES[i]=>SP_PHASE_UNION_NS[i]/1e9 for i in eachindex(SP_PHASE_NAMES)),
    symbol_inclusive=[(name=string(SP_NAMES[i]),calls=SP_CALLS[i],seconds=SP_NS[i]/1e9) for i in eachindex(SP_NAMES)],
    sample_interval_seconds=.005,warmup="full same day, then reload same checkpoint",
    storage="checkpoint and result JSON writes excluded; restoration and final summary included",
    limitations="Instrumented union includes helper overhead and nested child work; inclusive labels overlap. This is direct cost attribution, not a language-OFF counterfactual. Per-function allocations not measured.")
write(joinpath(SP_OUT,"metrics.json"),JSON3.write(profile_metrics))

const SP_WALL_PATHS=(
    r"^/social_relationships/[^/]+/gradient_maps/records/\d+/deliberation/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/records/\d+/seconds$",
    r"^/social_relationships/[^/]+/aid_deliberation/seconds_total$",
    r"^/social_relationships/[^/]+/aid_deliberation/receipts/[^/]+/selected/aid_deliberation_trace/seconds$")
const SP_DIFFERENCES=Any[]
function symbol_profile_compare(actual,expected,path="")
    if any(pattern->occursin(pattern,path),SP_WALL_PATHS)
        actual==expected || push!(SP_DIFFERENCES,(path=path,expected=expected,actual=actual,excluded=true))
        return true
    elseif actual isa AbstractDict && expected isa AbstractDict
        Set(keys(actual))==Set(keys(expected)) || (push!(SP_DIFFERENCES,(path=path,kind="keys",excluded=false));return false)
        return all([symbol_profile_compare(actual[key],expected[key],path*"/"*string(key)) for key in keys(expected)])
    elseif actual isa AbstractVector && expected isa AbstractVector
        length(actual)==length(expected) || (push!(SP_DIFFERENCES,(path=path,kind="length",excluded=false));return false)
        return all([symbol_profile_compare(actual[i],expected[i],path*"/"*string(i)) for i in eachindex(expected)])
    end
    actual==expected && return true
    push!(SP_DIFFERENCES,(path=path,kind="value",excluded=false));false
end
profile_baseline=JSON3.read(read(joinpath(SP_BASE,"run/result.json"),String),Dict{String,Any})
profile_actual=JSON3.read(JSON3.write(profile_result),Dict{String,Any})
profile_day_end=SP_DAY*Int(profile_input["clock"]["day_us"])
profile_checks=Dict("days_completed"=>length(profile_actual["daily"])==SP_DAY,
    "ticks"=>SP_TICKS[]==div(Int(profile_input["clock"]["day_us"]),1_000_000),
    "timer_depth_zero"=>SP_DEPTH[]==0,
    "full_daily_excluding_declared_host_timings"=>symbol_profile_compare(profile_actual["daily"][SP_DAY],profile_baseline["daily"][SP_DAY]),
    "all_events_through_day"=>profile_actual["events"]==[e for e in profile_baseline["events"] if e["us"]<profile_day_end])
for key in ("counts","physical","home_activity","sleep","incidental_items")
    profile_checks["daily_"*key]=profile_actual["daily"][SP_DAY][key]==profile_baseline["daily"][SP_DAY][key]
end
profile_verification=(checks=profile_checks,verified=all(values(profile_checks)),
    raw_full_daily_matches=profile_actual["daily"][SP_DAY]==profile_baseline["daily"][SP_DAY],
    differences=SP_DIFFERENCES,excluded_path_patterns=string.(SP_WALL_PATHS),
    scope="All daily JSON keys and complete event history; declared host aid timings excluded. No full internal-state/RNG comparison.")
write(joinpath(SP_OUT,"verification.json"),JSON3.write(profile_verification))
all(values(profile_checks)) || error("replay mismatch; inspect verification.json")
write(joinpath(SP_OUT,"completed.json"),JSON3.write((day=SP_DAY,verified=true,call_seconds=profile_measurement.time,
    symbol_union_seconds=SP_UNION_NS[]/1e9)))
println(JSON3.write((day=SP_DAY,call_seconds=profile_measurement.time,symbol_union_seconds=SP_UNION_NS[]/1e9,verified=true)))
