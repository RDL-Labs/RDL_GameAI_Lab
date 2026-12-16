# Local study only. Same fixed terrain as the trail test, 3 does + 1 stag.
include("rut.jl")
const VISIT=(origin=(-40.,0.),offsets=((3.,0.),(-1.5,2.6),(-1.5,-2.6)),
    contact=Deer.CHOICE.interval,seeds=64,free_seeds=8,
    site=Deer.DEER_ENCOUNTER.radius,group_size=2,seconds=DAY,late=RUT_TRIAL.window)
const VISIT_ARMS=(:empty,:empty_persistent,:empty_memory,:control,:scent,:memory,:both,
                  :late_scent,:late_both)

function visit_check(herd,encounters)
    a=herd.animals
    i=RUT_TRIAL.stag
    @assert herd.alive[i]
    @assert herd.world.initial+herd.world.grown≈sum(herd.world.grass)+herd.world.eaten
    @assert sum(a.consumed)≈herd.world.eaten
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    delta=Deer.position(a,i).-VISIT.origin
    @assert Deer.distance(encounters.observers[i].displacement,delta)<1e-8
end

function visit_morning(seed;separate=true,early_recall=false,search_H=false,fade_expansion=true)
    cfg=RUT_TRIAL
    positions=[VISIT.origin.+offset for offset in VISIT.offsets]
    push!(positions,VISIT.origin)
    herd=Deer.build(deer_scene(cfg.side),positions,zeros(Int,length(positions));
        seed,habitat_seed=cfg.habitat_seed,indexed=true,collective_walk=true)
    # 暫定固定の試験配置。雌3頭のうち翌日に匂いを出すのは2番だけ。
    # ほかの2頭は試験期間中に発情由来の匂いなし。
    rut=Deer.configured_deer_rut(herd;
        does=Tuple(j=>(j==cfg.source ? DAY : 5*DAY) for j in cfg.group),stags=(cfg.stag=>1.,))
    encounters=Deer.configured_deer_encounters(rut;recall=early_recall,search_H,fade_expansion)
    # No first-day scent. In the paired trials learn only on day 1, so
    # all branches inherit identical hunger, heading, memory, grass and RNG.
    for tick in 0:DAY-1
        if separate && tick==VISIT.contact
            # 暫定固定。場外の雌の身体と移動は一時停止。雄は通常のまま。
            @assert all(herd.alive)
            herd.alive[collect(cfg.group)].=false
        end
        Deer.step!(herd;encounters,flight_mode=:sync)
    end
    visit_check(herd,encounters)
    separate && (herd.alive[collect(cfg.group)].=true)
    @assert all(herd.alive)
    history=encounters.observers[cfg.stag]
    if separate
        @assert length(history.places)==1 && only(history.places).episodes==1
    end
    # World coordinates appear only in diagnostics.
    site=VISIT.origin.+first(history.places).centre
    stag=Deer.position(herd.animals,cfg.stag)
    gap=minimum(Deer.distance(stag,Deer.position(herd.animals,j)) for j in cfg.group)
    site_gap=Deer.distance(stag,site)
    visible=Deer.observe(herd,cfg.stag,nothing,1.).nearby
    eligible=min(gap,site_gap)>Deer.SENSE.companion_range && visible==0 && !any(herd.calling)
    (;herd,rut,encounters,site,info=(;seed,eligible,site_gap,gap,visible,stag))
end

function revisit(initial,arm;seconds=VISIT.seconds,search_H=initial.encounters.search_H,
                 fade_expansion=initial.encounters.fade_expansion,on_visit=nothing)
    arm in VISIT_ARMS || throw(ArgumentError("invalid visit condition"))
    @assert initial.info.eligible
    cfg=RUT_TRIAL
    i=cfg.stag
    herd,rut,encounters=deepcopy((initial.herd,initial.rut,initial.encounters))
    vacant=arm in (:empty,:empty_persistent,:empty_memory)
    # 暫定固定。遅い再登場は既存の匂い試験1区間後。雄の動きには連動させない。
    late=arm in (:late_scent,:late_both)
    (vacant || late) && (herd.alive[collect(cfg.group)].=false)
    encounters.recall=arm in (:memory,:both,:empty_memory,:empty_persistent,:late_both)
    encounters.cool_visits=arm!=:empty_persistent
    encounters.search_H=search_H
    encounters.fade_expansion=fade_expansion
    scent=arm in (:scent,:both,:late_scent,:late_both) ? rut : nothing
    history=encounters.observers[i]
    first_site=first_sight=first_group=first_detail=first_signal=nothing
    min_gap=initial.info.site_gap
    site_seconds=0
    # All event times are zero-based LW seconds since dawn. Sample position
    # BEFORE movement, as for vision, so a later step cannot create a visit.
    for elapsed in 0:seconds-1
        late && elapsed==VISIT.late && (herd.alive[collect(cfg.group)].=true)
        before=Deer.position(herd.animals,i)
        site_gap=Deer.distance(before,initial.site)
        min_gap=min(min_gap,site_gap)
        if site_gap<=VISIT.site
            site_seconds+=1
            first_site===nothing && (first_site=elapsed)
        end
        obs=Deer.step!(herd;encounters,rut=scent,flight_mode=:sync)[i]
        on_visit===nothing || on_visit(elapsed,before,site_gap,history)
        if scent!==nothing && scent.noses[i].cue.signal>0 && first_signal===nothing
            first_signal=elapsed
        end
        obs.nearby>0 && first_sight===nothing && (first_sight=elapsed)
        obs.nearby>=VISIT.group_size && first_group===nothing && (first_group=elapsed)
        obs.doe_seen && first_detail===nothing && (first_detail=elapsed)
    end
    visit_check(herd,encounters)
    @assert herd.tick==DAY+seconds
    @assert vacant || (late && seconds<=VISIT.late) || all(herd.alive)
    # The first slot is the original area. Do not silently count eviction.
    @assert length(history.places)<Deer.DEER_ENCOUNTER.slots
    support=first(history.places).episodes
    if vacant
        @assert first_sight===nothing && first_detail===nothing && support==1
    end
    record=(;arm,first_site,first_sight,first_group,first_detail,first_signal,
        min_gap,site_seconds,support)
    record,herd.rng
end

function visit_stats(trials,arm)
    rows=[trial.arms[arm] for trial in trials]
    found(row)=row.first_group!==nothing
    visited(row)=row.first_site!==nothing
    (;n=length(rows),visits=count(visited,rows),sight=count(r->r.first_sight!==nothing,rows),
        group=count(found,rows),detail=count(r->r.first_detail!==nothing,rows),
        both=count(r->visited(r) && found(r),rows),
        visit_then_group=count(r->visited(r) && found(r) && r.first_site<r.first_group,rows),
        visit_before_sight_then_group=count(r->visited(r) && found(r) && r.first_site<r.first_sight,rows),
        smell_before_sight=count(r->r.first_signal!==nothing &&
            (r.first_sight===nothing || r.first_signal<r.first_sight),rows),
        reinforced=count(r->r.support>1,rows))
end

function run_visit(out)
    println("3 does, 1 stag, detail-only recognition, learn-only day 1 for paired trials, ",
        "also check dawn distance with recall active from day 1, ",
        "freeze does off scene after ",VISIT.contact," seconds, day 2 release at 0 or ",
        VISIT.late," seconds or leave absent. Arms ",VISIT_ARMS,". ",
        "Peak emission only by doe 2 in scent arms. ",VISIT)
    free=[visit_morning(seed;separate=false).info for seed in first(SEEDS).+(0:VISIT.free_seeds-1)]
    early=NamedTuple[]
    for seed in first(SEEDS).+(0:VISIT.seeds-1)
        initial=visit_morning(seed;early_recall=true)
        # Keep these departures separate: recall already affected selection
        # into this subset. Only check the two timing conditions descriptively.
        visits=initial.info.eligible ?
            (both=first(revisit(initial,:both)),late_both=first(revisit(initial,:late_both))) : nothing
        push!(early,(;initial.info...,visits))
    end
    println("Already within site at dawn with early recall ",count(r->r.site_gap<=VISIT.site,early),
        " / ",length(early),", eligible ",count(r->r.eligible,early))
    trials=NamedTuple[]
    excluded=NamedTuple[]
    for seed in first(SEEDS).+(0:VISIT.seeds-1)
        initial=visit_morning(seed)
        if !initial.info.eligible
            push!(excluded,initial.info)
            continue
        end
        arms=Dict{Symbol,NamedTuple}()
        control_rng=nothing
        for arm in VISIT_ARMS
            record,rng=revisit(initial,arm)
            arms[arm]=record
            control_rng===nothing && (control_rng=rng)
            @assert rng==control_rng
        end
        push!(trials,(;initial.info...,arms))
    end
    @assert !isempty(trials)
    summary=Dict(arm=>visit_stats(trials,arm) for arm in VISIT_ARMS)
    for arm in VISIT_ARMS
        println(arm," ",summary[arm])
    end
    mkpath(out)
    write(joinpath(out,"results.json"),JSON3.write((;config=VISIT,side=RUT_TRIAL.side,
        habitat_seed=RUT_TRIAL.habitat_seed,rule=Deer.DEER_ENCOUNTER,
        summary,free,early,excluded,trials)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_visit(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut-visit") : only(ARGS))
end
