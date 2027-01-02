# Opt-in fixture only. Start the existing four-house driver at the first
# second of night. No route, action, central bearing or outcome supplied.
const MOON_JOIN_US=Ref(0)
const NIGHT_LOG=NamedTuple[]
function install_night_return!(swap)
    # Patch only the disposable LW copy. Both cohorts have the same elapsed
    # life, inventory and training. World days differ, elapsed trial ticks
    # and day-relative timestamps have separate origins.
    swap("tick_time=lw_tick_time(clock,world_offset+sec*1_000_000,world_offset)",
        """joined=world_offset+Main.MOON_JOIN_US[]
        tick_time=lw_tick_time(clock,joined+Main.village_sample_us(sec),joined)
        @assert tick_time.phase=="night" && tick_time.local_us==Main.village_sample_us(sec)""")
    swap("now=tick_time.now_us;w.seconds=sec","now=tick_time.now_us;w.seconds=div(now,1_000_000)")
    swap("w.seconds=sec+1","w.seconds=div(now,1_000_000)+1")
    anchor="Main.village_frame!(sec,w,plans,social_views)"
    swap(anchor,anchor*"\n        Main.night_observe!(sec,tick_time,w,yaw,plans)")
    swap("shape_links=tree_links)", """shape_links=tree_links,place_recall=Main.home_recall!(a,now,family,pool))
                                    Main.recall_offered!(a,pool,cue_activation)""")
    anchor="Main.tree_day_choice!(a,now,family,candidates,plan)"
    swap(anchor,anchor*"\n                            Main.recall_chosen!(a,now,plan)")
end
include("light_probe.jl")
include("home_recall.jl")

# Each resident's first position beyond 12 LW in the previous daytime
# outing (64667726 lighting comparison's morning reference, t=51/35/191/272).
const NIGHT_STARTS=((-9.481895402534802,14.13591904289698),
    (-11.646025700243989,1.8424841598258357),
    (12.207092018005143,5.331052168391486),
    (-5.750209084335171,17.066205294944798))

function night_observe!(sec,tick,w,yaw,plans)
    sky=VillageEyes.BACKEND[].lighting.sky
    @assert sky.dark && sky.age==VillageLight.moon_age(tick.world_day)
    for actor in LW.IDS
        eye=get(VillageEyes.CURRENT,actor,nothing)
        plan=get(plans,actor,nothing)
        push!(NIGHT_LOG,(;sec,actor,day=tick.world_day,local_us=tick.local_us,moon=sky.fraction,
            held=w.inventory[actor],yaw=yaw[actor],
            leg=isnothing(plan) ? nothing : get(plan,"purpose_family",nothing),
            rule=isnothing(plan) ? nothing : get(plan,"configured_rule",nothing),
            observed=eye!==nothing,hearth=eye!==nothing && VillageEyes.camp(eye.obs)!==nothing,
            torches=isnothing(eye) ? 0 : length(eye.obs.beacons),
            recall=isnothing(eye) ? nothing : recall_log(actor,tick.local_us)))
    end
end

function compare_night_return(source,out,mode="off";trace_new=false)
    mode=="off" || mode in HOME_RECALL_MODES || error("Unknown place recall mode")
    with_village_trial(source,out) do base,world,backend,shared
        clock=base.clock
        dusk=clock.phase_boundaries_us[3]
        @assert dusk+shared.seconds*1_000_000<=clock.quiet_night_us
        @assert all(p->hypot((p.-Tuple(base.scene.home))...)>LW.ISLAND_DISTRICT.clearing,NIGHT_STARTS)
        lesson=mode=="off" ? nothing : learn_home_views(base,world,backend)
        rehearsal=lesson===nothing ? nothing : (;angles=HOME_VIEW_TURNS,
            anchors=Dict(a=>length(lesson[a]) for a in LW.IDS))
        village_window_us[]=dusk
        scene=merge(base.scene,(positions=collect(NIGHT_STARTS),initial_inventory=fill(3,4)))
        input=(;scene,clock,base.config)
        cfg=merge(shared,(;start="input",positions=NIGHT_STARTS,initial_fruit=3,home=scene.home,
            clearing=LW.ISLAND_DISTRICT.clearing,centre=LW.HOME_ACTIVITY_RADIUS,sun=:below_horizon,
            start_us=dusk,quiet_us=clock.quiet_night_us,fire="all",warmup_seconds=shared.seconds,
            recall=mode,rehearsal,
            fixture="Night start with fruit. No assigned parent, route, heading or result. Optional fixed plaza photos only."))
        full=1+VillageLight.LUNATION÷2
        order=trace_new ? (("new-1",1),) :
            (("new-warm",1),("full-warm",full),("new-1",1),("full-1",full),("full-2",full),("new-2",1))
        println(JSON3.write((;cfg,order)))
        flush(stdout)
        try
            for (label,day) in order
                MOON_JOIN_US[]=(day-1)*clock.day_us
                reset_tree_day!()
                reset_village_stride!()
                reset_home_recall!(lesson,mode)
                empty!(NIGHT_LOG)
                println("START ",label)
                flush(stdout)
                record=store_trial(input,world,backend,merge(cfg,(;day)),cfg.start,cfg.seconds)
                @assert length(record.resolved)==length(record.trial)==cfg.seconds
                @assert length(NIGHT_LOG)==cfg.seconds*length(LW.IDS)
                @assert all(r->r.day==day && r.moon==(day==1 ? 0. : 1.),NIGHT_LOG)
                @assert Tuple(first(record.trial).positions)==NIGHT_STARTS
                @assert all(r->r.held==3,NIGHT_LOG[1:4])
                @assert sum(r.observed for r in NIGHT_LOG)==record.stats.frames
                @assert all(a->record.training[a].lesson["status"]=="complete",LW.IDS)
                println((;label,unloads=[(r.actor,r.t,r.amount) for r in record.receipts]))
                flush(stdout)
                endswith(label,"-warm") && continue
                write(joinpath(out,label*".json"),JSON3.write((;record...,night=NIGHT_LOG,
                    stride=village_stride_report())))
            end
        finally
            reset_home_recall!(nothing,"off")
            village_window_us[]=MOON_JOIN_US[]=0
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_night_return(ARGS...)
end
