# Local observation only. No habitat label or group measurement goes to the deer.
include("ten_days.jl")
using Random

# Each live animal contributes one sample at its own position per LW second.
# A group crossing a habitat boundary can have members in both histograms.
function record_sizes!(histogram,herd,groups)
    for i in eachindex(groups)
        groups[i]==0 && continue
        terrain=herd.world.material[herd.animals.current_cell[i]]
        row=terrain==H.FOREST ? 1 : terrain==H.GRASSLAND ? 2 : 3
        histogram[row,count(==(groups[i]),groups)]+=1
    end
end

function size_metrics(hist)
    samples=sum(hist)
    samples==0 && return nothing
    # Member-weighted mean, and group-weighted mean (a singleton counts as one).
    # Only compare the latter between homogeneous plots.
    (;samples,member_mean=sum(i*hist[i] for i in eachindex(hist))/samples,
        group_mean=samples/sum(hist[i]/i for i in eachindex(hist)),
        linked=hist[end]/samples,alone=hist[1]/samples)
end

function habitat_trial(herd,seed,condition,out;stimulus_at=disturbance)
    histogram=zeros(Int,3,length(START))
    record(h,g)=record_sizes!(histogram,h,g)
    measured=@timed continuous_trial(herd,TRIAL_DAYS;stimulus_at,observe_groups=record)
    trial=measured.value
    @assert sum(histogram)==sum(t==0 ? herd.tick : t-1 for t in trial.death_tick)
    @assert sum(histogram[:,end])==length(START)*sum(d.linked for d in trial.daily)
    hist=(forest=histogram[1,:],grassland=histogram[2,:],other=histogram[3,:])
    row=(;seed,condition,day_seconds=DAY,seconds=measured.time,hist,trial...)
    open(joinpath(out,"$condition-$seed.json"),"w") do io
        JSON3.pretty(io,row)
    end
    println(condition," ",seed," alive ",last(row.daily).alive," time ",round(row.seconds;digits=2),
            " forest ",size_metrics(hist.forest)," grassland ",size_metrics(hist.grassland))
    flush(stdout)
    row
end

function mixed_trials(out)
    mkpath(out)
    println("Original LW map, habitat seed ",first(SEEDS),", 6 deer, bonds and synchrony, ",
            TRIAL_DAYS," days, seeds ",SEEDS,", pulse ",PULSE,", link distance ",LINK_DISTANCE)
    for seed in SEEDS
        habitat_trial(family(seed;side=ORIGINAL_SIDE),seed,"mixed",out)
    end
end

# Matched 64 x 64 plots west of the river. Translate the initial family and
# stimulus together. Tree counts round the original map densities per 4096
# square LW units (42/2688 in forest and 48/12068 in grassland). Grass units
# per cell follow Herbivores.build. These are experiment inputs only.
const PLOT=(extent=(-64.,0.,-6.,58.),offset=(-26.,0.),sparse=16,dense=64,
            lean=2.,rich=6.,jitter=.3)
const PLOT_START=[p.+PLOT.offset for p in START]
function plot_pulse(t)
    point=disturbance(t)
    point===nothing ? nothing : point.+PLOT.offset
end
const PLOT_ARMS=((name="grassland",trees=PLOT.sparse,capacity=PLOT.rich),
                 (name="forest",trees=PLOT.dense,capacity=PLOT.lean),
                 (name="dense_rich",trees=PLOT.dense,capacity=PLOT.rich),
                 (name="sparse_lean",trees=PLOT.sparse,capacity=PLOT.lean))

function plot_trees(seed)
    rng=Xoshiro(seed)
    radii=[Float64(o.radius) for o in SCENE.obstacles if o.kind==H.WorldFeatures.TREE]
    xmin,xmax,zmin,zmax=PLOT.extent
    # Jitter cell corners so no trunk masks a grass cell centre. Start in
    # the same clearing in every arm, including the short initial stimulus.
    sites=[(x,z) for x in xmin+2:2:xmax-2 for z in zmin+2:2:zmax-2]
    clearing=vcat(PLOT_START,plot_pulse.(PULSE))
    xspan,zspan=extrema(first.(clearing)),extrema(last.(clearing))
    trees=H.RDLMigrationProbe.Circle[]
    for site in shuffle!(rng,sites)
        x,z=site.+PLOT.jitter.*(2 .*rand(rng,2).-1)
        r=rand(rng,radii)
        xspan[1]-1<=x<=xspan[2]+1 && zspan[1]-1<=z<=zspan[2]+1 && continue
        any(o->hypot(x-o.x,z-o.z)<r+o.radius+1,trees) && continue
        push!(trees,H.RDLMigrationProbe.Circle(x,z,r))
        length(trees)==PLOT.dense && return trees
    end
    error("not enough tree sites")
end

function plot_family(seed,arm,trees)
    scene=(landscape=(extent=PLOT.extent,phase=SCENE.landscape.phase),
           obstacles=trees[1:arm.trees],low_obstacles=[])
    herd=Deer.build(scene,PLOT_START,MOTHERS;seed,young=YOUNG)
    w=herd.world
    @assert all(w.walkable) && all(!=(H.WATER),w.material)
    @assert all(p->H.clear(w,p,p),plot_pulse.(PULSE))
    # Reuse the same grass patch densities and cell variation for all arms.
    grass_rng=MersenneTwister(seed)
    for k in eachindex(w.capacity)
        w.capacity[k]=arm.capacity*(.75+.5rand(grass_rng))*w.traits.density[k]
    end
    w.material.=arm.trees==PLOT.dense ? H.FOREST : H.GRASSLAND
    w.grass.=w.capacity
    w.initial=sum(w.grass)
    herd
end

function plot_trials(out)
    mkpath(out)
    println("Matched LW plots ",PLOT,", ",PLOT_ARMS,", 6 deer, bonds and synchrony, ",
            TRIAL_DAYS," days, seeds ",SEEDS,", pulse ",PULSE,", link distance ",LINK_DISTANCE)
    for seed in SEEDS
        trees=plot_trees(seed)
        herds=[plot_family(seed,arm,trees) for arm in PLOT_ARMS]
        grass,forest,dense_rich,sparse_lean=herds
        @assert grass.world.grass==dense_rich.world.grass
        @assert forest.world.grass==sparse_lean.world.grass
        @assert grass.world.grass≈3 .*forest.world.grass
        @assert forest.world.obstacles[1:PLOT.sparse]==grass.world.obstacles
        @assert all(h->h.animals.heading==grass.animals.heading,herds)
        for (arm,herd) in zip(PLOT_ARMS,herds)
            habitat_trial(herd,seed,arm.name,out;stimulus_at=plot_pulse)
        end
    end
end

# Integrate the post-step partitions, including the final second of each run.
function partition_times(rows)
    together=split=joined=four_two=mother_young=0
    for row in rows
        last_tick=row.day_seconds*length(row.daily)
        previous_full=true
        for (index,change) in enumerate(row.changes)
            next_tick=index<length(row.changes) ? row.changes[index+1].tick : last_tick+1
            duration=next_tick-max(1,change.tick)
            duration>0 || continue
            groups=change.groups
            full=all(==(1),groups)
            together+=full ? duration : 0
            split+=previous_full && !full
            joined+=!previous_full && full
            previous_full=full
            if length(unique(groups))==2 && count(==(1),groups) in (2,4)
                four_two+=duration
                for child in YOUNG
                    label=groups[child]
                    if groups[MOTHERS[child]]==label && count(==(label),groups)==2
                        mother_young+=duration
                    end
                end
            end
        end
    end
    @assert together==sum(d.linked for row in rows for d in row.daily)
    (;together,split,joined,four_two,mother_young)
end

function habitat_summary(out)
    for name in ("mixed",map(arm->arm.name,PLOT_ARMS)...)
        rows=[JSON3.read(read(joinpath(out,"$name-$seed.json"))) for seed in SEEDS]
        @assert all(r->length(r.daily)==TRIAL_DAYS && all(iszero,r.death_tick),rows)
        for terrain in (:forest,:grassland)
            hist=sum(collect(row.hist[terrain]) for row in rows)
            sum(hist)==0 && continue
            println(name," ",terrain," ",size_metrics(hist))
        end
        println(name," ",partition_times(rows))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-habitats-10d") : only(ARGS)
    mixed_trials(out)
    plot_trials(out)
    habitat_summary(out)
end
