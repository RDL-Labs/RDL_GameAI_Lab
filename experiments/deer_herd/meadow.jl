# One patch between the two largest groups at the end of day three.
# The footprint is identical in both runs. It is never an input to Deer.
include("collective_walk.jl")
const MEADOW=(centre=(-91.,130.),radii=(12.,16.),factor=4.,days=7,attraction=3.2)

function meadow_cells(world,radius)
    @assert world.layers===nothing
    cells=falses(length(world.grass))
    for k in eachindex(cells)
        if world.walkable[k] && world.material[k]==H.GRASSLAND &&
           Deer.distance(H.center(world,k),MEADOW.centre)<=radius
            cells[k]=true
        end
    end
    @assert any(cells)
    cells
end

function enrich_meadow!(world,cells,tick,factor)
    added=0.
    for k in findall(cells)
        # Settle prior regeneration at the old rate. The new capacity
        # automatically scales subsequent linear regrowth in H.grass!.
        before=H.grass!(world,k,tick)
        world.capacity[k]*=factor
        world.grass[k]=before*factor
        added+=world.grass[k]-before
        @assert 0<=world.grass[k]<=world.capacity[k]
    end
    added
end

# Records are runs of identical post-move memberships. Both the whole
# island and the induced graph restricted to meadow occupants use links <=8.
function follow_meadow(herd,cells,radius,factor)
    a=herd.animals
    w=herd.world
    n=length(herd.alive)
    labels=zeros(Int,n)
    sizes=copy(labels)
    count_groups!(labels,sizes,herd)
    origins=copy(labels)
    @assert all(herd.alive)
    initial_inside=findall(k->cells[k],a.current_cell)
    @assert radius!=first(MEADOW.radii) || isempty(initial_inside)
    @assert sort(filter(>(0),sizes);rev=true)==[19,14,12,5,5,3,2]
    start=collect(zip(a.x,a.z))
    branch_tick=herd.tick
    added=enrich_meadow!(w,cells,branch_tick,factor)
    patch_start=sum(w.grass[cells])
    patch_limit=sum(w.capacity[cells])
    inside=falses(n)
    patch_roster=(animals=a,alive=inside)
    local_labels=zeros(Int,n)
    local_sizes=copy(local_labels)
    patch_seconds=zeros(Int,n)
    patch_food=zeros(n)
    previous_intake=copy(a.consumed)
    spans=NamedTuple[]
    daily=NamedTuple[]
    for day in (branch_tick÷DAY+1):(branch_tick÷DAY+MEADOW.days)
        before=copy(a.counts)
        before_food=copy(a.consumed)
        before_patch=sum(patch_food)
        largest_total=majority=joined=alive_ticks=peak=patch_total=patch_peak=0
        for _ in 1:DAY
            alive_ticks+=count(herd.alive)
            Deer.step!(herd;stimulus=disturbance(herd.tick))
            largest=count_groups!(labels,sizes,herd)
            largest_total+=largest
            peak=max(peak,largest)
            majority+=2largest>n
            joined+=largest==n
            for i in eachindex(inside)
                on_grass=cells[a.current_cell[i]]
                inside[i]=herd.alive[i] && on_grass
                patch_seconds[i]+=inside[i]
                # Grazing and moving are mutually exclusive.
                on_grass && (patch_food[i]+=a.consumed[i]-previous_intake[i])
                previous_intake[i]=a.consumed[i]
            end
            patch_total+=count(inside)
            patch_peak=max(patch_peak,count(inside))
            count_groups!(local_labels,local_sizes,patch_roster)
            if isempty(spans) || spans[end].groups!=labels || spans[end].patch!=local_labels
                push!(spans,(;tick=herd.tick,groups=copy(labels),patch=copy(local_labels)))
            end
        end
        behavior=vec(sum(a.counts.-before;dims=1))
        @assert sum(behavior)==alive_ticks
        @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
        @assert w.initial+w.grown+added≈sum(w.grass)+w.eaten
        @assert w.eaten≈sum(a.consumed) && minimum(w.grass)>=0
        @assert 0<=sum(patch_food)-before_patch<=sum(a.consumed.-before_food)+1e-8
        final_sizes=sort(filter(>(0),sizes);rev=true)
        push!(daily,(;day,alive=count(herd.alive),largest_total,peak,majority,joined,final_sizes,
            patch_total,patch_peak,patch_eaten=sum(patch_food)-before_patch,behavior,
            energy=copy(a.energy),grass=a.consumed.-before_food,positions=collect(zip(a.x,a.z))))
        @printf("x%.1f d%d alive %d largest %.1f peak %d inside %.2f peak %d visitors %d\n",
            factor,day,count(herd.alive),largest_total/DAY,peak,patch_total/DAY,patch_peak,count(>(0),patch_seconds))
        flush(stdout)
    end
    @assert sum(patch_seconds)==sum(d.patch_total for d in daily)
    (;config=MEADOW,radius,initial_inside,seed=WALK_TRIAL.seed,side=DEFAULT_SIDE,day_seconds=DAY,link=LINK_DISTANCE,
      factor,branch_tick,end_tick=herd.tick,start,origins,patch_cells=count(cells),patch_start,patch_limit,
      added,patch_seconds,patch_food,daily,spans)
end

# A visit, a mixed group and a reunion of two original majorities are
# distinct. A deer outside the meadow cannot bridge two groups inside it.
function meadow_summary(record)
    origins=record.origins
    original_sizes=Dict(g=>count(==(g),origins) for g in unique(origins))
    whole_peak=maximum(d.peak for d in record.daily)
    elapsed=record.end_tick-record.branch_tick
    @assert record.spans[1].tick==record.branch_tick+1
    mixed_seconds=mixed_run=mixed_longest=mixed_peak=reunion_seconds=0
    peak_seconds=peak_run=peak_longest=peak_inside=occupancy=0
    previous_groups=origins
    new_link_ticks=0
    intact_seconds=Dict(g=>0 for g in keys(original_sizes))
    peak_origins=Int[]
    for (idx,span) in enumerate(record.spans)
        next_tick=idx==length(record.spans) ? record.end_tick+1 : record.spans[idx+1].tick
        duration=next_tick-span.tick
        @assert duration>0
        occupancy+=duration*count(>(0),span.patch)
        mixed=reunited=new_link=false
        for label in unique(span.patch)
            label==0 && continue
            indices=findall(==(label),span.patch)
            members=origins[indices]
            contributors=unique(members)
            for g in contributors
                if count(==(g),members)==original_sizes[g]
                    intact_seconds[g]+=duration
                end
            end
            length(contributors)>1 || continue
            # Did two deer from different origins also belong to separate
            # island components immediately before meeting here?
            new_link |= any(previous_groups[i]!=previous_groups[j] && origins[i]!=origins[j]
                            for i in indices for j in indices)
            mixed=true
            mixed_peak=max(mixed_peak,length(members))
            majorities=count(g->2*count(==(g),members)>original_sizes[g],contributors)
            reunited |= majorities>=2
        end
        previous_groups=span.groups
        new_link_ticks+=new_link
        mixed_seconds+=mixed*duration
        mixed_run=mixed ? mixed_run+duration : 0
        mixed_longest=max(mixed_longest,mixed_run)
        reunion_seconds+=reunited*duration
        at_peak=false
        for label in unique(span.groups)
            label==0 && continue
            members=findall(==(label),span.groups)
            length(members)==whole_peak || continue
            at_peak=true
            isempty(peak_origins) && append!(peak_origins,origins[members])
            peak_inside=max(peak_inside,count(i->span.patch[i]>0,members))
        end
        peak_seconds+=at_peak*duration
        peak_run=at_peak ? peak_run+duration : 0
        peak_longest=max(peak_longest,peak_run)
    end
    @assert occupancy==sum(record.patch_seconds)
    @assert reunion_seconds<=mixed_seconds<=elapsed
    (;visitors=count(>(0),record.patch_seconds),grazers=count(>(0),record.patch_food),
      mean_inside=occupancy/elapsed,max_inside=maximum(d.patch_peak for d in record.daily),
      mixed_peak,mixed_seconds,mixed_longest,reunion_seconds,new_link_ticks,intact_seconds,whole_peak,peak_inside,
      peak_origins,peak_seconds,peak_longest,alive=record.daily[end].alive)
end

function run_meadow(out,snapshot;radii=MEADOW.radii)
    mkpath(out)
    @assert snapshot.tick==WALK_TRIAL.days*DAY && snapshot.collective_walk &&
        snapshot.attraction==MEADOW.attraction && snapshot.synchrony
    for radius in radii
        cells=meadow_cells(snapshot.world,radius)
        println("Day 3 split, 60 deer, seed ",WALK_TRIAL.seed,". Mother calls and collective walking. ",
            "No predators or people. Radius=",radius," patch cells=",count(cells)," ",MEADOW)
        for factor in (MEADOW.factor,1.)
            GC.gc()
            record=follow_meadow(deepcopy(snapshot),cells,radius,factor)
            @assert record.end_tick-record.branch_tick==MEADOW.days*DAY
            summary=meadow_summary(record)
            write(joinpath(out,"meadow-$radius-$factor.json"),JSON3.write((;record...,summary)))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    herd,young=island_cohort(MEADOW.attraction,true)
    measure_cohort(herd,young)
    run_meadow(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-reunion") : first(ARGS),herd)
end
