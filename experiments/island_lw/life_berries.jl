# Enter the normal four-person island simulation on the first day of
# ripening. Record only successful field pickups, separately from lessons.
include("life_summer.jl")

function berry_day_summary(joined,input,prior_eaten,berry_receipts)
    patches=joined.saved.model.forage.patches
    balance=Deer.berry_balance(patches)
    @assert balance.picked==joined.local_food.berry_picked
    sites=findall(f->get(f,:berry,false) || get(f,:appearance,"")==LW.ISLAND_BERRY_PICKUP.appearance,
        input.scene.food)
    district=joined.cells[sites]
    picked=Set(r.cell for r in berry_receipts if r.status=="picked_up")
    eaten_today(k)=patches[k].eaten-prior_eaten[k]
    shared_today=sort!([k for k in picked if eaten_today(k)>0])
    shared_total=sort!([k for (k,p) in patches if p.picked>0 && p.eaten>0])
    deer_eaten=sum(eaten_today,keys(patches);init=0.)
    deer_at_sites=sum(eaten_today,district;init=0.)
    @assert all(k->k in district,picked)
    @assert balance.eaten≈sum(p->p.consumed,joined.saved.model.forage.intake;init=0.)
    (;balance,patches=length(patches),sites=length(sites),deer_eaten,deer_at_sites,
      human_stock=sum(joined.state[:stock][sites]),picked_sites=length(picked),
      grazed_sites=count(k->eaten_today(k)>0,keys(patches)),shared_today,shared_total,
      same_tick_claims=count(r->r.deer_request>0,berry_receipts))
end

function berry_life(source,output;anchor=SUMMER_CAMPS.coast)
    ispath(output) && error("choose a new output directory")
    wall_start=time_ns()
    source_sha=bytes2hex(open(sha256,source))
    prior=deserialize(source)
    @assert prior.version==VERSION && prior.layout==:zones && prior.whole_herd
    firstday=prior.run.elapsed+1
    @assert mod1(firstday,Deer.ISLAND_YEAR.days)==Deer.BERRY_CROP.first_day
    days=10
    saved=merge(prior,(model=Deer.berry_metabolism(prior.model),))
    patches=saved.model.forage.patches
    mkpath(output)
    header=(;source_sha,firstday,days,anchor,deer_enabled=true,actors=LW.IDS,
        config=LIFE_CONFIG,lessons=LIFE_COURSE,positions=LIFE_STARTS,
        crop=Deer.BERRY_CROP,patches=length(patches))
    println("Shared berries | ",header," | no scripted gathering or deer placement")
    flush(stdout)
    life_write(joinpath(output,"started.json"),header)
    trips=Dict(a=>life_trip() for a in LW.IDS)
    berries=Dict{String,NamedTuple}()
    returned=Dict{String,NamedTuple}()
    joined=input=nothing
    elapsed=save_elapsed=0.
    for day in firstday:firstday+days-1
        stats=Dict(a=>life_day_metrics() for a in LW.IDS)
        before=joined===nothing ? (picked=0,fruit_picked=0,unavailable=0) : joined.local_food
        prior_eaten=Dict(k=>p.eaten for (k,p) in patches)
        berry_receipts=NamedTuple[]
        started=time_ns()
        function record(stage,sec)
            row=(;day,sec,stage,elapsed_s=(time_ns()-started)/1e9,
                berry_picked=length(berries),berry_returned=length(returned),
                picked=Dict(a=>stats[a]["picked"] for a in LW.IDS))
            open(joinpath(output,"progress.jsonl"),"a") do io
                println(io,JSON3.write(row))
            end
        end
        function observe_tick(stamp,w,signatures,receipts,activity,cargo)
            life_measure!(stats,trips,stamp,w,signatures,receipts,activity,cargo)
            summer_receipts!(berries,returned,stamp,receipts,activity,cargo;berry=true)
            sec=stamp.local_us÷1_000_000+1
            for r in receipts
                get(r,:berry,false) && push!(berry_receipts,(;sec,r...))
            end
            (sec%600==0 || !isempty(receipts)) && record("running",sec)
        end
        progress=(stage,us)->record(stage,us÷1_000_000-(day-1)*DAY)
        if day==firstday
            entry=summer_entry(saved,source_sha,output,progress,observe_tick;anchor)
            joined,input=entry.joined,entry.input
        else
            next=LW.island_life_continue!(joined,input;ecology=Deer,progress,observe_tick)
            joined=merge(next,(scene_sha=joined.scene_sha,))
        end
        seconds=(time_ns()-started)/1e9
        elapsed+=seconds
        @assert joined.island.day==day && length(berries)==joined.local_food.berry_picked
        @assert get(joined.island,:deer_enabled,true)
        LW.island_life_check_resume(joined,input,Deer)
        row=life_row(joined,stats,trips,before,seconds)
        summary=berry_day_summary(joined,input,prior_eaten,berry_receipts)
        berry_by_actor=Dict(a=>count(p->get(p,:berry,false),stats[a]["pickups"]) for a in LW.IDS)
        arrivals=[r for r in values(returned) if r.day==day]
        life_write(joinpath(output,"day-$day.json"),(;row...,berry_by_actor,berry_receipts,
            berry_arrivals=arrivals,berries=summary,local_food=joined.local_food))
        println("Day ",day," in ",seconds,"s, berries ",berry_by_actor,", deer ",
            summary.deer_eaten,", shared today ",summary.shared_today)
        flush(stdout)
        stop=isfile(joinpath(output,"STOP"))
        finished=day==firstday+days-1
        if day==firstday || stop || finished
            path=joinpath(output,"joined-$day.jls")
            save_start=time_ns()
            serialize(path*".tmp",merge(joined,(;trips)))
            mv(path*".tmp",path)
            save_elapsed+=(time_ns()-save_start)/1e9
        end
        if stop || finished
            @assert source_sha==bytes2hex(open(sha256,source))
            harvest=Dict(a=>count(r->r.actor==a,values(berries)) for a in LW.IDS)
            life_write(joinpath(output,finished ? "completed.json" : "stopped.json"),
                (;source_sha,input_sha=joined.scene_sha,firstday,lastday=day,days=day-firstday+1,
                    anchor,deer_enabled=true,elapsed_s=elapsed,save_s=save_elapsed,
                    wall_s=(time_ns()-wall_start)/1e9,berry_by_actor=harvest,
                    berry_picked=length(berries),berry_returned=length(returned),
                    deer_eaten=summary.balance.eaten,shared_patches=summary.shared_total,
                    balance=summary.balance,local_food=joined.local_food))
            break
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (2,3) || error("life_berries.jl BERRY_EVE_JLS NEW_OUTPUT [--camp=coast|east|X,Z]")
    options=summer_options(length(ARGS)==2 ? ["--camp=coast"] : ARGS[3:end])
    options.deer_enabled || error("the shared berry experiment requires deer")
    berry_life(ARGS[1],ARGS[2];anchor=options.anchor)
end
