# One freely moving herd. The only annual cue added to the island is the
# onset of scent emission. Never remove, replace or steer animals for a visit.
include("rut_visit.jl")

# Same winter pasture as migration.jl and same relative start as rut_visit.jl.
const RUT_YEARS=(years=3,origin=(1240.,-70.),seed=first(SEEDS),terrain=Deer.ISLAND_TERRAIN.seed,
    group=RUT_TRIAL.group,source=RUT_TRIAL.source,stag=RUT_TRIAL.stag,drive=1.,
    reunion_gap=Deer.DEER_ENCOUNTER.apart,report_days=30)

function island_stag()
    cfg=RUT_YEARS
    positions=[cfg.origin.+offset for offset in VISIT.offsets]
    push!(positions,cfg.origin)
    run=Deer.seasonal_herd(positions,zeros(Int,length(positions));
        seed=cfg.seed,habitat_seed=cfg.terrain,collective_walk=true)
    rut=Deer.configured_deer_rut(run.herd;does=Tuple(i=>0 for i in cfg.group),
        stags=(cfg.stag=>cfg.drive,))
    Deer.configured_deer_island_rut!(rut,cfg.source,0)
    encounters=Deer.configured_deer_encounters(rut;search_H=true,fade_expansion=true)
    (;trial=Deer.migration_run(run),rut,encounters)
end

# Observational state only. Keep episode and gap accounting across days.
mutable struct RutObserver
    last_group::Union{Nothing,Int}
    known::Vector{Deer.EncounterPlace}
    pressure::Vector{Float64}
end
RutObserver()=RutObserver(nothing,Deer.EncounterPlace[],Float64[])

function island_stag_day!(state,monitor)
    (;trial,rut,encounters)=state
    herd=trial.island_run.herd
    cfg=RUT_YEARS
    i=cfg.stag
    a=herd.animals
    history=encounters.observers[i]
    elapsed=trial.island_run.pasture.elapsed_days
    year=Deer.ISLAND_YEAR.days
    @assert herd.tick==elapsed*DAY
    if elapsed>0 && iszero(elapsed%year)
        Deer.configured_deer_island_rut!(rut,cfg.source,elapsed)
    end
    season=trial.migration.season
    before_distance=copy(a.distance)
    before_intake=copy(a.consumed)
    start_alive=copy(herd.alive)
    active=group_seconds=detail_seconds=smell_seconds=reunions=0
    episodes=new_places=misses=releases=evictions=0
    max_H=maximum(monitor.pressure;init=0.)
    longest_gap=0
    for _ in 1:DAY
        tick=herd.tick
        previous=history.last_seen
        obs=Deer.step!(trial;rut,encounters,flight_mode=:sync)[i]
        obs===nothing && continue
        active+=1
        grouped=obs.nearby>=VISIT.group_size
        group_seconds+=grouped
        detail_seconds+=obs.doe_seen
        smell_seconds+=rut.noses[i].cue.signal>0
        if grouped
            reunions+=monitor.last_group!==nothing && tick-monitor.last_group-1>=cfg.reunion_gap
            monitor.last_group=tick
        else
            longest_gap=max(longest_gap,tick-something(monitor.last_group,-1))
        end
        episodes+=obs.doe_seen && (previous===nothing || tick-previous>=Deer.DEER_ENCOUNTER.apart)
        # A full place table replaces its weakest slot. Distinguish eviction
        # from an H release, and retain daily event counts after replacement.
        for (slot,place) in pairs(history.places)
            pressure=place.check.H
            if slot>length(monitor.known)
                new_places+=1
                push!(monitor.known,place)
                push!(monitor.pressure,pressure)
            elseif monitor.known[slot]!==place
                new_places+=1
                evictions+=1
                monitor.known[slot]=place
            else
                misses+=pressure>monitor.pressure[slot]
                releases+=pressure==0 && monitor.pressure[slot]>0
            end
            monitor.pressure[slot]=pressure
            max_H=max(max_H,pressure)
        end
    end
    @assert trial.island_run.pasture.elapsed_days==elapsed+1
    @assert trial.migration.guide===nothing && trial.migration.lesson===nothing
    @assert new_places<=episodes
    @assert Deer.distance(history.displacement,Deer.position(a,i).-cfg.origin)<1e-7
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    (;day=elapsed+1,year=1+elapsed÷year,season,alive=count(herd.alive),
        deaths=findall(start_alive .& .!herd.alive),active,group_seconds,detail_seconds,smell_seconds,
        reunions,longest_gap,episodes,new_places,evictions,misses,releases,max_H,
        retained=length(history.places),unresolved=count(>(0),monitor.pressure),
        energy=copy(a.energy),intake=a.consumed.-before_intake,travel=a.distance.-before_distance,
        positions=[Deer.position(a,j) for j in eachindex(herd.alive)])
end

function island_stag_balance(state;acorns_eaten=0.)
    run=state.trial.island_run
    w=run.herd.world
    @assert w===run.pasture.world
    @assert w.initial+w.grown≈sum(w.grass)+w.eaten+run.pasture.unavailable
    @assert sum(run.herd.animals.consumed)≈w.eaten+acorns_eaten
    (;initial=w.initial,grown=w.grown,eaten=w.eaten,unavailable=run.pasture.unavailable,
        remaining=sum(w.grass))
end

function annual_stats(rows)
    (;year=first(rows).year,days=length(rows),alive=last(rows).alive,
        active=sum(r.active for r in rows),group_seconds=sum(r.group_seconds for r in rows),
        detail_seconds=sum(r.detail_seconds for r in rows),smell_seconds=sum(r.smell_seconds for r in rows),
        longest_gap=maximum(r.longest_gap for r in rows),reunions=sum(r.reunions for r in rows),
        episodes=sum(r.episodes for r in rows),new_places=sum(r.new_places for r in rows),
        evictions=sum(r.evictions for r in rows),misses=sum(r.misses for r in rows),
        releases=sum(r.releases for r in rows),peak_H=maximum(r.max_H for r in rows),
        unresolved=last(rows).unresolved,stag_distance=sum(r.travel[RUT_YEARS.stag] for r in rows),
        seconds=sum(r.seconds for r in rows),gc=sum(r.gc for r in rows))
end

function run_island_stag(out;days=RUT_YEARS.years*Deer.ISLAND_YEAR.days)
    days>0 || throw(ArgumentError("positive days required"))
    mkpath(out)
    any(name->ispath(joinpath(out,name)),("days.jsonl","completed.json","STOP")) &&
        error("use a fresh directory")
    println("Seasonal 4096 island, ",days," days; ",RUT_YEARS,
        " | 3 does, 1 stag, start together, no scheduled separation, annual scent peak day ",
        Deer.ISLAND_YEAR.midpoints[3]," | detailed recognition, place H, fading expansion, ",
        "seasonal forage memory, collective walk ON | no guide, humans, predators or births")
    flush(stdout)
    started=time_ns()
    state=island_stag()
    monitor=RutObserver()
    annual=NamedTuple[]
    rows=NamedTuple[]
    open(joinpath(out,"days.jsonl"),"w") do stream
        for day in 1:days
            isfile(joinpath(out,"STOP")) && break
            timing=@timed island_stag_day!(state,monitor)
            row=(;timing.value...,seconds=timing.time,gc=timing.gctime,bytes=timing.bytes)
            push!(rows,row)
            println(stream,JSON3.write(row))
            flush(stream)
            if day==1 || iszero(day%RUT_YEARS.report_days) || !isempty(row.deaths)
                println("day ",day," alive ",row.alive," group ",row.group_seconds,
                    " misses ",row.misses," H ",row.max_H," elapsed ",round((time_ns()-started)/1e9;digits=2))
                flush(stdout)
            end
            if iszero(day%Deer.ISLAND_YEAR.days)
                island_stag_balance(state)
                push!(annual,annual_stats(rows))
                empty!(rows)
                println(JSON3.write(last(annual)))
                flush(stdout)
            end
        end
    end
    isempty(rows) || push!(annual,annual_stats(rows))
    balance=island_stag_balance(state)
    completed=state.trial.island_run.pasture.elapsed_days
    summary=(;config=RUT_YEARS,requested=days,days=completed,complete=completed==days,
        seconds=(time_ns()-started)/1e9,annual,balance)
    write(joinpath(out,"completed.json"),JSON3.write(summary))
    println(JSON3.write(summary))
    summary
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_island_stag(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut-years") : only(ARGS))
end
