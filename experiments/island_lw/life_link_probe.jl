# Trace the food choice after its single draw, and its feedback on the next tick.
# Only the disposable four-person source copy is instrumented.
include("life_probe_copy.jl")
load_life_probe([
    "if haskey(plan,\"social_peer\")" =>
        "family==\"food\" && Main.link_choice(a,now,s,candidates,plan,mb_maps[a],target)",
    "s.h_mode==:forecast_difference && (completion_reward=goal ? last(s.events).reward : nothing)" =>
        "t.family==\"food\" && Main.link_feedback(a,t.source,last(s.events),value,mb_maps[a])"
])
include("window_391.jl")

const LINK="mb_return_link"
const traces=Dict{String,IO}()
const base_us=Ref(0)
const edge_numbers=Dict{String,Int}()
const last_scan=Dict{String,String}()
const first_sample=Set{String}()
seconds(us)=(us-base_us[])÷1_000_000
function emit(name,row)
    io=traces[name]
    position(io)==0 && println(io,join(keys(row),'\t'))
    println(io,join(values(row),'\t'))
end

function link_choice(a,now,s,options,plan,mb,target)
    @assert s.probabilistic && s.h_mode==:forecast_difference
    sec=seconds(now)
    chosen=plan["method"]
    parts=[LW.method_score_parts(s,p) for p in options]
    scores=[part.score for part in parts]
    probs=LW.relational_score_distribution(scores)
    sel=only(findall(p->p["method"]==chosen,options))
    @assert probs[sel]≈plan["selection_probability"]
    link=findfirst(p->p["method"]==LINK,options)
    scan=link!==nothing && options[link]["action"]=="scan"
    emit("choices",(;a,sec,chosen,action=plan["action"],parent=s.H,visible=target!==nothing,
        link=link===nothing ? "-" : options[link]["action"],n=length(options)))
    scan || return
    chosen==LINK && (last_scan[a]=s.trial.source)
    p=options[link]
    e=p["mb_parent_estimate"]
    parent=mb["parent_mb"]
    active=get(parent["active"],"food",nothing)
    b=LW.mb_plan_budget(mb,e,"food") # pure read; used only for the shadow scores
    # No alternative draws or updates. Keep every other final score unchanged.
    function shadow(cost)
        adjusted=copy(scores)
        adjusted[link]-=cost
        LW.relational_score_distribution(adjusted)
    end
    budget=haskey(e,"planning") || b===nothing ? 0. : b["penalty"]
    effort=haskey(e,"planning") ? 0. : .1log1p(e["upper_actions"])
    step=findfirst(c->c["method"]=="step_0",options)
    move=findall(c->c["action"] in ("walk","run"),options)
    rival=isempty(move) ? nothing : move[argmax(scores[move])]
    edge=get!(edge_numbers,string(p["mb_edge"]),length(edge_numbers)+1)
    meta=s.methods[LINK]
    uniform=shadow(budget+effort)
    charged=count(options) do c
        est=get(c,"mb_parent_estimate",nothing)
        est!==nothing && haskey(est,"planning")
    end
    emit("scans",(;a,sec,chosen,parent=s.H,H=meta.H,Hcost=parts[link].penalty,
        learned=parts[link].learned,priority=p["priority"],score=scores[link],prob=probs[link],
        n=length(options),moves=length(move),move_prob=sum(probs[move]),edge,
        best_move=rival===nothing ? "-" : options[rival]["method"],
        move_score=rival===nothing ? NaN : scores[rival],
        step_score=step===nothing ? NaN : scores[step],step_prob=step===nothing ? NaN : probs[step],
        planned=haskey(e,"planning"),budget,effort,
        deadline=b===nothing ? NaN : seconds(b["deadline_us"]),
        available=b===nothing ? NaN : b["available_seconds"],
        expected=e["expected_actions"],upper=e["upper_actions"],
        active_since=active===nothing ? NaN : seconds(active["started_us"]),
        charged,budget_only=shadow(budget)[link],both=uniform[link],
        both_move=sum(uniform[move]),both_best=options[argmax(uniform)]["method"]))
    if !(a in first_sample) || sec in (600,3600,7200,8639)
        push!(first_sample,a)
        rows=map(eachindex(options)) do i
            c=options[i];m=c["method"];node=s.methods[m]
            est=get(c,"mb_parent_estimate",LW.D())
            (;method=m,action=c["action"],priority=c["priority"],H=node.H,threshold=node.threshold,
                forecast_H=get(c,"forecast_H",nothing),prior=get(c,"observation_log_prior",0.),
                parts=parts[i],prob=probs[i],planning=get(est,"planning",nothing),
                expected=get(est,"expected_actions",nothing),upper=get(est,"upper_actions",nothing),
                outlook=get(c,"mb_return_outlook",nothing))
        end
        println(traces["samples"],JSON3.write((;a,sec,chosen,parent=s.H,resources=parent["resources"],
            active=active===nothing ? nothing : active["estimate"],rows)))
    end
end

function link_feedback(a,source,event,value,mb)
    source==get(last_scan,a,nothing) || return
    @assert event.source==source && event.method==LINK
    delete!(last_scan,a)
    records=mb["parent_mb"]["records"]
    record=isempty(records) || last(records)["source"]!=source ? LW.D() : last(records)
    emit("feedback",(;a,source,observed=value,method_evidence=event.E,
        forecast=event.method_forecast!==nothing,before=event.H_before,after=event.H_after,
        parent=event.goal_H_after,increment=event.goal_H_increment,
        pressure=get(record,"planning_pressure",NaN),delay=get(record,"delay",NaN),
        stagnation=get(record,"stagnation",NaN),excess=get(record,"energy_excess",NaN)))
end

function replay_link(dir,day,out)
    mkdir(out)
    joined=deserialize(joinpath(dir,"joined-$(day-1).jls"))
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    base_us[]=LW.island_life_check_resume(joined,input,Deer)*DAY*1_000_000
    for name in ("choices","scans","feedback","samples")
        traces[name]=open(joinpath(out,name*(name=="samples" ? ".jsonl" : ".tsv")),"w")
    end
    function observe_tick(stamp,w,last,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000
        if sec==180 || (sec+1)%1200==0
            foreach(flush,values(traces))
            println("second ",sec);flush(stdout)
        end
    end
    result=try
        LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
    finally
        foreach(close,values(traces))
    end
    actual=result.state
    saved=deserialize(joinpath(dir,"joined-$day.jls")).state
    @testset "instrumented day $day" begin
        @test isequal(actual[:events],saved[:events])
        for k in ("counts","physical","home_activity")
            @test isequal(last(actual[:daily])[k],last(saved[:daily])[k])
        end
        for a in LW.IDS
            x,y=actual[:loops][a],saved[:loops][a]
            @test keys(x)==keys(y) && all(v.rng==y[k].rng for (k,v) in x)
            @test isequal(LW.loop_snapshot(x["food"]),LW.loop_snapshot(y["food"]))
        end
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_link_probe.jl TRUSTED_DIR DAY NEW_TRACE_DIR")
    replay_link(ARGS[1],parse(Int,ARGS[2]),ARGS[3])
end
