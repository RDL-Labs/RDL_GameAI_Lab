# Same four people and checkpoint as life_continue. Observe only the final
# navigation comparison on a disposable copy. Never make a second draw.
include("life_probe_copy.jl")
load_life_probe("if haskey(plan,\"social_peer\")",
    "Main.check_navigation_cost(a,now,phase,family,s,candidates,plan,mb_maps[a])")
include("life_continue_report.jl")

const navigation_cost=Dict(a=>LW.D("decisions"=>0,"options"=>0,"food"=>0,
    "link_scan"=>0,"link_walk"=>0,"offered"=>0,"prob_sum"=>0.,"streak"=>0,
    "longest"=>0,"previous_us"=>-1,"first"=>nothing,"types"=>Dict{String,Int}()) for a in LW.IDS)

function check_navigation_cost(a,now,phase,family,loop,options,plan,mb)
    stats=navigation_cost[a]
    stats["decisions"]+=1
    ctx=mb["parent_mb"]["resources"]
    @assert ctx["now"]==now
    for option in options
        estimate=option["mb_parent_estimate"]
        budget=estimate["planning"]
        @assert ctx["day_start_us"]<budget["deadline_us"]<=ctx["deadline_us"]
        stats["options"]+=1
        for tag in ("mb_return_link","mb_recheck","mb_abandon","mb_route")
            haskey(option,tag) || continue
            stats["types"][tag]=get(stats["types"],tag,0)+1
        end
        if startswith(option["method"],"goal_arrival:")
            stats["types"]["arrival"]=get(stats["types"],"arrival",0)+1
        end
    end
    phase=="exploration" && family=="food" || return
    stats["food"]+=1
    i=findfirst(p->get(p,"mb_return_link",false),options)
    i===nothing && return
    chosen=get(plan,"mb_return_link",false)
    if options[i]["action"]=="walk"
        stats["link_walk"]+=Int(chosen)
        return
    end
    @assert options[i]["action"]=="scan"
    probabilities=LW.method_distribution(loop,options)
    stats["offered"]+=1
    stats["prob_sum"]+=probabilities[i]
    if chosen
        stats["link_scan"]+=1
        stats["streak"]=now==stats["previous_us"]+1_000_000 ? stats["streak"]+1 : 1
        stats["previous_us"]=now
        stats["longest"]=max(stats["longest"],stats["streak"])
    end
    if stats["first"]===nothing
        describe(j)=begin
            p=options[j]
            estimate=p["mb_parent_estimate"]
            budget=estimate["planning"]
            (;method=p["method"],score=LW.method_score_parts(loop,p).score,prob=probabilities[j],
              expected=estimate["expected_actions"],upper=estimate["upper_actions"],
              remaining=budget["available_seconds"],penalty=budget["penalty"],H=loop.methods[p["method"]].H)
        end
        step=findfirst(p->p["method"]=="step_0",options)
        stats["first"]=(;sec=(now-ctx["day_start_us"])÷1_000_000,parent_H=loop.H,
            link=describe(i),forward=step===nothing ? nothing : describe(step),chosen=plan["method"])
        println(a," ",JSON3.write(stats["first"]));flush(stdout)
    end
end

function cost_day(dir,day,out)
    continue_life(joinpath(dir,"joined-$(day-1).jls"),joinpath(dir,"input.json"),out,1)
    life_write(joinpath(out,"costs.json"),navigation_cost)
    @testset "reloaded island and navigation choices" begin
        report=life_continue_report(out,day)
        for p in report.people
            stats=navigation_cost[p.actor]
            @test stats["decisions"]>0
            @test stats["link_scan"]==only(p.trace.link_scans)
        end
        life_write(joinpath(out,"report.json"),report)
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_cost_day.jl TRUSTED_DIR DAY NEW_OUTPUT")
    cost_day(ARGS[1],parse(Int,ARGS[2]),ARGS[3])
end
