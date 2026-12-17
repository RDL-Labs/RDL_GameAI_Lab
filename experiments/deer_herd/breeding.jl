# Seasonal deer only. Reuse both starting layouts without altering frozen trials.
include("rut_patrol.jl")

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

function run_breeding(out;layout=:family,days=BREEDING_TRIAL.days,comparison=:off)
    days>0 || throw(ArgumentError("positive duration required"))
    comparison in (:off,:control,:growth) || throw(ArgumentError("choose control or growth"))
    growth=comparison==:growth
    record_family=layout==:family && comparison!=:off
    mkpath(out)
    any(name->ispath(joinpath(out,name)),("days.jsonl","events.jsonl","completed.json","family.bin","STOP")) &&
        error("use a fresh output directory")
    println("Seasonal island | layout ",layout," | days ",days," | movement ",RUT_YEARS.seed,
        " | terrain ",RUT_YEARS.terrain," | breeding ",BREEDING_TRIAL.seed,
        " | calendar ",BREEDING_TRIAL.calendar_seed," ",Deer.DEER_BREEDING_CALENDAR,
        " | ",Deer.DEER_LIFE," | peak-day contacts, exclude parent/child & siblings, ",
        "maternal bonds, independent grazing from birth, collective movement, place H, scent ON",
        " | comparison ",comparison," | growth ",growth ? Deer.DEER_GROWTH : "off",
        " | family samples (LW seconds) ",record_family ? FAMILY_SAMPLE : "off",
        " | no guide, milk, calls, forced encounters, predators, humans or ageing deaths")
    flush(stdout)
    started=time_ns()
    run=breeding_state(layout;growth)
    herd=run.trial.island_run.herd
    initial=length(herd.alive)
    next_event=1
    frames=record_family ? IOBuffer() : nothing
    open(joinpath(out,"events.jsonl"),"w") do events
        open(joinpath(out,"days.jsonl"),"w") do stream
            for day in 1:days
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
                if day==1 || day%RUT_YEARS.report_days==0 || !isempty(row.deaths)
                    println("day ",day," alive ",row.alive," young ",row.young,
                        " deaths ",row.deaths," elapsed ",round((time_ns()-started)/1e9;digits=1))
                end
                flush(stdout)
            end
        end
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
        initial,requested=days,days=run.elapsed,complete=days==run.elapsed,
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
