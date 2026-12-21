# Offline diagnostic. Compare only the paired traces after execution.
using JSON3, Test
include("life_continue.jl")
function acquire_table(path,convert_row)
    open(path) do io
        header=Tuple(Symbol.(split(readline(io),'\t')))
        [convert_row(NamedTuple{header}(Tuple(split(line,'\t')))) for line in eachline(io)]
    end
end
function acquire_record(r)
    (;actor=String(r.actor),sec=parse(Int,r.sec),phase=String(r.phase),
      visible=parse(Int,r.visible),nearest=parse(Int,r.nearest),d=parse(Float64,r.d),
      known=parse(Int,r.known),new_sites=parse(Int,r.new_sites),newly_near=parse(Int,r.newly_near),first_new=parse(Int,r.first_new),
      trial=String(r.trial),elapsed=parse(Float64,r.elapsed),
      why=String(r.why),unbound=parse(Bool,r.unbound),center=parse(Float64,r.center),
      upper=parse(Float64,r.upper),residual=parse(Float64,r.residual),last_residual=parse(Float64,r.last_residual),
      H=parse(Float64,r.H),base_H=parse(Float64,r.base_H),draw=parse(Bool,r.draw),
      pickups=parse(Int,r.pickups),p_pickup=parse(Float64,r.p_pickup),p_close=parse(Float64,r.p_close),
      u=parse(Float64,r.u),selected=String(r.selected),technique=String(r.technique),
      selected_us=parse(Int,r.selected_us),target_count=parse(Int,r.target_count),reward=parse(Float64,r.reward))
end
close_food(r)=r.d<=1.25

function compact_decision(r)
    r===nothing && return nothing
    (;sec=r.sec,visible=r.visible,nearest=r.nearest,nearest_lw=isfinite(r.d) ? r.d : nothing,
        new_sites=r.new_sites,first_new_ref=r.first_new,trial=r.trial,elapsed=r.elapsed,why=r.why,unbound=r.unbound,
        draw=r.draw,pickups=r.pickups,p_pickup=r.draw ? r.p_pickup : nothing,
        p_close=r.draw ? r.p_close : nothing,u=r.draw ? r.u : nothing,
        technique=r.technique,selected=r.selected,target_count=r.target_count)
end
function first_matching(rows,f)
    i=findfirst(f,rows)
    compact_decision(i===nothing ? nothing : rows[i])
end

function acquire_summary(rows,actor_day)
    food=filter(r->r.phase=="exploration",rows)
    visible=filter(r->r.visible>0,food)
    close=filter(close_food,food)
    reoffers=filter(r->r.draw && r.pickups>0,food)
    drop(r)=r.unbound && r.target_count==0
    (;first_draw=first_matching(rows,r->r.draw),first_new=first_matching(rows,r->r.new_sites>0),
        first_close=first_matching(close,r->true),first_pickup=first_matching(rows,r->r.draw && r.technique=="pickup"),
        initial_known=first(rows).known,new_sites=sum(r->r.new_sites,rows),
        n=length(food),visible=length(visible),near=length(close),
        new_near=sum(r->r.newly_near,close),close_refs=length(unique(r.nearest for r in close)),
        no_active=count(r->r.trial=="-",food),elapsed_max=maximum(r.elapsed for r in food),
        unbound=count(drop,food),near_unbound=count(drop,close),draws=count(r->r.draw,food),
        near_known_only_unbound=count(r->drop(r) && r.new_sites==0,close),
        near_explore_draw=count(r->r.draw && r.technique=="explore",close),
        near_other_target_hidden=count(r->r.technique=="pickup" && r.target_count==0,close),
        near_target_visible=count(r->r.target_count>0,close),
        discovery_reviews=count(r->r.trial=="explore" && r.elapsed>0 && r.new_sites>0 && r.draw,food),
        pickup_offered=length(reoffers),pickup_chosen=count(r->r.technique=="pickup",reoffers),
        target_count=count(r->r.target_count>0,food),
        attempts=actor_day.attempts,picked=actor_day.picked,carried_back=actor_day.carried_back,
        first_taken_s=isempty(actor_day.pickups) ? nothing : first(actor_day.pickups).sec,
        max_radius=actor_day.max_radius,end_distance=actor_day.end_distance,
        trips=actor_day.food_trips,returns=actor_day.food_returns)
end
function initial_forecasts(inputdir,reference)
    path=joinpath(inputdir,"joined-392.jls")
    @test bytes2hex(open(sha256,path))==reference.source_sha
    state=deserialize(path).state
    forecasts=Dict{String,Any}()
    for a in LW.IDS
        map=state[:mb_maps][a]
        parent=LW.mb_parent_estimate!(map,LW.D(),"food",nothing;use_arrival=false)
        survival=LW.mb_parent_survival!(map["parent_mb"]["models"]["food:search"],"search")
        band=LW.acquisition_time_forecast(map,"explore",nothing,parent["upper_actions"])
        forecasts[a]=(;observations=parent["evidence_count"],last_observed=survival["last_observed"],
            q80=survival["q80"],parent_center=parent["expected_actions"],parent_upper=parent["upper_actions"],
            trial_center=band["center_seconds"],trial_upper=band["upper_seconds"])
    end
    forecasts
end
function check_close_actions(gate,records)
    state=deserialize(joinpath(gate,"joined-393.jls")).state
    start=(length(state[:daily])-1)*DAY
    actors=Dict{String,Any}()
    for a in LW.IDS
        events=filter(e->get(e,"actor",nothing)==a && haskey(e,"action") && haskey(e,"us"),state[:events])
        stamps=[e["us"]÷1_000_000-start for e in events]
        @test issorted(stamps)
        near=filter(r->r.actor==a && r.phase=="exploration" && close_food(r),records)
        totals=Dict{String,Int}()
        for r in near
            e=events[searchsortedlast(stamps,r.sec)]
            branch=r.unbound ? "retained_explore" : r.technique=="explore" ? "draw_explore" :
                r.target_count==0 ? "pickup_not_visible" : "pickup_visible"
            kind=string(branch,"/",get(e,"purpose_family","-"),"/",e["action"])
            totals[kind]=get(totals,kind,0)+1
        end
        actors[a]=totals
    end
    actors
end
function acquire_audit(inputdir,prev,normal,gate)
    json(dir,name)=JSON3.read(read(joinpath(dir,name*".json"),String))
    reference=json(joinpath(prev,"frontier"),"completed")
    forecasts=initial_forecasts(inputdir,reference)
    input=json(normal,"input").scene
    @test all(f->get(f,:acquisition,"pickup")!="fishing",input.food)
    @test json(gate,"gate").isolate_fishing_gate
    reference_rows=acquire_table(joinpath(prev,"frontier.tsv"),r->(;actor=String(r.actor),
        sec=parse(Int,r.sec),visible=parse(Int,r.visible),near=parse(Int,r.near)>0,
        technique=String(r.technique),target=parse(Int,r.target)>0))
    sample=json(normal,"samples")
    actors=sort(unique(r.actor for r in reference_rows))
    result=Dict{String,Any}()
    for (label,dir) in (("normal",normal),("without_gate",gate))
        run=json(dir,"completed")
        @test run.firstday==run.lastday==reference.lastday==393
        @test run.source_sha==reference.source_sha && run.input_sha==reference.input_sha
        trace=acquire_table(dir*".tsv",acquire_record)
        daily=json(dir,"day-393")
        @test all(r->!r.unbound || (!r.draw && r.target_count==0 && r.why=="retained"),trace)
        @test all(r->!r.draw || (0<=r.u<1 && 0<=r.p_close<=r.p_pickup+eps() && r.p_pickup<=1+1e-12),trace)
        @test all(r->r.draw || r.pickups==0,trace)
        people=Dict{String,Any}()
        for a in actors
            rows=filter(r->r.actor==a,trace)
            @test issorted([r.sec for r in rows]) && allunique(r.sec for r in rows)
            detail=acquire_summary(rows,daily.people[a])
            @test detail.near==detail.near_unbound+detail.near_explore_draw+
                detail.near_other_target_hidden+detail.near_target_visible
            people[a]=detail
            println(label," ",a," ",(detail.n,detail.near,detail.near_unbound,detail.pickup_offered,
                detail.pickup_chosen,detail.attempts,detail.picked,detail.carried_back))
            label=="normal" || continue
            expected=filter(r->r.actor==a,reference_rows)
            observed=filter(r->r.phase=="exploration",rows)
            @test length(expected)==length(observed)
            @test all(r.sec==e.sec && r.visible==e.visible && close_food(r)==e.near &&
                r.technique==e.technique && (r.target_count>0)==e.target for (r,e) in zip(observed,expected))
            @test all(r->r.elapsed==r.H==r.residual==0. && r.trial=="-" && r.unbound,observed)
            @test length(unique(r.selected_us for r in rows))==1
            @test count(r->r.draw,rows)==1 && first(rows).pickups==first(rows).visible==0
            @test all(r->r.center==forecasts[a].trial_center && r.upper==forecasts[a].trial_upper,observed)
            @test sample[a].row.sec==detail.first_close.sec && sample[a].if_nearest_admitted.action=="pickup"
            probs=sample[a].hypothetical.candidates
            @test sum(c.probability for c in probs)≈1.
            p_pickup=sum(c.probability for c in probs if startswith(c.method,"pickup:"))
            p_close=sum(c.probability for c in probs if c.distance!==nothing && c.distance<=1.25)
            people[a]=merge(detail,(;center=first(observed).center,upper=first(observed).upper,
                shadow_pickup=p_pickup,shadow_close=p_close))
        end
        @test sum(v.picked for v in values(people))==run.picked
        result[label]=people
    end
    # Compare D at the same first discovery before its two trajectories diverge.
    d0=result["normal"]["npc_d"].first_new
    d1=result["without_gate"]["npc_d"].first_new
    @test (d0.sec,d0.nearest,d0.nearest_lw,d0.visible,d0.new_sites,d0.first_new_ref)==
          (d1.sec,d1.nearest,d1.nearest_lw,d1.visible,d1.new_sites,d1.first_new_ref)
    @test d0.unbound && d1.draw && d1.trial=="explore" && d1.elapsed>0
    close_actions=check_close_actions(gate,acquire_table(gate*".tsv",acquire_record))
    open(joinpath(normal,"acquisition.json"),"w") do io
        JSON3.pretty(io,(;day=393,input_sha=reference.input_sha,source_sha=reference.source_sha,
            sites=length(input.food),forecasts,people=result,gate_close_actions=close_actions))
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_acquisition_report.jl INPUT_DIR FRONTIER_ROOT NORMAL WITHOUT_GATE")
    @testset "acquisition handoff in the paired day" begin
        acquire_audit(ARGS...)
    end
end
