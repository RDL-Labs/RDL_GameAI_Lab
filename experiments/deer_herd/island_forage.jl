# Same unassisted releases as river_trial.jl. All extra observations are
# read-only, and stay outside of the herd's decision and learning paths.
include("breeding.jl")

function day_intake(forage,i)
    i>length(forage.intake) && return (0.,0.,0.,0.)
    (map(p->p.consumed,forage.intake[i])...,forage.acorns.intake[i].consumed)
end

function day_intake(forage::Deer.BrowseForage,i)
    (day_intake(forage.ground,i)...,map(p->p.consumed,forage.intake[i])...)
end

function climate_herd_day!(run,model)
    forage=model.forage
    ground=Deer.ground_forage(forage)
    vegetation=ground.vegetation
    herd=run.trial.island_run.herd
    animals=herd.animals
    previous=copy(animals.current_cell)
    previous_distance=copy(animals.distance)
    before=[day_intake(forage,i) for i in eachindex(previous)]
    changes=zeros(Int,length(previous),3)
    # Count the foot cell at the start of each second, including the last
    # second lived. A birth at day's end starts observation tomorrow.
    living=copy(herd.alive)
    exposure=zeros(Int,length(previous),3)
    # Count actual crossings, not repeated observations of a stationary deer.
    # Compare exposed young amounts at the same instant on both sides. A deer
    # may just have eaten the origin bare. This is not a preference estimate.
    function track!(herd)
        for i in eachindex(previous)
            from=previous[i]
            if forage isa Deer.BrowseForage && living[i]
                snow=vegetation.cells[from].snow
                exposure[i,1]+=1
                exposure[i,2]+=snow>0
                exposure[i,3]+=Deer.snow_cover(snow)==1
                living[i]=herd.alive[i]
            end
            to=animals.current_cell[i]
            from==to && continue
            previous[i]=to
            origin=herd.world.grass[from]*Deer.grass_shares(vegetation.cells[from])[1]
            destination=herd.world.grass[to]*Deer.grass_shares(vegetation.cells[to])[1]
            changes[i,destination>origin ? 1 : destination<origin ? 2 : 3]+=1
        end
    end
    row=breeding_day!(run;seasonal=true,metabolism=model,early_stag=true,after_tick=track!)
    @assert row.day==vegetation.day
    @assert iszero(maximum(herd.world.updated)) # no lazy grass regeneration
    acorns=Deer.acorn_balance(ground.acorns)
    locations=map(eachindex(herd.alive)) do i
        k=animals.current_cell[i]
        point=Deer.position(animals,i)
        born=i>length(previous)
        diet=born ? day_intake(forage,i) : day_intake(forage,i).-before[i]
        crossings=born ? (0,0,0) : Tuple(changes[i,:])
        walked=born ? 0. : animals.distance[i]-previous_distance[i]
        record=(;point,zone=vegetation.map.zone[k],height=vegetation.map.elevation[k]*Deer.ISLAND_TERRAIN.peak_m,
            diet,crossings,walked,expectation=map(Deer.grass_expectation,Deer.island_portions(forage,i)))
        forage isa Deer.BrowseForage || return record
        ticks,snow_ticks,covered_ticks=born ? (0,0,0) : Tuple(exposure[i,:])
        (;record...,ticks,snow_ticks,covered_ticks)
    end
    biomass=(initial=herd.world.initial,grown=ground.grown,decayed=ground.decayed,
        eaten=herd.world.eaten,remaining=ground.remaining,exposed=ground.exposed)
    (;row...,locations,acorns,biomass)
end

function snapshot_climate(out,run,model)
    tmp=joinpath(out,"state.tmp")
    serialize(tmp,(;run,model,version=VERSION))
    Base.rename(tmp,joinpath(out,"day-$(run.elapsed).jls"))
end

function climate_herd(out;days=Deer.ISLAND_YEAR.days,resume=nothing,plant=false)
    days>0 || error("positive target day required")
    ispath(out) && error("use a fresh output directory")
    mkpath(out)
    started=time_ns()
    founders=bank_founders()
    plant && println("Finite sasa, twigs, bark | plant digestion | supply ",Deer.DEER_BROWSE,
        " | plant traits ",Deer.PlantTraits.FORAGE," | north founders ",
        findall(f->f.reach==:north,founders))
    println("Seasonal weather, 3 grass stages + acorns | island ",RUT_YEARS.terrain,
        " | weather ",Deer.ISLAND_WATER.seed," | movement ",RUT_YEARS.seed,
        " | breeding ",BREEDING_TRIAL," | warmup ",Deer.ISLAND_YEAR.days÷2,
        " | target day ",days," | resume ",resume,
        " | seasonal rut, early male appetite, growth, collective walk, place memory",
        " | no guide, seeded memories, humans, predators, milk or ageing deaths",
        " | half-year snapshots | initial releases ",JSON3.write(founders))
    flush(stdout)
    run,model=if isnothing(resume)
        fresh=breeding_state(:banks;growth=true)
        (fresh,plant ? Deer.browse_metabolism(fresh) : Deer.island_metabolism(fresh))
    else
        saved=deserialize(resume)
        saved.version==VERSION || error("restore with original Julia")
        saved_forage=saved.model.forage
        (saved_forage isa Deer.BrowseForage)==plant || error("forage mode mismatch")
        if plant
            saved_forage.digestion==Deer.plant_diet(Deer.PlantTraits.FORAGE) &&
                saved_forage.supply==Deer.DEER_BROWSE || error("plant settings mismatch")
        end
        Deer.ground_forage(saved_forage).world===saved.run.trial.island_run.herd.world || error("world mismatch")
        Deer.deer_body_balance(saved.run,saved.model)
        (saved.run,saved.model)
    end
    from_day=run.elapsed
    from_day<days || error("target already reached")
    daily_seconds=0.
    open(joinpath(out,"days.jsonl"),"w") do io
        for day in from_day+1:days
            isfile(joinpath(out,"STOP")) && break
            timing=@timed climate_herd_day!(run,model)
            row=timing.value
            daily_seconds+=timing.time
            println(io,JSON3.write((;row...,seconds=timing.time)))
            flush(io)
            if day==from_day+1 || day%RUT_YEARS.report_days==0 || !isempty(row.deaths)
                println("day ",day," alive ",row.alive," deaths ",row.deaths," pregnant ",row.pregnant,
                    " runtime ",round((time_ns()-started)/1e9;digits=1))
                flush(stdout)
            end
            breeding_checkpoint_due(day) && snapshot_climate(out,run,model)
        end
    end
    breeding_checkpoint_due(run.elapsed) || snapshot_climate(out,run,model)
    summary=(;from_day,target=days,day=run.elapsed,alive=count(run.trial.island_run.herd.alive),
        daily_seconds,runtime=(time_ns()-started)/1e9,events=run.events)
    if plant
        north_alive=findall(i->founders[i].reach==:north && run.trial.island_run.herd.alive[i],eachindex(founders))
        summary=(;summary...,plant,north_alive)
    end
    write(joinpath(out,run.elapsed==days ? "completed.json" : "stopped.json"),JSON3.write(summary))
    println("Finished day ",run.elapsed," in ",summary.runtime," seconds")
end

if abspath(PROGRAM_FILE)==@__FILE__
    plant_mode=!isempty(ARGS) && first(ARGS)=="--plant"
    positional=plant_mode ? ARGS[2:end] : ARGS
    1<=length(positional)<=3 || error("island_forage.jl [--plant] NEW_OUTPUT [target_day [snapshot]]")
    climate_herd(positional[1];plant=plant_mode,
        days=length(positional)>1 ? parse(Int,positional[2]) : Deer.ISLAND_YEAR.days,
        resume=length(positional)>2 ? positional[3] : nothing)
end
