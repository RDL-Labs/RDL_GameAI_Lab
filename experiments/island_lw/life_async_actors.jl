# One outstanding observation per person. Only the island owner settles actions.
# Replays this exact no-deer day in a disposable four-person source copy.
include("life_actor_helpers.jl")
const WORLD_CPU=6
const PACED_NS=8_000_000 # diagnostic wall clock, near the earlier 7.6 ms/tick
const ASYNC_INPUT_HASHES=("f240f50ad7e248f8383c919ac39782ccbc486c95ad982bf8119cc3474125ec0e",
    "cafb9903e2e4f816b8b38dcf583c7b368bdecbfa5a5673d344dab0bd1d3115b0")

mutable struct PersonLane
    inbox::Channel{Any}
    outbox::Channel{Any}
    captured::Int
    waits::Int
    delays::Vector{Int}
    work_ns::UInt64
end
PersonLane()=PersonLane(Channel{Any}(1),Channel{Any}(1),-1,0,Int[],0)
mutable struct IslandClockTrial
    mode::Symbol
    lanes::Dict{String,PersonLane}
    deadline::UInt64
    timer::Ptr{Cvoid}
    pace_ns::UInt64
    mixed_ticks::Int
    boundary_wait_ns::UInt64
    continue_walk::Bool
    strides::Dict{String,Any}
end
const clock_trial=Ref{IslandClockTrial}()
inflight(lane)=lane.captured>=0

function run_lane(lane,cpu)
    for compute in lane.inbox
        answer=try
            @assert test_cpu()==cpu
            started=time_ns()
            packet=compute()
            (;packet,work_ns=time_ns()-started)
        catch err
            CapturedException(err,catch_backtrace())
        end
        put!(lane.outbox,answer)
    end
end

# Let the OS sleep this one thread. Relative high-resolution timer, no global
# change to Windows timer granularity. Do not catch up with a burst after GC.
function pace_world!(trial)
    trial.mode==:paced || return
    t=time_ns()
    if trial.deadline>t
        due=Ref(-cld(Int64(trial.deadline-t),100))
        timer=trial.timer
        ok=@ccall "kernel32".SetWaitableTimer(timer::Ptr{Cvoid},due::Ref{Int64},
            0::Int32,C_NULL::Ptr{Cvoid},C_NULL::Ptr{Cvoid},0::Int32)::Int32
        @assert ok!=0
        ret=@ccall gc_safe=true "kernel32".WaitForSingleObject(timer::Ptr{Cvoid},0xffffffff::UInt32)::UInt32
        @assert ret==0
    end
    stopped=time_ns()
    trial.pace_ns+=stopped-t
    trial.deadline=stopped+PACED_NS
end

function with_actor_clock(f,mode;continue_walk=false)
    @assert mode in (:joined,:paced,:uncapped)
    @assert Threads.nthreads(:default)==5 && Threads.nthreads(:interactive)==0
    @assert Threads.threadid()==1
    classes=field_cpu_classes()
    cpus=[WORLD_CPU;actor_cpus]
    @assert length(unique(cpus))==5 && all(cpu->classes[cpu]==maximum(values(classes)),actor_cpus)
    lanes=Dict(a=>PersonLane() for a in LW.IDS)
    timer=@ccall "kernel32".CreateWaitableTimerExW(C_NULL::Ptr{Cvoid},C_NULL::Ptr{Cvoid},
        2::UInt32,0x00100002::UInt32)::Ptr{Cvoid}
    @assert timer!=C_NULL
    strides=Dict{String,Any}(a=>LW.configured_async_stride() for a in LW.IDS)
    trial=IslandClockTrial(mode,lanes,0,timer,0,0,0,continue_walk,strides)
    clock_trial[]=trial
    output=Ref{Any}()
    try
        # The only join across the five permanent tasks is at shutdown.
        # Buffered channels never hold more than one observation or result.
        Threads.@threads :static for slot in 1:5
            local previous=UInt(0)
            try
                @assert Threads.threadid()==slot
                previous=actor_affinity(UInt(1)<<cpus[slot])
                @assert test_cpu()==cpus[slot]
                if slot==1
                    output[]=f(trial)
                else
                    run_lane(lanes[LW.IDS[slot-1]],cpus[slot])
                end
            finally
                slot==1 && foreach(lane->close(lane.inbox),values(lanes))
                iszero(previous) || actor_affinity(previous)
            end
        end
    finally
        @ccall "kernel32".CloseHandle(timer::Ptr{Cvoid})::Int32
    end
    output[]
end

# Freeze the local cache at observation time, including recovery and roads.
# The most distant ground ray samples four units. Steering stays inside it.
function captured_wear(wear,p)
    local_wear=LW.GroundWear(wear.day;recovery=false)
    local_wear.now=wear.now
    x,z=floor.(Int,p)
    r=maximum(LW.GROUND_SAMPLE_DISTANCES)
    for i in x-r:x+r, j in z-r:z+r
        key=(i,j)
        haskey(wear.cells,key) || haskey(wear.roads,key) || continue
        local_wear.cells[key]=LW.D("wear"=>LW.surface_wear(wear,key))
    end
    local_wear
end

# The observation, its social evidence and the selection retain their time.
# Issue the operation ID at actual execution, together with its loop binding.
function bind_execution!(packet,loops,pending,states,actor,now)
    issued="op:$(packet.captured):$actor"
    op="op:$now:$actor"
    record=packet.record
    if record!==nothing
        loop=loops[actor][record.family]
        @assert record.status=="unexecuted" && record.source==loop.trial.source==issued
        loop.trial=merge(loop.trial,(source=op,))
        pending[actor]=merge(record,(source=op,))
    end
    if packet.plan["action"]=="request"
        request=states[actor]["pending"]
        @assert request["operation_id"]==issued
        request["operation_id"]=op
        request["message_id"]=actor*":"*op
        request["deadline"]+=now-packet.captured
    end
end

# 暫定固定の計測用待機。未完了時はその場で1秒の安静相当の身体更新だけ。
# 休息選択、睡眠、観測、成功、失敗として記憶しない。通常LWでは未使用。
# 将来は非同期の実行中動作と割り込みを扱う世界側の処理へ置換する。
function thinking_tick!(w,a,counts,previous,events,phase,now)
    w.bodies[a],_,_,_=LW.step(w.bodies[a],"rest",w.inventory[a])
    counts[a]["thinking_wait"]=get(counts[a],"thinking_wait",0)+1
    sig=(phase,nothing,"thinking_wait",nothing,"busy",nothing,nothing,nothing,nothing)
    if get(previous,a,nothing)!=sig
        push!(events,LW.D("us"=>now,"actor"=>a,"phase"=>phase,"purpose_family"=>nothing,
            "action"=>"thinking_wait","status"=>"busy","method"=>nothing,"target"=>nothing,
            "direction"=>nothing,"selection_mode"=>nothing,"configured_rule"=>"async_clock_probe"))
        previous[a]=sig
    end
end

function install_async_test(root)
    path=joinpath(root,"src/lw/simulation/day.jl")
    code=replace(read(path,String),"\r\n"=>"\n")
    @assert bytes2hex(sha256(code))=="c320f00069db419b94035df0a2fedb33b3c1529385ebc0bf26630b8c1c185692"
    lines=split(code,'\n')
    part(a,b)=join(lines[a:b],"\n")
    # Keep the actual sensory and choice functions, including harvest review,
    # private RNGs, navigation, personal memory and learning. Only that person
    # can touch their state between publication and delivery of the result.
    decide=replace(part(1206,1947),"integrate(a,now,obs[a]);"=>"","plans[a]=plan"=>"")
    job=join((part(972,995),part(1097,1156),part(1166,1187),decide),"\n")
    # Freeze changing bindings explicitly. Capture only static world geometry
    # and actor-indexed, non-resized outer tables by reference.
    queue="""
        $(part(1157,1165))
        $(part(1188,1194))
        if !isempty(thinking_ids)
            frame_body,frame_guts=deepcopy((w.bodies,guts))
            frame_world=(;positions=copy(w.positions),inventory=copy(w.inventory),
                bodies=frame_body,obstacles=w.obstacles,seconds=w.seconds)
            frame_yaw=copy(yaw)
            frame_food=deepcopy(foods)
            frame_stock=copy(stock)
            frame_stores=copy(stores)
            frame_metabolism=copy(metabolism)
            for actor_id in thinking_ids
                integrate(actor_id,now,obs[actor_id])
                lane=clock.lanes[actor_id]
                @assert !Main.inflight(lane)
                lane.captured=now
                let active_id=actor_id, now=now, sec=sec, phase=phase, day=day, local_us=local_us,
                    allow_stride=async_trial.continue_walk,
                    tick_time=tick_time, visual_illumination=visual_illumination, w=frame_world,
                    stores=frame_stores, stock=frame_stock, yaw=frame_yaw, foods=frame_food,
                    metabolism=frame_metabolism, guts=frame_guts, shared=shared,
                    ground_receipts=copy(ground_receipts), states=D(actor_id=>states[actor_id]),
                    harvest_pending=Main.one_pending!(harvest_pending,actor_id),
                    pending=Main.one_pending!(pending,actor_id),
                    wear=Main.captured_wear(wear,w.positions[actor_id]),
                    obs=obs, landmark_objects=landmark_objects, current_landmarks=current_landmarks,
                    hazard_sources=hazard_sources, teaching_views=teaching_views, guide_frame=guide_frame,
                    focused_ids=focused_ids, sleeping_ids=sleeping_ids, previous=copy(previous),
                    trade_workers=trade_workers, trade_training_participants=trade_training_participants,
                    facial_runtime_participants=facial_runtime_participants, meeting_participants=meeting_participants
                    local compute=()->begin
                        $(actor_locals(job))
                        local a=active_id
                        local thinking_ids=(active_id,)
                        local food_kitchen=person->(;actor=person,foods,facilities,position=w.positions[person],processing=food_processing_enabled)
                        local lane_resistance=p->1+(base_ground(p)-1)*(ground_wear && dry(p) ? wear_factor(wear,p) : 1.)
                        local resistance_at=DistrictGround(lane_resistance,Tuple(land.extent),base_resistance_at.coast)
                        $job
                        @assert isempty(harvest_pending)
                        local stride_prediction=allow_stride ?
                            configured_stride_forecast(plan,moves[a],homes[a],food_targets,phase,now) : nothing
                        (;plan,record=get(pending,a,nothing),captured=now,pose=(w.positions[a],yaw[a]),
                            stride_prediction,
                            observed=obs[a],move=moves[a],home=homes[a],section=sections[a],
                            landmark=landmarks[a],context=contexts[a])
                    end
                    put!(lane.inbox,compute)
                end
            end
        end
        moves=D()
        landmarks=D()
        sections=D()
        contexts=D()
        completed_obs=D()
        observed_at=Dict{String,Int}()
        stride_packets=Dict{String,Any}()
        Main.pace_world!(clock)
        waiting=Set{String}()
        # At the last tick drain any remaining decisions before closing the
        # day, counting this time. No state is saved with a worker in flight.
        for a in IDS
            lane=clock.lanes[a]
            Main.inflight(lane) || continue
            if clock.mode!=:joined && !tick_time.closes_day && !isready(lane.outbox)
                push!(waiting,a)
                lane.waits+=1
                continue
            end
            drain_started=time_ns()
            response=take!(lane.outbox)
            tick_time.closes_day && (clock.boundary_wait_ns+=time_ns()-drain_started)
            response isa CapturedException && throw(response)
            packet=response.packet
            @assert packet.captured==lane.captured<=now && packet.pose[2]==yaw[a]
            if async_trial.continue_walk
                stride_packets[a]=packet
            else
                @assert packet.pose[1]==w.positions[a]
            end
            @assert !(a in collapsed_ids) && !(a in sleeping_ids) && !(a in focused_ids)
            lane.captured=-1
            lane.work_ns+=response.work_ns
            push!(lane.delays,div(now-packet.captured,1_000_000))
            Main.bind_execution!(packet,loops,pending,states,a,now)
            if async_trial.strides[a].shifted_from!==nothing && haskey(pending,a)
                pending[a]=merge(pending[a],(movement_forecast=nothing,))
            end
            plans[a]=packet.plan
            observed_at[a]=packet.captured
            completed_obs[a]=packet.observed
            moves[a]=packet.move
            homes[a]=packet.home
            sections[a]=packet.section
            landmarks[a]=packet.landmark
            contexts[a]=packet.context
        end
        !isempty(waiting) && !isempty(observed_at) && (clock.mixed_ticks+=1)
        obs=completed_obs
    """
    queue=replace(queue,"clock.lanes"=>"async_trial.lanes","clock.mode"=>"async_trial.mode",
        "clock.boundary_wait_ns"=>"async_trial.boundary_wait_ns","clock.mixed_ticks"=>"async_trial.mixed_ticks",
        "Main.pace_world!(clock)"=>"Main.pace_world!(async_trial)")
    # Preserve the pre-existing focused-task and sleep paths. The owner of a
    # busy brain cannot also run task_focus, collapse or per-tick cognition.
    lines=String.(lines)
    lines[770]*="""
    \n        async_trial=Main.clock_trial[]
        @assert island_life!==nothing && !island_life.deer_enabled && district
        @assert !post_return_idle && !house_idle_enabled && !capacity_enabled && !camp_calls
        @assert !social_teaching_course && !trade_success_training && !social_vocabulary_training
        @assert !symbol_meeting_enabled && !facial_communication_repair && !shared_stores
        @assert !fishing_enabled && !item_exchange_enabled && !exchange_enabled && !dropping
        @assert relations===nothing && items===nothing && !climbing && !trade_work_wait
        @assert harvest_sleep && general_sleep && ground_perception && landmark_routes
        @assert !experience_bundles && !selection_trails && !predictability_enabled
        @assert !ground_wear || ground_continuity
        busy_ids=Tuple(person for person in IDS if Main.inflight(async_trial.lanes[person]))
    """
    lines[771]*="\n        @assert !tick_time.first_day && tick_time.world_day==501"
    lines[780]*="\n        @assert isempty(collapsed_ids) && all(a->body_mobility(w.bodies[a])>0,IDS)"
    lines[781]*="\n            a in busy_ids && continue"
    lines[928]*="\n            a in busy_ids && continue"
    lines[944]=replace(lines[944],"if !("=>"if !(a in busy_ids) && !(")
    # All per-view terrain work now runs inside the actor's job.
    lines[972:995].=""
    lines[1088:1187].=""
    lines[1188]="homes=D()\n"*queue
    lines[1189:1948].=""
    lines[1970]*="""
    \n            if a in waiting
                if async_trial.continue_walk && configured_stride_tick!(async_trial.strides[a],w,a,
                        yaw[a],phase,now,base_resistance_at,resistance_at,ground_wear ? wear : nothing,
                        wear_offset+now,dry,spec.home,distance,max_radius,plans,counts,previous,events)
                    continue
                end
                Main.thinking_tick!(w,a,counts,previous,events,phase,now)
                continue
            end
            if async_trial.continue_walk && !haskey(stride_packets,a)
                async_trial.strides[a].forecast=nothing
            end
    """
    lines[2292]="""
                stride_origin=p
                if haskey(stride_packets,a)
                    stride_packet=stride_packets[a]
                    stride_origin=stride_packet.pose[1]
                    stride_state=async_trial.strides[a]
                    stride_estimate=configured_stride_accept!(stride_state,stride_packet.stride_prediction,
                        stride_origin,yaw[a],p)
                    configured_stride_begin!(stride_state,stride_estimate,status,hypot((w.positions[a].-p)...))
                end
    """*replace(lines[2292],"-p["=>"-stride_origin[")
    lines[2293]=replace(lines[2293],"ob:\$now:"=>"ob:\$(get(observed_at,a,now)):")
    lines[2295]=replace(lines[2295],"\"before_us\"=>now"=>"\"before_us\"=>get(observed_at,a,now)")
    lines[2319]*="""
    \n            if async_trial.strides[a].shifted_from!==nothing
                configured_stride_gap!(async_trial.strides[a],mb_maps[a],observed_at[a],now)
            end
    """
    # Optional read-only tracing on the disposable copy, absent in timing runs.
    if isdefined(Main,:install_async_return_probe!)
        Main.install_async_return_probe!(root,lines)
    end
    write(path,join(lines,"\n"))
end

function one_pending!(table,actor)
    out=Dict{String,Any}()
    haskey(table,actor) && (out[actor]=pop!(table,actor))
    out
end
load_life_probe(();before_load="install_async_test(trial_root)\n")
Base.include(LW,joinpath(trial_root,"src/lw/configured_paths/async_walk_probe.jl"))
include("life_meadow_pipeline.jl")
