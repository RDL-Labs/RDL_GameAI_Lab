# Replay the two days after the original calendar switch. Read-only sampling:
# the destinations and inventory are never supplied to the actors.
include("island_forage.jl")
function inspect_first_days(base,out)
    source=joinpath(base,"day-360.jls")
    saved=deserialize(source)
    run=saved.run
    model=saved.model
    ground=model.forage.ground
    herd=run.trial.island_run.herd
    memory=run.trial.migration
    ids=21:23
    places=[Deer.position(herd.animals,i).-memory.displacement[i].+memory.memory[i].previous[1].centre for i in ids]
    history=import_acorn_decay(ground,source)
    rows=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    for idx in 1:2
        expected=rows[idx]
        Deer.prepare_forage_day!(ground,run.elapsed+1;acorn_decay=history)
        acorns=ground.acorns.patches
        for (j,pt) in pairs(places)
            gap(k)=Deer.distance(H.center(herd.world,k),pt)
            local_stock=sum(k->gap(k)<=Deer.DEER_PLACE.radius ? acorns[k].remaining : 0.,history.cells)
            near=minimum(gap(k) for k in history.cells if acorns[k].remaining>0)
            println(expected.day," #",ids[j]," morning at memory centre within 64: ",local_stock," closest ",near)
        end
        far=zeros(3)
        seen=[Set{Int}() for i in ids]
        nearest=fill(Inf,3)
        # Bound the offline distance check by a disk. Check its margin below.
        radius=2Deer.DEER_PLACE.radius
        patch_cells=[k for k in history.cells if acorns[k].remaining>0 &&
            Deer.distance(H.center(herd.world,k),places[1])<=radius]
        excursion=Ref(0.)
        function watch!(herd)
            idx==2 || return
            for (j,i) in pairs(ids)
                herd.alive[i] || continue
                point=Deer.position(herd.animals,i)
                excursion[]=max(excursion[],Deer.distance(point,places[1]))
                far[j]=max(far[j],Deer.distance(point,places[j]))
                push!(seen[j],herd.animals.current_cell[i])
                for k in patch_cells
                    nearest[j]=min(nearest[j],Deer.distance(point,H.center(herd.world,k)))
                end
            end
        end
        watch!(herd)
        row=breeding_day!(run;seasonal=true,metabolism=model,early_stag=true,after_tick=watch!)
        Deer.reconcile_acorn_falls!(ground.acorns,history)
        @assert row.deaths==expected.deaths && row.day==expected.day
        @assert all(i->Tuple(expected.locations[i].point)==Deer.position(herd.animals,i) && expected.bodies[i].spent==row.bodies[i].spent && expected.bodies[i].absorbed==row.bodies[i].absorbed,eachindex(herd.alive))
        if idx==2
            @assert excursion[]+maximum(nearest)<radius
            println("max distances ",far," unique cells ",length.(seen)," closest to morning nut patch ",nearest)
        end
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("acorn_replay.jl YEAR_DIRECTORY DECAY_DIRECTORY")
    inspect_first_days(ARGS...)
end
