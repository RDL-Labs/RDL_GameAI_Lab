# First-year passive comparison. No cohort labels or targets go to the walkers.
include("breeding.jl")

function audit_winter(dir)
    year=Deer.ISLAND_YEAR.days
    cfg=DEER_BANK_WINTER
    snapshot=deserialize(breeding_archive(dir,year))
    run=snapshot.run
    founders=bank_founders()
    n=length(founders)
    @assert snapshot.layout in (:banks,:winter_banks,:winter_arrival) && run.elapsed==year
    @assert n==snapshot.initial==length(run.life) # constant record width, no births
    @assert run.trial.migration.season==1
    groups=unique((f.reach,f.side) for f in founders)
    cohort=[findfirst(==((f.reach,f.side)),groups) for f in founders]
    does=[findfirst(i->cohort[i]==g && founders[i].female,1:n) for g in eachindex(groups)]
    if snapshot.layout!=:banks
        planted=deserialize(breeding_archive(dir,year÷2)).run.trial.migration.memory
        @assert findall(m->!isnothing(m.previous[cfg.season]),planted)==does
        for (id,target) in zip(does,cfg.sites)
            @assert Deer.distance(planted[id].previous[cfg.season].centre.+founders[id].point,target)<1e-7
        end
    end
    frames=DAY÷FAMILY_SAMPLE
    bytes=frames*n*(2sizeof(Float64)+sizeof(UInt8))
    start_day=findfirst(d->Deer.configured_deer_season(d)==cfg.season,1:year)
    radius=Deer.DEER_PLACE.radius
    nearby=Deer.SENSE.companion_range
    distances=fill(Inf,n)
    start_gaps=fill(Inf,n)
    start_doe=fill(Inf,n)
    arrival=zeros(Int,n)
    last_seen=zeros(Int,n)
    visits=zeros(Int,n)
    together=zeros(Int,n)
    positions=fill((NaN,NaN),n)
    inside=falses(n)
    open(joinpath(dir,"family.bin")) do io
        seek(io,(start_day-1)*bytes)
        for day in start_day:year
            block=IOBuffer(read(io,bytes))
            for tick in 1:frames
                for id in 1:n
                    point=(read(block,Float64),read(block,Float64))
                    alive=!iszero(read(block,UInt8))
                    positions[id]=point
                    inside[id]=false
                    alive || continue
                    gap=Deer.distance(point,cfg.sites[cohort[id]])
                    if day==start_day && tick==1
                        start_gaps[id]=gap
                    end
                    last_seen[id]=day
                    distances[id]=min(distances[id],gap)
                    inside[id]=gap<=radius
                    if inside[id]
                        visits[id]+=1
                        iszero(arrival[id]) && (arrival[id]=day)
                    end
                end
                for id in 1:n
                    doe=does[cohort[id]]
                    id==doe && continue
                    if day==start_day && tick==1 && isfinite(start_gaps[id]) && isfinite(start_gaps[doe])
                        start_doe[id]=Deer.distance(positions[id],positions[doe])
                    end
                    inside[id] && inside[doe] || continue
                    together[id]+=Deer.distance(positions[id],positions[doe])<=nearby
                end
            end
            @assert eof(block)
        end
    end
    rows=map(1:n) do id
        g=cohort[id]
        place=run.trial.migration.memory[id].previous[cfg.season]
        alive=run.trial.island_run.herd.alive[id]
        # Only living animals with actual winter intake can have learned a
        # destination. A prior alone could otherwise look like new learning.
        learned_gap=if alive && place!==nothing && !(snapshot.layout!=:banks && id==does[g])
            Deer.distance(place.centre.+founders[id].point,cfg.sites[g])
        end
        (;id,doe=does[g],alive,last_seen=last_seen[id],start=isfinite(start_gaps[id]) ? start_gaps[id] : nothing,
          start_doe=isfinite(start_doe[id]) ? start_doe[id] : nothing,nearest=isfinite(distances[id]) ? distances[id] : nothing,arrival=arrival[id],
          samples=visits[id],together=together[id],learned_gap)
    end
    (;layout=snapshot.layout,start_day,year,radius,nearby,sample_seconds=FAMILY_SAMPLE,rows)
end

# Compare the same calendar window even if the deer die on different days.
# Distance sums chords between living samples. Nutrition uses actual day totals.
function winter_window(dir,from_day,to_day)
    1<from_day<=to_day<=Deer.ISLAND_YEAR.days || throw(ArgumentError("choose an inclusive first-year window after day 1"))
    n=length(bank_founders())
    before,after=open(joinpath(dir,"days.jsonl")) do io
        for _ in 1:(from_day-2)
            readline(io)
        end
        initial=JSON3.read(readline(io))
        for _ in from_day:(to_day-1)
            readline(io)
        end
        initial,JSON3.read(readline(io))
    end
    @assert before.day==from_day-1 && after.day==to_day && length(after.bodies)==n
    bytes=(DAY÷FAMILY_SAMPLE)*n*(2sizeof(Float64)+sizeof(UInt8))
    previous=fill((NaN,NaN),n)
    path=zeros(n)
    samples=zeros(Int,n)
    moving=zeros(Int,n)
    chewing=zeros(Int,n)
    open(joinpath(dir,"family.bin")) do io
        seek(io,(from_day-1)*bytes)
        for day in from_day:to_day
            block=IOBuffer(read(io,bytes))
            for frame in 1:DAY÷FAMILY_SAMPLE, id in 1:n
                point=(read(block,Float64),read(block,Float64))
                state=read(block,UInt8)
                iszero(state) && continue
                if samples[id]>0
                    path[id]+=Deer.distance(previous[id],point)
                end
                previous[id]=point
                samples[id]+=1
                moving[id]+=state in (H.SEARCH,H.FLEE)
                chewing[id]+=state==Deer.RUMINATE
            end
        end
    end
    rows=map(1:n) do id
        b0,b1=before.bodies[id],after.bodies[id]
        (;id,alive=b1.alive,samples=samples[id],distance=path[id],moving=moving[id],
          chewing=chewing[id],eaten=after.consumed[id]-before.consumed[id],
          absorbed=b1.absorbed-b0.absorbed,spent=b1.spent-b0.spent,fat=b1.fat)
    end
    (;from_day,to_day,sample_seconds=FAMILY_SAMPLE,rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (1,3) || error("river_winter_audit.jl directory [from_day to_day]")
    report=length(ARGS)==1 ? audit_winter(only(ARGS)) :
        winter_window(ARGS[1],parse(Int,ARGS[2]),parse(Int,ARGS[3]))
    println(JSON3.write(report))
end
