# One day, same checkpoint for both arms. No change in visibility or stock.
include("season_memory_362.jl")

function search_arm(snapshot,reference,enabled)
    checks=enabled ? Dict(i=>Deer.FeedingCheck() for i in NORTH_DOES) : nothing
    peak=zeros(length(NORTH_DOES))
    pre_nut_peak=zeros(length(NORTH_DOES))
    first_outside=zeros(Int,length(NORTH_DOES))
    first_peak=zeros(Int,length(NORTH_DOES))
    first_nut_H=zeros(length(NORTH_DOES))
    got_nuts=falses(length(NORTH_DOES))
    function sample!(i,tick,mig,nuts)
        j=i-first(NORTH_DOES)+1
        h=enabled ? checks[i].H : 0.
        peak[j]=max(peak[j],h)
        site=mig.memory[i].previous[mig.season]
        if first_outside[j]==0 && Deer.distance(site.centre,mig.displacement[i])>Deer.DEER_PLACE.radius
            first_outside[j]=tick
        end
        if first_peak[j]==0 && h>=Deer.DEER_PLACE_SEARCH.full_H
            first_peak[j]=tick
        end
        if !got_nuts[j] && nuts>0
            got_nuts[j]=true
            first_nut_H[j]=h
        end
        got_nuts[j] || (pre_nut_peak[j]=peak[j])
    end
    arm=replay_north(snapshot,reference,false;place_checks=checks,after_step=sample!)
    rows=map(eachindex(NORTH_DOES)) do j
        row=arm.rows[j]
        diet=arm.diets[j]
        response=Deer.site_response(peak[j])
        ending=enabled ? checks[row.id].H : 0.
        (;search_H=enabled,id=row.id,alive=row.alive,ticks=row.ticks,
          peak_H=peak[j],final_H=ending,min_retention=response.retention,
          max_radius=response.radius,full_expansion_tick=first_peak[j],
          first_outside_tick=first_outside[j],first_nut_tick=row.first_nut_tick,
          first_nut_gap=row.first_nut_gap,pre_nut_peak_H=pre_nut_peak[j],first_nut_H=first_nut_H[j],
          walked=row.walked,cells=row.cells,max_gap=row.max_gap,
          grass=sum(diet[1:3]),acorn=row.acorn,sasa=diet[5],twigs=diet[6],bark=diet[7],
          absorbed=row.absorbed,spent=row.spent,
          fat=arm.model.bodies[row.id].fat,tissue=arm.model.bodies[row.id].tissue)
    end
    println.(rows)
    (;rows,rng=arm.rng,weather=arm.weather)
end

function compare_search(base,out,report)
    with_north_snapshot(base,out) do snapshot,reference,tmp
        println("362 only | 21:23 | baseline vs seasonal site H from zero | ",Deer.DEER_PLACE_SEARCH)
        baseline=search_arm(snapshot,reference,false)
        adaptive=search_arm(snapshot,reference,true)
        @assert baseline.rng==adaptive.rng && baseline.weather==adaptive.weather
        write_north(report,vcat(baseline.rows,adaptive.rows))
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("feeding_search_362.jl YEAR_DIR_OR_DAY_361_SNAPSHOT DECAY_DIR REPORT_CSV")
    compare_search(ARGS...)
end
