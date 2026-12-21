# Day 393 diagnostics only. Use life_perception_probe.jl --plans with a trusted
# reference returned by profile_life. No hooks are installed in normal LW.
using Test

# Disjoint spans in day.jl, from each anchor up to the next executed anchor.
const plan_cuts=[
    "setup"=>"plans=D()",
    "actor_setup"=>"integrate(a,now,obs[a]);o=obs[a];plan=nothing",
    "observe"=>"mb_simulation && mb_observe!(mb_maps[a]",
    "food_targets"=>"if mb_simulation && tree_resources !== nothing && any(",
    "place_arrival"=>"camp_view=configured_camp_landmark ? configured_camp_landmark_view(",
    "body"=>"replenishing=false;food_worried=",
    "daily"=>"if daily_delivery_enabled && !observing && !(a in trade_training_participants)",
    "feedback"=>"# Carrying raw food must not override energy-maintenance selection.",
    "structure"=>"if ground_perception && ground_continuity\n                    # Use this tick",
    "other_actions"=>"messages=[m for m in reverse(o",
    "interaction"=>"if plan===nothing && symbol_meeting_enabled",
    "continuation"=>"if get(spec,:gradient_roll,false) && plan===nothing",
    "generate_base"=>"candidates=search_candidates(moves[a],target,s)",
    "generate_landmarks"=>"if landmark_routes\n                                if routes[a]",
    "generate_ground"=>"# Local paths are movement options",
    "generate_cues"=>"if general_landmarks && target===nothing",
    "generate_routes"=>"if mb_simulation && (target===nothing || mb_maps[a]",
    "simulate"=>"fresh=mb_simulate!(mb_maps[a]",
    "after_simulate"=>"food_goal_route_filter!(mb_maps[a],fresh,family)",
    "clean_methods"=>"filter!(p->!(startswith(first(p),\"mb_route:\")",
    "restrict"=>"reposition && project_search_review!(",
    "fields"=>"counterfactual=nothing;field_trace=nothing",
    "preview"=>"sleep_maintenance && wake_sleep_usage!(",
    "other_scores"=>"bundle_trace=experience_bundles ? project_bundles!(",
    "return_offer"=>"return_context=mb_simulation && phase==\"exploration\"",
    "route_arrival"=>"mb_simulation && (candidates=mb_route_control!(",
    "estimate"=>"mb_simulation && (candidates=mb_parent_candidates!(",
    "outlook"=>"mb_simulation && phase==\"exploration\" && (candidates=mb_project_return!(",
    "choose"=>"plan=choose_method!(s,candidates,source)",
    "selected"=>"if haskey(plan,\"social_peer\")",
    "work"=>"if fishing_rod_item_id!==nothing\n                tool_choice=",
    "parent_begin"=>"if mb_simulation && haskey(pending,a) && !get(plan,\"configured_observation\"",
    "steering"=>"if continuous_descent && !get(plan,\"configured_observation\"",
    "finish"=>"if get(spec,:gradient_roll,false) && basic_loop",
]
# Nested times overlap the spans above and sometimes each other.
const detail_calls=[
    ("learning/mb_map.jl","mb_search"),
    ("learning/mb_map.jl","mb_outgoing"),
    ("learning/mb_return_outlook.jl","mb_return_outlook!"),
    ("learning/mb_recognition.jl","mb_correspondences"),
    ("learning/mb_daily_plan.jl","mb_daily_request!"),
    ("decision/basic_loop.jl","method_distribution"),
    ("decision/basic_loop.jl","method_choice"),
    ("perception/observed_cues.jl","observed_cues"),
    ("perception/observed_cues.jl","cue_candidates!"),
    ("learning/mb_goal_cues.jl","mb_goal_cue_project!"),
    ("learning/mb_exploration_relations.jl","mb_exploration_project!"),
]
const detail_labels=[last.(detail_calls); "edge_sort"; "queue_sort"; "return_sort"]
const spans=zeros(Int64,5,length(plan_cuts))
const details=zeros(Int64,5,length(detail_labels))
const alloc_buffer=Ref{Int64}(0)
const previous_cut=Ref(0)
const previous_clock=Ref((0,0,0))
Base.@kwdef mutable struct SearchWork
    edge_cost_calls::Int=0
    enqueued::Int=0
    expanded::Int=0
    searches::Int=0
    builds::Int=0
    return_keys::Int=0
    return_expanded::Int=0
    distinct_edges::Int=0
    unchanged_queues::Int=0
    unchanged_keys::Int=0
end
const work=Ref(SearchWork())
const search_edges=Set{String}()
const count_keys=Ref(false)
function reset_plan_stats!()
    @assert previous_cut[]==0
    fill!(spans,0);fill!(details,0);work[]=SearchWork()
end
function plan_clock()
    Base.gc_bytes(alloc_buffer)
    (Int(time_ns()),Int(Base.gc_time_ns()),alloc_buffer[])
end
function record_plan!(stats,i,t0,t1)
    for j in 1:3
        stats[j,i]+=t1[j]-t0[j]
    end
end
function plan_cut!(i,n=0)
    clock=plan_clock()
    last=previous_cut[]
    last!=0 && record_plan!(spans,last,previous_clock[],clock)
    if i!=0
        spans[4,i]+=1;spans[5,i]+=n
    end
    previous_cut[]=i;previous_clock[]=clock
end
function finish_detail!(i,t,n=0)
    record_plan!(details,i,t,plan_clock())
    details[4,i]+=1;details[5,i]+=n
end
function note_edges!(edges)
    prior=length(search_edges)
    union!(search_edges,edges)
    work[].distinct_edges+=length(search_edges)-prior
end

function instrument_plans!(root)
    # Normalise line endings in the disposable copy only.
    day=joinpath(root,"src/lw/simulation/day.jl")
    write(day,replace(read(day,String),"\r\n"=>"\n"))
    for (i,(label,anchor)) in enumerate(plan_cuts)
        units=label in ("restrict","fields","return_offer","estimate","outlook","route_arrival","choose") ?
            ",length(candidates)" : ""
        label=="clean_methods" && (units=",length(s.methods)")
        instrument_life_copy(root,anchor,"Main.plan_cut!($i$units)")
    end
    instrument_life_copy(root,"island_life!==nothing && island_life_step!","Main.plan_cut!(0)")
    # Surround whole function bodies (including early returns) with a timer.
    for (i,(file,name)) in enumerate(detail_calls)
        path=joinpath(root,"src/lw",file)
        code=read(path,String)
        start=first(only(findall("function "*name*"(",code)))
        entry=findnext('\n',code,start)
        stop=first(findnext(r"(?m)^end\r?$",code,entry))
        units=startswith(name,"method_") ? "length(candidates)" : "0"
        write(path,code[1:entry]*"    timer_start=Main.plan_clock()\n    try\n"*
            code[nextind(code,entry):prevind(code,stop)]*
            "    finally\n        Main.finish_detail!($i,timer_start,$units)\n    end\n"*code[stop:end])
    end
    function change!(file,edits...)
        path=joinpath(root,"src/lw/learning",file)
        code=read(path,String)
        for (anchor,replacement) in edits
            @assert length(findall(anchor,code))==1 anchor
            code=replace(code,anchor=>replacement)
        end
        write(path,code)
    end
    # The first timer covers filtering and sorting. Each queue timer stops
    # before truncation. Count edge evaluations and return keys only in a separate replay.
    n=length(detail_calls)
    change!("mb_map.jl",
        "expanded=0;solution=nothing"=>"expanded=0;solution=nothing;Main.count_keys[] && empty!(Main.search_edges)",
        "empty!(ranked_edges)"=>"sort_start=Main.plan_clock()\n        empty!(ranked_edges)",
        "                mb_edge_cost(e)"=>
            "                Main.count_keys[] && (Main.work[].edge_cost_calls+=1)\n"*
            "                mb_edge_cost(e)",
        "sort!(ranked_edges)"=>
            "sort!(ranked_edges)\n"*
            "        Main.finish_detail!($(n+1),sort_start,length(ranked_edges))\n"*
            "        Main.count_keys[] && Main.note_edges!(last.(ranked_edges))",
        "next_path=vcat(item.path,[key])"=>
            "Main.count_keys[] && (Main.work[].enqueued+=1)\n            next_path=vcat(item.path,[key])",
        "sort!(queue,by=x->(x.cost,x.path_key));"=>
            "sort_start=Main.plan_clock()\n"*
            "        sort!(queue,by=x->(x.cost,x.path_key));"*
            "Main.finish_detail!($(n+2),sort_start,length(queue));",
        "(solution=solution,expanded=expanded)"=>"Main.work[].expanded+=expanded\n    (solution=solution,expanded=expanded)",
        "s[\"searches\"]+=1"=>"s[\"searches\"]+=1;Main.work[].searches+=1")
    change!("mb_return_outlook.jl",
        "for key in get(incoming,item.node"=>"queue_before=length(queue)\n        for key in get(incoming,item.node",
        "state[\"builds\"]+=1"=>"state[\"builds\"]+=1;Main.work[].builds+=1",
        "sort!(queue,by=x->(x.cost,x.node,x.path_key));" =>
            "keys_before=Main.work[].return_keys\n"*
            "        sort_start=Main.plan_clock()\n"*
            "        sort!(queue,by=Main.count_keys[] ? "*
            "(x->(Main.work[].return_keys+=1;(x.cost,x.node,x.path_key))) : (x->(x.cost,x.node,x.path_key)));"*
            "Main.finish_detail!($(n+3),sort_start,length(queue))\n"*
            "        if length(queue)==queue_before\n"*
            "            Main.work[].unchanged_queues+=1\n"*
            "            Main.work[].unchanged_keys+=Main.work[].return_keys-keys_before\n"*
            "        end\n"*
            "        ",
        "state[\"paths\"]=paths"=>"Main.work[].return_expanded+=expanded\n    state[\"paths\"]=paths")
end

function plan_rows(stats,labels)
    Dict(labels[i]=>(;elapsed=stats[1,i]/1e9,gc=stats[2,i]/1e9,bytes=stats[3,i],
        calls=stats[4,i],units=stats[5,i]) for i in eachindex(labels))
end
function run_plan_probe(dir,out,reference)
    ispath(out) && error("use a new output directory")
    ref=deserialize(reference)
    for label in ("timing1","timing2","keys")
        count_keys[]=label=="keys"
        path=joinpath(out,label)
        result=profile_life(dir,path,true)
        @test keys(ref)==keys(result)
        for key in keys(ref)
            @test isequal(ref[key],result[key])
        end
        @test previous_cut[]==0
        @test spans[4,1]==240 && spans[4,2]==960
        if count_keys[]
            @test work[].edge_cost_calls==work[].distinct_edges
        end
        report=(;spans=plan_rows(spans,first.(plan_cuts)),details=plan_rows(details,detail_labels),work=work[])
        write(joinpath(path,"plans.json"),JSON3.write(report))
    end
end
