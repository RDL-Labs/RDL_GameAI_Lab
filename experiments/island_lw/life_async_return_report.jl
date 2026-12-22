# The trace analysis reads only recorded decisions. ScanCheck is a separate control.
using JSON3
include(joinpath(@__DIR__,"../../src/geometry/RDLMigrationProbe.jl"))
using .RDLMigrationProbe
const RETURN_SEC=8640
const NIGHT_SEC=11520
const DAY_SEC=17280
dist(p,h)=hypot(p[1]-h[1],p[2]-h[2])
read_trace(path)=JSON3.read(read(path,String))

module ScanCheck
const D=Dict{String,Any}
check(ok,msg)=ok || error(msg)
include("../../src/lw/decision/basic_loop.jl")
include("../../src/lw/decision/navigation_forecast.jl")
include("../../src/lw/decision/relation_field.jl")
include("../../src/lw/perception/home_distance.jl")
include("../../src/lw/learning/mb_place.jl")

# Isolated control, not a reconstruction of C's memory. Keep other candidates
# out to examine only the scan's own evidence across one full turn.
function full_turn()
    loop=BasicLoop("test:home")
    place=mb_place_state()
    place["complete"]=place["active"]=true
    est=place["estimate"]
    est["known"]=true
    est["uncertainty"]=4.
    est["forward"]=60.
    n=0
    for op in 1:6
        c=mb_place_candidate!(place,nothing)
        plan=choose_method!(loop,[c],op)
        @assert plan["action"]=="scan" && plan["scan_angle"]==60.
        forecast=navigation_forecast(plan,nothing,nothing,"home")
        receipt=D("forward"=>0.,"right"=>0.,"yaw"=>plan["scan_angle"],"operation"=>op)
        mb_place_recall!(place,nothing,receipt,false)
        evidence=navigation_forecast_result(forecast,nothing,())
        @assert evidence===nothing
        resolve_method!(loop,op,forecast_method_evidence(0.,false,true,false),false;
            goal_H_increment=0.,goal_forecast=(0.,0.),method_forecast=evidence,creditable=false)
        n+=1
    end
    method_H=loop.methods[place["method"]].H
    next_action=mb_place_candidate!(place,nothing)["action"]
    @assert iszero(method_H) && next_action=="scan"
    (;n,method_H,next_action,uncertainty=est["uncertainty"])
end
end

function original_bounds(trial,scene)
    c=trial.people.npc_c
    a=c.actions
    @assert a.walk+a.scan+a.eat+a.retrieve+a.thinking_wait==DAY_SEC
    @assert c.food_returns==0 && c.food_trips==1
    # At most one delayed exploration decision can arrive after RETURN_SEC.
    # The previous step forecast cannot continue across the phase change.
    non_outdoor_food=a.walk-c.food_walk
    min_wait=DAY_SEC-RETURN_SEC-(non_outdoor_food+1+a.scan+a.eat+a.retrieve)
    point=Tuple(c.end_position)
    home=Tuple(scene.home)
    @assert dist(point,home)≈c.end_distance
    ray=(home.-point)./c.end_distance
    blockers=NamedTuple[]
    for obj in scene.obstacles
        circle=RDLMigrationProbe.Circle(obj...)
        segment_hit(point,home,circle,0.) || continue
        push!(blockers,(;circle=obj,first_hit=ray_hit(point,ray,circle)))
    end
    # Hypothetical geometry only, two half-unit lateral probes facing the camp.
    # Neither ground feasibility nor the actual heading is inferred here.
    side=(-ray[2],ray[1])
    side_blocked=map((-.5,.5)) do offset
        p=point.+offset.*side
        any(obj->segment_hit(p,home,RDLMigrationProbe.Circle(obj...),0.),scene.obstacles)
    end
    (;actions=a,food_walk=c.food_walk,max_home_walk=non_outdoor_food,min_wait,
       end_position=point,end_distance=c.end_distance,blockers,side_blocked)
end

function histogram(keys)
    counts=Dict{String,Int}()
    for k in keys
        label=string(k)
        counts[label]=get(counts,label,0)+1
    end
    counts
end
function top_methods(keys)
    counts=histogram(keys)
    ranked=sort(collect(counts),by=p->(-last(p),first(p)))
    [(;method=k,n=v) for (k,v) in first(ranked,4)]
end

function window(rows,home,from,until)
    until<=from && return nothing
    frames=rows[from+1:until]
    origin=rows[from].position
    start_distance=dist(origin,home)
    waits=count(f->f.action=="thinking_wait",frames)
    walks=filter(f->f.action=="walk",frames)
    replies=filter(f->f.leg=="home" && f.detail!==nothing,frames)
    choices=filter(f->f.detail.choice!==nothing && f.detail.probability!==nothing,replies)
    delays=sort([f.detail.delay for f in replies])
    h=[f.detail.H for f in replies]
    camp=filter(f->f.method=="mb_place:camp",replies)
    camp_scans=count(f->f.action=="scan",camp)
    camp_walks=count(f->f.action=="walk",camp)
    detail=isempty(replies) || !haskey(first(replies).detail,:camp) ? nothing : (
        fire_seen=count(f->f.detail.camp.visible,replies),
        uncertainty=(first(replies).detail.camp.uncertainty,last(replies).detail.camp.uncertainty),
        turns_60=count(f->f.action=="scan" && f.detail.camp.scan_angle==60,camp),
        uncertain_scans=count(f->f.action=="scan" && f.detail.camp.uncertainty>3.,camp))
    path_length=sum(f->dist(f.position,rows[f.sec].position),walks;init=0.)
    finish=last(frames).position
    toward=count(f->dist(f.position,home)<dist(rows[f.sec].position,home),walks)
    (;from,until,origin,finish,start_distance,end_distance=dist(finish,home),toward,
      min_distance=minimum(f->dist(f.position,home),frames),path_length,
      waits,walks=length(walks),continued=count(f->f.continuing,walks),
      scans=count(f->f.action=="scan",frames),blocked=count(f->f.status=="blocked",walks),
      home_replies=length(replies),sight=histogram(f.detail.sight for f in replies),
      camp_scans,camp_walks,detail,methods=top_methods(f.method for f in replies),
      delay_p95=isempty(delays) ? nothing : delays[cld(95length(delays),100)],
      H=isempty(h) ? nothing : (first(h),maximum(h),last(h)),
      samples=length(choices),walk_absent=count(f->f.detail.choice.n_walk==0,choices),
      mean_p_walk=isempty(choices) ? nothing : sum(f->f.detail.choice.p_walk,choices)/length(choices))
end

function milestone(r)
    c=r.detail
    (;sec=r.sec,observed_sec=r.sec-c.delay,action=r.action,method=r.method,sight=c.sight,
      H=c.H,p_walk=c.choice===nothing ? nothing : c.choice.p_walk,camp=get(c,:camp,nothing))
end

function analyze_trace(t)
    rows=t.rows
    h=t.home
    c=t.summary
    @assert length(rows)==DAY_SEC && all(i->rows[i].sec==i-1,eachindex(rows))
    @assert all(r->r.phase==(r.sec<NIGHT_SEC ? "return" : "night"),rows[RETURN_SEC+1:end])
    @assert all(r->!r.continuing || r.sec<NIGHT_SEC,rows)
    @assert histogram(r.action for r in rows)==Dict(string(k)=>v for (k,v) in pairs(c.actions))
    @assert count(f->f.leg=="home" && f.action=="walk" && f.status=="performed",rows)==t.people.npc_c.home_walk_s
    arrival=findnext(r->dist(r.position,h)<=1.25,rows,RETURN_SEC+1)
    stop=something(arrival,DAY_SEC)
    alone=findnext(r->r.sleeping==3,rows,RETURN_SEC+1)
    turn=findnext(r->r.leg=="home" && r.detail!==nothing,rows,RETURN_SEC+1)
    @assert turn!==nothing
    seen=findnext(r->r.leg=="home" && r.detail!==nothing && r.detail.sight=="seen",rows,turn)
    split=seen===nothing || seen>stop ? nothing : seen-1
    has_camp=haskey(rows[turn].detail,:camp)
    fire=has_camp ? findnext(r->r.leg=="home" && r.detail!==nothing && r.detail.camp.visible,rows,turn) : nothing
    fire=fire===nothing || fire>stop ? nothing : fire
    last_walk=findlast(r->r.action=="walk" && r.status=="performed",rows[RETURN_SEC+1:stop])
    last_walk_sec=isnothing(last_walk) ? nothing : last_walk-1+RETURN_SEC
    # Longest unbroken interval without displacement, including the final interval.
    left=RETURN_SEC
    gap=(left,left)
    for j in RETURN_SEC+1:stop
        if rows[j].position!=rows[j-1].position
            j-1-left>gap[2]-gap[1] && (gap=(left,j-1))
            left=j
        end
    end
    stop-left>gap[2]-gap[1] && (gap=(left,stop))
    (;i=t.i,max_radius=t.people.npc_c.max_radius,food_trips=c.food_trips,food_returns=c.food_returns,
       picked=c.picked,end_distance=c.end_distance,
       first_home_sec=turn-1,arrival_sec=isnothing(arrival) ? nothing : arrival-1,last_walk_sec,
       first_home=milestone(rows[turn]),
       first_seen=split===nothing ? nothing : milestone(rows[seen]),
       first_fire=fire===nothing ? nothing : milestone(rows[fire]),
       pre_sight=split===nothing ? nothing : window(rows,h,turn-1,split),
       after_fire=fire===nothing ? nothing : window(rows,h,fire-1,stop),
       longest_still=window(rows,h,gap...),
       return_window=window(rows,h,RETURN_SEC,min(stop,NIGHT_SEC)),
       night=window(rows,h,NIGHT_SEC,stop),
       others_asleep=alone===nothing ? nothing : window(rows,h,alone-1,stop))
end

function analyze_dir(dirs)
    base=read_trace(joinpath(@__DIR__,"life_async_walk_501.json"))
    trial=only(filter(r->r.mode=="uncapped" && r.continue_walk,base.rows))
    files=filter(f->occursin(r"^c-\d+\.json$",basename(f)),reduce(vcat,[readdir(dir;join=true) for dir in dirs]))
    sample=read_trace(first(files))
    runs=NamedTuple[]
    for f in files
        t=read_trace(f)
        @assert t.hashes==base.hashes && t.start==sample.start && t.home==sample.home
        @assert t.features==sample.features && t.obstacles==sample.obstacles
        push!(runs,analyze_trace(t))
    end
    sort!(runs;by=r->r.i)
    @assert allunique(r.i for r in runs)
    (;hashes=base.hashes,features=sample.features,home=sample.home,range=sample.range,
      original=original_bounds(trial,sample),scan_control=ScanCheck.full_turn(),runs)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("life_async_return_report.jl TRACE_DIR [TRACE_DIR...] NEW_REPORT")
    ispath(last(ARGS)) && error("choose a new report")
    result=analyze_dir(ARGS[1:end-1])
    open(last(ARGS),"w") do io
        JSON3.pretty(io,result)
        println(io)
    end
end
