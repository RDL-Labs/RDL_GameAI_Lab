# Split the top day.jl sites reported by the unmodified sampler. Only the
# first full pass does the extra census, the second pass times the calls.
include("life_probe_copy.jl")
const focus_calls=[
    (:ground_map,"ground_continuity && !goal_arrival_enabled && update_structures!",1),
    (:goal_map,"structure=effective==\"off\" ? local_structures(",2),
    (:observe_mb,"mb_simulation && mb_observe!(mb_maps[a]",1),
    (:cues,"cue_options=cue_candidates!",1),
    (:return_projection,"mb_simulation && phase==\"exploration\" && (candidates=mb_project_return!",1),
    (:frontier,"mb_simulation && ground_continuity && phase==\"exploration\" &&",2)]
const focus_stats=zeros(Int,2,length(focus_calls))
const census_enabled=Ref(false)
const census=zeros(Int,7)
const walk_reads=Ref(0)
# Count only reads for resolving an ordinary walk, not the independent
# cached-chain validity checks. The timed pass uses the original edge table.
struct FocusWalkEdges{T}
    edges::T
end
function Base.get(w::FocusWalkEdges,key,default)
    walk_reads[]+=1
    get(w.edges,key,default)
end
function count_projection!(options,context)
    context===nothing && return
    (;frame,state)=context
    edges=length(get(state["outgoing"],frame.key,()))
    queries=Set{Tuple{DataType,Any,DataType,Any}}()
    walks=0
    for p in options
        get(p,"mb_expected",nothing)===nothing && p["action"]=="walk" || continue
        angle=get(p,"approach_angle",LW.ANGLES[get(p,"direction",0)+1])
        span=get(p,"approach_span",.5)
        push!(queries,(typeof(angle),angle,typeof(span),span))
        walks+=1
    end
    census[1]+=1
    census[2]+=length(options)
    census[3]+=walks
    census[4]+=length(queries)
    census[5]+=walks*edges
    census[6]+=length(queries)*edges
    census[7]+=walks>0 ? edges : 0
end
function record_focus!(i,t)
    focus_stats[1,i]+=Int(time_ns()-t)
    focus_stats[2,i]+=1
end
function instrument_focus!(root)
    path=joinpath(root,"src/lw/simulation/day.jl")
    lines=readlines(path)
    for (i,(key,anchor,width)) in enumerate(focus_calls)
        row=only(findall(s->startswith(strip(s),anchor),lines))
        hook=key==:return_projection ?
            "Main.census_enabled[] && Main.count_projection!(candidates,return_context)\n" : ""
        lines[row]=hook*"focus_clock=time_ns()\n"*lines[row]
        lines[row+width-1]*="\nMain.record_focus!($i,focus_clock)"
    end
    write(path,join(lines,"\n")*"\n")
    source=joinpath(root,"src/lw/learning/mb_return_outlook.jl")
    code=read(source,String)
    anchor="walks=mb_return_walks(s[\"edges\"],ids,frame.anchor)"
    @assert count(anchor,code)==1
    probe="walks=mb_return_walks(Main.census_enabled[] ? Main.FocusWalkEdges(s[\"edges\"]) : s[\"edges\"],ids,frame.anchor)"
    write(source,replace(code,anchor=>probe))
end
load_life_probe(();before_load="instrument_focus!(trial_root)\n")

function clear_spans!(pass)
    fill!(focus_stats,0)
    fill!(census,0)
    walk_reads[]=0
    census_enabled[]=pass==1
end
function collect_spans(trial)
    calls=Dict(label=>(;elapsed=focus_stats[1,i]/1e9,calls=focus_stats[2,i])
        for (i,(label,_,_)) in enumerate(focus_calls))
    @test calls[:frontier].calls==calls[:return_projection].calls>0
    @test sum(focus_stats[1,:])/1e9<trial.row.day501_s
    batches,options,walks,queries,lookups,unique_lookups,edges_once=census
    @test edges_once<=unique_lookups<=lookups
    @test queries<=walks<=options
    @test !census_enabled[] || batches>0
    @test walk_reads[]==edges_once
    work=census_enabled[] ? (;batches,options,walks,queries,lookups,unique_lookups,edges_once,walk_reads=walk_reads[]) : nothing
    (;calls,work)
end
