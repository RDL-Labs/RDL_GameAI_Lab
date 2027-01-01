# Explicit island ecology mode. An aggregate save cannot restore individuals.
include("island_forage.jl")
using SHA

function population_profile(;grouped=false)
    record=JSON3.read(read(joinpath(@__DIR__,"deer_rates.json")))
    # Ignore platform-specific line endings; a changed calibration needs a new run.
    if grouped
        sizes=JSON3.read(read(joinpath(@__DIR__,"deer_move_groups.json")))
        return (;rates=Deer.deer_group_rates(record,sizes),
            digest=bytes2hex(sha256(JSON3.write((;record,sizes)))))
    end
    (;rates=Deer.deer_population_rates(record),digest=bytes2hex(sha256(JSON3.write(record))))
end

function initial_census(resume,digest;seed=BREEDING_TRIAL.seed,grouped=false)
    if isnothing(resume)
        founders=zone_founders()
        counts=map(zone->count(f->f.reach==zone,founders),Deer.ISLAND_ZONES)
        groups=grouped ? ntuple(g->ntuple(i->i==g ? counts[i] : 0,length(counts)),length(counts)) : nothing
        return Deer.DeerCensus(0,counts,seed,1+Deer.DEER_LIFE.gestation_days,groups)
    end
    if endswith(resume,".jls")
        saved=deserialize(resume)
        saved.version==VERSION && get(saved,:layout,nothing)==:zones &&
            get(saved,:whole_herd,false) && get(saved,:deer_enabled,true) ||
            error("Use a six-zone full checkpoint with active deer and matching Julia")
        founder_groups=grouped ? [only(findall(==(f.reach),Deer.ISLAND_ZONES)) for f in zone_founders()] : nothing
        return Deer.deer_census(saved.run,seed;founder_groups)
    end
    saved=JSON3.read(read(resume))
    saved.schema==(grouped ? 3 : 2) && saved.mode=="approx" && saved.julia==string(VERSION) &&
        saved.rates_sha==digest && Tuple(Symbol.(saved.zones))==Deer.ISLAND_ZONES ||
        error("Incompatible regional census")
    groups=grouped ? Tuple(Tuple(Int.(row)) for row in saved.groups) : nothing
    Deer.DeerCensus(Int(saved.day),Tuple(Int.(saved.counts)),Int(saved.seed),saved.first_birth_day,groups)
end

function save_census(out,census,digest)
    record=(;schema=2,mode="approx",julia=string(VERSION),rates_sha=digest,
        zones=Deer.ISLAND_ZONES,census.day,census.counts,census.seed,census.first_birth_day)
    census.groups===nothing || (record=(;record...,schema=3,census.groups))
    path=joinpath(out,"day-$(census.day).json")
    write(path*".tmp",JSON3.write(record))
    Base.rename(path*".tmp",path)
end

function approximate_population(out,target,resume;grouped=true)
    ispath(out) && error("Use a fresh output path")
    # Schema 2 stored no cohorts. Resume its original random stream and
    # movement rule rather than invent groups from today's occupancy.
    if grouped && resume!==nothing && !endswith(resume,".jls") && JSON3.read(read(resume)).schema==2
        grouped=false
    end
    movement=grouped ? "group" : "independent"
    profile=population_profile(;grouped)
    census=initial_census(resume,profile.digest;grouped)
    from_day=census.day
    target>from_day || error("Target day must follow the last completed day")
    mkpath(out)
    println("mode=approx | movement=",movement," | seasonal regional flows | pooled family births | no individual simulation, weather or grazing")
    println((;from_day,target,resume,census.seed,zones=Deer.ISLAND_ZONES,census.counts,census.first_birth_day,profile.digest))
    # The transition is pure; compile with the initial input before timing.
    Deer.deer_population_day(census,profile.rates)
    total_births=total_deaths=total_moves=0
    elapsed_ns=UInt64(0)
    started=time_ns()
    open(joinpath(out,"days.jsonl"),"w") do io
        for day in from_day+1:target
            isfile(joinpath(out,"STOP")) && break
            t0=time_ns()
            flow=Deer.deer_population_day(census,profile.rates)
            elapsed_ns+=time_ns()-t0
            census=flow.census
            total_births+=sum(flow.births)
            total_deaths+=sum(flow.deaths)
            total_moves+=sum(flow.moves)
            # Explicit origin rows; Julia's default JSON matrix order is column-major.
            row=(;day,alive=sum(census.counts),census.counts,flow.births,flow.deaths,
                moves=collect(eachrow(flow.moves)))
            grouped && (row=(;row...,census.groups))
            println(io,JSON3.write(row))
            if breeding_checkpoint_due(day)
                flush(io)
                save_census(out,census,profile.digest)
            end
        end
    end
    if !breeding_checkpoint_due(census.day)
        save_census(out,census,profile.digest)
    end
    summary=(;mode="approx",movement,from_day,target,census.day,census.seed,zones=Deer.ISLAND_ZONES,
        census.counts,census.first_birth_day,alive=sum(census.counts),total_births,total_deaths,total_moves,
        daily_seconds=elapsed_ns*1e-9,runtime=(time_ns()-started)*1e-9,rates_sha=profile.digest)
    write(joinpath(out,census.day==target ? "completed.json" : "stopped.json"),JSON3.write(summary))
    println(summary)
    summary
end

function full_population(out,target,resume)
    !isnothing(resume) && !endswith(resume,".jls") &&
        error("Full mode requires an individual checkpoint. A census cannot restore deer identities.")
    println("mode=full | individual bodies, kin, memories, weather and feeding | six-zone release")
    climate_herd(out;days=target,resume,plant=true,decay=true,whole_herd=true,layout=:zones)
end

function population_main(args)
    length(args) in (3,4) || error("population_modes.jl --full|--approx|--independent NEW_OUTPUT TARGET_DAY [SNAPSHOT]")
    mode,out,limit=args[1:3]
    target=parse(Int,limit)
    resume=length(args)==4 ? args[4] : nothing
    mode=="--full" && return full_population(out,target,resume)
    mode=="--approx" && return approximate_population(out,target,resume)
    mode=="--independent" && return approximate_population(out,target,resume;grouped=false)
    error("Choose --full, --approx or --independent")
end

if abspath(PROGRAM_FILE)==@__FILE__
    population_main(ARGS)
end
