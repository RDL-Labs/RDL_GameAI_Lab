# Keep the other reaches and their RNG slots in both arms. Only IDs from the
# north release contribute to the report. Optionally audit the previous run.
include("island_forage.jl")
const OPENING_FIELDS="arm,day,id,bank,alive,seconds,full_cover,walked,young,mature,dry,acorns,sasa,twigs,bark,absorbed,spent,sugar,fat,tissue,gut"

function opening_diet(forage,i)
    ground=day_intake(Deer.ground_forage(forage),i)
    extra=forage isa Deer.BrowseForage ? map(p->p.consumed,forage.intake[i]) : (0.,0.,0.)
    (ground...,extra...)
end

function opening_arm!(io,run,model,arm,reference;after_day=nothing)
    founders=bank_founders()
    ids=findall(f->f.reach==:north,founders)
    herd=run.trial.island_run.herd
    animals=herd.animals
    ground=Deer.ground_forage(model.forage)
    for day in 1:3
        before=[opening_diet(model.forage,i) for i in eachindex(founders)]
        previous=map(model.bodies) do body
            (;body.ingested,body.spent)
        end
        walked=copy(animals.distance)
        Deer.prepare_forage_day!(model.forage,day)
        # Start-of-second foot cell, including the last second lived.
        full=zeros(Int,length(founders))
        ticks=zeros(Int,length(founders))
        function sample!(herd)
            for i in ids
                herd.alive[i] || continue
                ticks[i]+=1
                cell=ground.vegetation.cells[animals.current_cell[i]]
                full[i]+=Deer.snow_cover(cell.snow)==1
            end
        end
        sample!(herd)
        row=breeding_day!(run;seasonal=true,metabolism=model,early_stag=true,
            after_tick=h->mod(h.tick,DAY)==0 || sample!(h))
        @assert row.day==day==ground.vegetation.day && all(iszero,herd.world.updated)
        Deer.acorn_balance(ground.acorns)
        after_day===nothing || after_day(day,model,ids)
        diet=[opening_diet(model.forage,i).-before[i] for i in eachindex(founders)]
        if reference!==nothing
            expected=reference[day]
            @assert expected.day==day
            for i in eachindex(founders)
                @assert expected.bodies[i].alive==herd.alive[i]
                @assert Tuple(expected.locations[i].point)==Deer.position(animals,i)
                @assert Tuple(expected.locations[i].diet)==diet[i][1:4]
                @assert expected.bodies[i].spent==model.bodies[i].spent
            end
        end
        absorbed=spent=distance=0.
        for i in ids
            body=model.bodies[i]
            gained=body.ingested-previous[i].ingested
            used=body.spent-previous[i].spent
            travel=animals.distance[i]-walked[i]
            absorbed+=gained
            spent+=used
            distance+=travel
            println(io,join((arm,day,i,founders[i].side,herd.alive[i],ticks[i],full[i],
                travel,diet[i]...,gained,used,body.sugar,body.fat,body.tissue,animals.gut[i]),","))
        end
        total=ntuple(j->sum(i->diet[i][j],ids),7)
        println(arm," day ",day," north alive ",count(i->herd.alive[i],ids),
            " deaths ",intersect(row.deaths,ids)," covered ",sum(full),"/",sum(ticks),
            " diet ",round.(total;digits=3)," absorbed/spent ",round.((absorbed,spent);digits=2),
            " walked ",round(distance;digits=2))
        flush(stdout)
    end
    vegetation=ground.vegetation
    (copy(herd.rng),copy(vegetation.rng),copy(vegetation.clouds.spell_rng),copy(vegetation.clouds.storms.motion_rng))
end

function opening_comparison(path,archive=nothing)
    reference=isnothing(archive) ? nothing : open(archive) do io
        [JSON3.read(readline(io)) for _ in 1:3]
    end
    println("4096 island | 180 weather days before release | days 1–3 | 24 founders, north 17–24",
        " | seasonal rut, early stag appetite, growth, collective walk, empty place memory, no guide",
        " | terrain ",RUT_YEARS.terrain," weather ",Deer.ISLAND_WATER.seed,
        " movement ",RUT_YEARS.seed," breeding ",BREEDING_TRIAL.seed," calendar ",BREEDING_TRIAL.calendar_seed,
        " | control, all browse, sasa only, wood only ",Deer.DEER_BROWSE," | archive ",archive)
    flush(stdout)
    open(path,"w") do io
        println(io,OPENING_FIELDS)
        function arm!(arm,build,expected)
            run=breeding_state(:banks;growth=true)
            opening_arm!(io,run,build(run),arm,expected)
        end
        control=arm!(:control,Deer.island_metabolism,reference)
        cfg=Deer.DEER_BROWSE
        for (arm,supply) in ((:browse,cfg),(:sasa,merge(cfg,(twigs_per_tree=0.,bark_per_tree=0.))),
                             (:wood,merge(cfg,(sasa_capacity=0.,))))
            GC.gc()
            treatment=arm!(arm,run->Deer.browse_metabolism(run;supply,plant_traits=nothing),nothing)
            @assert control==treatment
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    1<=length(ARGS)<=2 || error("winter_browse.jl OUTPUT.csv [original_days.jsonl]")
    opening_comparison(ARGS...)
end
