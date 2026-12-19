# Compare the original release cohorts. A death cannot be cancelled by a
# birth or by another deer moving into a cohort's original region.
include("plant_year_summary.jl")

function regional_snapshot(out,day)
    saved=deserialize(joinpath(out,"day-$day.jls"))
    @assert saved.version==VERSION && saved.run.elapsed==day && saved.whole_herd
    @assert saved.search_config==Deer.DEER_PLACE_SEARCH && saved.decay_config==Deer.ACORN_DECAY
    @assert issetequal(keys(saved.place_checks),eachindex(saved.run.life))
    @assert saved.run.trial.island_run.herd.world===saved.model.forage.ground.world
    Deer.deer_body_balance(saved.run,saved.model)
    Deer.acorn_balance(saved.model.forage.ground.acorns)
    saved
end

# The day-360 file is read-only. Keep seasonal recall, the very same stores,
# cloud history and random streams, changing only the optional H feedback.
function comparison_spring(out,report,through)
    year=Deer.ISLAND_YEAR.days
    saved=regional_snapshot(out,year)
    @assert all(p->isnothing(p.place) && iszero(p.H),values(saved.place_checks))
    println("Checkpoint day ",year," | re-run through ",through,
        " | same climate, decay, digestion, breeding and seasonal memory | feeding H off")
    flush(stdout)
    open(joinpath(report,"without-H.jsonl"),"w") do io
        for day in year+1:through
            row=climate_herd_day!(saved.run,saved.model,saved.acorn_decay)
            @assert row.day==day
            println(io,JSON3.write(row))
            flush(io)
            isempty(row.deaths) || println("Without H day ",day," deaths ",row.deaths)
        end
    end
end

# Actual daily occupancy, including calves. Never count the last recorded
# position of a dead animal. Zone membership is allowed to change each day.
function daily_occupancy(days,report)
    open(joinpath(report,"regional-occupancy.csv"),"w") do io
        println(io,join(("day","living",Deer.ISLAND_ZONES...,"pregnant","deaths"),","))
        for row in days
            zones=zeros(Int,length(Deer.ISLAND_ZONES))
            for (i,body) in pairs(row.bodies)
                body.alive && (zones[row.locations[i].zone]+=1)
            end
            @assert sum(zones)==row.alive
            println(io,join((row.day,row.alive,zones...,row.pregnant,length(row.deaths)),","))
        end
    end
end

function northern_opening(days,founders)
    # Compare equal exposure before the first loss on day five.
    ids=findall(f->f.reach==:north,founders)
    opening=days[1:4]
    live_days=length(opening)*length(ids)
    mean_location(f)=sum(f(row.locations[i]) for row in opening for i in ids)/live_days
    @assert mean_location(p->p.ticks)==DAY
    # Body intake and expenditure start at zero and are cumulative.
    mean_body(key)=sum(opening[end].bodies[i][key] for i in ids)/live_days
    println("North days 1-4 per deer-day | walk ",mean_location(p->p.walked),
        " | sasa ",mean_location(p->p.diet[5])," | absorbed ",mean_body(:absorbed),
        " | spent ",mean_body(:spent))
end

function regional_report(out,report)
    done=JSON3.read(read(joinpath(out,"completed.json"),String))
    year=Deer.ISLAND_YEAR.days
    @assert done.from_day==0 && done.target==done.day>year && done.whole_herd
    days=JSON3.read.(readlines(joinpath(out,"days.jsonl")))
    @assert length(days)==done.target && days[end].alive==done.alive
    by_zone=hasproperty(done,:layout) && done.layout=="zones"
    founders=by_zone ? zone_founders() : bank_founders()
    cohorts=unique([(f.reach,f.side) for f in founders])
    @assert length(founders)==length(done.founders)
    for (i,f) in pairs(founders)
        recorded=done.founders[i]
        @assert f.reach==Symbol(recorded.reach) && f.side==Symbol(recorded.side)
        @assert f.female==recorded.female && f.point==Tuple(recorded.point)
    end
    by_zone || plant_opening_check(days,founders,findall(f->f.reach==:north,founders))
    for (day,row) in pairs(days)
        @assert row.day==day && row.alive==count(b->b.alive,row.bodies)
        @assert length(row.bodies)==length(row.locations)==length(row.sites)>=length(founders)
        for (i,body) in pairs(row.bodies)
            site=row.sites[i]
            @assert body.alive==!isnothing(site)
            @assert body.alive || body.tissue==Deer.DEER_MACRO.tissue_minimum
            if body.alive && day<=year
                @assert isnothing(site.gap) && iszero(site.H)
            end
        end
    end
    @assert sum(row->sum(p->sum(p.diet[1:3]),row.locations),days)≈days[end].biomass.eaten
    @assert sum(row->sum(p->p.diet[4],row.locations),days)≈days[end].acorns.eaten
    @assert done.alive+sum(row->length(row.deaths),days)==length(days[end].bodies)
    @assert length(days[end].bodies)==length(founders)+count(e->e.kind=="birth",done.events)
    final=regional_snapshot(out,done.target)
    @assert final.run.trial.island_run.herd.alive==[b.alive for b in days[end].bodies]
    mig=final.run.trial.migration
    for (i,site) in pairs(days[end].sites)
        isnothing(site) && continue
        check=final.place_checks[i]
        @assert check.H==site.H
        @assert iszero(check.season) ? isnothing(check.place) : check.place===mig.memory[i].previous[check.season]
    end
    off=JSON3.read.(readlines(joinpath(report,"without-H.jsonl")))
    @assert length(off)==length(days)-year && all(i->off[i].day==i+year,eachindex(off))
    daily_occupancy(days,report)
    northern_opening(days,founders)
    walked(rows)=sum(row->sum(p->p.walked,row.locations),rows)
    println("Spring total LW, with H ",walked(days[year+1:end])," without H ",walked(off))
    winter=year-year÷4+1
    open(joinpath(report,"regional-deer.csv"),"w") do io
        println(io,"id,reach,bank,sex,start_x,start_z,death_day,alive_before_winter,alive_year_end,alive_end,alive_end_without_H,first_recall_end,first_positive_H_end,max_H_end,winter_snow_ticks,winter_ticks,last_x,last_z,final_fat,final_tissue,last_zone,death_day_without_H")
        for (i,f) in pairs(founders)
            death=findfirst(row->i in row.deaths,days)
            recall=findfirst(row->row.bodies[i].alive && !isnothing(row.sites[i].gap),days)
            positive=findfirst(row->row.bodies[i].alive && row.sites[i].H>0,days)
            peak=maximum((row.sites[i].H for row in days if row.bodies[i].alive);init=0.)
            last_location=days[something(death,length(days))].locations[i]
            off_loss=findfirst(row->i in row.deaths,off)
            ticks(key)=sum(d->days[d].locations[i][key],winter:year)
            body=days[end].bodies[i]
            println(io,join((i,f.reach,f.side,f.female ? "F" : "M",f.point...,something(death,""),
                days[winter-1].bodies[i].alive,days[year].bodies[i].alive,body.alive,
                off[end].bodies[i].alive,something(recall,""),something(positive,""),peak,
                ticks(:snow_ticks),ticks(:ticks),last_location.point...,
                body.alive ? body.fat : "",body.alive ? body.tissue : "",
                Deer.ISLAND_ZONES[last_location.zone],
                isnothing(off_loss) ? (days[year].bodies[i].alive ? "" : death) : off[off_loss].day),","))
        end
    end
    open(joinpath(report,"regional-days.csv"),"w") do io
        println(io,"day,reach,bank,surviving_founders,without_H,recall_end,positive_H_end,end_with_snow,mean_fat_end,mean_tissue_end")
        for (day,row) in pairs(days), (reach,side) in cohorts
            ids=findall(f->f.reach==reach && f.side==side,founders)
            live=filter(i->row.bodies[i].alive,ids)
            without=day>year ? count(i->off[day-year].bodies[i].alive,ids) : ""
            mean_body(key)=isempty(live) ? "" : sum(i->row.bodies[i][key],live)/length(live)
            println(io,join((day,reach,side,length(live),without,
                count(i->!isnothing(row.sites[i].gap),live),count(i->row.sites[i].H>0,live),
                count(i->row.sites[i].snow_water_mm>0,live),mean_body(:fat),mean_body(:tissue)),","))
        end
    end
    for reach in unique(f.reach for f in founders)
        ids=findall(f->f.reach==reach,founders)
        survivors(row)=filter(i->row.bodies[i].alive,ids)
        println(reach," | founders ",ids," | before winter ",survivors(days[winter-1]),
            " | year-end ",survivors(days[year])," | with H ",survivors(days[end]),
            " | without H ",survivors(off[end]))
    end
    println("Confirmed days ",length(days)," | final living ",done.alive," | elapsed ",done.runtime)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("regional_feeding_summary.jl RUN_DIRECTORY NEW_REPORT_DIRECTORY")
    out,report=ARGS
    ispath(report) && error("use a fresh report directory")
    mkpath(report)
    completed=JSON3.read(read(joinpath(out,"completed.json"),String))
    @assert completed.from_day==0 && completed.whole_herd && completed.day==completed.target>Deer.ISLAND_YEAR.days
    comparison_spring(out,report,completed.target)
    regional_report(out,report)
end
