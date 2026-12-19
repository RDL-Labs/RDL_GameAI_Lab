# Recreate day 362 from the original plant-decay checkpoint. Only these three
# northern founders evaluate remembered sites. Do not reset their H overnight.
include("season_memory_362.jl")

function verify_initial_search(records)
    reference=readlines(joinpath(@__DIR__,"seasons","forage","feeding-search-362.csv"))
    labels=split(first(reference),',')
    expected=[Dict(zip(labels,split(line,','))) for line in reference if startswith(line,"true,")]
    @assert length(expected)==length(records)
    for (record,ref) in zip(records,expected)
        @assert record.id==parse(Int,ref["id"]) && record.alive==parse(Bool,ref["alive"])
        for key in (:ticks,:walked,:grass,:acorn,:sasa,:twigs,:bark,:absorbed,:spent,:fat,:tissue,:final_H)
            @assert getproperty(record,key)==parse(Float64,ref[string(key)]) key
        end
    end
end

function feeding_thaw(source,out)
    ispath(out) && error("fresh output directory required")
    saved=deserialize(source)
    (;run,model,acorn_decay)=saved
    ground=Deer.ground_forage(model.forage)
    herd=run.trial.island_run.herd
    mig=run.trial.migration
    ids=NORTH_DOES
    @assert saved.version==VERSION && run.elapsed==361 && saved.decay_config==Deer.ACORN_DECAY
    @assert !hasproperty(saved,:place_checks) && ground.world===herd.world
    @assert mig.season==1 && mig.use_memory && mig.lesson===nothing && all(herd.alive[ids])
    @assert model.forage.digestion==Deer.plant_diet(Deer.PlantTraits.FORAGE)
    place_checks=Dict(i=>Deer.FeedingCheck() for i in ids)
    println("From day 361 | same island, weather, plant digestion and acorn ageing | day 362 validation then through 390 | seasonal search H only for ",ids," | ",Deer.DEER_PLACE_SEARCH)
    mkpath(out)
    records=NamedTuple[]
    started=time_ns()
    daily_seconds=0.
    open(joinpath(out,"days.jsonl"),"w") do io
        for day in 362:390
            before=[(b.ingested,b.spent) for b in model.bodies]
            timing=@timed climate_herd_day!(run,model,acorn_decay;place_checks)
            daily_seconds+=timing.time
            row=timing.value
            @assert row.day==day
            for i in ids
                point=row.locations[i]
                body=row.bodies[i]
                # After death the cell stays fixed. Its weather is not a live observation.
                snow=ground.vegetation.cells[herd.animals.current_cell[i]].snow
                @assert 0<=point.covered_ticks<=point.snow_ticks<=point.ticks<=DAY
                @assert place_checks[i].place===mig.memory[i].previous[mig.season]
                gap=Deer.distance(place_checks[i].place.centre,mig.displacement[i])
                push!(records,(;day,id=i,alive=body.alive,ticks=point.ticks,snow_ticks=point.snow_ticks,
                    snow_water_mm=snow,final_H=place_checks[i].H,gap,walked=point.walked,
                    grass=sum(point.diet[1:3]),acorn=point.diet[4],sasa=point.diet[5],
                    twigs=point.diet[6],bark=point.diet[7],absorbed=body.absorbed-before[i][1],
                    spent=body.spent-before[i][2],sugar=body.sugar,fat=body.fat,tissue=body.tissue))
            end
            if day==362
                verify_initial_search(records)
                println("Day 362 matches saved comparison for all three does")
            end
            println(io,JSON3.write((;row...,seconds=timing.time)))
            flush(io)
            println(day," | alive ",row.alive," north ",filter(i->herd.alive[i],ids),
                " deaths ",row.deaths," fat ",round.([row.bodies[i].fat for i in ids];digits=2))
            flush(stdout)
        end
    end
    snapshot_climate(out,run,model,acorn_decay;place_checks)
    restored=deserialize(joinpath(out,"day-390.jls"))
    for i in ids
        @assert restored.place_checks[i].place===restored.run.trial.migration.memory[i].previous[1]
        @assert restored.place_checks[i].H==place_checks[i].H
    end
    Deer.deer_body_balance(restored.run,restored.model)
    Deer.acorn_balance(Deer.ground_forage(restored.model.forage).acorns)
    write_north(joinpath(out,"north.csv"),records)
    done=(;from_day=361,target=390,day=run.elapsed,alive=count(herd.alive),
        north_alive=filter(i->herd.alive[i],ids),daily_seconds,runtime=(time_ns()-started)/1e9,
        plant=true,decay_config=Deer.ACORN_DECAY,search_config=Deer.DEER_PLACE_SEARCH,search_ids=ids)
    write(joinpath(out,"completed.json"),JSON3.write(done))
    println(JSON3.write(done))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("feeding_search_thaw.jl DAY_361_SNAPSHOT NEW_OUTPUT")
    feeding_thaw(ARGS...)
end
