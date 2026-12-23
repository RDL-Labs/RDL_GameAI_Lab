# Run with the same four-actor build and trusted combined save as life_391.
include("life_391.jl")

function life_trip()
    LW.D("beyond"=>false,"search"=>false,"picked"=>0)
end

function life_day_metrics()
    LW.D("max_radius"=>0.,"outside_s"=>0,"food_walk_s"=>0,"food_trips"=>0,
        "food_returns"=>0,"after_pickup"=>0,"carried_back"=>0,"attempts"=>0,
        "picked"=>0,"home_walk_s"=>0,"home_blocked_s"=>0,"pickups"=>Any[])
end

# Observer only. A trip survives a day boundary. Do not count oscillations
# at the edge of the deposit radius as successful exploration.
function life_measure!(stats,trips,stamp,w,signatures,receipts,activity,cargo)
    done=stamp.now_us+1_000_000
    for a in LW.IDS
        m=stats[a];trip=trips[a]
        d=hypot((w.positions[a].-LW.ISLAND_DISTRICT.local_home)...)
        m["max_radius"]=max(m["max_radius"],d)
        outside=d>LW.ISLAND_DISTRICT.clearing
        m["outside_s"]+=outside
        trip["beyond"]|=outside
        sig=get(signatures,a,())
        # Sleep/idle gates use shorter signatures than ordinary actions.
        if length(sig)>=5
            leg,action,status=sig[2],sig[3],sig[5]
            if action in ("walk","run")
                if leg=="food" && outside && status=="performed"
                    m["food_walk_s"]+=1
                    if !trip["search"]
                        m["food_trips"]+=1
                        trip["search"]=true
                    end
                elseif leg=="home"
                    m["home_walk_s"]+=status=="performed"
                    m["home_blocked_s"]+=status=="blocked"
                end
            elseif action=="pickup"
                m["attempts"]+=1
            end
        end
    end
    for r in receipts
        r.status=="picked_up" || continue
        a=r.actor
        stats[a]["picked"]+=1;trips[a]["picked"]+=1
        pickup=(;sec=stamp.local_us÷1_000_000,cell=r.cell,position=w.positions[a],
            food_kind=get(r,:food_kind,LW.RDLBody.RAW_ACORN))
        push!(stats[a]["pickups"],get(r,:berry,false) ? (;pickup...,berry=true) : pickup)
    end
    for e in Iterators.reverse(activity["events"])
        e["us"]==done || break
        e["kind"]=="returns" || continue
        a=e["actor"];m=stats[a];trip=trips[a]
        m["food_returns"]+=trip["search"]
        m["after_pickup"]+=trip["picked"]>0
        # Non-null cargo references denote locally acquired portions in this
        # finite island trial. Workshop samples and withdrawals have none.
        if trip["picked"]>0
            m["carried_back"]+=count(!isnothing,cargo[a])
        end
        trips[a]=life_trip()
    end
end

function life_row(joined,stats,trips,prior_food,elapsed)
    s=joined.state
    daily=last(s[:daily])
    entry=length(s[:daily])==1
    @assert entry || !haskey(daily,"camp_guide")
    @assert sum(m["picked"] for m in values(stats))==joined.local_food.picked-prior_food.picked
    @assert sum(count(p->p.food_kind==LW.RDLBody.FRUIT_FOOD && !get(p,:berry,false),m["pickups"]) for m in values(stats))==
        joined.local_food.fruit_picked-get(prior_food,:fruit_picked,0)
    @assert sum(count(p->get(p,:berry,false),m["pickups"]) for m in values(stats))==
        get(joined.local_food,:berry_picked,0)-get(prior_food,:berry_picked,0)
    @assert sum(count(p->p.food_kind==LW.RDLBody.RAW_SHELLFISH,m["pickups"]) for m in values(stats))==
        joined.local_food.shellfish_picked-get(prior_food,:shellfish_picked,0)
    @assert daily["ground"]==joined.local_food.remaining
    @assert sum(f->sum(f.quantity),joined.saved.acorn_decay.falls;init=0.)≈joined.island.acorns.remaining
    people=Dict{String,Any}()
    for a in LW.IDS
        prev=entry ? LW.D() : s[:daily][end-1]["counts"][a]
        counts=Dict(k=>v-get(prev,k,0) for (k,v) in daily["counts"][a] if v>get(prev,k,0))
        @assert sum(values(counts))==DAY && get(counts,"pickup",0)==stats[a]["attempts"]
        body=daily["physical"][a]["body"]
        @assert body==LW.bodydict(s[:w].bodies[a])
        @assert LW.home_activity_inside(s[:w].positions[a],LW.ISLAND_DISTRICT.local_home)==
            daily["home_activity"]["totals"][a]["inside"]
        people[a]=merge(stats[a],daily["home_activity"]["actors"][a],LW.D(
            "end_distance"=>hypot((s[:w].positions[a].-LW.ISLAND_DISTRICT.local_home)...),
            "end_position"=>s[:w].positions[a],"body"=>body,"actions"=>counts,
            "away_search"=>trips[a]["search"],"bag"=>s[:w].inventory[a],"store"=>s[:stores][a]))
    end
    (;day=joined.island.day,elapsed_s=elapsed,people,ground=joined.local_food.remaining,
        removed=joined.local_food.unavailable-prior_food.unavailable,added=joined.dawn.gained,
        deer=joined.island.alive,deer_seconds=joined.deer_seconds)
end

function life_write(path,data)
    ispath(path) && error("refusing to overwrite $path")
    open(path*".tmp","w") do io
        JSON3.pretty(io,data)
    end
    mv(path*".tmp",path)
end

function continue_life(archive,input_file,output,days;save_days=nothing)
    days>0 || error("positive continuation length required")
    ispath(output) && error("choose an unused directory")
    mkpath(output)
    source_sha=bytes2hex(open(sha256,archive))
    input_sha=bytes2hex(open(sha256,input_file))
    cp(input_file,joinpath(output,"input.json"))
    input=JSON3.read(read(input_file,String))
    println("Continuing ",archive," for ",days," days. ",LW.IDS," ",input.config)
    println("No re-entry, repeated training, private supply, scripted gathering or API. ",
        "Shared acorns, summer fruit trees=",count(f->f.food_kind==LW.RDLBody.FRUIT_FOOD,input.scene.food),
        ". Home sleep gate and body rules unchanged.")
    println("Outside > ",LW.ISLAND_DISTRICT.clearing," LW; returns <= ",LW.HOME_ACTIVITY_RADIUS," LW.")
    flush(stdout)
    joined=deserialize(archive)
    if haskey(joined,:scene_sha)
        @assert joined.scene_sha==input_sha
    else
        @assert joined.island.day==391 && input.config.seed==LIFE_CONFIG.seed
        @assert JSON3.read(JSON3.write(LIFE_CONFIG),Dict{String,Any})==JSON3.read(JSON3.write(input.config),Dict{String,Any})
        @assert all(k->input.scene[k]==LIFE_COURSE[k],keys(LIFE_COURSE))
    end
    LW.island_life_check_resume(joined,input,Deer)
    firstday=joined.island.day+1
    trips=get(joined,:trips,Dict(a=>life_trip() for a in LW.IDS))
    rows=Any[]
    save_days===nothing || all(d->firstday<=d<firstday+days,save_days) || error("checkpoint day outside run")
    header=(;source_sha,input_sha,firstday,days)
    life_write(joinpath(output,"started.json"),save_days===nothing ? header : (;header...,save_days))
    for day in firstday:firstday+days-1
        stats=Dict(a=>life_day_metrics() for a in LW.IDS)
        before=joined.local_food
        started=time_ns()
        function record(stage,sec)
            row=(;day,sec,stage,elapsed_s=(time_ns()-started)/1e9,
                people=Dict(a=>(;picked=m["picked"],radius=m["max_radius"],food_walk=m["food_walk_s"],
                    returns=m["food_returns"],carried=m["carried_back"]) for (a,m) in stats))
            open(joinpath(output,"progress.jsonl"),"a") do io
                println(io,JSON3.write(row))
            end
        end
        function observe_tick(stamp,w,last,receipts,activity,cargo)
            life_measure!(stats,trips,stamp,w,last,receipts,activity,cargo)
            sec=stamp.local_us÷1_000_000+1
            sec%600==0 && record("running",sec)
        end
        progress=(stage,us)->record(stage,us÷1_000_000-(day-1)*DAY)
        timed=@timed LW.island_life_continue!(joined,input;ecology=Deer,progress,observe_tick)
        joined=merge(timed.value,(;trips,scene_sha=input_sha))
        @assert joined.island.day==day
        LW.island_life_check_resume(joined,input,Deer)
        row=life_row(joined,stats,trips,before,timed.time)
        push!(rows,row)
        life_write(joinpath(output,"day-$day.json"),row)
        println("Day ",day," in ",timed.time,"s. ",[(a,m["picked"],m["food_returns"],m["carried_back"]) for (a,m) in stats])
        flush(stdout)
        stop=isfile(joinpath(output,"STOP"))
        scheduled_save=save_days===nothing ? (day==firstday || iseven(day-firstday+1)) : day in save_days
        if scheduled_save || day==firstday+days-1 || stop
            path=joinpath(output,"joined-$day.jls")
            serialize(path*".tmp",joined)
            mv(path*".tmp",path)
        end
        record("saved_day_report",DAY)
        stop && break
    end
    @assert source_sha==bytes2hex(open(sha256,archive))
    finished=length(rows)==days
    life_write(joinpath(output,finished ? "completed.json" : "stopped.json"),
        (;firstday,lastday=last(rows).day,days=length(rows),source_sha,input_sha,
          elapsed_s=sum(r->r.elapsed_s,rows),picked=joined.local_food.picked))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (4,5) || error("life_continue.jl ARCHIVE INPUT_JSON NEW_OUTPUT DAYS [CHECKPOINT_DAYS_CSV]")
    save_days=length(ARGS)==5 ? parse.(Int,split(ARGS[5],',')) : nothing
    continue_life(ARGS[1],ARGS[2],ARGS[3],parse(Int,ARGS[4]);save_days)
end
