# Check a trusted continuation archive offline. No simulation or inference.
include("life_continue.jl")

# A crossing is physical. Attribute it to the action on the preceding tick
# using the change log, only after checking its durations against tick counts.
function life_crossings(state,a,first_us)
    # An assisted meal is a separate receipt, not a change of action.
    events=filter(e->get(e,"actor",nothing)==a && e["action"]!="assist_feed",state[:events])
    times=[e["us"] for e in events]
    @test issorted(times) && first(times)==0
    ticks=Dict{String,Int}()
    meal_times=Int[]
    for e in state[:events]
        get(e,"action",nothing)=="assist_feed" && e["status"]=="assisted_fed" || continue
        e["actor"]==a && (ticks["assisted_feed"]=get(ticks,"assisted_feed",0)+1)
        e["target"]==a && push!(meal_times,e["us"])
    end
    food_moves=0
    food_scans=0
    worn_ground_scans=0
    day_us=DAY*1_000_000
    link_scans=zeros(Int,length(state[:daily])-first_us÷day_us)
    for i in eachindex(events)
        stop=i==length(events) ? length(state[:daily])*DAY*1_000_000 : times[i+1]
        stop==times[i] && continue
        e=events[i]
        # The physical gate steps the body with rest but counts its status.
        action=e["action"]
        counter=action=="rest" && e["status"] in ("collapsed","dead") ? e["status"] : action
        ticks[counter]=get(ticks,counter,0)+(stop-times[i])÷1_000_000
        if action=="eat" && e["status"]=="ate"
            append!(meal_times,times[i]:1_000_000:stop-1)
        end
        get(e,"purpose_family",nothing)=="food" && e["status"]=="performed" || continue
        duration=max(0,stop-max(first_us,times[i]))÷1_000_000
        if action in ("walk","run")
            food_moves+=duration
        elseif action=="scan"
            food_scans+=duration
            if startswith(something(get(e,"method",nothing),""),"cue:surface:worn_ground:")
                worn_ground_scans+=duration
            elseif get(e,"method",nothing)=="mb_return_link"
                t=max(times[i],first_us)
                while t<stop
                    day=(t-first_us)÷day_us+1
                    until=min(stop,first_us+day*day_us)
                    link_scans[day]+=(until-t)÷1_000_000
                    t=until
                end
            end
        end
    end
    @test ticks==state[:counts][a]
    counts=Dict{String,Int}()
    for daily in state[:daily], e in daily["home_activity"]["events"]
        e["actor"]==a && e["us"]>first_us && e["kind"]=="returns" || continue
        step=events[searchsortedlast(times,e["us"]-1_000_000)]
        family=something(get(step,"purpose_family",nothing),"other")
        counts[family]=get(counts,family,0)+1
    end
    @test sum(link_scans)+worn_ground_scans<=food_scans
    (;food_moves,food_scans,worn_ground_scans,link_scans,all_reentries_by_purpose=counts,
        meals=count(>=(first_us),meal_times),lifetime_meals=length(meal_times))
end

# Snapshot counters include the history BEFORE the continuation, unlike the
# per-day trip totals. Inspect stored evidence only, without backfilling memory.
function acquisition_at_end(state,actor)
    ledger=get(state[:mb_maps][actor],"acquisition",nothing)
    ledger===nothing && return nothing
    known=get(ledger,"known_sources",nothing)
    methods=ledger["methods"]
    completed(method)=get(get(methods,method,LW.D()),"completed",0)
    (;discoveries=completed("explore"),pickups=completed("pickup"),
      known_sites=known===nothing ? nothing : length(known),
      remaining_at_known_sites=known===nothing ? nothing :
        sum(n for (j,n) in enumerate(state[:stock]) if haskey(known,j-1);init=0))
end

function life_continue_report(dir,lastday)
    loadjson(name)=JSON3.read(read(joinpath(dir,name*".json"),String))
    start=loadjson("started")
    joined=deserialize(joinpath(dir,"joined-$lastday.jls"))
    input=loadjson("input")
    @test joined.scene_sha==start.input_sha==bytes2hex(open(sha256,joinpath(dir,"input.json")))
    @test lastday==joined.island.day
    @test LW.island_life_check_resume(joined,input,Deer)==length(joined.state[:daily])
    (;state,saved,island,local_food)=joined
    @test Deer.acorn_balance(saved.model.forage.ground.acorns;picked=island.acorns.picked).remaining≈island.acorns.remaining
    rows=[loadjson("day-$d") for d in start.firstday:lastday]
    initial=length(state[:daily])-length(rows)
    @test initial>=1
    before=state[:daily][initial]
    first_us=initial*DAY*1_000_000
    # food_record_meal! retains just the latest 64 meals across the cohort.
    @test length(state[:foods].meals)==min(64,state[:w].consumed)
    @test sum(state[:foods].consumed)==state[:w].consumed
    days=NamedTuple[]
    for (i,r) in enumerate(rows)
        prior=state[:daily][initial+i-1]
        current=state[:daily][initial+i]
        @test r.day==start.firstday+i-1
        @test !haskey(current,"camp_guide")
        picked=sum(r.people[a].picked for a in LW.IDS)
        @test prior["ground"]+r.added-r.removed-picked==r.ground==current["ground"]
        for a in LW.IDS
            p=r.people[a]
            physical=current["physical"][a]
            @test p.bag==physical["inventory"] && p.store==physical["personal_stock"]
            @test p.body.energy==physical["body"]["energy"]
            @test p.body.incapacitated==physical["body"]["incapacitated"]
            @test p.body.alive==physical["body"]["alive"]
            @test p.end_distance≈hypot((physical["position"].-LW.ISLAND_DISTRICT.local_home)...)
            @test p.picked==length(p.pickups)<=p.attempts
            @test sum(values(p.actions))==DAY
            @test all(v-get(prior["counts"][a],k,0)==get(p.actions,Symbol(k),0)
                for (k,v) in current["counts"][a])
            @test all(p[k]==v for (k,v) in current["home_activity"]["actors"][a])
        end
        push!(days,(;day=r.day,seconds=round(r.elapsed_s;digits=2),r.ground,r.removed,r.added,
            r.deer,r.deer_seconds,picked,meals=current["consumed"]-prior["consumed"]))
    end
    people=map(LW.IDS) do a
        trace=life_crossings(state,a,first_us)
        records=[r.people[a] for r in rows]
        @test sum(values(trace.all_reentries_by_purpose);init=0)==sum(p.returns for p in records)
        @test sum(p.food_walk_s for p in records)<=trace.food_moves
        @test last(records).away_search==joined.trips[a]["search"]
        # Only a start immediately after the course is known to have no open trip.
        if initial==1
            @test sum(p.food_trips-p.food_returns for p in records)==Int(last(records).away_search)
            @test sum(d.picked for d in days)==local_food.picked
        end
        fields=(:food_walk_s,:food_trips,:food_returns,:attempts,:picked,:after_pickup,
            :carried_back,:unloaded_units,:home_walk_s,:home_blocked_s)
        totals=Dict(k=>sum(p[k] for p in records) for k in fields)
        meals=trace.meals
        (;actor=a,totals,meals,trace,acquisition_at_end=acquisition_at_end(state,a),
          daily=[(;max_radius=round(p.max_radius;digits=2),p.food_trips,p.food_returns,
              p.picked,p.carried_back,p.unloaded_units,end_distance=round(p.end_distance;digits=2),
              energy=round(p.body.energy;digits=2),p.body.incapacitated,p.body.alive) for p in records])
    end
    @test sum(p.trace.lifetime_meals for p in people)==state[:w].consumed
    @test sum(p.meals for p in people)==sum(d.meals for d in days)==state[:w].consumed-before["consumed"]
    (;start,lastday,local_food,days,people)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_continue_report.jl OUTPUT_DIR NEW_REPORT_JSON")
    finished=JSON3.read(read(joinpath(ARGS[1],"completed.json"),String))
    let result
        @testset "Island food trips and returns" begin
            result=life_continue_report(ARGS[1],finished.lastday)
            @test result.start.days==length(result.days)==finished.days
            @test result.start.source_sha==finished.source_sha
            @test result.local_food.picked==finished.picked
        end
        life_write(ARGS[2],result)
    end
end
