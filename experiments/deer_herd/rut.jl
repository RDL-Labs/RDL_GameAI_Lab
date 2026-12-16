# Reproduce a passage with real movement before the stag enters the scene.
# The crossing stimulus is gone before branching. Its position and the
# females' actual positions are never used as inputs to the stag's search.
include("fixture.jl")

const RUT_TRIAL=(side=256,habitat_seed=first(SEEDS),seeds=32,group=(1,2,3),
    source=2,stag=4,spacing=2.,west=-64.,east=-16.,offset=3.,
    stimulus_gap=8.,stimulus_speed=.5,silhouette=2.5,pulse=78,entry=180,
    window=1800,older_by=3*Deer.DEER_SCENT.lifetime÷4)
const RUT_ARMS=(:off,:level,:old,:trail,:renewed)

function crossing(seed,sign_x;screen=false)
    cfg=RUT_TRIAL
    origin=sign_x>0 ? cfg.west : cfg.east
    positions=[(origin+sign_x*cfg.spacing*(i-1),0.) for i in cfg.group]
    push!(positions,(origin,isodd(seed) ? cfg.offset : -cfg.offset))
    herd=Deer.build(deer_scene(cfg.side),positions,zeros(Int,length(positions));
        seed,habitat_seed=cfg.habitat_seed,indexed=true,collective_walk=true)
    # Fourth slot is reserved off scene. Preserve the movement RNG budget.
    herd.alive[cfg.stag]=false
    rut=Deer.configured_deer_rut(herd;does=(cfg.source=>0,),stags=(cfg.stag=>1.,))
    for tick in 0:cfg.entry-1
        stimulus=tick<cfg.pulse ? (origin+sign_x*(cfg.stimulus_speed*tick-cfg.stimulus_gap),0.) : nothing
        Deer.step!(herd;rut,stimulus,flight_mode=:sync,silhouette_scale=cfg.silhouette)
    end
    herd.alive[cfg.stag]=true
    stag=Deer.position(herd.animals,cfg.stag)
    gap=minimum(Deer.distance(stag,Deer.position(herd.animals,i)) for i in cfg.group)
    alarm=any(herd.calling)
    visible=Deer.observe(herd,cfg.stag,nothing,1.).nearby
    eligible=gap>Deer.SENSE.companion_range && !alarm && visible==0
    if !eligible && screen
        return (;eligible,gap,sign_x,alarm,visible)
    end
    @assert eligible
    @assert all(m->m.tick<cfg.entry,values(rut.marks))
    (;herd,rut,gap,sign_x,eligible)
end

function replay_scent(initial,arm;temporal=false)
    cfg=RUT_TRIAL
    arm in RUT_ARMS || throw(ArgumentError("unknown arm"))
    arm==:off && return nothing
    rut=Deer.configured_deer_rut(initial.herd;stags=(cfg.stag=>1.,),bearings=arm!=:level,temporal)
    arm==:renewed && copyto!(rut.starts,initial.rut.starts)
    age_shift=arm==:old ? cfg.older_by : 0
    for (cell,mark) in initial.rut.marks
        rut.marks[cell]=Deer.RutMark(mark.point,mark.strength,mark.tick-age_shift)
    end
    rut
end

function follow_trail(initial,arm;temporal=false)
    cfg=RUT_TRIAL
    herd=deepcopy(initial.herd)
    rut=replay_scent(initial,arm;temporal)
    a=herd.animals
    i=cfg.stag
    first_signal=first_seen=first_group=nothing
    directed_walk=0
    trend_walk=forward_walk=backward_walk=0
    nearest=initial.gap
    peak_signal=0.
    # Diagnostics only, relative to the frozen trail at entry. Stop on
    # first sight so subsequent social attraction cannot inflate progress.
    start_x=a.x[i]
    max_forward=0.
    last_in_range=0
    inspected=Set{Deer.RutCell}()
    for second in 1:cfg.window
        before=Deer.position(a,i)
        if first_seen===nothing
            max_forward=max(max_forward,initial.sign_x*(before[1]-start_x))
            for (key,mark) in initial.rut.marks
                mark_gap=Deer.distance(before,mark.point)
                mark_gap<Deer.DEER_SCENT.radius && (last_in_range=second)
                mark_gap<=Deer.DEER_SCENT.inspected && push!(inspected,key)
            end
        end
        gap=minimum(Deer.distance(before,Deer.position(a,j)) for j in cfg.group)
        nearest=min(nearest,gap)
        observations=Deer.step!(herd;rut,flight_mode=:sync)
        # Only normal sight counts. The male can see only the three does.
        seen=observations[i].nearby
        seen>0 && first_seen===nothing && (first_seen=second)
        seen>=2 && first_group===nothing && (first_group=second)
        if first_seen===nothing && rut!==nothing
            cue=rut.noses[i].cue
            if cue.signal>0
                first_signal===nothing && (first_signal=second)
                peak_signal=max(peak_signal,cue.signal)
                steering=a.state[i]==H.SEARCH && herd.moved[i] && !iszero(hypot(cue.direction...))
                directed_walk+=steering
                # Compare the inferred heading to the crossing axis only
                # after acting. Never expose sign_x to the nose or planner.
                sample=rut.noses[i].sample
                if steering && sample!==nothing && hypot(sample.trend...)>0
                    trend_walk+=1
                    forward_walk+=sample.trend[1]*initial.sign_x>0
                    backward_walk+=sample.trend[1]*initial.sign_x<0
                end
            end
        end
    end
    @assert all(herd.alive)
    @assert herd.world.initial+herd.world.grown≈sum(herd.world.grass)+herd.world.eaten
    @assert sum(a.consumed)≈herd.world.eaten
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    if rut!==nothing && arm!=:renewed
        @assert all(m->m.tick<cfg.entry,values(rut.marks))
    end
    row=(;arm,first_signal,first_seen,first_group,peak_signal,directed_walk,
        nearest,travel=a.distance[i],walk_ticks=a.counts[i,H.SEARCH],
        max_forward,last_in_range,cells_approached=length(inspected))
    temporal && (row=merge(row,(;trend_walk,forward_walk,backward_walk)))
    row,herd.rng
end

function rut_summary(records,arm)
    rows=[r for trial in records for r in trial.runs if r.arm==arm]
    times=sort([r.first_group for r in rows if r.first_group!==nothing])
    n=length(times)
    median=n==0 ? nothing : (times[cld(n,2)]+times[n÷2+1])/2
    (;arm,trials=length(rows),signal=count(r->r.first_signal!==nothing,rows),
      seen=count(r->r.first_seen!==nothing,rows),group=n,median,
      after_steering=count(r->r.first_group!==nothing && r.directed_walk>0,rows),
      mean_travel=sum(r.travel for r in rows)/length(rows))
end

function run_rut(out)
    cfg=RUT_TRIAL
    println("Local LW deer | ",cfg," | ",Deer.DEER_RUT_PHASE," | ",Deer.DEER_SCENT,
        " | 3 does, only #2 in estrus from tick 0 | staged crossing east/west",
        " | stag enters after stimulus, drive 1 | no migration or guide | ",RUT_ARMS)
    trials=NamedTuple[]
    for sign_x in (1,-1),seed in cfg.habitat_seed:cfg.habitat_seed+cfg.seeds-1
        initial=crossing(seed,sign_x)
        runs=NamedTuple[]
        control_rng=nothing
        for arm in RUT_ARMS
            row,rng=follow_trail(initial,arm)
            if control_rng===nothing
                control_rng=rng
            else
                @assert rng==control_rng
            end
            push!(runs,row)
        end
        reach=maximum(sign_x*(m.point[1]-initial.herd.animals.x[cfg.stag]) for m in values(initial.rut.marks))
        push!(trials,(;seed,sign_x,initial.gap,marks=length(initial.rut.marks),reach,runs))
    end
    summary=[rut_summary(trials,arm) for arm in RUT_ARMS]
    foreach(println,summary)
    mkpath(out)
    write(joinpath(out,"results.json"),JSON3.write((;config=cfg,phase=Deer.DEER_RUT_PHASE,
        scent=Deer.DEER_SCENT,summary,trials)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_rut(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut") : only(ARGS))
end
