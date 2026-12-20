# Run via life_perception_probe.jl --goals. Only the temporary build is edited.
using Test
const goal_enabled=Ref(false)
const goal_detail=Ref(false)
const goal_attempts=zeros(Int,2)
const goal_pressure=Tuple{String,String,Float64}[]
const goal_work=zeros(Int,5) # elapsed ns, searches, expansions, costs, no link
const goal_actions=Tuple{String,String,String}[]

function reset_goal_stats!()
    fill!(goal_attempts,0)
    fill!(goal_work,0)
    empty!(goal_pressure)
    empty!(goal_actions)
end

function instrument_goal_version(code,enabled)
    anchors=("s[\"searches\"]+=1","(solution=solution,expanded=expanded)","                mb_edge_cost(e)")
    @assert all(k->count(k,code)==1,anchors)
    # Time the entire work after the common body/H/cooldown gates, including
    # preparing the activation index. Extra work counters only in separate runs.
    code=replace(code,
        anchors[1]=>anchors[1]*"""

            Main.goal_attempts[$(enabled ? 2 : 1)]+=1
            if Main.goal_detail[]
                push!(Main.goal_pressure,(s["actor"],goal,H))
                goal_start=time_ns()
            end
            try
            """,
        anchors[2]=>"Main.goal_detail[] && (Main.goal_work[2]+=1; Main.goal_work[3]+=expanded)\n    "*anchors[2],
        anchors[3]=>"                Main.goal_detail[] && (Main.goal_work[4]+=1)\n"*anchors[3],
        "mb_reject!(s,\"wake\",\"no_goal_link\")"=>"(Main.goal_detail[] && (Main.goal_work[5]+=1); mb_reject!(s,\"wake\",\"no_goal_link\"))")
    @assert endswith(rstrip(code),"end")
    chop(rstrip(code);tail=3)*"""
        finally
            Main.goal_detail[] && (Main.goal_work[1]+=Int(time_ns()-goal_start))
        end
    end
    """
end

function install_goal_comparison(root,before)
    file=joinpath(root,"src/lw/learning/mb_map.jl")
    code=read(file,String)
    old=read(joinpath(before,"src/lw/learning/mb_map.jl"),String)
    search_start=first(only(findall("function mb_search(",old)))
    outgoing_start=first(only(findall("function mb_outgoing(",old)))
    archived=old[search_start:prevind(old,outgoing_start)]*wake_source(before)
    archived=replace(archived,"mb_search("=>"mb_search_before(","mb_simulate!("=>"mb_simulate_before!(")
    write(file,instrument_goal_version(code,true)*"\n"*instrument_goal_version(archived,false))
    day=joinpath(root,"src/lw/simulation/day.jl")
    caller="fresh=mb_simulate!("
    source=read(day,String)
    @assert count(caller,source)==1
    write(day,replace(source,caller=>"fresh=(Main.goal_enabled[] ? mb_simulate! : mb_simulate_before!)("))
    instrument_life_copy(root,"counts[a][action]=get(counts[a],action,0)+1",
        "Main.goal_detail[] && push!(Main.goal_actions,(a,action,status))")
end

# A separate counterfactual. Ask for home routes from each distinct non-home
# memory linked within four steps, without current movement/visibility gates.
# No change to the replay. This measures hypotheses, never physical returns.
function check_home_recall(saved)
    maps=deserialize(saved).state[:mb_maps]
    summary=Dict{String,Any}()
    for actor in LW.IDS
        m=maps[actor]
        terminals=get(m,"navigation_mode","explicit_join")=="goal_cues" ? Dict() : LW.mb_channel_terminals(m,"home")
        trials=[LW.mb_goal_activation(m,"home",terminals,h,4) for h in (2.,3.,7.)]
        if first(trials)===nothing
            summary[actor]=(;linked=0)
            continue
        end
        starts=sort([k for k in keys(first(trials).origins) if !m["nodes"][k]["home"]])
        outgoing=LW.mb_outgoing(m)
        @test all(t->t.origins==first(trials).origins,trials)
        function paths(activation)
            rows=[LW.mb_search(m,k,"home",m["current_us"];terminals,outgoing,activation) for k in starts]
            [(;expanded=r.expanded,path=r.solution===nothing ? String[] : r.solution.path) for r in rows]
        end
        baseline=paths(nothing)
        variants=map(paths,trials)
        stats(rows)=(;proposed=count(r->!isempty(r.path),rows),expanded=sum(r->r.expanded,rows;init=0),
            no_path_at_limit=count(r->isempty(r.path) && r.expanded==64,rows),
            different=count(i->rows[i].path!=baseline[i].path,eachindex(rows)))
        summary[actor]=(;linked=length(starts),before=stats(baseline),H2=stats(variants[1]),
            H3=stats(variants[2]),H7=stats(variants[3]),
            changed_H2_H7=count(i->variants[1][i].path!=variants[3][i].path,eachindex(starts)))
    end
    summary
end

function compare_goal_runs(dir,out,reference;reverse_order=false)
    ispath(out) && error("use a fresh output directory")
    before=deserialize(reference)
    after=nothing
    reports=Dict{String,Any}()
    order=reverse_order ? ("after1","before1","before2","after2") : ("before1","after1","after2","before2")
    for label in (order...,"before_detail","after_detail")
        goal_enabled[]=startswith(label,"after")
        goal_detail[]=endswith(label,"detail")
        path=joinpath(out,label)
        current=profile_life(dir,path,true;check_saved=!goal_enabled[])
        i=goal_enabled[] ? 2 : 1
        @test goal_attempts[i]>0 && goal_attempts[3-i]==0
        if goal_enabled[] && after===nothing
            after=current
        end
        ref=goal_enabled[] ? after : before
        @test keys(current)==keys(ref)
        for key in keys(current)
            @test isequal(current[key],ref[key])
        end
        times=JSON3.read(read(joinpath(path,"times.json"),String))
        if goal_detail[]
            @test length(goal_pressure)==sum(goal_attempts)
            @test length(goal_actions)==times.actors
            hist=Dict(a=>Dict(k=>count(x->x[1]==a && x[2]==k,goal_actions)
                for k in unique(x[2] for x in goal_actions if x[1]==a)) for a in LW.IDS)
            reports[label]=(;attempts=sum(goal_attempts),H_range=extrema(last.(goal_pressure)),
                goals=unique(x[2] for x in goal_pressure),wake_s=goal_work[1]/1e9,
                searches=goal_work[2],expanded=goal_work[3],costs=goal_work[4],no_link=goal_work[5],actions=hist)
            if goal_enabled[]
                old_actions=deserialize(joinpath(out,"actions.jls"))
                reports["action_status_changes"]=count(i->goal_actions[i]!=old_actions[i],eachindex(goal_actions))
            else
                serialize(joinpath(out,"actions.jls"),copy(goal_actions))
            end
        else
            reports[label]=(;times.elapsed_s,times.allocated,times.gc_s,plans_s=times.seconds.plans,
                times.transitions,times.actors)
        end
    end
    reports["equal"]=Dict(string(k)=>isequal(before[k],after[k]) for k in keys(before))
    write(joinpath(out,"comparison.json"),JSON3.write(reports))
    println(JSON3.write(reports))
    goal_detail[]=false
    home_recall=check_home_recall(joinpath(dir,"joined-393.jls"))
    write(joinpath(out,"home.json"),JSON3.write(home_recall))
    println(JSON3.write(home_recall))
end
