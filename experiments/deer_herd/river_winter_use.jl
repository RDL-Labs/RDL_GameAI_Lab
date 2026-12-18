# Diagnostic replay of the frozen first-year river trial. No observer input to the herd.
include("breeding.jl")

function winter_patch_totals(w,forage,patch,keep)
    grass=0.; cap=0.; nuts=0.; cells=0; rich=0
    for k in patch
        grass+=w.grass[k]
        cap+=w.capacity[k]
        acorn=get(forage.patches,k,nothing)
        available=acorn===nothing ? 0. : acorn.remaining*keep
        nuts+=available
        cells+=w.capacity[k]>0 || available>0
        rich+=w.grass[k]+available>=Deer.BODY.bite
    end
    (;grass,cap,nuts,cells,rich)
end

function winter_replay(source,dest)
    year=Deer.ISLAND_YEAR.days
    winter=Deer.DEER_AUTUMN.winter_day
    initial_day=year÷2
    checkpoint=deserialize(breeding_archive(source,initial_day))
    @assert checkpoint.version==VERSION && checkpoint.layout in (:winter_arrival,:winter_banks)
    run=checkpoint.run
    herd=run.trial.island_run.herd
    a=herd.animals
    w=herd.world
    body=checkpoint.metabolism
    forage=body.forage
    n=length(a.x)
    cfg=DEER_BANK_WINTER
    founders=bank_founders()
    groups=unique((f.reach,f.side) for f in founders)
    site=[cfg.sites[findfirst(==((f.reach,f.side)),groups)] for f in founders]
    @assert n==length(site) && n==checkpoint.initial
    for i in 1:n
        p=run.trial.migration.memory[i].previous[cfg.season]
        p===nothing || @assert Deer.distance(p.centre.+founders[i].point,site[i])<1e-6
    end
    radius=Deer.DEER_PLACE.radius
    locations=unique(site)
    patches=[Int[k for k in eachindex(w.capacity) if Deer.distance(H.center(w,k),target)<=radius] for target in locations]
    history=readlines(joinpath(source,"days.jsonl"))
    @assert length(history)>=year && checkpoint.comparison==:early_stag_forage
    frames=IOBuffer()
    prior=fill((0.,0.),n)
    alive=falses(n)
    # One record for the previous winter place, one for the next radius, one beyond.
    t0=time()
    open(joinpath(source,"family.bin")) do original
        seek(original,initial_day*(DAY÷FAMILY_SAMPLE)*n*17)
        open(joinpath(dest,"observed.jsonl"),"w") do log
            for day in (initial_day+1):year
                @assert run.elapsed==day-1
                saved=JSON3.read(history[day])
                if day<winter
                    breeding_day!(run,frames;seasonal=true,metabolism=body,early_stag=true,
                                  stop_winter_pull=checkpoint.layout==:winter_arrival)
                else
                    activity=zeros(Int,3,n)
                    motion=zeros(Int,3,n)
                    grazing=zeros(Int,3,n)
                    chewing=zeros(Int,3,n)
                    intake=zeros(3,n)
                    acorns=zeros(3,n)
                    spent=zeros(3,n)
                    absorbed=zeros(3,n)
                    path=zeros(3,n)
                    prior_intake=copy(a.consumed)
                    prior_nuts=getfield.(forage.intake,:consumed)
                    prior_spent=getfield.(body.bodies,:spent)
                    prior_absorbed=getfield.(body.bodies,:ingested)
                    # The first tick thins last autumn's crop before any animal eats.
                    keep=day==winter ? Deer.DEER_AUTUMN.winter_keep : 1.
                    openings=[winter_patch_totals(w,forage,p,keep) for p in patches]
                    stag_drive_active=Deer.configured_deer_stag_drive_active(run.elapsed;seasonal=true)
                    stag_appetite=Deer.early_stag_appetite(run)
                    place_arrivals=checkpoint.layout==:winter_arrival ? configured_winter_arrivals(run) : nothing
                    for tick in 0:DAY-1
                        iszero(tick%FAMILY_SAMPLE) && family_frame!(frames,herd)
                        place_arrivals===nothing || configured_check_winter_arrivals!(run,place_arrivals,tick)
                        copyto!(alive,herd.alive)
                        for i in 1:n
                            prior[i]=Deer.position(a,i)
                        end
                        Deer.step!(run;flight_mode=:sync,stag_drive_active,metabolism=body,stag_appetite,place_arrivals)
                        for i in 1:n
                            alive[i] || continue
                            d=Deer.distance(prior[i],site[i])
                            z=d<=radius ? 1 : d<=2radius ? 2 : 3
                            activity[z,i]+=1
                            motion[z,i]+=a.state[i] in (H.SEARCH,H.FLEE)
                            grazing[z,i]+=a.state[i]==H.GRAZE
                            chewing[z,i]+=a.state[i]==Deer.RUMINATE
                            path[z,i]+=Deer.distance(prior[i],Deer.position(a,i))
                            intake[z,i]+=a.consumed[i]-prior_intake[i]
                            acorns[z,i]+=forage.intake[i].consumed-prior_nuts[i]
                            spent[z,i]+=body.bodies[i].spent-prior_spent[i]
                            absorbed[z,i]+=body.bodies[i].ingested-prior_absorbed[i]
                            prior_intake[i]=a.consumed[i]
                            prior_nuts[i]=forage.intake[i].consumed
                            prior_spent[i]=body.bodies[i].spent
                            prior_absorbed[i]=body.bodies[i].ingested
                        end
                    end
                    stock=[(;site=target,grass=s.grass,cap=s.cap,nuts=s.nuts,cells=s.cells,rich=s.rich) for (target,s) in zip(locations,openings)]
                    rows=[(;id=i,zone=z,seconds=activity[z,i],moving=motion[z,i],chewing=chewing[z,i],grazing=grazing[z,i],distance=path[z,i],eaten=intake[z,i],nuts=acorns[z,i],spent=spent[z,i],absorbed=absorbed[z,i]) for i=1:n for z=1:3 if activity[z,i]>0]
                    println(log,JSON3.write((;day,stock,rows)))
                    flush(log)
                end
                block=take!(frames)
                @assert length(block)==(DAY÷FAMILY_SAMPLE)*n*17
                @assert read(original,length(block))==block
                @assert run.elapsed==saved.day && count(herd.alive)==saved.alive
                for i in 1:n
                    b=body.bodies[i]; r=saved.bodies[i]
                    @assert saved.consumed[i]==a.consumed[i] && saved.acorn_consumed[i]==forage.intake[i].consumed
                    @assert b.fat==r.fat && b.tissue==r.tissue && b.sugar==r.sugar && b.spent==r.spent && b.ingested==r.absorbed
                end
                if day%10==0 || !isempty(saved.deaths)
                    println("matched through ",day," in ",round(time()-t0,digits=2)," seconds");flush(stdout)
                end
            end
        end
        @assert position(original)==year*(DAY÷FAMILY_SAMPLE)*n*17
    end
    (;complete=true,days=run.elapsed,requested=year,from_day=initial_day,seconds=time()-t0,layout=checkpoint.layout,radius,sites=locations)
end

function winter_use(source,dest)
    records=JSON3.read.(readlines(joinpath(dest,"observed.jsonl")))
    n=length(bank_founders())
    history=readlines(joinpath(source,"days.jsonl"))
    first_day=Deer.DEER_AUTUMN.winter_day
    last_day=last(records).day
    @assert last_day==Deer.ISLAND_YEAR.days
    @assert first(records).day==first_day && length(records)==last_day-first_day+1
    for row in records
        before=JSON3.read(history[row.day-1])
        after=JSON3.read(history[row.day])
        for i in 1:n
            by_zone=[r for r in row.rows if r.id==i]
            for (key,delta) in ((:nuts,after.acorn_consumed[i]-before.acorn_consumed[i]),
                    (:eaten,after.consumed[i]-before.consumed[i]),
                    (:spent,after.bodies[i].spent-before.bodies[i].spent),
                    (:absorbed,after.bodies[i].absorbed-before.bodies[i].absorbed))
                @assert isapprox(sum(r->r[key],by_zone;init=0.),delta;atol=1e-7)
            end
        end
    end
    function window(ids,lo=first_day,hi=last_day)
        selected=[r for row in records if lo<=row.day<=hi for r in row.rows if r.id in ids]
        function totals(zone)
            rows=[r for r in selected if zone==0 || zone==r.zone]
            combined(key)=sum(r->r[key],rows;init=0.)
            nuts=combined(:nuts)
            grass=combined(:eaten)-nuts
            # Potential food energy at the bite location. Its digestion and
            # later use can happen elsewhere; do not credit it twice.
            energy=(grass+nuts*Deer.DEER_AUTUMN.relative_energy)*Deer.BODY.yield*Deer.DEER_NUTRITION.yield_multiplier
            (;zone,days=combined(:seconds)/DAY,grass,nuts,energy,
              spent=combined(:spent),after_rumen=combined(:absorbed),
              distance=combined(:distance),moving=combined(:moving),grazing=combined(:grazing))
        end
        overall=totals(0)
        zones=totals.(1:3)
        (;ids=collect(ids),lo,hi,overall,zones)
    end
    groups=unique((f.reach,f.side) for f in bank_founders())
    cohorts=[window(findall(f->(f.reach,f.side)==group,bank_founders())) for group in groups]
    north=findall(f->f.reach==:north,bank_founders())
    individuals=[window(i:i) for i in 1:n]
    north_days=[window(north,d,d) for d in first_day:last_day]
    # Three reporting intervals in the 90-day winter, not herd decisions.
    period=Deer.ISLAND_YEAR.days÷4÷3
    north_thirds=[window(north,d,min(last_day,d+period-1)) for d in first_day:period:last_day]
    (;first_day,last_day,cohorts,individuals,north=window(north),north_days,north_thirds)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (2,3) || error("river_winter_use.jl source destination [--summary-only]")
    source,dest=ARGS[1:2]
    if length(ARGS)==3
        ARGS[3]=="--summary-only" || error("unknown option")
        println(JSON3.write(winter_use(source,dest)))
    else
        ispath(dest) && error("use a new directory for the replay")
        mkpath(dest)
        completion=winter_replay(source,dest)
        write(joinpath(dest,"summary.json"),JSON3.write(winter_use(source,dest)))
        write(joinpath(dest,"completed.json"),JSON3.write(completion))
        println(JSON3.write(completion))
    end
end
