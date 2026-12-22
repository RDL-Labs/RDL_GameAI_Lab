# Disjoint top-level spans, with the existing planner spans nested in "plans".
# Called only from life_profile_501.jl time. No change to the live sources.
include("life_probe_copy.jl")
include("life_plan_probe.jl")

const day_cuts=[
    "setup"=>"tick_time=lw_tick_time(clock,world_offset+",
    "attention"=>"house_paused_ids=Set{String}();house_woken_ids=",
    "windows"=>"(ground_wear || ground_perception) && advance_wear!",
    "lateral"=>"lateral_views=lateral_side!=",
    "ground"=>"rho_baselines=D()",
    "body"=>"day=tick_time.participant_days;local_us=",
    "peers"=>"obs=Dict(a=>observe(w,a) for a in thinking_ids)",
    "movement"=>"moves=Dict(a=>movement_observation(w,a,yaw,food,stock",
    "social"=>"fishing_enabled && foreach(a->fishing_observation!",
    "home_harvest"=>"homes=Dict{String,Any}(a=>home_observation(w,a,yaw,",
    "landmarks"=>"if seasonal_trees && (tick_time.opens_day || refresh_crowns)",
    "other_views"=>"skyline_views=skyline_mode==",
    "plans"=>"plans=D()",
    "island"=>"island_life!==nothing && island_life_step!",
    "execution_setup"=>"w.seconds=sec+1",
    "inactive"=>"if a in collapsed_ids",
    "execute"=>"plan=plans[a];action=plan[\"action\"];op=",
    "feedback"=>"get(plan,\"visual_aid\",false) && visual_aid_executed!",
    "experience"=>"general_sleep && !(a in focused_ids) && remember_general!",
    "record"=>"mb_simulation && mb_record!(mb_maps[a]",
    "receipts"=>"if social_teaching_course && get(plan,\"learning_parent\",false)",
    "events"=>"sig=(phase,leg,action,get(plan,\"target\",nothing)",
    "physiology"=>"facial_communication_repair && configured_facial_runtime_after_actions!",
    "audit"=>"unavailable=island_life===nothing",
    "recorder"=>"if island_life!==nothing && get(island_life,:observe_tick,nothing)!==nothing",
    "close"=>"if tick_time.closes_day"]
const day_stats=zeros(Int64,5,length(day_cuts))
const last_day_mark=Ref(0)
const last_day_time=Ref((0,0,0))
function day_mark!(i)
    now=plan_clock()
    prev=last_day_mark[]
    prev!=0 && record_plan!(day_stats,prev,last_day_time[],now)
    i!=0 && (day_stats[4,i]+=1)
    last_day_mark[]=i
    last_day_time[]=now
end
function instrument_day!(root)
    # Place outer boundaries outside both planner clock reads.
    instrument_plans!(root)
    for (i,(label,anchor)) in enumerate(day_cuts)
        start=label=="plans" ? "Main.plan_cut!(1)" : anchor
        instrument_life_copy(root,start,"Main.day_mark!($i)")
    end
    instrument_life_copy(root,"island_life!==nothing && haskey(island_life,:prior) && return nothing",
        "Main.day_mark!(0)")
end
load_life_probe(();before_load="instrument_day!(trial_root)\n")

function clear_spans!(pass)
    # Warm-up stops inside the recorder, so the last interval is left open.
    last_day_mark[]=0
    fill!(day_stats,0)
    reset_plan_stats!()
end
function collect_spans(trial)
    @test last_day_mark[]==previous_cut[]==0
    day=plan_rows(day_stats,first.(day_cuts))
    @test day["setup"].calls==day["recorder"].calls==day["plans"].calls==spans[4,1]==DAY
    @test day["inactive"].calls==length(LW.IDS)*DAY
    @test day["execute"].calls==day["record"].calls==day["events"].calls
    @test sum(spans[1,:])/1e9<=day["plans"].elapsed
    outside_s=trial.row.day501_s-sum(day_stats[1,:])/1e9
    @test outside_s>=0
    (;outside_s,day,planner=plan_rows(spans,first.(plan_cuts)),
        nested=plan_rows(details,detail_labels),search=work[])
end
