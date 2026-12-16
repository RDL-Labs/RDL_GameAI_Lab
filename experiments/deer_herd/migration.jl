# Local three-year test, year 3 replayed from the same post-training state.
include("fixture.jl")
const MIGRATION_TRIAL=(seed=first(SEEDS),summer=(1140.,575.),winter=(1240.,-70.),
    spacing=2.,arrival=Deer.DEER_PLACE.radius,years=3)

function pair_trial()
    cfg=MIGRATION_TRIAL
    positions=[cfg.winter,cfg.winter.+(cfg.spacing,0.)]
    run=Deer.seasonal_herd(positions,[0,1];seed=cfg.seed,young=(2,),collective_walk=true)
    Deer.enable_contact_calls!(run.herd,(.25,.30))
    Deer.migration_run(run;guide=(summer=cfg.summer,winter=cfg.winter))
end

function trial_days!(trial,days,stream,arm)
    run=trial.island_run
    herd=run.herd
    a=herd.animals
    w=herd.world
    cfg=MIGRATION_TRIAL
    migration=trial.migration
    ids=eachindex(herd.alive)
    records=NamedTuple[]
    for _ in 1:days
        any(herd.alive) || break
        day=1+run.pasture.elapsed_days
        season=migration.season
        guide=migration.lesson===nothing ? 0. : migration.lesson.scale
        target=season<=2 ? cfg.summer : cfg.winter # observer only, even after year 2
        previous=[m.previous[season] for m in migration.memory]
        remembered=[p===nothing ? nothing : Deer.position(a,i).-
            migration.displacement[i].+p.centre for (i,p) in enumerate(previous)]
        before=copy(a.consumed)
        initial=copy(herd.alive)
        near=zeros(Int,length(ids))
        recalled=zeros(Int,length(ids))
        within=zeros(length(ids))
        individual_seconds=zeros(Int,length(ids))
        first_entry=zeros(Int,length(ids))
        together=0
        for t in 1:DAY
            Deer.step!(trial)
            for i in ids
                herd.alive[i] || continue
                individual_seconds[i]+=1
                p=Deer.position(a,i)
                if Deer.distance(p,target)<=cfg.arrival
                    near[i]+=1
                    first_entry[i]==0 && (first_entry[i]=t)
                end
                if remembered[i]!==nothing && Deer.distance(p,remembered[i])<=cfg.arrival
                    recalled[i]+=1
                end
                within[i]+=Deer.distance(p,target)
            end
            together+=all(herd.alive) && Deer.distance(Deer.position(a,1),Deer.position(a,2))<=Deer.SENSE.detail_range
        end
        agents=[(;id=i,alive=herd.alive[i],died=initial[i] && !herd.alive[i],
            seconds=individual_seconds[i],near=near[i],first_entry=first_entry[i],
            distance_sum=within[i],near_memory=recalled[i],remembered=remembered[i],
            evidence=previous[i]===nothing ? 0. : previous[i].food,
            position=Deer.position(a,i),intake=a.consumed[i]-before[i],energy=a.energy[i]) for i in ids]
        row=(;arm,day,season,guide,use_memory=migration.use_memory,together,agents)
        push!(records,row)
        println(stream,JSON3.write(row))
        if day%30==0 || any(r->r.died,agents)
            println(arm," day ",day," guide ",guide," z ",round.(Int,a.z),
                    " energy ",round.(Int,a.energy)," alive ",count(herd.alive))
            flush(stdout)
            flush(stream)
        end
    end
    @assert w.initial+w.grown≈sum(w.grass)+w.eaten+run.pasture.unavailable
    @assert w.eaten≈sum(a.consumed)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    records
end

function run_migration(out)
    cfg=MIGRATION_TRIAL
    year=Deer.ISLAND_YEAR.days
    println("4096 island seed ",Deer.ISLAND_TERRAIN.seed," | ",cfg,
        " | mother and young | calls / collective walk ON | no disturbance, predators or people",
        " | seasonal cue from clock | temporary SEARCH guidance ",Deer.DEER_MIGRATION_GUIDE,
        " | third year guidance OFF, compare recall ON/OFF")
    mkpath(out)
    trial=pair_trial()
    open(joinpath(out,"days.jsonl"),"w") do stream
        training=@timed trial_days!(trial,2year,stream,:training)
        if any(trial.island_run.herd.alive)
            @assert trial.migration.guide===nothing && trial.migration.lesson===nothing
            control=deepcopy(trial)
            control.migration.use_memory=false
            @assert control.island_run.herd.rng==trial.island_run.herd.rng
            @assert control.island_run.herd.world===control.island_run.pasture.world
            recall=@timed trial_days!(trial,year,stream,:recall)
            silent=@timed trial_days!(control,year,stream,:silent)
        else
            recall=silent=(time=0.,value=NamedTuple[])
        end
        summary=(config=cfg,habitat_seed=Deer.ISLAND_TERRAIN.seed,
            guide=Deer.DEER_MIGRATION_GUIDE,place=Deer.DEER_PLACE,day_seconds=DAY,
            elapsed=(training=training.time,recall=recall.time,silent=silent.time),
            training=training.value,recall=recall.value,silent=silent.value)
        write(joinpath(out,"migration.json"),JSON3.write(summary))
        println("Completed days and elapsed seconds ",length.((training.value,recall.value,silent.value)),
                " ",summary.elapsed)
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    run_migration(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-migration") : only(ARGS))
end
