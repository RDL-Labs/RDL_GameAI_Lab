# Four people join an unoccupied island at midsummer. The first day of
# instruction counts toward the ten days. No changes to policy or supply.
include("life_continue.jl")

# Island coordinates in LW. The coastal example leaves the existing clearing
# and first-day course on dry ground on the six-region summer island.
const SUMMER_CAMPS=(east=LW.ISLAND_DISTRICT.anchor,coast=(1748,86))

function summer_anchor(name)
    for key in keys(SUMMER_CAMPS)
        name==String(key) && return SUMMER_CAMPS[key]
    end
    coords=split(name,',')
    length(coords)==2 || throw(ArgumentError("expected east, coast or X,Z"))
    (parse(Int,coords[1]),parse(Int,coords[2]))
end

function summer_options(args)
    camps=filter(arg->startswith(arg,"--camp="),args)
    disabled=count(==("--no-deer"),args)
    length(camps)<=1 && disabled<=1 && length(args)==length(camps)+disabled ||
        throw(ArgumentError("use [--no-deer] [--camp=east|coast|X,Z] once each"))
    anchor=isempty(camps) ? SUMMER_CAMPS.east : summer_anchor(chopprefix(only(camps),"--camp="))
    (;anchor,deer_enabled=iszero(disabled))
end

function summer_entry(saved,source_sha,output,progress,observe_tick;deer_enabled=true,anchor=SUMMER_CAMPS.east,
                      config=LIFE_CONFIG,lessons=LIFE_COURSE)
    (;run,model,acorn_decay,whole_herd,place_checks)=saved
    result=LW.island_life_day!(run,model;config,positions=LIFE_STARTS,anchor,
        lessons,ecology=Deer,acorn_decay,whole_herd,place_checks,progress,observe_tick,deer_enabled)
    (;island,input,state,cells,local_food,deer_seconds)=result
    path=joinpath(output,"input.json")
    life_write(path,input)
    scene_sha=bytes2hex(open(sha256,path))
    joined=(;saved,state,cells,island,local_food,deer_seconds,input_sha=source_sha,
        scene_sha,dawn=(gained=0,lost=0))
    (;joined,input)
end

# Follow receipt IDs across midnight. Count the first physical return with
# each fruit only once. Tasting, trading and withdrawals do not create IDs.
function summer_receipts!(fruit,returned,stamp,receipts,activity,cargo;berry=false)
    for r in receipts
        r.status=="picked_up" && get(r,:food_kind,nothing)==LW.RDLBody.FRUIT_FOOD || continue
        get(r,:berry,false)==berry || continue
        id="op:$(stamp.now_us):$(r.actor)"
        fruit[id]=(;day=stamp.world_day,actor=r.actor,cell=r.cell)
    end
    for e in Iterators.reverse(activity["events"])
        e["us"]==stamp.now_us+1_000_000 || break
        e["kind"]=="returns" || continue
        a=e["actor"]
        for id in cargo[a]
            id===nothing && continue
            haskey(fruit,id) && !haskey(returned,id) || continue
            returned[id]=(;source=fruit[id],actor=a,day=stamp.world_day,sec=stamp.local_us÷1_000_000+1)
        end
    end
end

function summer_life(source,output;deer_enabled=true,anchor=SUMMER_CAMPS.east)
    source_sha=bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.layout==:zones && saved.whole_herd
    firstday=saved.run.elapsed+1
    @assert mod1(firstday,Deer.ISLAND_YEAR.days)==Deer.ISLAND_YEAR.midpoints[2]
    days=10
    ispath(output) && error("choose a new output directory")
    mkpath(output)
    println("Summer camp ",anchor," LW, ",days," days, deer enabled=",deer_enabled,
        ", actors ",LW.IDS,", course ",LIFE_COURSE)
    life_write(joinpath(output,"started.json"),(;source_sha,firstday,days,anchor,deer_enabled,actors=LW.IDS,
        config=LIFE_CONFIG,lessons=LIFE_COURSE,positions=LIFE_STARTS))
    trips=Dict(a=>life_trip() for a in LW.IDS)
    fruit=Dict{String,NamedTuple}()
    returned=Dict{String,NamedTuple}()
    joined=input=nothing
    elapsed=0.
    for day in firstday:firstday+days-1
        stats=Dict(a=>life_day_metrics() for a in LW.IDS)
        before=joined===nothing ? (picked=0,fruit_picked=0,unavailable=0) : joined.local_food
        started=time_ns()
        function record(stage,sec)
            row=(;day,sec,stage,elapsed_s=(time_ns()-started)/1e9,
                fruit_picked=length(fruit),fruit_returned=length(returned),
                picked=Dict(a=>stats[a]["picked"] for a in LW.IDS))
            open(joinpath(output,"progress.jsonl"),"a") do io
                println(io,JSON3.write(row))
            end
        end
        function observe_tick(stamp,w,last,receipts,activity,cargo)
            life_measure!(stats,trips,stamp,w,last,receipts,activity,cargo)
            summer_receipts!(fruit,returned,stamp,receipts,activity,cargo)
            sec=stamp.local_us÷1_000_000+1
            (sec%600==0 || !isempty(receipts)) && record("running",sec)
        end
        progress=(stage,us)->record(stage,us÷1_000_000-(day-1)*DAY)
        if day==firstday
            entry=summer_entry(saved,source_sha,output,progress,observe_tick;deer_enabled,anchor)
            joined,input=entry.joined,entry.input
        else
            next=LW.island_life_continue!(joined,input;ecology=Deer,progress,observe_tick)
            joined=merge(next,(scene_sha=joined.scene_sha,))
        end
        seconds=(time_ns()-started)/1e9
        elapsed+=seconds
        @assert joined.island.day==day && length(fruit)==joined.local_food.fruit_picked
        @assert get(joined.island,:deer_enabled,true)==deer_enabled
        @assert deer_enabled || (joined.island.alive==0 && joined.deer_seconds==0)
        LW.island_life_check_resume(joined,input,Deer)
        row=life_row(joined,stats,trips,before,seconds)
        sites=findall(f->f.food_kind==LW.RDLBody.FRUIT_FOOD,input.scene.food)
        stock=sum(joined.state[:stock][sites])
        beds=findall(f->f.food_kind==LW.RDLBody.RAW_SHELLFISH,input.scene.food)
        shellfish_stock=sum(joined.state[:stock][beds])
        shellfish_by_actor=Dict(a=>count(p->p.food_kind==LW.RDLBody.RAW_SHELLFISH,stats[a]["pickups"]) for a in LW.IDS)
        pickups=Dict(a=>count(p->p.food_kind==LW.RDLBody.FRUIT_FOOD && !get(p,:berry,false),stats[a]["pickups"]) for a in LW.IDS)
        arrivals=[r for r in values(returned) if r.day==day]
        life_write(joinpath(output,"day-$day.json"),(;row...,fruit_stock=stock,
            fruit_by_actor=pickups,fruit_arrivals=arrivals,shellfish_by_actor,shellfish_stock,local_food=joined.local_food))
        println("Day ",day," in ",seconds,"s, wild fruit ",pickups," on trees ",stock,
            ", shellfish ",shellfish_by_actor," in beds ",shellfish_stock)
        flush(stdout)
        stop=isfile(joinpath(output,"STOP"))
        if stop || day==firstday+days-1
            path=joinpath(output,"joined-$day.jls")
            serialize(path*".tmp",merge(joined,(;trips)))
            mv(path*".tmp",path)
            @assert source_sha==bytes2hex(open(sha256,source))
            finished=day==firstday+days-1
            life_write(joinpath(output,finished ? "completed.json" : "stopped.json"),
                (;source_sha,input_sha=joined.scene_sha,firstday,lastday=day,days=day-firstday+1,deer_enabled,
                    elapsed_s=elapsed,picked=joined.local_food.picked,fruit_picked=length(fruit),
                    fruit_returned=length(returned),fruit_stock=stock,
                    shellfish_picked=joined.local_food.shellfish_picked,shellfish_stock))
            break
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("life_summer.jl MIDSUMMER_EVE_JLS NEW_OUTPUT [--no-deer] [--camp=east|coast|X,Z]")
    summer_life(ARGS[1],ARGS[2];summer_options(ARGS[3:end])...)
end
