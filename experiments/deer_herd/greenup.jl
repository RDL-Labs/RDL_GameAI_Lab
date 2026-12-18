# A moving band of new growth on a flat, initially uniform pasture. Only the
# observer knows the schedule. No place memories, guide, obstacles or threats.
include("fixture.jl")
const MEADOW_WAVE=(side=128,stock=6.,width=12.,epochs=12,
    positions=[(-2.,-2.),(2.,-2.),(-2.,2.),(2.,2.)],mothers=[0,1,1,1],
    seeds=20261219:20261230)
const WAVE_ARMS=(:uniform,:taste,:nutrition,:both)
function wave_start(seed)
    cfg=MEADOW_WAVE
    half=cfg.side/2
    side=cfg.side÷Deer.ISLAND_TERRAIN.cell
    surface=fill(H.GRASSLAND,side,side)
    island=Deer.IslandMap(side,surface,zeros(Float32,side^2),falses(side^2),
        zeros(UInt8,side^2),fill(ntuple(_->0f0,4),side^2))
    landscape=(extent=(-half,half,-half,half),phase=0.,surface_grid=surface)
    scene=(;landscape,obstacles=[],low_obstacles=[])
    herd=Deer.build(scene,cfg.positions,cfg.mothers;seed,indexed=true,collective_walk=true)
    w=herd.world
    w.capacity.=cfg.stock
    w.grass.=w.capacity
    w.initial=sum(w.grass)
    (;island,herd)
end

function set_band!(stages,world,centre)
    for k in eachindex(stages)
        inside=abs(H.center(world,k)[2]-centre)<MEADOW_WAVE.width/2
        stages[k]=inside ? Deer.YOUNG_GRASS : Deer.MATURE_GRASS
    end
end

function wave_trial(start,seed,arm,direction,days)
    arm in WAVE_ARMS || throw(ArgumentError("unknown wave comparison"))
    herd=deepcopy(start.herd)
    # The reference uses the original single rumen. Even a neutral split into
    # three portions can alter rounding enough to change the path after days.
    if arm==:uniform
        model=Deer.initial_deer_metabolism(herd)
        stages=fill(Deer.MATURE_GRASS,length(herd.world.grass))
    else
        model=Deer.green_metabolism(herd;taste=arm!=:nutrition,nutrition=arm!=:taste)
        stages=model.forage.stage
    end
    follow_wave!(herd,start.island,model,stages,seed,arm,direction,days)
end

function follow_wave!(herd,island,model,stages,seed,arm,direction,days)
    world=herd.world
    animals=herd.animals
    n=length(herd.alive)
    epochs=MEADOW_WAVE.epochs
    @assert iszero(days*DAY%epochs)
    duration=days*DAY÷epochs
    trajectory=NamedTuple[]
    previous_intake=copy(animals.consumed)
    young=0.
    # Only count the trailing row *outside* the band. Even here the deer
    # still needs to be looking the right way and choose to walk.
    behind=falses(n)
    edge_ticks=edge_walks=entries=0
    half_width=MEADOW_WAVE.width/2
    for epoch in 1:epochs
        front=direction*(epoch-1)*world.cellsize
        set_band!(stages,world,front)
        inside=0
        progress=gap=0.
        for _ in 1:duration
            for i in eachindex(behind)
                lag=direction*(front-H.center(world,animals.current_cell[i])[2])
                behind[i]=half_width<=lag<half_width+world.cellsize
            end
            Deer.step!(herd;island,metabolism=model)
            for i in eachindex(herd.alive)
                on_young=stages[animals.current_cell[i]]==Deer.YOUNG_GRASS
                # Grazing excludes walking. Measure the same external quantity
                # in all arms, including the unmodified reference.
                on_young && (young+=animals.consumed[i]-previous_intake[i])
                previous_intake[i]=animals.consumed[i]
                if behind[i]
                    edge_ticks+=1
                    edge_walks+=animals.state[i]==H.SEARCH
                    entries+=on_young
                end
                inside+=on_young
                progress+=direction*animals.z[i]
                gap+=abs(animals.z[i]-front)
            end
        end
        push!(trajectory,(;front=direction*front,centre=progress/(n*duration),
            gap=gap/(n*duration),occupancy=inside/(n*duration)))
    end
    @assert all(herd.alive)
    @assert world.initial+world.grown≈sum(world.grass)+world.eaten
    @assert world.eaten≈sum(animals.consumed)
    @assert animals.consumed≈animals.gut.+animals.digested.+getfield.(herd.rumens,:downstream)
    forage=Deer.deer_forage(model)
    absorbed=Deer.deer_ration_energy(animals,forage)
    @assert absorbed≈sum(b->b.ingested,model.bodies)
    @assert model.initial+absorbed≈sum(b->Deer.Macronutrients.nutrient_energy(b)+b.spent+
        b.excreted+b.conversion_loss,model.bodies)
    if forage!==nothing
        @assert young≈sum(p->p[Deer.YOUNG_GRASS].consumed,forage.intake)
    end
    (;seed,arm,direction,trajectory,young,total=world.eaten,absorbed,edge_ticks,edge_walks,entries,
        distance=sum(animals.distance)/n,final_z=copy(animals.z))
end

wave_mean(f,rows)=sum(f,rows)/length(rows)
function wave_summary(rows)
    # Each seed contributes a mirrored pair. A fixed heading bias cancels out.
    late(r)=r.trajectory[end-length(r.trajectory)÷4+1:end]
    per_seed=[wave_mean(r->wave_mean(t->t.centre,late(r)),filter(r->r.seed==seed,rows))
              for seed in MEADOW_WAVE.seeds]
    (;late_centre=wave_mean(identity,per_seed),forward_pairs=count(>(Deer.BODY.walk_speed),per_seed),
      edge_ticks=sum(r->r.edge_ticks,rows),edge_walks=sum(r->r.edge_walks,rows),entries=sum(r->r.entries,rows),
      late_gap=wave_mean(r->wave_mean(t->t.gap,late(r)),rows),
      late_occupancy=wave_mean(r->wave_mean(t->t.occupancy,late(r)),rows),
      young_share=sum(r->r.young,rows)/sum(r->r.total,rows),
      distance=wave_mean(r->r.distance,rows),per_seed)
end

function greenup_trials(out,days)
    days>0 || throw(ArgumentError("expected a positive number of days"))
    println("4 deer, $days LW day(s), equal grass, moving band +/-z, no guide; ",MEADOW_WAVE)
    rows=NamedTuple[]
    for seed in MEADOW_WAVE.seeds
        start=wave_start(seed)
        for arm in WAVE_ARMS
            south=wave_trial(start,seed,arm,-1,days)
            north=wave_trial(start,seed,arm,1,days)
            if arm==:uniform
                @assert south.final_z==north.final_z && south.total==north.total
                @assert all(a.centre == -b.centre for (a,b) in zip(south.trajectory,north.trajectory))
            end
            push!(rows,south,north)
        end
    end
    summaries=Dict(arm=>wave_summary(filter(r->r.arm==arm,rows)) for arm in WAVE_ARMS)
    for arm in WAVE_ARMS
        println(arm," ",summaries[arm])
    end
    mkpath(dirname(out))
    write(out,JSON3.write((;config=MEADOW_WAVE,days,day=DAY,profiles=Deer.GRASS_STAGE,
        learning=Deer.GRASS_LEARNING,summaries,rows)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    @time greenup_trials(ARGS[1],parse(Int,ARGS[2]))
end
