# Seasonal deer only. Reuse both starting layouts without altering frozen trials.
include("rut_patrol.jl")
include("river_banks.jl")
include("../../src/lw/configured_paths/deer_winter_memory.jl")
using Serialization

const BREEDING_TRIAL=(seed=20261218,calendar_seed=PATROL.calendar_seed,days=3Deer.ISLAND_YEAR.days)

function breeding_state(layout;growth=false)
    layout in (:family,:patrol,:banks,:zones) || throw(ArgumentError("unknown deer layout: $layout"))
    state=layout==:zones ? river_bank_state(zone_founders()) :
          layout==:banks ? river_bank_state() : layout==:family ? island_stag() : patrol_state()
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

function breeding_day!(run,frames=nothing;seasonal=false,metabolism=nothing,early_stag=false,
                       stop_winter_pull=false,after_tick=nothing,place_checks=nothing)
    herd=run.trial.island_run.herd
    a=herd.animals
    before=copy(herd.alive)
    stag_drive_active=Deer.configured_deer_stag_drive_active(run.elapsed;seasonal)
    stag_appetite=early_stag ? Deer.early_stag_appetite(run) : nothing
    place_arrivals=stop_winter_pull ? configured_winter_arrivals(run) : nothing
    for tick in 0:DAY-1
        frames===nothing || !iszero(tick%FAMILY_SAMPLE) || family_frame!(frames,herd)
        place_arrivals===nothing || configured_check_winter_arrivals!(run,place_arrivals,tick)
        Deer.step!(run;flight_mode=:sync,stag_drive_active,metabolism,stag_appetite,place_arrivals,place_checks)
        after_tick===nothing || after_tick(herd)
    end
    n=length(run.life)
    @assert run.trial.island_run.pasture.elapsed_days==run.elapsed
    @assert run.trial.migration.guide===nothing && run.trial.migration.lesson===nothing
    @assert n==length(herd.alive)==length(run.encounters.observers)==size(a.counts,1)==length(herd.profiles)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    @assert all(i->!herd.alive[i] || sum(@view a.counts[i,:])==
        (run.elapsed-max(0,run.life[i].born))*DAY,1:n)
    daily=(;day=run.elapsed,alive=count(herd.alive),deaths=[i for i in eachindex(before) if before[i] && !herd.alive[i]],
        pregnant=count(d->d.due>0,run.life),young=count(i->herd.alive[i] &&
            !Deer.deer_mature(run.life[i],run.elapsed),1:n),energy=copy(a.energy),
        mother_distance=[herd.mother[i]>0 && herd.alive[i] && herd.alive[herd.mother[i]] ?
            Deer.distance(Deer.position(a,i),Deer.position(a,herd.mother[i])) : nothing for i in 1:n])
    row=seasonal ? (;daily...,stag_drive_active) : daily
    metabolism===nothing && return row
    nutrition=Deer.deer_body_balance(run,metabolism)
    bodies=[(;alive=b.alive,sugar=b.sugar,fat=b.fat,amino=b.amino,tissue=b.tissue,
        absorbed=b.ingested,spent=b.spent,conversion_loss=b.conversion_loss,
        excreted=b.excreted,unmet=b.unmet,rumen=a.gut[i]) for (i,b) in pairs(metabolism.bodies)]
    detail=(;row...,nutrition,bodies)
    forage=Deer.deer_forage(metabolism)
    forage===nothing && return detail
    forage isa Union{Deer.IslandForage,Deer.BrowseForage} && (forage=Deer.ground_forage(forage).acorns)
    @assert forage.day==run.elapsed
    if early_stag
        detail=(;detail...,stag_fat_reference=stag_appetite.params.fat_reference,
            mature_stags=findall(stag_appetite.mature_stags))
    end
    (;detail...,fat_reference=forage.appetite.fat_reference,
        acorn_consumed=getfield.(forage.intake,:consumed),acorn_digested=getfield.(forage.intake,:digested),
        acorn_fallen=forage.fallen,acorn_lost=forage.lost)
end

function breeding_balance(run,metabolism)
    forage=Deer.deer_forage(metabolism)
    forage===nothing && return island_stag_balance(run)
    @assert forage.day==run.elapsed
    acorns=Deer.acorn_balance(forage)
    grass=island_stag_balance(run;acorns_eaten=acorns.eaten)
    (;grass...,acorns)
end

const BREEDING_CHECKPOINT_DAYS=Deer.ISLAND_YEAR.days÷2
uses_autumn_forage(comparison)=comparison in (:autumn_forage,:early_stag_forage)
breeding_checkpoint_due(day)=day>0 && iszero(day%BREEDING_CHECKPOINT_DAYS)
breeding_archive(out,day)=joinpath(out,"checkpoints","day-$(lpad(day,6,'0')).jls")

# Publish a complete snapshot. Never write through state.jls: on filesystems
# with hard links the latest state and its dated archive share the same bytes.
function save_breeding(out,run,initial,layout,comparison,record_family;metabolism=nothing)
    names=record_family ? ("days.jsonl","events.jsonl","family.bin") : ("days.jsonl","events.jsonl")
    lengths=[name=>filesize(joinpath(out,name)) for name in names]
    tmp=joinpath(out,"state.tmp")
    snapshot=(;version=VERSION,run,initial,layout,comparison,lengths)
    serialize(tmp,metabolism===nothing ? snapshot : (;snapshot...,metabolism))
    latest=joinpath(out,"state.jls")
    Base.rename(tmp,latest)
    if breeding_checkpoint_due(run.elapsed)
        archive=breeding_archive(out,run.elapsed)
        mkpath(dirname(archive))
        try
            hardlink(latest,archive)
        catch err
            err isa Base.IOError && !ispath(archive) || rethrow()
            cp(latest,tmp)
            Base.rename(tmp,archive)
        end
    end
    println("checkpoint day ",run.elapsed)
    flush(stdout)
end

function restore_breeding(source,out,layout,comparison,days;resume_day=nothing,copy_history=true)
    path=resume_day===nothing ? joinpath(source,"state.jls") : breeding_archive(source,resume_day)
    isfile(path) || error("checkpoint not found: $path")
    saved=deserialize(path)
    saved.version==VERSION && saved.layout==layout && saved.comparison==comparison ||
        error("checkpoint needs matching Julia, layout and comparison")
    run=saved.run
    resume_day===nothing || run.elapsed==resume_day || error("checkpoint day mismatch: $path")
    run.elapsed<days || error("target must be after the saved day")
    @assert run.trial.island_run.herd.tick==DAY*run.elapsed
    @assert run.rut.drives===run.encounters.drives
    metabolism=get(saved,:metabolism,nothing)
    (metabolism!==nothing)==(comparison==:seasonal_macro || uses_autumn_forage(comparison)) || error("checkpoint body mode mismatch")
    (metabolism isa Deer.AutumnMetabolism)==uses_autumn_forage(comparison) || error("checkpoint forage mode mismatch")
    breeding_balance(run,metabolism)
    metabolism===nothing || Deer.deer_body_balance(run,metabolism)
    # Each cloud segment owns only its new observations. The state already
    # contains the full event history, pedigree, clocks and random streams.
    # Keep next_event past all saved events, including the next year's calendar.
    if !copy_history
        return run,saved.initial,length(run.events)+1,metabolism
    end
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
    run,saved.initial,length(run.events)+1,metabolism
end

function run_breeding(out;layout=:family,days=BREEDING_TRIAL.days,comparison=:off,
                      checkpoint=false,resume=nothing,resume_day=nothing,copy_history=true,
                      final_only=false)
    days>0 || throw(ArgumentError("positive duration required"))
    if resume_day!==nothing
        resume===nothing && throw(ArgumentError("resume_day needs a previous output directory"))
        resume_day isa Int && breeding_checkpoint_due(resume_day) && resume_day<days ||
            throw(ArgumentError("choose a positive multiple of $BREEDING_CHECKPOINT_DAYS before the target day"))
    end
    autumn=uses_autumn_forage(comparison)
    autumn || comparison in (:off,:control,:growth,:seasonal_growth,:seasonal_macro) || throw(ArgumentError("invalid comparison"))
    early_stag=comparison==:early_stag_forage
    use_macro=autumn || comparison==:seasonal_macro
    seasonal=comparison==:seasonal_growth || use_macro
    growth=comparison==:growth || seasonal
    stop_winter_pull=layout==:winter_arrival
    winter=layout==:winter_banks || stop_winter_pull
    winter && !early_stag && error("winter banks require the same early stag forage conditions")
    # A dated half-year fork reads the unseeded control. A normal resume
    # of the experimental arm restores its own memories without re-seeding.
    fork_banks=winter && resume_day===BREEDING_CHECKPOINT_DAYS
    record_family=(layout in (:family,:banks) || winter) && comparison!=:off
    mkpath(out)
    any(name->ispath(joinpath(out,name)),("days.jsonl","events.jsonl","completed.json","family.bin","STOP","state.jls","state.tmp","checkpoints")) &&
        error("use a fresh output directory")
    println("Seasonal island | layout ",layout," | days ",days," | movement ",RUT_YEARS.seed,
        " | terrain ",RUT_YEARS.terrain," | breeding ",BREEDING_TRIAL.seed,
        " | calendar ",BREEDING_TRIAL.calendar_seed," ",Deer.DEER_BREEDING_CALENDAR,
        " | ",Deer.DEER_LIFE," | peak-day contacts, exclude parent/child & siblings, ",
        "maternal bonds, independent grazing from birth, collective movement, place H, scent ON",
        " | shore ",Deer.SHORE_RESPONSE," ",Deer.DEER_SHORE,
        " | comparison ",comparison," | growth ",growth ? Deer.DEER_GROWTH : "off",
        " | post-rumen macros ",use_macro ? Deer.DEER_NUTRITION : "off",
        " | autumn forage ",autumn ? Deer.DEER_AUTUMN : "off",
        " | mature stag fat lead (days) ",early_stag ? Deer.STAG_FAT_LEAD_DAYS : 0,
        " | stag drive for movement ",seasonal ? Deer.configured_deer_breeding_window() : "all year",
        " | family samples (LW seconds) ",record_family ? FAMILY_SAMPLE : "off",
        " | end winter recall on entry (radius LW) ",stop_winter_pull ? Deer.DEER_PLACE.radius : "off",
        " | checkpoint interval (days) ",checkpoint && !final_only ? BREEDING_CHECKPOINT_DAYS : "off",
        " | final save ",checkpoint," | resume ",resume," | resume day ",resume_day,
        " | no guide, milk, calls, forced encounters, predators, humans or ageing deaths")
    flush(stdout)
    started=time_ns()
    run,initial,next_event,metabolism=if resume===nothing
        fresh=breeding_state(winter ? :banks : layout;growth)
        body_model=autumn ? Deer.autumn_metabolism(fresh) : use_macro ? Deer.deer_metabolism(fresh) : nothing
        (fresh,length(fresh.life),1,body_model)
    else
        restore_breeding(resume,out,fork_banks ? :banks : layout,comparison,days;resume_day,copy_history)
    end
    if winter && (resume===nothing || fork_banks)
        seed_record=configured_bank_winter_memory!(run)
        write(joinpath(out,"winter_seed.json"),JSON3.write(seed_record))
        println("Prior winter place memory only | ",JSON3.write(seed_record))
        fork_banks && checkpoint && save_breeding(out,run,initial,layout,comparison,record_family;metabolism)
    end
    herd=run.trial.island_run.herd
    from_day=run.elapsed
    frames=record_family ? IOBuffer() : nothing
    open(joinpath(out,"events.jsonl"),"a") do events
        open(joinpath(out,"days.jsonl"),"a") do stream
            for day in from_day+1:days
                isfile(joinpath(out,"STOP")) && break
                tm=@timed breeding_day!(run,frames;seasonal,metabolism,early_stag,stop_winter_pull)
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
                if checkpoint && breeding_checkpoint_due(day) && (!final_only || day==days)
                    save_breeding(out,run,initial,layout,comparison,record_family;metabolism)
                end
                if day==1 || day%RUT_YEARS.report_days==0 || !isempty(row.deaths)
                    println("day ",day," alive ",row.alive," young ",row.young,
                        " deaths ",row.deaths," elapsed ",round((time_ns()-started)/1e9;digits=1))
                end
                flush(stdout)
            end
        end
    end
    if checkpoint && run.elapsed>0 && (!breeding_checkpoint_due(run.elapsed) ||
                                      run.elapsed==from_day || (final_only && run.elapsed<days))
        save_breeding(out,run,initial,layout,comparison,record_family;metabolism)
    end
    conceptions=count(e->e.kind==:peak && e.father>0,run.events)
    births=count(e->e.kind==:birth,run.events)
    losses=count(e->e.kind==:loss,run.events)
    mature=count(e->e.kind==:mature,run.events)
    pending=count(d->d.due>0,run.life)
    @assert conceptions==births+losses+pending
    @assert initial+births==length(herd.alive)
    balance=breeding_balance(run,metabolism)
    summary=(;layout,comparison,sample=record_family ? FAMILY_SAMPLE : nothing,
        shore=(;Deer.SHORE_RESPONSE...,Deer.DEER_SHORE...),
        initial,from_day,requested=days,days=run.elapsed,complete=days==run.elapsed,
        alive=count(herd.alive),deaths=count(!,herd.alive),conceptions,births,losses,pending,mature,
        paid=run.paid,delivered=run.delivered,lost=run.lost,invested=sum(d->d.invested,run.life),
        balance,seconds=(time_ns()-started)/1e9)
    if !copy_history
        summary=(;summary...,observations_from_day=from_day+1)
    end
    if use_macro
        summary=(;summary...,settings=Deer.DEER_NUTRITION,nutrition=Deer.deer_body_balance(run,metabolism))
    end
    if autumn
        summary=(;summary...,autumn=Deer.DEER_AUTUMN)
    end
    if early_stag
        summary=(;summary...,stag_fat_lead_days=Deer.STAG_FAT_LEAD_DAYS)
    end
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
