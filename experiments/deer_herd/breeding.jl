# Seasonal deer only. Reuse both starting layouts without altering frozen trials.
include("rut_patrol.jl")
using Serialization

const BREEDING_TRIAL=(seed=20261218,calendar_seed=PATROL.calendar_seed,days=3Deer.ISLAND_YEAR.days)

function breeding_state(layout;growth=false)
    layout in (:family,:patrol) || throw(ArgumentError("layout must be family or patrol"))
    state=layout==:family ? island_stag() : patrol_state()
    Deer.breeding_run(;state...,seed=BREEDING_TRIAL.seed,calendar_seed=BREEDING_TRIAL.calendar_seed,growth)
end

# Optional passive samples for the single-family comparison. Snapshot before
# movement, in stable ID order. State 0 denotes dead. Newborns start tomorrow.
const FAMILY_SAMPLE=Deer.CHOICE.interval
function family_frame!(buffer,herd)
    a=herd.animals
    for i in eachindex(herd.alive)
        write(buffer,Float64(a.x[i]),Float64(a.z[i]),herd.alive[i] ? UInt8(a.state[i]) : UInt8(0))
    end
end

function breeding_day!(run,frames=nothing)
    herd=run.trial.island_run.herd
    a=herd.animals
    before=copy(herd.alive)
    for tick in 0:DAY-1
        frames===nothing || !iszero(tick%FAMILY_SAMPLE) || family_frame!(frames,herd)
        Deer.step!(run;flight_mode=:sync)
    end
    n=length(run.life)
    @assert run.trial.island_run.pasture.elapsed_days==run.elapsed
    @assert run.trial.migration.guide===nothing && run.trial.migration.lesson===nothing
    @assert n==length(herd.alive)==length(run.encounters.observers)==size(a.counts,1)==length(herd.profiles)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    @assert all(i->!herd.alive[i] || sum(@view a.counts[i,:])==
        (run.elapsed-max(0,run.life[i].born))*DAY,1:n)
    (;day=run.elapsed,alive=count(herd.alive),deaths=[i for i in eachindex(before) if before[i] && !herd.alive[i]],
        pregnant=count(d->d.due>0,run.life),young=count(i->herd.alive[i] &&
            !Deer.deer_mature(run.life[i],run.elapsed),1:n),energy=copy(a.energy),
        mother_distance=[herd.mother[i]>0 && herd.alive[i] && herd.alive[herd.mother[i]] ?
            Deer.distance(Deer.position(a,i),Deer.position(a,herd.mother[i])) : nothing for i in 1:n])
end

# Only the long trial opts in. Replace the last good checkpoint after the
# new state has been fully written. On resume the source is read-only.
function save_breeding(out,run,initial,layout,comparison,record_family)
    names=record_family ? ("days.jsonl","events.jsonl","family.bin") : ("days.jsonl","events.jsonl")
    lengths=[name=>filesize(joinpath(out,name)) for name in names]
    tmp=joinpath(out,"state.tmp")
    serialize(tmp,(;version=VERSION,run,initial,layout,comparison,lengths))
    Base.rename(tmp,joinpath(out,"state.jls"))
    println("checkpoint day ",run.elapsed)
    flush(stdout)
end

function restore_breeding(source,out,layout,comparison,days)
    saved=deserialize(joinpath(source,"state.jls"))
    saved.version==VERSION && saved.layout==layout && saved.comparison==comparison ||
        error("checkpoint needs matching Julia, layout and comparison")
    run=saved.run
    run.elapsed<days || error("target must be after the saved day")
    @assert run.trial.island_run.herd.tick==DAY*run.elapsed
    @assert run.rut.drives===run.encounters.drives
    island_stag_balance(run)
    # The old run can have continued or crashed after this save. Copy just
    # the matching log prefixes in bounded chunks into a fresh directory.
    for (name,n) in saved.lengths
        open(joinpath(source,name),"r") do src
            open(joinpath(out,name),"w") do dest
                while n>0
                    chunk=read(src,min(n,1024^2))
                    isempty(chunk) && error("truncated checkpoint log: $name")
                    n-=write(dest,chunk)
                end
            end
        end
    end
    run,saved.initial,length(run.events)+1
end

function run_breeding(out;layout=:family,days=BREEDING_TRIAL.days,comparison=:off,
                      checkpoint=false,resume=nothing)
    days>0 || throw(ArgumentError("positive duration required"))
    comparison in (:off,:control,:growth) || throw(ArgumentError("choose control or growth"))
    growth=comparison==:growth
    record_family=layout==:family && comparison!=:off
    mkpath(out)
    any(name->ispath(joinpath(out,name)),("days.jsonl","events.jsonl","completed.json","family.bin","STOP","state.jls","state.tmp")) &&
        error("use a fresh output directory")
    println("Seasonal island | layout ",layout," | days ",days," | movement ",RUT_YEARS.seed,
        " | terrain ",RUT_YEARS.terrain," | breeding ",BREEDING_TRIAL.seed,
        " | calendar ",BREEDING_TRIAL.calendar_seed," ",Deer.DEER_BREEDING_CALENDAR,
        " | ",Deer.DEER_LIFE," | peak-day contacts, exclude parent/child & siblings, ",
        "maternal bonds, independent grazing from birth, collective movement, place H, scent ON",
        " | comparison ",comparison," | growth ",growth ? Deer.DEER_GROWTH : "off",
        " | family samples (LW seconds) ",record_family ? FAMILY_SAMPLE : "off",
        " | annual and final save ",checkpoint," | resume ",resume,
        " | no guide, milk, calls, forced encounters, predators, humans or ageing deaths")
    flush(stdout)
    started=time_ns()
    run,initial,next_event=if resume===nothing
        fresh=breeding_state(layout;growth)
        (fresh,length(fresh.life),1)
    else
        restore_breeding(resume,out,layout,comparison,days)
    end
    herd=run.trial.island_run.herd
    from_day=run.elapsed
    frames=record_family ? IOBuffer() : nothing
    open(joinpath(out,"events.jsonl"),"a") do events
        open(joinpath(out,"days.jsonl"),"a") do stream
            for day in from_day+1:days
                isfile(joinpath(out,"STOP")) && break
                tm=@timed breeding_day!(run,frames)
                row=tm.value
                if record_family
                    open(joinpath(out,"family.bin"),"a") do io
                        write(io,take!(frames))
                    end
                end
                println(stream,JSON3.write((;row...,consumed=herd.animals.consumed,seconds=tm.time)))
                flush(stream)
                for index in next_event:length(run.events)
                    println(events,JSON3.write(run.events[index]))
                    println(JSON3.write(run.events[index]))
                end
                next_event=length(run.events)+1
                flush(events)
                if checkpoint && iszero(day%Deer.ISLAND_YEAR.days)
                    save_breeding(out,run,initial,layout,comparison,record_family)
                end
                if day==1 || day%RUT_YEARS.report_days==0 || !isempty(row.deaths)
                    println("day ",day," alive ",row.alive," young ",row.young,
                        " deaths ",row.deaths," elapsed ",round((time_ns()-started)/1e9;digits=1))
                end
                flush(stdout)
            end
        end
    end
    if checkpoint && run.elapsed>0 && (!iszero(run.elapsed%Deer.ISLAND_YEAR.days) || run.elapsed==from_day)
        save_breeding(out,run,initial,layout,comparison,record_family)
    end
    conceptions=count(e->e.kind==:peak && e.father>0,run.events)
    births=count(e->e.kind==:birth,run.events)
    losses=count(e->e.kind==:loss,run.events)
    mature=count(e->e.kind==:mature,run.events)
    pending=count(d->d.due>0,run.life)
    @assert conceptions==births+losses+pending
    @assert initial+births==length(herd.alive)
    balance=island_stag_balance(run)
    summary=(;layout,comparison,sample=record_family ? FAMILY_SAMPLE : nothing,
        initial,from_day,requested=days,days=run.elapsed,complete=days==run.elapsed,
        alive=count(herd.alive),deaths=count(!,herd.alive),conceptions,births,losses,pending,mature,
        paid=run.paid,delivered=run.delivered,lost=run.lost,invested=sum(d->d.invested,run.life),
        balance,seconds=(time_ns()-started)/1e9)
    write(joinpath(out,"completed.json"),JSON3.write(summary))
    println(JSON3.write(summary))
    summary
end

if abspath(PROGRAM_FILE)==@__FILE__
    1<=length(ARGS)<=4 || error("breeding.jl output_directory [family|patrol] [days] [control|growth]")
    run_breeding(ARGS[1];layout=length(ARGS)>1 ? Symbol(ARGS[2]) : :family,
        days=length(ARGS)>2 ? parse(Int,ARGS[3]) : BREEDING_TRIAL.days,
        comparison=length(ARGS)>3 ? Symbol(ARGS[4]) : :off)
end
