# Diagnostic only. Observe C's already drawn probabilities on its own thread.
# The island thread never reads them until the day has drained and joined.
const RETURN_ACTOR="npc_c"
const c_choices=Dict{String,Any}()
const c_replies=Dict{Int,Any}()
const c_scene=Ref{Any}()
function capture_c_choice!(source,options,probabilities,selected)
    probabilities===nothing && return
    startswith(source,"op:") && endswith(source,":npc_c") || return
    p_walk=0.
    p_scan=0.
    n_walk=0
    for (candidate,weight) in zip(options,probabilities)
        if candidate["action"]=="walk"
            p_walk+=weight
            n_walk+=1
        elseif candidate["action"]=="scan"
            p_scan+=weight
        end
    end
    best=argmax(probabilities)
    c_choices[source]=(;p_walk,p_scan,n_walk,n=length(options),best=options[best]["method"],
        top=probabilities[best],selected=selected["method"])
end
function capture_c_reply!(at,packet,plan,origin,home_H,food_H,high,range,lighting,features,place)
    isassigned(c_scene) || (c_scene[]=(;high,range,lighting,features))
    estimate=place["estimate"]
    camp=(;visible=place["visible"],active=place["active"],uncertainty=estimate["uncertainty"],
        angle=atand(estimate["right"],estimate["forward"]),scan_angle=get(plan,"scan_angle",nothing))
    c_replies[at]=(;captured=packet.captured,position=packet.pose[1],yaw=packet.pose[2],
        before=origin,saw=packet.home!==nothing,home_H,food_H,camp,
        probability=get(plan,"selection_probability",nothing),cue=get(plan,"cue_kind",nothing))
end
function install_async_return_probe!(root,lines)
    path=joinpath(root,"src/lw/decision/basic_loop.jl")
    source=read(path,String)
    anchor="s.last_method=selected[\"method\"];out"
    @assert length(findall(anchor,source))==1
    write(path,replace(source,anchor=>"Main.capture_c_choice!(source,candidates,probabilities,selected)\n    "*anchor))
    @assert occursin("sig=(phase,leg,action",lines[2426])
    lines[2426]*="""
    \n            if a=="npc_c" && haskey(stride_packets,a)
                Main.capture_c_reply!(now,stride_packets[a],plan,p,loops[a]["home"].H,
                    loops[a]["food"].H,high,skyline_mode=="off" ? 60 : 6,local_lighting,
                    (;daily_delivery_enabled,embedded_rest_enabled,body_purpose,
                      hunger_forecast=get(spec,:hunger_forecast,true),acorn_quest,provision_enabled,
                      camp_calls,fishing_enabled,capacity_enabled,relations=relations!==nothing),
                    mb_maps[a]["place_mb"])
            end
    """
end
include("life_async_walk_501.jl")

function trace_c_day(archive,input;warmup=false)
    empty!(c_choices)
    empty!(c_replies)
    with_actor_clock(:uncapped;continue_walk=true) do trial
        joined=deserialize(archive)
        @assert !joined.island.deer_enabled && joined.island.day==500
        @assert LW.island_life_check_resume(joined,input,Deer)==5
        metrics=Dict(a=>life_day_metrics() for a in LW.IDS)
        trace=Any[]
        sizehint!(trace,DAY)
        start=joined.state[:w].positions[RETURN_ACTOR]
        function observe_tick(stamp,w,previous,receipts,activity,cargo)
            life_measure!(metrics,joined.trips,stamp,w,previous,receipts,activity,cargo)
            sleeping=count(a->a!=RETURN_ACTOR && get(previous,a,())==("night","sleep_external_gate"),LW.IDS)
            push!(trace,(stamp.now_us,stamp.phase,w.positions[RETURN_ACTOR],previous[RETURN_ACTOR],sleeping))
            warmup && length(trace)==240 && throw(FieldStop())
            if length(trace)%8640==0
                println("C trace ",length(trace),"/",DAY)
                flush(stdout)
            end
        end
        GC.gc()
        finished=try
            LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
        catch err
            warmup && err isa FieldStop || rethrow()
            return nothing
        end
        @assert finished.island.day==501 && length(trace)==DAY
        daily=life_row(merge(finished,(trips=joined.trips,)),metrics,joined.trips,joined.local_food,0.)
        summary=walk_summary(trial,(;daily,),RETURN_ACTOR)
        (;start,trace,summary,people=daily.people)
    end
end

function sight_reason(point,yaw,sec,input)
    scene=c_scene[]
    home=LW.ISLAND_DISTRICT.local_home
    dx,dz=home.-point
    sn,cs=sincos(deg2rad(yaw))
    distance=hypot(dx,dz)
    light=LW.lw_tick_time(input.clock,sec*1_000_000,0).illumination
    reach=LW.local_visual_range(scene.lighting,home,light,scene.range)
    distance>reach && return "range"
    dx*sn+dz*cs<0 && distance>1.25 && return "behind"
    any(o->LW.segment_hit(point,home,o,0.),scene.high) && return "occluded"
    "seen"
end

function trace_rows(replay,input)
    rows=Any[]
    origin=replay.start
    for (i,(at,phase,position,sig,sleeping)) in enumerate(replay.trace)
        if length(sig)==2
            @assert sig[2] in ("sleep_external_gate","capacity_sleep","personal_house_idle","configured_post_return_idle")
            leg,action,status,method=nothing,"rest","performed",sig[2]
        else
            leg,action,status=sig[2],sig[3],sig[5]
            method=length(sig)>=6 ? sig[6] : nothing
        end
        continuing=length(sig)>=9 && sig[9]=="async_walk"
        response=get(c_replies,at,nothing)
        if response!==nothing
            @assert response.before==origin
            delay=div(at-response.captured,1_000_000)
            reason=sight_reason(response.position,response.yaw,i-1-delay,input)
            @assert response.saw==(reason=="seen")
            choice=get(c_choices,"op:$(response.captured):npc_c",nothing)
            choice!==nothing && choice.selected!=method && (choice=nothing)
            detail=(;delay,sight=reason,H=response.home_H,food_H=response.food_H,probability=response.probability,
                cue=response.cue,choice,camp=response.camp)
        else
            detail=nothing
        end
        push!(rows,(;sec=i-1,phase,leg,action,status,method,continuing,position,sleeping,detail))
        origin=position
    end
    @assert count(r->r.detail!==nothing,rows)==replay.summary.decisions
    @assert sum(r->r.detail===nothing ? 0 : r.detail.delay,rows)==replay.summary.actions["thinking_wait"]+replay.summary.continued
    rows
end

function diagnose_return(dir,output_dir,limit,offset=0)
    archive=joinpath(dir,"joined-500.jls")
    input_path=joinpath(dir,"input.json")
    hash_file(file)=bytes2hex(open(sha256,file))
    @assert map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
    @assert limit>0 && !ispath(output_dir)
    mkpath(output_dir)
    input=JSON3.read(read(input_path,String))
    BLAS.set_num_threads(1)
    @assert Threads.ngcthreads()==1
    println("C, summer, no deer, uncapped, walking while thinking, CPU ",actor_cpus," island ",WORLD_CPU)
    flush(stdout)
    trace_c_day(archive,input;warmup=true)
    outcomes=Set{Bool}()
    for i in offset+1:offset+limit
        println("Replay ",i)
        flush(stdout)
        replay=trace_c_day(archive,input)
        rows=trace_rows(replay,input)
        person=replay.people[RETURN_ACTOR]
        return_failed=person["away_search"] && person["end_distance"]>LW.ISLAND_DISTRICT.clearing
        push!(outcomes,return_failed)
        home=LW.ISLAND_DISTRICT.local_home
        (;high,range,features)=c_scene[]
        obstacles=[(o.x,o.z,o.radius) for o in high]
        report=(;i,hashes=ASYNC_INPUT_HASHES,home,range,features,obstacles,start=replay.start,
            summary=replay.summary,people=replay.people,rows)
        open(joinpath(output_dir,"c-$i.json"),"w") do io
            JSON3.write(io,report)
        end
        println((;i,return_failed,remaining=person["end_distance"],home_walk=person["home_walk_s"],blocked=person["home_blocked_s"],
            home_decisions=count(r->r.leg=="home" && r.detail!==nothing,rows)))
        flush(stdout)
        (length(outcomes)==2 || (offset>0 && return_failed)) && break
    end
    @assert map(hash_file,(archive,input_path))==ASYNC_INPUT_HASHES
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (3,4) || error("life_async_return_501.jl FIRST5 NEW_TRACE_DIR MAX_TRIALS [PRIOR_SUCCESSES]")
    diagnose_return(ARGS[1],ARGS[2],parse(Int,ARGS[3]),length(ARGS)==4 ? parse(Int,ARGS[4]) : 0)
end
