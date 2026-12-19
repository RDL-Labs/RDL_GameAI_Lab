# Compare physical digestion with the archived, per-food factors. All arms
# start with the same 24 founders so the north keeps its original draw slots.
include("winter_browse.jl")

function digestion_snapshot(io,arm,day,model,ids)
    forage=model.forage
    profiles=(Deer.island_profiles(forage)...,Deer.acorn_profile(forage))
    labels=(:young,:mature,:dry,:sasa,:twigs,:bark,:acorns)
    portions=[(Deer.island_portions(forage,i)...,forage.ground.acorns.intake[i]) for i in ids]
    absorbed=0.
    for j in eachindex(labels)
        profile=profiles[j]
        consumed=sum(row->row[j].consumed,portions)
        gut=sum(row->row[j].gut,portions)
        downstream=sum(row->row[j].rumen.downstream,portions)
        digested=sum(row->row[j].digested,portions)
        @assert consumed≈gut+downstream+digested
        credit=digested*profile.yield*Deer.BODY.yield*Deer.DEER_NUTRITION.yield_multiplier
        absorbed+=credit
        println(io,join((arm,day,labels[j],profile.yield,profile.fermentation,
            consumed,gut,downstream,digested,credit),","))
    end
    @assert absorbed≈sum(i->model.bodies[i].ingested,ids)
end

function plant_arm!(records,ledger,arm,supply,traits)
    run=breeding_state(:banks;growth=true)
    model=Deer.browse_metabolism(run;supply,plant_traits=traits)
    after_day=(day,model,ids)->digestion_snapshot(ledger,arm,day,model,ids)
    opening_arm!(records,run,model,arm,nothing;after_day)
end

function compare_plant_digestion(out)
    cfg=Deer.DEER_BROWSE
    traits=Deer.PlantTraits.FORAGE
    println("4096 | days 1–3 after 180 weather days | 24 founders, north 17–24 | seasonal rut, ",
        "early stag appetite, growth, collective walk, no guide | terrain ",RUT_YEARS.terrain,
        " weather ",Deer.ISLAND_WATER.seed," movement ",RUT_YEARS.seed," breeding ",
        BREEDING_TRIAL.seed," calendar ",BREEDING_TRIAL.calendar_seed,
        " | previous browse then traits: all, sasa only, wood only | ",cfg," | ",traits)
    flush(stdout)
    previous=readlines(joinpath(@__DIR__,"seasons","forage","winter-browse.csv"))
    records=IOBuffer()
    ledger=IOBuffer()
    println(ledger,"arm,day,source,relative_yield,relative_fermentation,consumed,gut,downstream,digested,absorbed")
    reference=plant_arm!(records,ledger,:browse,cfg,nothing)
    baseline=String(take!(records))
    @assert split(chomp(baseline),'\n')==filter(line->startswith(line,"browse,"),previous)
    println(records,OPENING_FIELDS)
    print(records,baseline)
    for (arm,supply) in ((:plant,cfg),(:plant_sasa,merge(cfg,(twigs_per_tree=0.,bark_per_tree=0.))),
                         (:plant_wood,merge(cfg,(sasa_capacity=0.,))))
        GC.gc()
        @assert plant_arm!(records,ledger,arm,supply,traits)==reference
    end
    mkpath(out)
    write(joinpath(out,"plant-opening.csv"),take!(records))
    write(joinpath(out,"plant-digestion.csv"),take!(ledger))
    println("Completed. Baseline rows, energy, mass and final movement/weather RNG matched.")
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==1 || error("plant_digestion.jl OUTPUT_DIRECTORY")
    compare_plant_digestion(ARGS[1])
end
