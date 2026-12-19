# Follow actual movement and the remembered location, including times between
# day-end records. Compare each replayed day with the ordinary --zones run.
include("regional_feeding_summary.jl")

function alpine_spring(out,path)
    ispath(path) && error("choose a new report file")
    year=Deer.ISLAND_YEAR.days
    saved=regional_snapshot(out,year)
    @assert saved.layout==:zones
    (;run,model,place_checks,acorn_decay)=saved
    herd=run.trial.island_run.herd
    mig=run.trial.migration
    founders=zone_founders()
    ids=findall(i->herd.alive[i] && founders[i].reach==:alpine,eachindex(founders))
    @assert ids==[5,6,7]
    records=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    places=[mig.memory[i].previous[mig.season] for i in ids]
    ground=model.forage.ground
    open(path,"w") do io
        println(io,"day,id,ticks,min_gap_lw,inside_ticks,peak_H,walked,absorbed,spent,alive_end")
        for day in year+1:length(records)
            any(herd.alive[ids]) || break
            start_alive=copy(herd.alive[ids])
            current=copy(start_alive)
            gap(j)=Deer.distance(places[j].centre,mig.displacement[ids[j]])
            closest=fill(Inf,length(ids))
            ticks=zeros(Int,length(ids))
            inside=zeros(Int,length(ids))
            peak=zeros(length(ids))
            previous_gap=gap.(eachindex(ids))
            function observe!(herd)
                for (j,i) in pairs(ids)
                    current[j] || continue
                    ticks[j]+=1
                    closest[j]=min(closest[j],previous_gap[j])
                    previous_gap[j]<=Deer.DEER_PLACE.radius && (inside[j]+=1)
                    previous_gap[j]=gap(j)
                    peak[j]=max(peak[j],place_checks[i].H)
                    current[j]=herd.alive[i]
                end
            end
            Deer.prepare_forage_day!(ground,day;acorn_decay)
            row=breeding_day!(run;seasonal=true,metabolism=model,early_stag=true,
                              after_tick=observe!,place_checks)
            Deer.reconcile_acorn_falls!(ground.acorns,acorn_decay)
            @assert row.deaths==records[day].deaths
            for (j,i) in pairs(ids)
                start_alive[j] || continue
                loc=records[day].locations[i]
                body=row.bodies[i]
                @assert ticks[j]==loc.ticks && loc.point==collect(Deer.position(herd.animals,i))
                @assert all(key->body[key]==records[day].bodies[i][key],keys(body))
                delta(key)=body[key]-records[day-1].bodies[i][key]
                println(io,join((day,i,ticks[j],closest[j],inside[j],peak[j],loc.walked,
                    delta(:absorbed),delta(:spent),body.alive),","))
            end
        end
    end
    @assert !any(herd.alive[ids])
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("alpine_spring.jl ZONE_RUN NEW_CSV")
    alpine_spring(ARGS...)
end
