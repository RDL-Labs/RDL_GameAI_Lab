# Offline diagnosis of the three surviving northern does in the plant-decay run.
# No observations, draws, or state changes are added to the production policy.
include("island_forage.jl")
const NORTH_DOES=21:23

Base.@kwdef mutable struct ForageTrace
    ticks::Int=0
    cells::Set{Int}=Set{Int}()
    far::Float64=0.
    requests::Int=0
    short::Int=0
    empty::Int=0
    choices::Int=0
    penalized::Int=0
    different::Int=0
    walk_choices::Int=0
    stronger::Int=0
    total_pull::Float64=0.
    peak_pull::Float64=0.
    walking::Int=0
    first_nut::Int=0
    nut_gap::Float64=0.
end

function check_reference(run,model,before,expected)
    herd=run.trial.island_run.herd
    @assert expected.day==run.elapsed && length(expected.bodies)==length(herd.alive)
    for i in eachindex(herd.alive)
        b=model.bodies[i]
        ref=expected.bodies[i]
        @assert herd.alive[i]==ref.alive && ref.spent==b.spent && ref.absorbed==b.ingested
        @assert Tuple(expected.locations[i].point)==Deer.position(herd.animals,i)
        @assert Tuple(expected.locations[i].diet)==day_intake(model.forage,i).-before[i]
    end
end

function replay_north(snapshot,expected,mute;place_checks=nothing,after_step=nothing)
    (;run,model,acorn_decay)=deserialize(snapshot)
    mig=run.trial.migration
    herd=run.trial.island_run.herd
    a=herd.animals
    ids=NORTH_DOES
    ground=Deer.ground_forage(model.forage)
    @assert run.elapsed==361 && mig.season==1 && mig.use_memory && mig.lesson===nothing
    @assert all(i->herd.alive[i] && run.life[i].female && iszero(run.encounters.drives[i]),ids)
    stag_drive_active=Deer.configured_deer_stag_drive_active(run.elapsed;seasonal=true)
    @assert !stag_drive_active
    stag_appetite=Deer.early_stag_appetite(run)
    Deer.prepare_forage_day!(ground,362;acorn_decay)
    # Test-only comparison. The existing arrival mask suppresses recall for
    # these three walkers for this day. It does not erase or edit their memory.
    place_arrivals=mute ? [i in ids for i in eachindex(herd.alive)] : nothing
    before=[day_intake(model.forage,i) for i in eachindex(herd.alive)]
    energy=[(b.ingested,b.spent) for b in model.bodies]
    distances=copy(a.distance)
    previous=copy(a.consumed)
    places=[mig.memory[i].previous[1] for i in ids]
    start=[Deer.distance(places[j].centre,mig.displacement[i]) for (j,i) in pairs(ids)]
    traces=[ForageTrace() for i in ids]
    # Ignore roundoff only when counting shortages, never in the actual policy.
    tol=sqrt(eps(Float64))
    function choice!(i,state,draw,scores,social,drive)
        i in ids || return
        t=traces[i-first(ids)+1]
        t.choices+=1
        k=a.current_cell[i]
        att=herd.attention[i]
        penalty=att.empty_patch==k ? att.grazing_H : 0.
        if penalty>tol
            t.penalized+=1
            original=collect(scores)
            original[2]+=penalty
            t.different+=Deer.choose_activity(original,draw)!=state
        end
        state==H.SEARCH || return
        # At this callback digestion is complete and bites are not yet allocated.
        # Evaluate the same directional term, without a new observation.
        t.walk_choices+=1
        food=Deer.deer_food(herd.world.grass[k],model.forage,k,i).amount
        site_H=place_checks===nothing ? 0. : place_checks[i].H
        pull(x)=hypot(Deer.migration_pull(mig,i,Deer.position(a,i),nothing,(;drive),x,k;
            food,place_reached=mute,site_H)...)
        value=pull(att)
        t.total_pull+=value
        t.peak_pull=max(t.peak_pull,value)
        t.stronger+=value>pull((;empty_patch=att.empty_patch,grazing_H=0.,risk=att.risk))+tol
    end
    for tick in 1:DAY
        for (j,i) in pairs(ids)
            herd.alive[i] || continue
            t=traces[j]
            t.ticks=tick
            previous[i]=a.consumed[i]
            t.far=max(t.far,Deer.distance(places[j].centre,mig.displacement[i]))
            push!(t.cells,a.current_cell[i])
        end
        Deer.step!(run;flight_mode=:sync,stag_drive_active,metabolism=model,stag_appetite,
                   place_arrivals,place_checks,on_choice=choice!)
        for (j,i) in pairs(ids)
            t=traces[j]
            t.ticks==tick || continue
            after_step===nothing || after_step(i,tick,mig,ground.acorns.intake[i].consumed-before[i][4])
            t.walking+=a.state[i]==H.SEARCH
            a.state[i]==H.GRAZE || continue
            # Full rumens can keep the eating posture without requesting a bite.
            a.gut[i]>=Deer.BODY.gut_limit && a.consumed[i]==previous[i] && continue
            if t.first_nut==0 && ground.acorns.intake[i].consumed>before[i][4]
                t.first_nut=tick
                t.nut_gap=Deer.distance(places[j].centre,mig.displacement[i])
            end
            h=herd.attention[i].grazing_H
            t.requests+=1
            t.short+=h>tol
            t.empty+=h>=Deer.CHOICE.empty_patch_H-tol
        end
    end
    Deer.reconcile_acorn_falls!(ground.acorns,acorn_decay)
    Deer.deer_body_balance(run,model)
    Deer.acorn_balance(ground.acorns)
    mute || place_checks!==nothing || check_reference(run,model,before,expected)
    rows=map(eachindex(ids)) do j
        i=ids[j]
        t=traces[j]
        b=model.bodies[i]
        intake=day_intake(model.forage,i).-before[i]
        @assert places[j]===mig.memory[i].previous[1]
        (;recall=!mute,id=i,alive=herd.alive[i],ticks=t.ticks,start_gap=start[j],
          memory_food=places[j].food,walked=a.distance[i]-distances[i],walk_ticks=t.walking,
          cells=length(t.cells),max_gap=t.far,graze=t.requests,short=t.short,empty=t.empty,
          choices=t.choices,penalized=t.penalized,changed_same_draw=t.different,
          walk_choices=t.walk_choices,mean_pull=t.total_pull/t.walk_choices,peak_pull=t.peak_pull,
          stronger_from_H=t.stronger,first_nut_tick=t.first_nut,first_nut_gap=t.nut_gap,
          acorn=intake[4],browse=sum(intake[5:7]),
          absorbed=b.ingested-energy[i][1],spent=b.spent-energy[i][2])
    end
    rng=copy(herd.rng)
    weather=copy(ground.vegetation.rng)
    diets=[day_intake(model.forage,i).-before[i] for i in ids]
    (;rows,rng,weather,run,model,acorn_decay,diets)
end

# Branch from the same day-end state. In the second branch keep suppressing
# just these three pulls. Rebuild the mask daily in case of roster changes.
function follow_north(snapshot,mute)
    (;run,model,acorn_decay)=deserialize(snapshot)
    ground=Deer.ground_forage(model.forage)
    herd=run.trial.island_run.herd
    mig=run.trial.migration
    ids=NORTH_DOES
    rows=NamedTuple[]
    while run.elapsed<390 && any(i->herd.alive[i],ids)
        before=copy(herd.alive)
        nuts=[p.consumed for p in ground.acorns.intake]
        if !mute
            climate_herd_day!(run,model,acorn_decay)
        else
            Deer.prepare_forage_day!(ground,run.elapsed+1;acorn_decay)
            place_arrivals=[i in ids for i in eachindex(herd.alive)]
            stag_appetite=Deer.early_stag_appetite(run)
            stag_drive_active=Deer.configured_deer_stag_drive_active(run.elapsed;seasonal=true)
            for _ in 1:DAY
                Deer.step!(run;flight_mode=:sync,stag_drive_active,metabolism=model,stag_appetite,place_arrivals)
            end
            Deer.reconcile_acorn_falls!(ground.acorns,acorn_decay)
            Deer.deer_body_balance(run,model)
            Deer.acorn_balance(ground.acorns)
        end
        for i in ids
            before[i] || continue
            gap=Deer.distance(mig.memory[i].previous[1].centre,mig.displacement[i])
            snow=ground.vegetation.cells[herd.animals.current_cell[i]].snow
            push!(rows,(;recall=!mute,day=run.elapsed,id=i,alive=herd.alive[i],gap,snow,
                acorn=ground.acorns.intake[i].consumed-nuts[i],fat=model.bodies[i].fat))
        end
    end
    println("Recall ",!mute," through day ",run.elapsed,", surviving IDs ",filter(i->herd.alive[i],ids))
    rows
end

function write_north(path,rows)
    open(path,"w") do io
        println(io,join(keys(first(rows)),','))
        for row in rows
            println(io,join(values(row),','))
        end
    end
end

function with_north_snapshot(compare,base,out)
    expected=open(joinpath(out,"days.jsonl")) do io
        [JSON3.read(readline(io)) for _ in 1:2]
    end
    mktempdir() do tmp
        if isdir(base)
            source=joinpath(base,"day-360.jls")
            (;run,model)=deserialize(source)
            before=[day_intake(model.forage,i) for i in eachindex(run.life)]
            decay=import_acorn_decay(Deer.ground_forage(model.forage),source)
            climate_herd_day!(run,model,decay)
            check_reference(run,model,before,expected[1])
            snapshot_climate(tmp,run,model,decay)
            base=joinpath(tmp,"day-361.jls")
        end
        compare(base,expected[2],tmp)
    end
end

function compare_north(base,out,report,followup)
    with_north_snapshot(base,out) do snapshot,reference,tmp
        println("21:23 | baseline vs recall muted on day 362 | then restore or keep muted through death or 390")
        active=replay_north(snapshot,reference,false)
        muted=replay_north(snapshot,reference,true)
        @assert active.rng==muted.rng && active.weather==muted.weather
        snapshot_climate(tmp,muted.run,muted.model,muted.acorn_decay)
        branch=joinpath(tmp,"day-362.jls")
        restored=follow_north(branch,false)
        continued=follow_north(branch,true)
        write_north(report,vcat(active.rows,muted.rows))
        write_north(followup,vcat(restored,continued))
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("season_memory_362.jl YEAR_DIR_OR_DAY_361_SNAPSHOT DECAY_DIR REPORT_CSV FOLLOWUP_CSV")
    compare_north(ARGS...)
end
