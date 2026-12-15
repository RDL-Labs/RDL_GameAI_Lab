# Diagnostic only. Distances are measured after each step and never fed back.
include("ten_days.jl")
const EDGE_BAND=1. # LW units, strictly less than half a grass cell

function boundary_run(seed,side,days)
    GC.gc()
    setup=@timed family(seed;side,island=false)
    herd=setup.value
    world=herd.world
    nearest=fill(Inf,length(START))
    near_ticks=zeros(Int,length(START))
    function measure(herd,groups)
        a=herd.animals
        for i in eachindex(groups)
            groups[i]==0 && continue
            gap=min(a.x[i]-world.xmin,world.xmax-a.x[i],a.z[i]-world.zmin,world.zmax-a.z[i])
            nearest[i]=min(nearest[i],gap)
            near_ticks[i]+=gap<EDGE_BAND
        end
    end
    GC.gc()
    run=@timed continuous_trial(herd,days;observe_groups=measure)
    (;seed,side,days,solids=length(world.obstacles),nearest=minimum(nearest),
      near_deer_seconds=sum(near_ticks),near_deer=count(>(0),near_ticks),
      alive=last(run.value.daily).alive,build_s=setup.time,run_s=run.time,
      alloc_bytes=run.bytes,gc_s=run.gctime)
end

function compare_boundaries(out)
    sides=(ORIGINAL_SIDE,2ORIGINAL_SIDE,4ORIGINAL_SIDE,WIDE_SIDE)
    println("6 deer, bonds and synchrony, indexed, sides ",sides,", habitat seed ",first(SEEDS),
        ", seeds ",SEEDS,", ",TRIAL_DAYS," days, pulse ",PULSE,", no other species, distance < ",EDGE_BAND)
    boundary_run(first(SEEDS),WIDE_SIDE,1)
    boundary_run(first(SEEDS),ORIGINAL_SIDE,1)
    mkpath(out)
    open(joinpath(out,"boundary.csv"),"w") do io
        for (i,seed) in enumerate(SEEDS), side in (isodd(i) ? sides : reverse(sides))
            row=boundary_run(seed,side,TRIAL_DAYS)
            position(io)==0 && println(io,join(keys(row),","))
            println(io,join(values(row),","))
            flush(io)
            println(row)
            flush(stdout)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_boundaries(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-boundary-$WIDE_SIDE") : only(ARGS))
end
