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

function climate_herd_day!(run,model,acorn_decay=nothing;place_checks=nothing,after_tick=nothing)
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
        after_tick===nothing || after_tick(herd)
    end
    # Prepare once before the first bite. The ordinary first-tick call is
    # idempotent for this day and must not apply the calendar loss as well.
    acorn_decay===nothing || Deer.prepare_forage_day!(ground,run.elapsed+1;acorn_decay)
    row=breeding_day!(run;seasonal=true,metabolism=model,early_stag=true,after_tick=track!,place_checks)
    acorn_decay===nothing || Deer.reconcile_acorn_falls!(ground.acorns,acorn_decay)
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
    detail=(;row...,locations,acorns,biomass)
    acorn_decay===nothing && return detail
    falls=[(;day=f.day,remaining=sum(f.quantity)) for f in acorn_decay.falls]
    @assert sum(f->f.remaining,falls;init=0.)≈acorns.remaining
    (;detail...,falls)
end

# Life IDs are append-only. A calf born at day end gets its own empty
# check before the snapshot and before taking its first step tomorrow.
function register_herd_sites!(place_checks,life)
    for i in eachindex(life)
        get!(Deer.FeedingCheck,place_checks,i)
    end
    place_checks
end

function herd_site_observations(run,model,place_checks)
    herd=run.trial.island_run.herd
    migration=run.trial.migration
    cells=Deer.ground_forage(model.forage).vegetation.cells
    map(eachindex(run.life)) do i
        herd.alive[i] || return nothing
        check=place_checks[i]
        gap=isnothing(check.place) ? nothing : Deer.distance(check.place.centre,migration.displacement[i])
        (;H=check.H,gap,snow_water_mm=cells[herd.animals.current_cell[i]].snow)
    end
end

function snapshot_climate(out,run,model,acorn_decay=nothing;place_checks=nothing,whole_herd=false,layout=:banks)
    tmp=joinpath(out,"state.tmp")
    state=(;run,model,version=VERSION,layout)
    if place_checks!==nothing
        state=(;state...,place_checks,search_config=Deer.DEER_PLACE_SEARCH,whole_herd)
    end
    serialize(tmp,acorn_decay===nothing ? state : (;state...,acorn_decay,decay_config=Deer.ACORN_DECAY))
    Base.rename(tmp,joinpath(out,"day-$(run.elapsed).jls"))
end

# The old checkpoint contains no individual fall dates. Only the weather
# history is recoverable. Keep every actual cell total (including past losses);
# estimate its split from the three surviving shares without re-running deer.
function import_acorn_decay(ground,resume)
    target=ground.vegetation
    target.day==Deer.ISLAND_YEAR.days || error("import requires the first year-end checkpoint")
    prior=deserialize(joinpath(dirname(resume),"day-$BREEDING_CHECKPOINT_DAYS.jls"))
    prior.version==VERSION && prior.run.elapsed==BREEDING_CHECKPOINT_DAYS ||
        error("expected a matching pre-fall checkpoint")
    replay=Deer.ground_forage(prior.model.forage)
    decay=Deer.AcornDecay(replay.acorns)
    keys(replay.acorns.patches)==keys(ground.acorns.patches) || error("acorn cells differ")
    for day in prior.run.elapsed+1:target.day
        Deer.prepare_forage_day!(replay,day;acorn_decay=decay)
    end
    weather=replay.vegetation
    @assert weather.rng==target.rng && weather.clouds.spell_rng==target.clouds.spell_rng
    @assert weather.clouds.storms.motion_rng==target.clouds.storms.motion_rng
    @assert all(k->weather.cells[k].snow==target.cells[k].snow &&
                   weather.cells[k].soil==target.cells[k].soil,target.land)
    Deer.reconcile_acorn_falls!(ground.acorns,decay;import_stock=true)
    @assert sum(f->sum(f.quantity),decay.falls)≈Deer.acorn_balance(ground.acorns).remaining
    println("Replayed pre-fall weather, retained day ",target.day," cell stocks. Estimated shares ",
        [(f.day,sum(f.quantity)) for f in decay.falls])
    flush(stdout)
    decay
end

function climate_herd(out;days=Deer.ISLAND_YEAR.days,resume=nothing,plant=false,decay=false,
                      whole_herd=false,layout=nothing)
    decay && !plant && error("acorn ageing requires plant digestion")
    days>0 || error("positive target day required")
    ispath(out) && error("use a fresh output directory")
    mkpath(out)
    started=time_ns()
    saved=isnothing(resume) ? nothing : deserialize(resume)
    if !isnothing(saved)
        saved_layout=hasproperty(saved,:layout) ? saved.layout : :banks
        isnothing(layout) || layout==saved_layout || error("release layout mismatch")
        layout=saved_layout
    end
    layout=something(layout,:banks)
    layout in (:banks,:zones) || error("unknown release layout")
    founders=layout==:zones ? zone_founders() : bank_founders()
    println("Acorns ",decay ? ("daily weather ageing",Deer.ACORN_DECAY) : "calendar loss")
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
    place_checks=nothing
    run,model,acorn_decay=if isnothing(resume)
        fresh=breeding_state(layout;growth=true)
        fresh_model=plant ? Deer.browse_metabolism(fresh) : Deer.island_metabolism(fresh)
        (fresh,fresh_model,decay ? Deer.AcornDecay(Deer.ground_forage(fresh_model.forage).acorns) : nothing)
    else
        saved.version==VERSION || error("restore with original Julia")
        if hasproperty(saved,:place_checks)
            saved.search_config==Deer.DEER_PLACE_SEARCH || error("feeding search settings mismatch")
            place_checks=saved.place_checks
            println("Continuing feeding site H for IDs ",sort!(collect(keys(place_checks))))
        end
        # Older snapshots can intentionally target a subset (e.g. IDs 21–23).
        saved_whole_herd=hasproperty(saved,:whole_herd) && saved.whole_herd
        whole_herd && !saved_whole_herd && error("whole-herd search needs a new or matching run")
        whole_herd=saved_whole_herd
        saved_forage=saved.model.forage
        (saved_forage isa Deer.BrowseForage)==plant || error("forage mode mismatch")
        if plant
            saved_forage.digestion==Deer.plant_diet(Deer.PlantTraits.FORAGE) &&
                saved_forage.supply==Deer.DEER_BROWSE || error("plant settings mismatch")
        end
        ground=Deer.ground_forage(saved_forage)
        ground.world===saved.run.trial.island_run.herd.world || error("world mismatch")
        Deer.deer_body_balance(saved.run,saved.model)
        history=if hasproperty(saved,:acorn_decay)
            decay && saved.decay_config==Deer.ACORN_DECAY || error("acorn ageing mode/config mismatch")
            saved.acorn_decay
        elseif decay
            import_acorn_decay(ground,resume)
        end
        (saved.run,saved.model,history)
    end
    if whole_herd
        isnothing(resume) && (place_checks=register_herd_sites!(Dict{Int,Deer.FeedingCheck}(),run.life))
        issetequal(keys(place_checks),eachindex(run.life)) || error("incomplete feeding checks")
        println("Feeding site H for all releases and newborns ",Deer.DEER_PLACE_SEARCH)
        flush(stdout)
    end
    from_day=run.elapsed
    from_day<days || error("target already reached")
    daily_seconds=0.
    open(joinpath(out,"days.jsonl"),"w") do io
        for day in from_day+1:days
            isfile(joinpath(out,"STOP")) && break
            timing=@timed climate_herd_day!(run,model,acorn_decay;place_checks)
            row=timing.value
            if whole_herd
                register_herd_sites!(place_checks,run.life)
                row=(;row...,sites=herd_site_observations(run,model,place_checks))
            end
            daily_seconds+=timing.time
            println(io,JSON3.write((;row...,seconds=timing.time)))
            flush(io)
            if day==from_day+1 || day%RUT_YEARS.report_days==0 || !isempty(row.deaths)
                println("day ",day," alive ",row.alive," deaths ",row.deaths," pregnant ",row.pregnant,
                    " runtime ",round((time_ns()-started)/1e9;digits=1))
                flush(stdout)
            end
            breeding_checkpoint_due(day) && snapshot_climate(out,run,model,acorn_decay;place_checks,whole_herd,layout)
        end
    end
    breeding_checkpoint_due(run.elapsed) || snapshot_climate(out,run,model,acorn_decay;place_checks,whole_herd,layout)
    summary=(;from_day,target=days,day=run.elapsed,alive=count(run.trial.island_run.herd.alive),
        daily_seconds,runtime=(time_ns()-started)/1e9,events=run.events)
    if plant
        north_alive=findall(i->founders[i].reach==:north && run.trial.island_run.herd.alive[i],eachindex(founders))
        summary=(;summary...,plant,north_alive)
    end
    decay && (summary=(;summary...,decay_config=Deer.ACORN_DECAY))
    whole_herd && (summary=(;summary...,whole_herd,layout,founders,search_config=Deer.DEER_PLACE_SEARCH))
    write(joinpath(out,run.elapsed==days ? "completed.json" : "stopped.json"),JSON3.write(summary))
    println("Finished day ",run.elapsed," in ",summary.runtime," seconds")
end

if abspath(PROGRAM_FILE)==@__FILE__
    zones_mode=!isempty(ARGS) && first(ARGS)=="--zones"
    search_mode=zones_mode || (!isempty(ARGS) && first(ARGS)=="--plant-decay-search")
    decay_mode=search_mode || (!isempty(ARGS) && first(ARGS)=="--plant-decay")
    plant_mode=decay_mode || (!isempty(ARGS) && first(ARGS)=="--plant")
    positional=plant_mode ? ARGS[2:end] : ARGS
    1<=length(positional)<=3 || error("island_forage.jl [--plant|--plant-decay|--plant-decay-search|--zones] NEW_OUTPUT [target_day [snapshot]]")
    climate_herd(positional[1];plant=plant_mode,decay=decay_mode,whole_herd=search_mode,
        layout=zones_mode ? :zones : nothing,
        days=length(positional)>1 ? parse(Int,positional[2]) : Deer.ISLAND_YEAR.days,
        resume=length(positional)>2 ? positional[3] : nothing)
end
