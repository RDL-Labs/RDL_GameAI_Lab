# Diagnostic runs. A translated starting position is a world input only.
include("ten_days.jl")
const ISLAND_PROBE_SEED=first(SEEDS)

function shoreline_start!(herd)
    w=herd.world
    # Westernmost land on the row through A. Find the closest admissible
    # translation of the full family, retaining the original spacing and gaze.
    x0,z0=first(START)
    for ix in 1:w.nx
        x=w.xmin+(ix-.5)*w.cellsize
        positions=[(x+px-x0,pz) for (px,pz) in START]
        all(p->w.walkable[H.cell(w,p...)] && H.clear(w,p,p,herd.obstacle_grid),positions) || continue
        for (i,p) in enumerate(positions)
            herd.animals.x[i],herd.animals.z[i]=p
            herd.animals.current_cell[i]=H.cell(w,p...)
        end
        return positions
    end
    error("No clear shore start")
end

function coastal_cell(w,k)
    # Land always has a complete one-cell neighbourhood inside the sea border.
    any(d->w.material[k+d[1]+d[2]*w.nx]==H.OCEAN,H.OFFSETS)
end

function island_run(seed,shore,days)
    GC.gc()
    build=@timed family(seed)
    herd=build.value
    w=herd.world
    @assert H.island_world(w)
    start=shore ? shoreline_start!(herd) : START
    @assert !shore || any(k->coastal_cell(w,k),herd.animals.current_cell)
    shore_ticks=zeros(Int,length(START))
    last_near=zeros(Int,length(START))
    function measure(h,groups)
        for (i,k) in enumerate(h.animals.current_cell)
            @assert w.material[k]!=H.OCEAN
            if groups[i]!=0 && coastal_cell(w,k)
                shore_ticks[i]+=1
                last_near[i]=h.tick
            end
        end
    end
    # Same one-time pulse as ten_days at the centre. No stimulus on the shore.
    GC.gc()
    trial=@timed continuous_trial(herd,days;stimulus_at=shore ? Returns(nothing) : disturbance,
                                  observe_groups=measure)
    a=herd.animals
    (;side=DEFAULT_SIDE,seed,days,shore,start,solids=length(w.obstacles),cells=length(w.material),
      ocean=count(==(H.OCEAN),w.material),alive=count(herd.alive),shore_ticks,last_near,
      blocked=a.blocked,distance=a.distance,finish=collect(zip(a.x,a.z)),
      build_s=build.time,run_s=trial.time,gc_s=trial.gctime,held_bytes=Base.summarysize(herd))
end

function island_comparison(out)
    println("LW island ",DEFAULT_SIDE," square, 6 deer, indexed, no other species, seeds ",SEEDS,
            ", centre: ",TRIAL_DAYS," days, initial pulse ",PULSE,", west coast: 1 day, no stimulus")
    for shore in (false,true)
        island_run(ISLAND_PROBE_SEED,shore,1)
    end
    mkpath(out)
    for seed in SEEDS, shore in (false,true)
        row=island_run(seed,shore,shore ? 1 : TRIAL_DAYS)
        label=shore ? "west" : "centre"
        open(joinpath(out,"$label-$seed.json"),"w") do io
            JSON3.pretty(io,row)
        end
        println(label," ",seed," alive ",row.alive," near ",row.shore_ticks," last ",row.last_near,
                " blocked ",row.blocked," build ",row.build_s," run ",row.run_s)
        flush(stdout)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    island_comparison(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-island-$DEFAULT_SIDE") : only(ARGS))
end
