# Offline census for the founder-only runs. Refuse to mix in newborns.
include("island_forage.jl")

function recall_census(io,directory,days,previous_day)
    saved=deserialize(joinpath(directory,"day-$previous_day.jls"))
    migration=saved.run.trial.migration
    @assert saved.run.elapsed==previous_day && migration.guide===nothing && migration.use_memory
    year=Deer.ISLAND_YEAR.days
    quarter=year÷4
    for season in 1:4, (i,memory) in pairs(migration.memory)
        start=previous_day+(season-1)*quarter
        days[start].bodies[i].alive || continue
        place=memory.previous[season]
        place===nothing && continue
        origin=Tuple(days[previous_day].locations[i].point).-migration.displacement[i]
        destination=origin.+place.centre
        gap(d)=Deer.distance(Tuple(days[d].locations[i].point),destination)
        samples=[d for d in start+1:start+quarter if days[d].bodies[i].alive]
        visits=filter(d->gap(d)<=Deer.DEER_PLACE.radius,samples)
        println(io,join((previous_day÷year+1,season,i,destination...,gap(start),length(samples),
            length(visits),isempty(visits) ? "" : first(visits)-start),","))
    end
end

function summarize_climate(out,report,continuations...)
    days=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    runs=(out,continuations...)
    sources=Dict{Int,String}()
    for (j,directory) in pairs(runs)
        completion=JSON3.read(read(joinpath(directory,"completed.json"),String))
        @assert completion.from_day==(j==1 ? 0 : length(days))
        j==1 || append!(days,JSON3.read.(readlines(joinpath(directory,"days.jsonl"))))
        @assert completion.day==completion.target==length(days)
        for day in completion.from_day+1:completion.day
            sources[day]=directory
        end
    end
    founders=bank_founders()
    @assert iszero(length(days)%Deer.ISLAND_YEAR.days)
    @assert all(d->days[d].day==d && length(days[d].locations)==length(founders),eachindex(days))
    @assert all(row->all(i->!row.bodies[i].alive &&
        row.bodies[i].tissue==Deer.DEER_MACRO.tissue_minimum,row.deaths),days)
    @assert sum(row->sum(p->sum(p.diet[1:3]),row.locations),days)≈days[end].biomass.eaten
    @assert sum(row->sum(p->p.diet[4],row.locations),days)≈days[end].acorns.eaten
    mkpath(report)
    open(joinpath(report,"seasons.csv"),"w") do io
        println(io,"first_day,last_day,alive_east,alive_west,alive_north,alive_males,young,mature,dry,acorns,young_share_diet_grass,young_share_island_grass,more,less,equal,walked,seconds")
        for season in Iterators.partition(days,Deer.ISLAND_YEAR.days÷4)
            final=season[end]
            survivors=[i for i in eachindex(founders) if final.bodies[i].alive]
            alive=map(r->count(i->founders[i].reach==r.name,survivors),RIVER_REACHES)
            stages=ntuple(j->sum(row->sum(p->p.diet[j],row.locations),season),4)
            crossings=ntuple(j->sum(row->sum(p->p.crossings[j],row.locations),season),3)
            young_share=sum(row->row.biomass.exposed[1],season)/sum(row->sum(row.biomass.exposed),season)
            distance=sum(row->sum(p->p.walked,row.locations),season)
            eaten_grass=sum(stages[1:3])
            println(io,join((season[1].day,final.day,alive...,count(i->!founders[i].female,survivors),
                stages...,iszero(eaten_grass) ? "" : stages[1]/eaten_grass,young_share,crossings...,distance,sum(r->r.seconds,season)),","))
        end
    end
    open(joinpath(report,"recall.csv"),"w") do io
        println(io,"year,season,id,target_x,target_z,gap_before,live_days,days_within_radius,first_day_within_season")
        for previous_day in Deer.ISLAND_YEAR.days:Deer.ISLAND_YEAR.days:length(days)-1
            recall_census(io,sources[previous_day],days,previous_day)
        end
    end
    open(joinpath(report,"individuals.csv"),"w") do io
        println(io,"id,reach,side,female,death_day,walked,max_end_of_day_displacement,final_x,final_z,young,mature,dry,acorns")
        for (i,founder) in pairs(founders)
            death=findfirst(row->i in row.deaths,days)
            locations=map(row->row.locations[i],days)
            displacement=maximum(p->Deer.distance(Tuple(p.point),founder.point),locations)
            diet=ntuple(j->sum(p->p.diet[j],locations),4)
            println(io,join((i,founder.reach,founder.side,founder.female,something(death,""),
                sum(p->p.walked,locations),displacement,locations[end].point...,diet...),","))
        end
    end
    open(joinpath(report,"fuel.csv"),"w") do io
        println(io,"day,reach,sex,alive,mean_fat,mean_sugar,mean_tissue,mean_daily_ingested,mean_daily_spent")
        for row in days, reach in RIVER_REACHES, female in (true,false)
            ids=findall(i->row.bodies[i].alive && founders[i].reach==reach.name &&
                founders[i].female==female,eachindex(founders))
            isempty(ids) && continue
            mean_body(field)=sum(i->row.bodies[i][field],ids)/length(ids)
            change(field)=mean_body(field)-(row.day==1 ? 0. :
                sum(i->days[row.day-1].bodies[i][field],ids)/length(ids))
            println(io,join((row.day,reach.name,female ? "F" : "M",length(ids),
                mean_body(:fat),mean_body(:sugar),mean_body(:tissue),change(:absorbed),change(:spent)),","))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    summarize_climate(ARGS[1],ARGS[2],ARGS[3:end]...)
end
