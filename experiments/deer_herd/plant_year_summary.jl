# Offline analysis. Follow the founding deer by ID even after they leave the
# north. A calf never takes the place of a founder in a survival count.
include("winter_browse.jl")

function plant_opening_check(days,founders,ids)
    reference=readlines(joinpath(@__DIR__,"seasons","forage","plant-opening.csv"))
    @assert first(reference)==OPENING_FIELDS
    expected=filter(line->startswith(line,"plant,"),reference)
    observed=String[]
    for day in 1:3, i in ids
        row=days[day]
        p,b=row.locations[i],row.bodies[i]
        delta(key)=b[key]-(day==1 ? 0. : days[day-1].bodies[i][key])
        push!(observed,join(("plant",day,i,founders[i].side,b.alive,p.ticks,p.covered_ticks,
            Float64(p.walked),Float64.(p.diet)...,delta(:absorbed),delta(:spent),
            Float64(b.sugar),Float64(b.fat),Float64(b.tissue),Float64(b.rumen)),","))
    end
    @assert observed==expected
    println("Reproduced ",length(observed)," north founder-days, all opening columns")
end

function plant_year_summary(out,report)
    completed=JSON3.read(read(joinpath(out,"completed.json"),String))
    days=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    year=Deer.ISLAND_YEAR.days
    winter=year-year÷4+1
    @assert completed.plant && completed.from_day==0
    @assert completed.day==completed.target==year==length(days)
    founders=bank_founders()
    ids=findall(f->f.reach==:north,founders)
    plant_opening_check(days,founders,ids)
    for (d,row) in pairs(days)
        @assert row.day==d && row.alive==count(b->b.alive,row.bodies)
        @assert length(row.bodies)==length(row.locations)>=length(founders)
        for i in eachindex(founders)
            p,b=row.locations[i],row.bodies[i]
            living=d==1 || days[d-1].bodies[i].alive
            @assert b.alive==(living && !(i in row.deaths))
            @assert b.alive || b.tissue==Deer.DEER_MACRO.tissue_minimum
            @assert 0<=p.covered_ticks<=p.snow_ticks<=p.ticks<=DAY
            @assert living==(p.ticks>0)
            @assert !b.alive || p.ticks==DAY
            @assert length(p.diet)==7 && all(>=(0),p.diet)
        end
    end
    @assert sum(row->sum(p->sum(p.diet[1:3]),row.locations),days)≈days[end].biomass.eaten
    @assert sum(row->sum(p->p.diet[4],row.locations),days)≈days[end].acorns.eaten
    survivors(row)=filter(i->row.bodies[i].alive,ids)
    @assert completed.alive==days[end].alive && survivors(days[end])==completed.north_alive
    println("North founders before winter ",survivors(days[winter-1])," at year end ",completed.north_alive)
    mkpath(report)
    open(joinpath(report,"plant-year-losses.csv"),"w") do io
        println(io,"id,day,alive,ticks,snow_ticks,walked,grass,acorns,sasa,twigs,bark,absorbed,spent,sugar,fat,tissue")
        # Include surviving peers for the same dates. Merge overlapping
        # windows of seven complete days plus the day of death.
        last_loss=0
        for row in days
            isdisjoint(row.deaths,ids) && continue
            for d in max(1+last_loss,row.day-7):row.day, i in ids
                p,b=days[d].locations[i],days[d].bodies[i]
                iszero(p.ticks) && continue
                diff_body(key)=b[key]-(d==1 ? 0. : days[d-1].bodies[i][key])
                println(io,join((i,d,b.alive,p.ticks,p.snow_ticks,p.walked,sum(p.diet[1:3]),
                    p.diet[4:7]...,diff_body(:absorbed),diff_body(:spent),b.sugar,b.fat,b.tissue),","))
            end
            last_loss=row.day
        end
    end
    open(joinpath(report,"plant-year-north.csv"),"w") do io
        println(io,"day,alive_all,alive_north,ticks,snow_ticks,covered_ticks,mean_fat,mean_sugar,mean_tissue,absorbed,spent,walked,young,mature,dry,acorns,sasa,twigs,bark")
        for (d,row) in pairs(days)
            live=survivors(row)
            mean_body(key)=isempty(live) ? "" : sum(i->row.bodies[i][key],live)/length(live)
            # Include consumption through the last living second, even on a death day.
            delta(key)=sum(i->row.bodies[i][key]-(d==1 ? 0. : days[d-1].bodies[i][key]),ids)
            total(key)=sum(i->row.locations[i][key],ids)
            diet=ntuple(j->sum(i->row.locations[i].diet[j],ids),7)
            println(io,join((d,row.alive,length(live),total(:ticks),total(:snow_ticks),
                total(:covered_ticks),mean_body(:fat),mean_body(:sugar),mean_body(:tissue),
                delta(:absorbed),delta(:spent),total(:walked),diet...),","))
        end
    end
    open(joinpath(report,"plant-year-individuals.csv"),"w") do io
        println(io,"id,reach,bank,sex,death_day,alive_before_winter,alive_end,fat_before_winter,final_fat,final_sugar,final_tissue,winter_ticks,winter_snow_ticks,winter_covered_ticks,last_x,last_z")
        for (i,f) in pairs(founders)
            death=findfirst(row->i in row.deaths,days)
            start=days[winter-1].bodies[i]
            final=days[end].bodies[i]
            ticks(key)=sum(d->days[d].locations[i][key],winter:year)
            println(io,join((i,f.reach,f.side,f.female ? "F" : "M",something(death,""),
                start.alive,final.alive,start.alive ? start.fat : "",final.fat,final.sugar,
                final.tissue,ticks(:ticks),ticks(:snow_ticks),ticks(:covered_ticks),
                days[something(death,year)].locations[i].point...),","))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("plant_year_summary.jl RUN_DIRECTORY REPORT_DIRECTORY")
    plant_year_summary(ARGS...)
end
