# Standard four-house start and full LW clock. Only a fresh rehearsal of
# the plaza survives into the outing; there is no night-start fixture.
const DAY_VIEWS=NamedTuple[]
const DAY_FIXED_NIGHT_WAIT=Ref(false)
# Optional onset of the local A/B test, in elapsed seconds. No change of
# purpose, movement, observer state or RNG at the comparison boundary.
const CHECK_FROM_US=Ref{Union{Nothing,Int}}(nothing)
day_check_visibility(now)=CHECK_FROM_US[]!==nothing && now>=CHECK_FROM_US[]
const DAY_OPTIONS=Dict{String,NamedTuple}()
# For saved diagnostics only. A tuple gives every missing-ray pattern a
# different type, forcing JSON3 to compile thousands of writers at day end.
day_distances(xs)=Union{Nothing,eltype(xs)}[isfinite(x) ? x : nothing for x in xs]
function day_options!(actor,now,family,candidates,move)
    day_check_visibility(now) || return
    frame=VillageEyes.CURRENT[actor]
    DAY_OPTIONS[actor]=(;now,family,total=length(candidates),
        walking=count(c->get(c,"action",nothing) in ("walk","run"),candidates),
        steps=count(row->row["cost"]!==nothing,move["energy"]["rows"]),
        clearance=day_distances(frame.obs.clearance),
        front_colors=Tuple(frame.obs.colors[:,1]),
        front_depths=day_distances(@view frame.obs.fan[:,1]))
end
function install_day_recall!(swap)
    install_home_recall!(swap)
    # Only the disposable full-day driver. Keep ongoing sleep, safety and
    # the observation settling the previous action ahead of the wait plan.
    anchor="focus_phase=tick_time.phase"
    swap(anchor,anchor*"\n        village_wait=configured_village_night_wait(focus_phase;enabled=Main.DAY_FIXED_NIGHT_WAIT[])")
    anchor="enabled=focus_enabled && !(a in meeting_participants)"
    swap(anchor,anchor*" && !village_wait")
    anchor="if capacity_enabled && !observing && !fishing_lesson_active"
    swap(anchor,anchor*" && !village_wait")
    anchor="# Safety has authority before social, food and night priorities."
    swap(anchor,anchor*"\n            elseif village_wait\n                plan=configured_village_wait_plan()")
    camera="Main.VillageLight.sync!(Main.VillageEyes.BACKEND[],clock,tick_time.world_us,"
    swap(camera,"Main.day_canopy!(sec)\n            "*camera)
    choice="plan=choose_method!(s,candidates,source;observe_distribution=route_review)"
    swap(choice,"Main.day_options!(a,now,family,candidates,moves[a])\n                            "*choice)
    anchor="Main.village_frame!(sec,w,plans,social_views)"
    swap(anchor,anchor*"\n        Main.day_views!(sec,tick_time,plans)")
    anchor="checkpoint_dir!==nothing && checkpoint_save("
    swap(anchor,"Main.village_day_closed!(tick_time.world_day,sec+1,w,stock,stores)\n            "*anchor)
end
include("light_probe.jl")
include("home_recall.jl")

# A progress record at each real LW close, independent of the final frame dump.
const DAY_TIMING=Ref{Union{Nothing,NamedTuple}}(nothing)
function village_day_closed!(day,elapsed,w,stock,stores)
    log=DAY_TIMING[]
    log===nothing && return
    stamp=time_ns()
    first_sec=elapsed-log.day_seconds
    people=map(LW.IDS) do actor
        person=outing[].people[actor]
        (;actor,picks=count(p->first_sec<p.t<=elapsed,person.pickups),
          returns=count(t->t.arrival!==nothing && first_sec<t.arrival<=elapsed,person.trips),
          held=w.inventory[actor],stored=stores[actor],position=w.positions[actor])
    end
    row=(;day,elapsed,wall_seconds=(stamp-log.stamp[])*1e-9,stock=sum(stock),people)
    open(joinpath(log.out,"daily.jsonl"),"a") do io
        println(io,JSON3.write(row))
    end
    println(JSON3.write(row))
    flush(stdout)
    log.stamp[]=time_ns()
end

# Experiment only. Both camera paths must see the new mesh on the first
# changed observation, including any close look within that same tick.
const CANOPY_REPLAY=Ref{Union{Nothing,NamedTuple}}(nothing)
function canopy_replay(out,shared,at,seconds)
    next_path=joinpath(out,"standard.bin")
    if at===nothing
        isfile(next_path) && error("Unexpected second camera mesh")
        return nothing
    end
    0<at<seconds || error("Canopy switch must be inside the first day")
    standard_sha=bytes2hex(open(sha256,next_path))
    @assert split(read(next_path*".geometry",String))==[shared.geometry_sha,standard_sha]
    @assert standard_sha==JSON3.read(read(joinpath(out,"endpoint.json"))).standard_sha
    @assert standard_sha!=shared.mesh_sha
    (;at,standard_sha,mesh=RGBDCamera.load_mesh(next_path))
end

function day_canopy!(sec)
    replay=CANOPY_REPLAY[]
    (replay===nothing || sec!=replay.at) && return
    backend=VillageEyes.BACKEND[]::VillageGodot.Renderer
    # All previous batches have been consumed. Wait for Godot before
    # publishing the replacement to the detail camera and CPU observers.
    command=Int32(-1) # USE_STANDARD_CANOPY in sensor.gd
    write(backend.socket,command)
    read(backend.socket,Int32)==command || error("Camera mesh switch failed")
    old=GROUND_CAMERA[]
    GROUND_CAMERA[]=VillageGPU.Renderer(replay.mesh;max_foot_width=old.max_foot_width)
    close(old)
    backend.mesh=VillageEyes.MESH[]=replay.mesh
    backend.info=merge(backend.info,(;mesh_sha=replay.standard_sha))
    CANOPY_REPLAY[]=nothing
    println((;standard_crowns_from=sec,mesh_sha=replay.standard_sha))
    flush(stdout)
end

# Log the resident's own estimate before this tick's movement. The distance
# to the actual centre is evaluated offline, never by the observer.
function day_views!(sec,tick,plans)
    @assert tick.now_us==sec*1_000_000 && tick.world_day==tick.participant_days+1
    for actor in LW.IDS
        eye=get(VillageEyes.CURRENT,actor,nothing)
        plan=get(plans,actor,nothing)
        rule=plan===nothing ? nothing : get(plan,"configured_rule",nothing)
        observed=eye!==nothing
        hearth=observed && VillageEyes.camp(eye.obs)!==nothing
        recall=observed ? recall_log(actor,tick.now_us) : nothing
        owner=HOME_OBSERVERS[actor]
        location=if observed && owner.motion["known"]
            review=owner.beliefs.review
            (;review.id,review.event,review.R,review.H,review.effective,owner.heading,
                right=owner.motion["right"],forward=owner.motion["forward"],
                prior_R=get(review,:prior_R,nothing),evidence=get(review,:evidence,nothing),
                advantage=get(review,:advantage,nothing))
        end
        frame=(;sec,actor,rule,observed,hearth,recall,location)
        if day_check_visibility(tick.now_us)
            audit=get(DAY_OPTIONS,actor,nothing)
            options=audit!==nothing && audit.now==tick.now_us ? audit : nothing
            omission=observed ? get(owner.beliefs.review,:omission,nothing) : nothing
            frame=merge(frame,(;options,omission))
        end
        push!(DAY_VIEWS,frame)
    end
end

function run_village_day(source,out,check_from=nothing,standard_from=nothing,days=1;
        fixed_night_wait=true)
    with_village_trial(source,out) do base,world,backend,shared
        clock=base.clock
        day_seconds,remainder=divrem(clock.day_us,1_000_000)
        days>=1 || error("Expected at least one day")
        seconds=Base.Checked.checked_mul(days,day_seconds)
        @assert remainder==0 && village_window_us[]==0 && shared.start=="return"
        check_from===nothing || 0<=check_from<seconds || error("Check interval must start within the day")
        replay=canopy_replay(out,shared,standard_from,day_seconds)
        mode="binding_h"
        lesson=learn_home_views(base,world,backend)
        rehearsal=(;angles=HOME_VIEW_TURNS,anchors=Dict(a=>length(lesson[a]) for a in LW.IDS))
        cfg=merge(shared,(;seconds,day=1,start_us=0,initial_fruit=1,home=base.scene.home,
            clearing=LW.ISLAND_DISTRICT.clearing,dusk_us=clock.phase_boundaries_us[3],
            quiet_us=clock.quiet_night_us,fixed_night_wait,warmup_seconds=0,recall=mode,rehearsal))
        days>1 && (cfg=merge(cfg,(;days,day_seconds)))
        check_from===nothing || (cfg=merge(cfg,(;check_landmarks_from=check_from)))
        replay===nothing || (cfg=merge(cfg,(;standard_crowns_from=replay.at,standard_mesh_sha=replay.standard_sha)))
        println(JSON3.write(cfg))
        flush(stdout)
        reset_tree_day!()
        reset_village_stride!()
        reset_home_recall!(lesson,mode)
        empty!(DAY_VIEWS)
        empty!(DAY_OPTIONS)
        CHECK_FROM_US[]=check_from===nothing ? nothing : check_from*1_000_000
        CANOPY_REPLAY[]=replay
        try
            DAY_FIXED_NIGHT_WAIT[]=fixed_night_wait
            days>1 && (DAY_TIMING[]=(;out,day_seconds,stamp=Ref(time_ns())))
            record=store_trial(base,world,backend,cfg,cfg.start,seconds)
            @assert CANOPY_REPLAY[]===nothing
            @assert length(record.trial)==length(record.resolved)==seconds
            @assert length(DAY_VIEWS)==seconds*length(LW.IDS)
            @assert count(v->v.observed,DAY_VIEWS)==record.stats.frames
            @assert sum(s[:captures] for s in values(TREE_DAY_STATS))==record.stats.frames
            @assert all(a->record.training[a].lesson["status"]=="complete",LW.IDS)
            open(joinpath(out,"day.json"),"w") do io
                JSON3.write(io,(;record...,views=DAY_VIEWS,landmarks=tree_day_report(),
                    stride=village_stride_report()))
            end
        finally
            DAY_FIXED_NIGHT_WAIT[]=false
            DAY_TIMING[]=nothing
            CANOPY_REPLAY[]=nothing
            CHECK_FROM_US[]=nothing
            empty!(DAY_OPTIONS)
            reset_home_recall!(nothing,"off")
            empty!(DAY_VIEWS)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_village_day(ARGS[1],ARGS[2],length(ARGS)>=3 && ARGS[3]!="off" ? parse(Int,ARGS[3]) : nothing,
                    length(ARGS)>=4 && ARGS[4]!="off" ? parse(Int,ARGS[4]) : nothing,
                    length(ARGS)>=5 ? parse(Int,ARGS[5]) : 1;
                    fixed_night_wait=!("--allow-night-activity" in ARGS))
end
