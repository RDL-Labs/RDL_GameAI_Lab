# World time owns the boundaries. Old experimental saves were written under
# Main.LWGrazing; pass their DeerHerd module explicitly, keeping all object
# identities intact. The island advances even if nobody is observing.
"""Run the next complete seasonal day with the six-zone ecology settings.

Supply the original joined_day for sampling or gathering. request_pickups
returns actor IDs at the start of a second, before deer plan. For a mobile
gathering, request_walks returns actor => target pairs in home coordinates.
Walking and picking up are exclusive for each actor in a second. Resume with
the same gathering, acorn_decay and place_checks. No district replenishment.
For a human-only comparison, deer_enabled=false keeps the island clock and
plant ledger running. Deer state is dormant and must stay off on continuation.
"""
function island_day!(run,model;day,acorn_decay,place_checks=nothing,whole_herd=false,
        clock=native_clock(),joined_day=nothing,observe=nothing,ecology=LWGrazing.DeerHerd,
        gathering=nothing,request_pickups=nothing,request_walks=nothing,human_day=nothing,
        deer_enabled::Bool=true)
    run isa ecology.BreedingRun && model isa Union{ecology.IslandMetabolism,ecology.BrowseMetabolism,ecology.BerryMetabolism} ||
        throw(ArgumentError("load the seasonal run and metabolism with their original module"))
    island=run.trial.island_run
    ground=ecology.ground_forage(model.forage)
    vegetation=ground.vegetation
    island.herd.world===island.pasture.world && ground.world===island.herd.world &&
        vegetation.map===island.pasture.map || throw(ArgumentError("mixed island states"))
    acorn_decay===nothing || acorn_decay isa ecology.AcornDecay ||
        throw(ArgumentError("acorn history belongs to another module"))
    seconds=ecology.ISLAND_YEAR.seconds
    clock.day_us==seconds*1_000_000 &&
        length(clock.phase_boundaries_us)==4 && issorted(clock.phase_boundaries_us) &&
        first(clock.phase_boundaries_us)>=0 && last(clock.phase_boundaries_us)==clock.day_us &&
        clock.phase_boundaries_us[3]==clock.day_us*AmbientVision.RULE.night_fraction ||
        throw(ArgumentError("human and seasonal clocks disagree"))
    day isa Int && day>0 && island.pasture.first_day==1 &&
        day-1==run.elapsed==island.pasture.elapsed_days==vegetation.day==ground.acorns.day &&
        island.herd.tick==run.elapsed*seconds ||
        throw(ArgumentError("expected the preceding completed island day"))
    !deer_enabled && human_day===nothing && throw(ArgumentError("deer-free mode requires the human clock"))
    if whole_herd && deer_enabled
        !isnothing(place_checks) && issetequal(keys(place_checks),eachindex(run.life)) ||
            throw(ArgumentError("missing feeding-site state"))
    end
    if human_day!==nothing && (observe!==nothing || gathering!==nothing)
        throw(ArgumentError("human life owns the tick loop and food ledger"))
    end
    if observe!==nothing || gathering!==nothing || human_day!==nothing
        joined_day isa Int && 1<=joined_day<=day || throw(ArgumentError("specify the original entry day"))
    end
    if request_walks!==nothing && (gathering===nothing || !get(gathering,:mobile,false))
        throw(ArgumentError("walk requests require a mobile gathering"))
    end
    if gathering!==nothing
        gathering.ground===ground && gathering.land.first_day==joined_day &&
            gathering.last_tick[]<island.herd.tick || throw(ArgumentError("mismatched island gathering"))
        food_expire_batches!(gathering.foods,NamedTuple[],Int[],0,day-joined_day)
    elseif request_pickups!==nothing
        throw(ArgumentError("pickup requests require a shared food ledger"))
    end
    joined_us=joined_day===nothing ? 0 : (joined_day-1)*clock.day_us
    ecology.prepare_forage_day!(model.forage,day;acorn_decay)
    settings=deer_enabled ? (;flight_mode=:sync,metabolism=model,place_checks,
        stag_drive_active=ecology.configured_deer_stag_drive_active(run.elapsed;seasonal=true),
        stag_appetite=ecology.early_stag_appetite(run)) : (;metabolism=model)
    if human_day===nothing
        island_seconds!(ecology.breeding_second!,run,settings,clock,joined_us,observe,seconds,
            gathering,request_pickups,ecology,request_walks)
    else
        picked=human_day(settings,clock,joined_us)
        @assert island.herd.tick==day*seconds
    end
    if deer_enabled
        ecology.finish_breeding_day!(run,model)
    else
        ecology.finish_pasture_day!(island.pasture,model.forage)
        run.elapsed+=1
    end
    acorn_decay===nothing || ecology.reconcile_acorn_falls!(ground.acorns,acorn_decay)
    if whole_herd && deer_enabled
        for i in eachindex(run.life)
            get!(ecology.FeedingCheck,place_checks,i)
        end
    end
    @assert day==run.elapsed==island.pasture.elapsed_days==vegetation.day==ground.acorns.day
    acorns=if human_day!==nothing
        (;ecology.acorn_balance(ground.acorns;picked)...,picked)
    elseif gathering===nothing
        ecology.acorn_balance(ground.acorns)
    else
        island_pickup_balance(gathering,ecology)
    end
    deer_enabled || return (;day,tick=island.herd.tick,alive=0,nutrition=nothing,acorns,deer_enabled)
    (;day,tick=island.herd.tick,alive=count(island.herd.alive),
        nutrition=ecology.deer_body_balance(run,model),acorns)
end

# The observer receives only the time at the start of the second. Its result
# is ignored. A single shared tick advances all animals, even with no observer.
function island_seconds!(step_second!::F,run,settings,clock,joined_us,observe,seconds,
        gathering,request_pickups,ecology,request_walks=nothing) where F
    herd=run.trial.island_run.herd
    first_tick=herd.tick
    for tick in first_tick:first_tick+seconds-1
        @assert herd.tick==tick
        stamp=lw_tick_time(clock,tick*1_000_000,joined_us)
        observe===nothing || observe(stamp)
        actors=request_pickups===nothing ? () : request_pickups(stamp)
        walks=request_walks===nothing ? () : request_walks(stamp)
        if !isempty(walks)
            allunique(first,walks) && all(a in IDS && !(a in actors) &&
                length(q)==2 && all(isfinite,q) for (a,q) in walks) ||
                throw(ArgumentError("expected one valid action per known participant"))
        end
        if isempty(actors)
            step_second!(run;settings...,light=stamp.illumination)
        else
            batch=island_pickup_requests(gathering,tick,actors)
            settle=(h,f)->settle_island_pickups!(gathering,batch,h,f,ecology)
            step_second!(run;settings...,light=stamp.illumination,allocate_meal! = settle)
        end
        for (actor,target) in walks
            island_walk!(gathering,herd,actor,target,ecology)
        end
    end
end
