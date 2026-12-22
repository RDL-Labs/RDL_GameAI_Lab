# Offline only. Keep directions separate in the actual draw, then measure how
# much mass they would have as one relation at that same instant. No redraw.
include("life_wear_report.jl")
include("../../src/common/relational_selection.jl")

camp_worn(p)=startswith(p.method,"cue:surface:worn_ground:")
camp_dim(p)=p.action=="walk" && startswith(p.method,"cue:light:dim:")
camp_move(p)=p.action in ("walk","run")
function camp_group(p)
    camp_worn(p) && return "worn_scan"
    camp_dim(p) && return "dim_walk"
    startswith(p.method,"step_") && return "step"
    startswith(p.method,"cue:shape:") && return "shape_"*p.action
    startswith(p.method,"cue:light:bright:") && return "bright_"*p.action
    p.method=="mb_return_link" && return "link_"*p.action
    p.method=="survey" && return "survey"
    "other_"*p.action
end

function camp_row(draw,step,feedback)
    candidates=draw.options
    chosen=candidates[draw.selected]
    @assert step.sec==draw.sec && step.sig[2]=="food" && step.sig[3]==chosen.action && step.sig[6]==chosen.method
    @assert feedback===nothing || feedback.method==chosen.method
    probs=Float64[p.prob for p in candidates]
    scores=Float64[p.score for p in candidates]
    @assert relational_score_distribution(scores)≈probs
    @assert all(p->isapprox(p.priority+p.learned-p.penalty+p.prior,p.score;atol=1e-12),candidates)
    worn=findall(camp_worn,candidates)
    dim=findall(camp_dim,candidates)
    moves=findall(camp_move,candidates)
    # Remove only the explicitly recorded local exploration terms in the shadow.
    unpriced=relational_score_distribution([p.score-p.bonus+p.place_cost for p in candidates])
    peak=maximum(probs[worn];init=0.)
    normalizer=1-sum(probs[worn])+peak
    (;sec=draw.sec,x=draw.position[1],z=draw.position[2],x2=step.position[1],z2=step.position[2],
        yaw=draw.yaw,method=chosen.method,action=chosen.action,executed=step.sig[3],status=step.sig[5],
        parent=draw.parent,threshold=draw.threshold,technique=draw.technique,technique_H=draw.technique_H,
        acquisition=draw.acquisition,target=draw.target,visible=draw.visible,effort=draw.effort,selected=chosen,feedback,
        candidates,move_p=sum(probs[moves]),worn_p=sum(probs[worn]),dim_p=sum(probs[dim]),
        worn_grouped=peak/normalizer,move_grouped=sum(probs[moves])/normalizer,
        worn_unpriced=sum(unpriced[worn]),move_unpriced=sum(unpriced[moves]),
        dim_unpriced=sum(unpriced[dim]))
end

function camp_groups(rows)
    offers=Dict{String,Vector{Any}}()
    selected=Dict{String,Vector{Any}}()
    for r in rows
        for p in r.candidates
            push!(get!(() -> Any[],offers,camp_group(p)),p)
        end
        push!(get!(() -> Any[],selected,camp_group(r.selected)),r)
    end
    result=Dict{String,Any}()
    for (group,options) in offers
        actual=get(selected,group,Any[])
        walked=filter(is_walk,actual)
        resolved=filter(r->r.feedback!==nothing,actual)
        result[group]=(;offers=length(options),per_draw=length(options)/length(rows),
            prob=sum(p->p.prob,options)/length(rows),chosen=length(actual),
            mean_score=mean(p->p.score,options),mean_priority=mean(p->p.priority,options),
            mean_learned=mean(p->p.learned,options),mean_H_cost=mean(p->p.penalty,options),
            mean_H=mean(p->p.H,options),max_H=maximum(p->p.H,options),
            priced=count(p->p.place_H!==nothing,options),
            chosen_with_place_H=count(r->something(r.selected.place_H,0.)>0,actual),
            mean_place_cost=mean(p->p.place_cost,options),mean_bonus=mean(p->p.bonus,options),
            mean_return_cost=mean(p->p.return_cost,options),
            resolved=length(resolved),forecast=count(r->r.feedback.forecast!==nothing,resolved),
            H_changed=count(r->r.feedback.before!=r.feedback.after,resolved),
            walk=walk_stats(walked))
    end
    @assert sum(r.prob for r in values(result))≈1.
    result
end

function camp_band(rows)
    isempty(rows) && return nothing
    walks=filter(is_walk,rows)
    dim=filter(r->camp_dim(r.selected),walks)
    (;start=first(rows).sec,stop=last(rows).sec,n=length(rows),
        parent_start=first(rows).parent,parent_end=last(rows).parent,
        technique_H_start=first(rows).technique_H,technique_H_end=last(rows).technique_H,
        radius_max=maximum(radius_after,rows),move_p=mean(r->r.move_p,rows),
        dim_p=mean(r->r.dim_p,rows),worn_p=mean(r->r.worn_p,rows),
        walk=walk_stats(walks),dim=walk_stats(dim),
        other=walk_stats(filter(r->!camp_dim(r.selected),walks)))
end

# Keep exact probabilities on the real candidate set. Grouping worn cues or
# removing a place term below is a one-decision sensitivity check only.
function camp_summary(rows)
    isempty(rows) && return nothing
    feedback=filter(r->r.feedback!==nothing,rows)
    causes=Dict{String,Float64}()
    for r in feedback
        step=r.feedback
        step.increment>0 || continue
        key=step.causes===nothing ? "other" :
            join(sort([string(k) for (k,v) in pairs(step.causes) if v==maximum(values(step.causes))]),"+")
        causes[key]=get(causes,key,0.)+step.increment
    end
    (;all=camp_band(rows),threshold=unique(r.threshold for r in rows),
      parent_levels=[count(r->min(2,floor(Int,r.parent/r.threshold))==level,rows) for level in 0:2],
      technique=Dict(string(k)=>count(r->r.technique==k,rows) for k in unique(r.technique for r in rows)),
      acquisition_choices=length(unique(r.acquisition for r in rows)),
      visible=count(r->r.visible>0,rows),target=count(r->r.target,rows),
      parent_increase=causes,resolved=length(feedback),
      cycles=length(loops(rows)),outer=camp_band(filter(r->radius(r)>=WEAR_EXCURSION.outer,rows)),
      shadow=(;move_grouped=mean(r->r.move_grouped,rows),worn_grouped=mean(r->r.worn_grouped,rows),
          move_unpriced=mean(r->r.move_unpriced,rows),worn_unpriced=mean(r->r.worn_unpriced,rows),
          dim_unpriced=mean(r->r.dim_unpriced,rows)),
      groups=camp_groups(rows))
end

# Summarize each instant over candidate families; keep the literal scores for
# the chosen method and two alternatives at the first excursion outside.
function camp_sample(r)
    compare=Any[r.selected]
    for pred in (camp_worn,camp_dim,p->startswith(p.method,"step_"))
        options=filter(pred,r.candidates)
        isempty(options) && continue
        best=options[argmax([p.prob for p in options])]
        best.method==r.method || push!(compare,best)
    end
    dim=filter(camp_dim,r.candidates)
    (;r.sec,before=radius(r),after=radius_after(r),r.method,r.parent,r.effort,r.technique_H,
      dim_offers=length(dim),dim_cells=unique(p.cell for p in dim),worn_offers=count(camp_worn,r.candidates),
      r.worn_p,r.move_p,r.dim_p,choices=map(compare) do p
          (;p.method,p.cell,p.priority,p.learned,p.H,p.penalty,p.prior,p.score,p.prob,
              p.place_H,p.place_cost,p.bonus,p.unknown)
      end)
end

function read_camp_trace(dir)
    parse_rows(name)=(JSON3.read(line) for line in eachline(joinpath(dir,name*".jsonl")))
    outcomes=Dict(r.source=>r for r in parse_rows("results"))
    steps=collect(parse_rows("steps"))
    rows=NamedTuple[]
    reviews=Any[]
    for draw in parse_rows("draws")
        step=steps[draw.sec+1]
        row=camp_row(draw,step,get(outcomes,draw.source,nothing))
        if draw.review!==nothing
            push!(reviews,(;draw.sec,draw.review.reason,draw.review.choice,n=length(draw.review.alternatives)))
        end
        push!(rows,row)
    end
    (;steps,rows,reviews,supply=collect(parse_rows("supply")))
end

function camp_report(dir)
    completion=JSON3.read(read(joinpath(dir,"completed.json"),String))
    @assert (completion.home[1],completion.home[2])==WEAR_HOME && completion.outer==WEAR_CLEARING
    (;steps,rows,reviews,supply)=read_camp_trace(dir)
    @test all(i->steps[i].sec==i-1,eachindex(steps))
    @test length(steps)==17280 && length(rows)==length(unique(r.sec for r in rows))
    @test count(s->length(s.sig)>=3 && s.sig[2]=="food" && s.sig[3] in ("walk","scan"),steps)==length(rows)
    @test all(r->r.status=="performed",rows)
    @test all(r->r.sec==0 || steps[r.sec].position==[r.x,r.z],rows)
    outside=[s.sec for s in steps if hypot((Tuple(s.position).-WEAR_HOME)...)>WEAR_CLEARING]
    @test length(outside)==4
    crossing=first(outside)
    @test length(rows)==8640 && all(r->r.feedback!==nothing,rows)
    @test count(r->r.feedback.forecast!==nothing,rows)==0
    @test all(r->r.feedback.parent_before==r.parent,rows)
    @test all(r->r.n==1 && r.choice=="explore",reviews)
    near_crossing=[camp_sample(r) for r in rows if crossing-1<=r.sec<=last(outside)+1]
    by_time=[camp_band(filter(r->lo<=r.sec<hi,rows)) for (lo,hi) in
        ((0,60),(60,1800),(1800,3600),(3600,5400),(5400,7200),(7200,8640),(8640,17280))]
    (;completion,supply,review_count=length(reviews),review_options=unique(r.n for r in reviews),
        review_reasons=Dict(reason=>count(r->r.reason==reason,reviews) for reason in unique(r.reason for r in reviews)),
        review_intervals=unique(diff([r.sec for r in reviews])),
        selected_H_max=maximum(r->r.selected.H,rows),parent_range=extrema(r.parent for r in rows),
        parent_zero_debt=count(r->r.feedback.causes!==nothing && maximum(values(r.feedback.causes))==0,rows),
        first_review=isempty(reviews) ? nothing : first(reviews),outside,near_crossing,
        full=camp_summary(rows),by_time,
        exploration=camp_summary(filter(r->60<=r.sec<8640,rows)),
        controls=isfile(joinpath(dir,"controls.json")) ? JSON3.read(read(joinpath(dir,"controls.json"),String)) : nothing)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_camp_report.jl TRACE_DIR NEW_REPORT")
    ispath(ARGS[2]) && error("new report required")
    let report
        @testset "Candidate weights, movements and feedback" begin
            report=camp_report(ARGS[1])
        end
        open(ARGS[2],"w") do io
            JSON3.pretty(io,report)
        end
        println(report.full.all)
    end
end
