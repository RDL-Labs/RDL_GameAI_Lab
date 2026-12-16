# Reproduce the first three days of the sixty-deer island trial.
include("contact_day8.jl")

# Fixed inputs from the original ten families, in the original order.
const FAMILY_OFFSETS=((0,0),(0,4),(0,-5),(0,12),(6,-12),(-12,2),(-12,6),(-12,-7),(-12,12),(-12,-12))
const VOICE_SHIFTS=(0.,-.1,.1,-.2,.2,-.05,.05,-.15,.15,.24)
const WALK_TRIAL=(seed=first(SEEDS),days=3,attractions=(3.2,2.4,1.6))

function island_family_inputs()
    positions=[p.+offset for offset in FAMILY_OFFSETS for p in START]
    family_size=length(START)
    families=eachindex(FAMILY_OFFSETS)
    mothers=[m==0 ? 0 : m+(f-1)*family_size for f in families for m in MOTHERS]
    young=[(f-1)*family_size+i for f in families for i in YOUNG]
    voices=[i in (2,3) ? TIMBRES[i]+VOICE_SHIFTS[f] : TIMBRES[i] for f in families for i in eachindex(START)]
    (;positions,mothers,young,voices)
end

function island_cohort(attraction,collective_walk)
    (;positions,mothers,young,voices)=island_family_inputs()
    herd=Deer.build(deer_scene(DEFAULT_SIDE),positions,mothers;seed=WALK_TRIAL.seed,
        indexed=true,young,attraction,collective_walk)
    restore_central_grass!(herd.world,WALK_TRIAL.seed)
    Deer.enable_contact_calls!(herd,voices)
    @assert length(unique(voices[mothers[young]]))==length(young)
    @assert H.island_world(herd.world) && all(>(0),herd.animals.energy)
    @assert all(p->herd.world.walkable[H.cell(herd.world,p...)] &&
        H.clear(herd.world,p,p,herd.obstacle_grid),positions)
    herd,young
end

# Diagnostic only. Use the same transitive links as components! for a larger roster.
function count_groups!(labels,sizes,herd)
    animals=herd.animals
    fill!(sizes,0)
    for i in eachindex(labels)
        labels[i]=herd.alive[i] ? i : 0
        herd.alive[i] || continue
        for j in 1:i-1
            (labels[j]==0 || labels[j]==labels[i]) && continue
            abs(animals.x[i]-animals.x[j])<=LINK_DISTANCE || continue
            abs(animals.z[i]-animals.z[j])<=LINK_DISTANCE || continue
            Deer.distance(Deer.position(animals,i),Deer.position(animals,j))<=LINK_DISTANCE || continue
            keep,drop=minmax(labels[i],labels[j])
            for k in 1:i
                labels[k]==drop && (labels[k]=keep)
            end
        end
    end
    for label in labels
        label>0 && (sizes[label]+=1)
    end
    maximum(sizes)
end

function measure_cohort(herd,young)
    animals=herd.animals
    n=length(herd.alive)
    labels=zeros(Int,n)
    sizes=copy(labels)
    death=copy(labels)
    @assert count_groups!(labels,sizes,herd)==n
    daily=NamedTuple[]
    for day in 1:WALK_TRIAL.days
        before=copy(animals.counts)
        initial_grass=copy(animals.consumed)
        initial_dist=copy(animals.distance)
        largest_total=joined=majority=close=both=alive_ticks=0
        for _ in 1:DAY
            Deer.step!(herd;stimulus=disturbance(herd.tick))
            largest=count_groups!(labels,sizes,herd)
            largest_total+=largest
            joined+=largest==n
            majority+=2largest>n
            alive_ticks+=count(herd.alive)
            for i in 1:n
                if !herd.alive[i] && death[i]==0
                    @assert animals.energy[i]==0 && animals.starvation_ticks[i]==1
                    death[i]=herd.tick
                end
            end
            for i in young
                m=herd.mother[i]
                herd.alive[i] && herd.alive[m] || continue
                both+=1
                close+=Deer.distance(Deer.position(animals,i),Deer.position(animals,m))<=LINK_DISTANCE
            end
        end
        behavior=vec(sum(animals.counts.-before;dims=1))
        @assert sum(behavior)==alive_ticks+count(t->(day-1)*DAY<t<=day*DAY,death)
        @assert animals.consumed≈animals.gut.+animals.digested.+getfield.(herd.rumens,:downstream)
        world=herd.world
        @assert world.initial+world.grown≈sum(world.grass)+world.eaten
        @assert world.eaten≈sum(animals.consumed) && minimum(world.grass)>=0
        final_sizes=sort(filter(>(0),sizes);rev=true)
        @assert sum(final_sizes)==count(herd.alive)
        push!(daily,(;day,alive=count(herd.alive),largest_total,joined,majority,close,both,
            groups=copy(labels),final_sizes,behavior,energy=copy(animals.energy),
            distance=animals.distance.-initial_dist,grass=animals.consumed.-initial_grass))
        @printf("d%d alive %d largest %.2f groups %s walk %.2f%%\n",day,count(herd.alive),
            largest_total/DAY,join(final_sizes,"+"),100behavior[H.SEARCH]/sum(behavior))
        flush(stdout)
    end
    (;daily,death)
end

function run_walk_trial(out)
    mkpath(out)
    println("Island ",DEFAULT_SIDE," | seed ",WALK_TRIAL.seed," | 60 deer | 3 days | contact ON | ",
        "synchrony ON | initial pulse 0:4 | no humans or predators | attraction ",WALK_TRIAL.attractions,
        " | collective ON/OFF")
    for attraction in WALK_TRIAL.attractions, collective_walk in (true,false)
        GC.gc()
        herd,young=island_cohort(attraction,collective_walk)
        start=collect(zip(herd.animals.x,herd.animals.z))
        println("attraction=",attraction," collective=",collective_walk)
        flush(stdout)
        trial=measure_cohort(herd,young)
        record=(;seed=WALK_TRIAL.seed,side=DEFAULT_SIDE,day_seconds=DAY,start,mothers=herd.mother,
            timbre=herd.calls.timbre,young,states=Deer.STATES,attraction,collective_walk,trial...)
        write(joinpath(out,"walk-$attraction-$collective_walk.json"),JSON3.write(record))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_walk_trial(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-collective-walk") : first(ARGS))
end
