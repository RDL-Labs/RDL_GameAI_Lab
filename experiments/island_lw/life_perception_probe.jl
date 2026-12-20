# Time a prefix in a temporary four-person build. No extra calls to perception,
# decision functions or RNGs. Compare action transitions with the saved run.
using Profile
include("life_probe_copy.jl")
const cuts=(
    "tick_time=lw_tick_time(clock,world_offset+"=>"setup",
    "(ground_wear || ground_perception) && advance_wear!"=>"wear",
    "lateral_views=lateral_side!="=>"lateral",
    "rho_baselines=D()"=>"ground",
    "day=tick_time.participant_days;local_us="=>"body",
    "obs=Dict(a=>observe(w,a) for a in thinking_ids)"=>"peers",
    "moves=Dict(a=>movement_observation(w,a,yaw,food,stock"=>"movement",
    "fishing_enabled && foreach(a->fishing_observation!"=>"social",
    "homes=Dict{String,Any}(a=>home_observation(w,a,yaw,"=>"home_harvest",
    "current_landmarks=landmark_routes && items"=>"landmarks",
    "skyline_views=skyline_mode=="=>"other_views",
    "plans=D()"=>"plans",
    "island_life!==nothing && island_life_step!"=>"island",
    "w.seconds=sec+1"=>"execution",
    "unavailable_acorns=island_life===nothing"=>"audit")
const durations=zeros(UInt64,length(cuts))
const last_index=Ref(0)
const prior_ns=Ref(UInt64(0))
const counts=zeros(Int,7)
const cache_grid=Ref(false)
function phase_mark(i)
    now=time_ns()
    last_index[]>0 && (durations[last_index[]]+=now-prior_ns[])
    last_index[]=i
    prior_ns[]=now
end
function view_counts(ids,objects,food,circles,moves,landmarks)
    counts[1]+=length(ids)
    counts[2]+=length(ids)*length(food)
    counts[3]+=length(ids)*length(circles)
    counts[4]+=length(ids)*length(objects)
    counts[5]+=sum(a->length(moves[a]["visible"]),ids;init=0)
    counts[6]+=sum(a->length(landmarks[a]["features"]),ids;init=0)
    counts[7]+=count(a->!isempty(moves[a]["visible"]),ids)
end
const hooks=[anchor=>("Main.phase_mark($i)"*(name=="other_views" ?
    "\nMain.view_counts(thinking_ids,current_landmarks,food,w.obstacles,moves,landmarks)" : ""))
    for (i,(anchor,name)) in enumerate(cuts)]
# In the disposable build only, switch the two ground queries back to
# the raw scene when measuring the pre-optimization path.
push!(hooks,"dry=p->ground_land===nothing"=>"local dry,base_ground\nlet ground_land=Main.cache_grid[] ? ground_land : land",
    "worn_ground=p->1+"=>"end")
const probe_plans=abspath(PROGRAM_FILE)==(@__FILE__) && !isempty(ARGS) && first(ARGS)=="--plans"
const probe_edges=abspath(PROGRAM_FILE)==(@__FILE__) && !isempty(ARGS) && first(ARGS)=="--edges"
const probe_goals=abspath(PROGRAM_FILE)==(@__FILE__) && !isempty(ARGS) && first(ARGS) in ("--goals","--goals-reverse")
if probe_plans
    include("life_plan_probe.jl")
    load_life_probe(hooks;before_load="instrument_plans!(trial_root)\n")
elseif probe_edges
    length(ARGS)==5 || error("--edges BEFORE CONTINUATION_DIR NEW_OUTPUT REFERENCE_JLS")
    include("life_edge_checks.jl")
    load_life_probe(hooks;before_load="install_search_comparison(trial_root,ARGS[2])\n")
elseif probe_goals
    length(ARGS)==5 || error("--goals BEFORE CONTINUATION_DIR NEW_OUTPUT REFERENCE_JLS")
    include("life_goal_comparison.jl")
    load_life_probe(hooks;before_load="install_goal_comparison(trial_root,ARGS[2])\n")
else
    load_life_probe(hooks)
end
include("window_391.jl")

struct PerceptionEnd <: Exception end
function profile_life(dir,out,cached;warm=180,measure=240,sample=false,check_saved=true)
    cache_grid[]=cached
    ispath(out) && error("use an unused output path")
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    joined=deserialize(joinpath(dir,"joined-392.jls"))
    @assert LW.island_life_check_resume(joined,input,Deer)==2
    sample && Profile.init(n=12_000_000,delay=.005)
    started=Ref(UInt64(0))
    elapsed=Ref(0.)
    gc_start=Ref(Base.gc_num())
    gc_end=Ref(Base.gc_num())
    function probe(stamp,args...)
        phase_mark(0)
        sec=stamp.local_us÷1_000_000+1
        if sec==warm
            fill!(durations,0);fill!(counts,0)
            probe_plans && reset_plan_stats!()
            probe_goals && reset_goal_stats!()
            GC.gc()
            sample && Profile.clear()
            sample && Profile.start_timer()
            gc_start[]=Base.gc_num()
            started[]=time_ns()
        elseif sec==warm+measure
            elapsed[]=(time_ns()-started[])/1e9
            gc_end[]=Base.gc_num()
            throw(PerceptionEnd())
        end
    end
    try
        @test_throws PerceptionEnd LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=probe)
    finally
        sample && Profile.stop_timer()
    end
    stop=(2DAY+warm+measure)*1_000_000
    prefix(s)=[e for e in s[:events] if 2DAY*1_000_000<=e["us"]<stop]
    actual=prefix(joined.state)
    @test !isempty(actual)
    if check_saved
        @test actual==prefix(deserialize(joinpath(dir,"joined-393.jls")).state)
    end
    @test counts[1]==measure*length(LW.IDS)
    gc=Base.GC_Diff(gc_end[],gc_start[])
    report=(;warm,measure,cached,sample,elapsed_s=elapsed[],allocated=gc.allocd,gc_s=gc.total_time/1e9,
        transitions=length(actual),actors=counts[1],food_per_view=counts[2]÷counts[1],
        obstacles_per_view=counts[3]÷counts[1],objects_per_view=counts[4]÷counts[1],
        district_cells=length(input.scene.landscape.surface),visible_food_entries=counts[5],features=counts[6],
        views_with_food=counts[7],seconds=Dict(cuts[i].second=>durations[i]/1e9 for i in eachindex(cuts)))
    println(JSON3.write(report))
    flush(stdout)
    mkpath(out)
    write(joinpath(out,"times.json"),JSON3.write(report))
    sample && open(joinpath(out,"flat.txt"),"w") do io
        Profile.print(IOContext(io,:displaysize=>(10000,350));format=:flat,sortedby=:count,mincount=4)
    end
    s=joined.state
    (;actual,views=copy(counts),operations=s[:counts],positions=s[:w].positions,yaw=s[:yaw],
        bodies=map(a->LW.bodydict(s[:w].bodies[a]),LW.IDS),stock=s[:stock],
        inventory=s[:w].inventory,stores=s[:stores],cargo=s[:cargo],
        rng=Dict((a,k)=>copy(v.rng) for a in LW.IDS for (k,v) in s[:loops][a]))
end
if probe_plans
    length(ARGS)==4 || error("--plans CONTINUATION_DIR NEW_OUTPUT REFERENCE_JLS")
    @testset "Day 393 / navigation cost and recorded behavior" run_plan_probe(ARGS[2:end]...)
elseif probe_edges
    @testset "Day 393 / edge costs, search order and recorded behavior" compare_edge_runs(ARGS[3:end]...)
elseif probe_goals
    @testset "Day 393 / goal-directed waking recall" compare_goal_runs(ARGS[3:end]...;reverse_order=ARGS[1]=="--goals-reverse")
elseif abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_perception_probe.jl CONTINUATION_DIR NEW_OUTPUT")
    dir,out=ARGS
    ispath(out) && error("choose a fresh directory")
    @testset "Terrain lookup, view counts and replayed behavior" begin
        ref=profile_life(dir,joinpath(out,"original1"),false)
        for (label,cache) in (("prepared1",true),("prepared2",true),("original2",false))
            other=profile_life(dir,joinpath(out,label),cache)
            for k in keys(ref)
                @test ref[k]==other[k]
            end
        end
    end
end
