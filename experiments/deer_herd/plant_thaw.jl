# Postmortem of the three surviving northern founders in the plant-year run.
# Never treat an absence of live observations after death as a thaw.
include("island_forage.jl")
function check_thaw(base,out,report)
    a=deserialize(joinpath(base,"day-360.jls"))
    b=deserialize(joinpath(out,"day-390.jls"))
    done=JSON3.read(read(joinpath(out,"completed.json"),String))
    @assert a.run.elapsed==done.from_day==360 && b.run.elapsed==done.day==done.target==390 && done.plant
    @assert a.version==b.version==VERSION
    ids=JSON3.read(read(joinpath(base,"completed.json"),String)).north_alive
    @assert collect(ids)==collect(21:23) && isempty(done.north_alive)
    herd=b.run.trial.island_run.herd
    @assert count(herd.alive)==done.alive
    Deer.deer_body_balance(b.run,b.model)
    prev=JSON3.read(last(readlines(joinpath(base,"days.jsonl"))))
    rows=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    @assert [r.day for r in rows]==collect(361:390)
    @assert all(i->prev.bodies[i].alive && a.model.bodies[i].fat==prev.bodies[i].fat,ids)
    @assert all(i->rows[end].bodies[i].alive==herd.alive[i] && rows[end].bodies[i].spent==b.model.bodies[i].spent,eachindex(herd.alive))
    @assert all(i->all(isapprox.(day_intake(a.model.forage,i).+ntuple(j->sum(r->r.locations[i].diet[j],rows),7),day_intake(b.model.forage,i))),eachindex(herd.alive))
    if hasproperty(done,:decay_config)
        @assert b.decay_config==Deer.ACORN_DECAY
        @assert rows[1].acorns.remaining>0
        @assert all(r->sum(f->f.remaining,r.falls)≈r.acorns.remaining,rows)
        @assert prev.acorns.remaining≈rows[end].acorns.remaining+
            (rows[end].acorns.lost-prev.acorns.lost)+(rows[end].acorns.eaten-prev.acorns.eaten)
        for (j,k) in pairs(b.acorn_decay.cells)
            @assert sum(f->f.quantity[j],b.acorn_decay.falls)≈b.model.forage.ground.acorns.patches[k].remaining
        end
    else
        @assert prev.acorns.remaining≈rows[1].acorns.lost-prev.acorns.lost && rows[1].acorns.remaining==0
    end
    println("acorn stock ",prev.acorns.remaining," lost ",rows[1].acorns.lost-prev.acorns.lost)
    mig=a.run.trial.migration
    @assert mig.use_memory && mig.season==1
    places=map(ids) do i
        origin=Tuple(prev.locations[i].point).-mig.displacement[i]
        dest=origin.+mig.memory[i].previous[1].centre
        println(i," destination ",dest," gap360-362 ",[Deer.distance(dest,Tuple(r.locations[i].point)) for r in (prev,rows[1],rows[2])])
        # Offline inventory around last spring's remembered centre. The
        # memory radius is not a claim about visibility or reachability.
        patches=a.model.forage.ground.acorns.patches
        distance_to_cell(k)=Deer.distance(dest,H.center(herd.world,k))
        nearby=[k for k in keys(patches) if distance_to_cell(k)<=Deer.DEER_PLACE.radius]
        println("day 360 cells within memory radius ",length(nearby),
            " remaining ",sum(k->patches[k].remaining,nearby;init=0.),
            " nearest stocked cell ",minimum(distance_to_cell(k) for k in keys(patches) if patches[k].remaining>0))
        dest
    end
    weather=a.model.forage.ground.vegetation
    final=b.model.forage.ground.vegetation
    # Dead deer retain their last cell. Reconstruct weather in memory at
    # those fixed sites, independently of the live animal's changing position.
    cells=herd.animals.current_cell[ids]
    for i in ids
        death=only(filter(r->i in r.deaths,rows))
        @assert Tuple(death.locations[i].point)==Deer.position(herd.animals,i)
        @assert death.bodies[i].tissue==Deer.DEER_MACRO.tissue_minimum
    end
    @assert all(k->k in weather.land,cells)
    println("day death-cell snow, mm water")
    open(report,"w") do io
        println(io,"day,id,death_cell_snow_mm,alive,live_ticks,snow_ticks,covered_ticks,x,z,spring_memory_distance,walked,grass,acorns,sasa,twigs,bark,absorbed,spent,sugar,fat,tissue")
        for (d,r) in pairs(rows)
            Deer.advance_vegetation!(weather)
            @assert weather.day==r.day
            println(r.day," ",round.([weather.cells[k].snow for k in cells];digits=2))
            for (j,i) in pairs(ids)
                p=r.locations[i]
                body=r.bodies[i]
                old=(d==1 ? prev : rows[d-1]).bodies[i]
                @assert 0<=p.covered_ticks<=p.snow_ticks<=p.ticks<=DAY
                @assert old.alive==(p.ticks>0)
                prefix=(r.day,i,weather.cells[cells[j]].snow,body.alive,p.ticks,p.snow_ticks,p.covered_ticks)
                data=if p.ticks==0
                    ntuple(_->"",14)
                else
                    (p.point...,Deer.distance(places[j],Tuple(p.point)),p.walked,sum(p.diet[1:3]),p.diet[4:7]...,body.absorbed-old.absorbed,body.spent-old.spent,body.sugar,body.fat,body.tissue)
                end
                println(io,join((prefix...,data...),","))
            end
        end
        @assert weather.day==final.day && all(k->weather.cells[k].snow==final.cells[k].snow,weather.land)
        println("final snow matched on ",length(weather.land)," land cells")
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("plant_thaw.jl YEAR_DIRECTORY CONTINUATION_DIRECTORY OUTPUT.csv")
    check_thaw(ARGS...)
end
