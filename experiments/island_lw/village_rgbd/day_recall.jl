# Standard four-house start and full LW clock. Only a fresh rehearsal of
# the plaza survives into the outing; there is no night-start fixture.
const DAY_VIEWS=NamedTuple[]
function install_day_recall!(swap)
    install_home_recall!(swap)
    anchor="Main.village_frame!(sec,w,plans,social_views)"
    swap(anchor,anchor*"\n        Main.day_views!(sec,tick_time,plans)")
end
include("light_probe.jl")
include("home_recall.jl")

# Log the resident's own estimate before this tick's movement. The distance
# to the actual centre is evaluated offline, never by the observer.
function day_views!(sec,tick,plans)
    @assert tick.local_us==sec*1_000_000 && tick.world_day==1
    for actor in LW.IDS
        eye=get(VillageEyes.CURRENT,actor,nothing)
        plan=get(plans,actor,nothing)
        rule=plan===nothing ? nothing : get(plan,"configured_rule",nothing)
        observed=eye!==nothing
        hearth=observed && VillageEyes.camp(eye.obs)!==nothing
        recall=observed ? recall_log(actor,tick.local_us) : nothing
        owner=HOME_OBSERVERS[actor]
        location=if observed && owner.motion["known"]
            review=owner.beliefs.review
            (;review.id,review.event,review.R,review.H,review.effective,owner.heading,
                right=owner.motion["right"],forward=owner.motion["forward"],
                prior_R=get(review,:prior_R,nothing),evidence=get(review,:evidence,nothing),
                advantage=get(review,:advantage,nothing))
        end
        push!(DAY_VIEWS,(;sec,actor,rule,observed,hearth,recall,location))
    end
end

function run_village_day(source,out)
    with_village_trial(source,out) do base,world,backend,shared
        clock=base.clock
        seconds,remainder=divrem(clock.day_us,1_000_000)
        @assert remainder==0 && village_window_us[]==0 && shared.start=="return"
        mode="binding_h"
        lesson=learn_home_views(base,world,backend)
        rehearsal=(;angles=HOME_VIEW_TURNS,anchors=Dict(a=>length(lesson[a]) for a in LW.IDS))
        cfg=merge(shared,(;seconds,day=1,start_us=0,initial_fruit=1,home=base.scene.home,
            clearing=LW.ISLAND_DISTRICT.clearing,dusk_us=clock.phase_boundaries_us[3],
            quiet_us=clock.quiet_night_us,warmup_seconds=0,recall=mode,rehearsal))
        println(JSON3.write(cfg))
        flush(stdout)
        reset_tree_day!()
        reset_village_stride!()
        reset_home_recall!(lesson,mode)
        empty!(DAY_VIEWS)
        try
            record=store_trial(base,world,backend,cfg,cfg.start,seconds)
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
            reset_home_recall!(nothing,"off")
            empty!(DAY_VIEWS)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_village_day(ARGS...)
end
