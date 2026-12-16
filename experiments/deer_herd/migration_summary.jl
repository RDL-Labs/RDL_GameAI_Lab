using JSON3
# Weight distances and residence by live seconds. The reference disk changes
# halfway through the year. The actor does not get access to these diagnostics.
function half_results(rows)
    agents=collect(Iterators.flatten(r.agents for r in rows))
    seconds=sum(a.seconds for a in agents)
    arrivals=map(eachindex(first(rows).agents)) do i
        ndx=findfirst(r->r.agents[i].first_entry>0,rows)
        ndx===nothing ? nothing : mod1(rows[ndx].day,360)
    end
    (;arrivals,seconds,inside=sum(a.near for a in agents),
       intake=sum(a.intake for a in agents),
       distance_sum=sum(a.distance_sum for a in agents),
       together=sum(r.together for r in rows))
end

function year_results(rows)
    @assert length(rows)==360
    @assert mod1(rows[1].day,360)==1
    @assert all(i->rows[i].day==rows[1].day+i-1,eachindex(rows))
    summer=half_results(rows[1:180])
    winter=half_results(rows[181:360])
    seconds=summer.seconds+winter.seconds
    @assert all(r->(r.guide,r.arm,r.use_memory)==(rows[1].guide,rows[1].arm,rows[1].use_memory),rows)
    # First tick's reconstructed coordinates are diagnostic only. Both
    # branches can retain identical memories even with recall disabled.
    places=[[(;a.remembered,a.evidence) for a in rows[d].agents] for d in 1:90:360]
    (;year=cld(rows[1].day,360),arm=rows[1].arm,guide=rows[1].guide,
      use_memory=rows[1].use_memory,places,summer,winter,alive=count(a->a.alive,rows[end].agents),
      fraction=(summer.inside+winter.inside)/seconds,
      mean_distance=(summer.distance_sum+winter.distance_sum)/seconds,
      mean_intake=(summer.intake+winter.intake)/sum(count(a->a.seconds>0,r.agents) for r in rows))
end

function migration_summary(out)
    pair=JSON3.read(read(joinpath(out,"migration.json")))
    transfer=JSON3.read(read(joinpath(out,"transfer.json")))
    solo=JSON3.read(read(joinpath(out,"solo.json")))
    @assert pair.config==transfer.settings==solo.settings
    rows=[year_results(pair.training[1:360]),year_results(pair.training[361:720])]
    for series in (pair.recall,pair.silent,transfer.following,transfer.carrying,transfer.silent,solo.solo,solo.silent)
        @assert all(r->r.guide==0,series)
        push!(rows,year_results(series))
    end
    for (active,control) in ((rows[3],rows[4]),(rows[6],rows[7]),(rows[8],rows[9]))
        @assert active.use_memory && !control.use_memory
        @assert active.places[1]==control.places[1]
    end
    @assert rows[6].places[1][2]==rows[8].places[1][2]
    for row in rows
        println((row.year,row.arm,row.summer.arrivals,row.winter.arrivals,
            row.fraction,row.mean_distance,row.mean_intake,row.alive,
            (row.summer.together+row.winter.together)/pair.day_seconds))
    end
    write(joinpath(out,"summary.json"),JSON3.write((;config=pair.config,guide=pair.guide,
        habitat_seed=pair.habitat_seed,place=pair.place,day_seconds=pair.day_seconds,rows)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    migration_summary(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-migration") : only(ARGS))
end
