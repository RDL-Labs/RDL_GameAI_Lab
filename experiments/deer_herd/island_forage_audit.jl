# Recreate the opening of a fresh bank run. Observe local stocks at the
# start of every tick, before anyone eats. Never call H.grass! for a probe.
include("island_forage.jl")

function audit_opening(out,days)
    run=breeding_state(:banks;growth=true)
    herd=run.trial.island_run.herd
    model=Deer.island_metabolism(run)
    forage=model.forage
    cells=forage.vegetation.cells
    world=herd.world
    founders=bank_founders()
    println("day,reach,seconds,full_cover,mean_morning,mean_exposed,mean_left,short_bite,walked,young,mature,dry,absorbed,spent,deaths")
    open(joinpath(out,"days.jsonl")) do io
        for day in 1:days
            expected=JSON3.read(readline(io))
            @assert expected.day==day
            before=map(p->p.ingested,model.bodies)
            spent=map(p->p.spent,model.bodies)
            distance=copy(herd.animals.distance)
            intake=[day_intake(forage,i) for i in eachindex(founders)]
            conditions=zeros(length(founders),6)
            Deer.prepare_forage_day!(forage,day)
            stag_appetite=Deer.early_stag_appetite(run)
            stag_drive_active=Deer.configured_deer_stag_drive_active(run.elapsed;seasonal=true)
            for tick in 1:DAY
                for i in eachindex(founders)
                    herd.alive[i] || continue
                    k=herd.animals.current_cell[i]
                    cell=cells[k]
                    conditions[i,1]+=1
                    conditions[i,2]+=Deer.snow_cover(cell.snow)==1
                    conditions[i,3]+=Deer.biomass(cell)
                    conditions[i,4]+=sum(Deer.available_grass(cell))
                    conditions[i,5]+=world.grass[k]
                    conditions[i,6]+=world.grass[k]<Deer.BODY.bite
                end
                Deer.step!(run;flight_mode=:sync,metabolism=model,stag_drive_active,stag_appetite)
            end
            Deer.deer_body_balance(run,model)
            for i in eachindex(founders)
                @assert expected.bodies[i].alive==herd.alive[i]
                @assert Tuple(expected.locations[i].point)==Deer.position(herd.animals,i)
                @assert Tuple(expected.locations[i].diet)==day_intake(forage,i).-intake[i]
                @assert expected.bodies[i].spent==model.bodies[i].spent
            end
            for reach in RIVER_REACHES
                ids=findall(f->f.reach==reach.name,founders)
                exposure=vec(sum(conditions[ids,:],dims=1))
                seconds=exposure[1]
                seconds>0 || continue
                walked=sum(i->herd.animals.distance[i]-distance[i],ids)
                diet=ntuple(j->sum(i->day_intake(forage,i)[j]-intake[i][j],ids),3)
                absorbed=sum(i->model.bodies[i].ingested-before[i],ids)
                used=sum(i->model.bodies[i].spent-spent[i],ids)
                println(join((day,reach.name,Int(seconds),(exposure[2:end]./seconds)...,
                    walked,diet...,absorbed,used,count(in(ids),expected.deaths)),","))
            end
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    audit_opening(ARGS[1],parse(Int,ARGS[2]))
end
