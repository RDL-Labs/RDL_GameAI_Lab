# Offline only. Join the actual decision and its receipt by actor and operation.
using JSON3, Test

function read_link_table(dir,name)
    open(joinpath(dir,name*".tsv")) do io
        names=Tuple(Symbol.(split(readline(io),'\t')))
        [NamedTuple{names}(Tuple(split(line,'\t'))) for line in eachline(io)]
    end
end

function link_stats(choices,scans,feedback)
    span=[parse(Int,r.sec) for r in scans]
    picked=[r for r in scans if r.chosen=="mb_return_link"]
    steps=[r for r in scans if r.step_score!="NaN"]
    numeric(r,k)=parse(Float64,getproperty(r,k))
    bounds(rows,k)=extrema(numeric(r,k) for r in rows)
    avg(rows,k)=sum(numeric(r,k) for r in rows)/length(rows)
    left=[r for r in choices if r.link=="-"]
    crossed=[r for r in choices if r.link=="walk"]
    # When only the link loses weight, the move-to-link odds increase
    # by exp(cost). Verify the reconstruction against the full rescore.
    move_share(r,link_share,cost)=numeric(r,:move_prob)/numeric(r,:prob)*exp(cost)*link_share
    @assert all(r->isapprox(move_share(r,numeric(r,:both),numeric(r,:budget)+numeric(r,:effort)),
        numeric(r,:both_move)),scans)
    budget_move=sum(move_share(r,numeric(r,:budget_only),numeric(r,:budget)) for r in scans)/length(scans)
    (;choices=length(choices),has_target=count(r->r.visible=="true",choices),
      scan_offers=length(scans),scan_picks=length(picked),feedback=length(feedback),
      link_walk_offers=length(crossed),link_walk_picks=count(r->r.chosen=="mb_return_link",crossed),
      no_link=length(left),moves_without_link=count(r->r.action in ("walk","run"),left),
      with_moves=count(r->r.moves!="0",scans),with_forward=length(steps),
      move_count=bounds(scans,:moves),candidate_count=bounds(scans,:n),
      charged_others=count(r->r.planned=="false" && parse(Int,r.charged)==parse(Int,r.n)-1,scans),
      scan_seconds=extrema(span),parent_H=bounds(scans,:parent),scan_H=bounds(scans,:H),
      scan_H_penalty=bounds(scans,:Hcost),scan_learned=bounds(scans,:learned),
      parent_started_s=bounds(scans,:active_since),deadline_s=bounds(scans,:deadline),
      available_s=bounds(scans,:available),expected=bounds(scans,:expected),upper=bounds(scans,:upper),
      budget=bounds(scans,:budget),effort=bounds(scans,:effort),
      scan_score=bounds(scans,:score),scan_prob=bounds(scans,:prob),mean_scan=avg(scans,:prob),
      mean_move=avg(scans,:move_prob),mean_forward=isempty(steps) ? nothing : avg(steps,:step_prob),
      shadow_scan_budget=avg(scans,:budget_only),shadow_move_budget=budget_move,
      shadow_scan_both=avg(scans,:both),
      shadow_move_both=avg(scans,:both_move),
      shadow_link_top=count(r->r.both_best=="mb_return_link",scans),
      missed=count(r->r.observed=="false",feedback),
      method_error=count(r->r.method_evidence=="1",feedback),
      method_forecast=count(r->r.forecast=="true",feedback),
      method_H_changed=count(r->r.before!=r.after,feedback),
      parent_increment=bounds(feedback,:increment),parent_delay=bounds(feedback,:delay),
      parent_budget_pressure=bounds(feedback,:pressure))
end

# Describe repeats in the last uninterrupted run. IDs are categories of
# remembered edges, not angles or proof that a visual prediction was correct.
function edge_repeat(picks)
    edges=[r.edge for r in picks]
    n=length(edges)
    period=findfirst(1:n÷2) do p
        all(edges[j]==edges[j-p] for j in n:-1:n÷2+1)
    end
    period===nothing && return nothing
    i=n
    while i>period && edges[i]==edges[i-period]
        i-=1
    end
    start=i-period+1
    pattern=edges[start:i]
    symbols=unique(pattern)
    (;start=parse(Int,picks[start].sec),period,pattern=[findfirst(==(k),symbols) for k in pattern],
      length_s=n-start+1)
end

function link_actor(a,choices,scans,feedback)
    own(rows)=[r for r in rows if r.a==a]
    c,s,f=own(choices),own(scans),own(feedback)
    picks=[r for r in s if r.chosen=="mb_return_link"]
    runs=UnitRange{Int}[]
    start=1
    for j in eachindex(picks)
        if j==length(picks) || parse(Int,picks[j+1].sec)!=parse(Int,picks[j].sec)+1
            push!(runs,start:j)
            start=j+1
        end
    end
    longest=picks[argmax(length,runs)]
    first_pick=first(picks)
    (;actor=a,stats=link_stats(c,s,f),repeat_at_end=edge_repeat(picks[last(runs)]),
      longest=(;first=parse(Int,first(longest).sec),last=parse(Int,last(longest).sec),seconds=length(longest),
        distinct_edges=length(unique(r.edge for r in longest))),
      first=(;sec=parse(Int,first_pick.sec),n=parse(Int,first_pick.n),moves=parse(Int,first_pick.moves),
          score=parse(Float64,first_pick.score),best_move=first_pick.best_move,
          move_score=parse(Float64,first_pick.move_score),step_score=parse(Float64,first_pick.step_score),
          probability=parse(Float64,first_pick.prob),if_budget=parse(Float64,first_pick.budget_only),
          if_both=parse(Float64,first_pick.both)))
end

function link_report(run,dir,day)
    read_json(path)=JSON3.read(read(joinpath(run,path),String))
    input=read_json("input.json")
    original=read_json("report.json")
    i=day-read_json("started.json").firstday+1
    origin=(day-input.scene.landscape.first_day)*input.clock.day_us
    lo,hi=input.clock.phase_boundaries_us[1:2].÷1_000_000
    in_phase(r)=lo<=parse(Int,r.sec)<hi
    choices=filter(in_phase,read_link_table(dir,"choices"))
    scans=filter(in_phase,read_link_table(dir,"scans"))
    picked=Set("op:$(origin+1_000_000*parse(Int,r.sec)):$(r.a)" for r in scans if r.chosen=="mb_return_link")
    feedback=filter(r->r.source in picked,read_link_table(dir,"feedback"))
    actors=[link_actor(p.actor,choices,scans,feedback) for p in original.people]
    @testset "decision, receipt and executed duration" begin
        @test length(choices)==length(original.people)*(hi-lo)
        @test length(choices)==length(Set((r.a,r.sec) for r in choices))
        @test Set((r.a,r.sec) for r in choices if r.link=="scan")==Set((r.a,r.sec) for r in scans)
        @test length(picked)==length(feedback)==length(unique(r.source for r in feedback))
        for (actor,p) in zip(actors,original.people)
            st=actor.stats
            @test st.choices==st.scan_offers+st.link_walk_offers+st.no_link
            @test st.scan_picks==st.feedback==p.trace.link_scans[i]
        end
    end
    (;day,origin,from=lo,until_exclusive=hi,total=link_stats(choices,scans,feedback),actors)
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_link_report.jl TRUSTED_DIR TRACE_DIR DAY")
    report=link_report(ARGS[1],ARGS[2],parse(Int,ARGS[3]))
    open(joinpath(ARGS[2],"summary.json"),"w") do io
        JSON3.pretty(io,report)
    end
    println(JSON3.write(report.total))
end
