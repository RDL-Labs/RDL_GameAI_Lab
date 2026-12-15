# The same six animals, world, gut contents and RNG continue across midnight.
include("run.jl")
const TRIAL_DAYS=10

# Connected components under the original distance criterion, after movement.
# A zero label denotes a dead animal. Labels never enter Deer.step!.
function components!(labels,herd)
    for i in eachindex(labels)
        labels[i]=herd.alive[i] ? i : 0
    end
    a=herd.animals
    for (i,j) in PAIRS
        herd.alive[i] && herd.alive[j] && labels[i]!=labels[j] || continue
        Deer.distance(Deer.position(a,i),Deer.position(a,j))<=LINK_DISTANCE || continue
        keep,drop=minmax(labels[i],labels[j])
        for k in eachindex(labels)
            labels[k]==drop && (labels[k]=keep)
        end
    end
    Tuple(labels)
end

pending(herd)=Deer.BODY.yield .* (herd.animals.gut .+ getfield.(herd.rumens,:downstream))

function continuous_trial(herd,days;stimulus_at=disturbance,observe_groups=nothing)
    a=herd.animals
    n=length(START)
    labels=zeros(Int,n)
    previous_group=components!(labels,herd)
    changes=[(tick=0,groups=previous_group)]
    death_tick=zeros(Int,n)
    daily=NamedTuple[]
    for day in 1:days
        initial_energy=copy(a.energy)
        initial_pending=pending(herd)
        initial_grass=copy(a.consumed)
        initial_digested=copy(a.digested)
        initial_counts=copy(a.counts)
        prev_energy=copy(a.energy)
        prev_digest=copy(a.digested)
        prev_grass=copy(a.consumed)
        overflow=zeros(n)
        minimum_energy=copy(a.energy)
        linked=all_grazing=all_quiet=mixed=intake=peer_intake=0
        for _ in 1:DAY
            # The initial 0:4 pulse happens once, never again at daybreak.
            Deer.step!(herd;stimulus=stimulus_at(herd.tick))
            groups=components!(labels,herd)
            observe_groups===nothing || observe_groups(herd,groups)
            if groups!=previous_group
                push!(changes,(tick=herd.tick,groups=groups))
                previous_group=groups
            end
            eating=0
            for i in eachindex(a.energy)
                if !herd.alive[i] && death_tick[i]==0
                    death_tick[i]=herd.tick
                end
                released=(a.digested[i]-prev_digest[i])*Deer.BODY.yield
                overflow[i]+=max(0.,prev_energy[i]+released-Deer.BODY.energy_limit)
                minimum_energy[i]=min(minimum_energy[i],a.energy[i])
                eating+=a.consumed[i]>prev_grass[i]
            end
            copyto!(prev_energy,a.energy)
            copyto!(prev_digest,a.digested)
            copyto!(prev_grass,a.consumed)
            intake+=eating
            peer_intake+=eating*(eating-1)
            all(herd.alive) || continue
            linked+=all(==(1),groups)
            grazing=count(==(H.GRAZE),a.state)
            quiet=count(k->k in (H.REST,Deer.RUMINATE),a.state)
            all_grazing+=grazing==n
            all_quiet+=quiet==n
            mixed+=grazing>0 && quiet>0 && grazing+quiet==n
        end
        w=herd.world
        @assert w.initial+w.grown≈sum(w.grass)+w.eaten && w.eaten≈sum(a.consumed)
        @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
        @assert herd.tick==day*DAY
        grass=a.consumed.-initial_grass
        released=(a.digested.-initial_digested).*Deer.BODY.yield
        spent=initial_energy.+released.-overflow.-a.energy
        remaining=pending(herd)
        net=a.energy.+remaining.-initial_energy.-initial_pending
        @assert isapprox(net,grass.*Deer.BODY.yield.-spent.-overflow;atol=1e-8)
        push!(daily,(;day,alive=count(herd.alive),linked,all_grazing,all_quiet,mixed,
            intake,peer_intake,behavior=vec(sum(a.counts.-initial_counts;dims=1)),
            grass,released,spent,overflow,energy=copy(a.energy),remaining,net,
            minimum_energy,end_groups=previous_group))
    end
    (;daily,changes,death_tick)
end

function run_ten_days(out;side=DEFAULT_SIDE,island=default_island(side))
    mkpath(out)
    println("6 deer, ",side," x ",side,", island=",island,", indexed LW habitat ",first(SEEDS),", seeds ",SEEDS,", ",TRIAL_DAYS,
        " continuous days of ",DAY," s, pulse only at ",PULSE,", bite ",Deer.BODY.bite,
        ", links <= ",LINK_DISTANCE,", no people or other species. Arms ",reverse(ARMS))
    continuous_trial(family(first(SEEDS);side,island),1)
    for arm in reverse(ARMS), seed in SEEDS
        herd=family(seed;bonds=arm.bonds,synchrony=arm.synchrony,side,island)
        measured=@timed continuous_trial(herd,TRIAL_DAYS)
        row=(;seed,side,island,indexed=true,arm=arm.name,bite=Deer.BODY.bite,day_seconds=DAY,seconds=measured.time,
              measured.value...)
        open(joinpath(out,"$(arm.name)-$seed.json"),"w") do io
            JSON3.pretty(io,row)
        end
        final_day=row.daily[end]
        @printf("%s %d %d alive, %.2fs, linked %.2f%%, final energy %.2f to %.2f, deaths %s\n",
            arm.name,seed,final_day.alive,row.seconds,100sum(d.linked for d in row.daily)/herd.tick,
            extrema(final_day.energy)...,string(row.death_tick))
        flush(stdout)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)<=2 || error("usage: ten_days.jl [out_dir [side]]")
    side=length(ARGS)==2 ? parse(Int,ARGS[2]) : DEFAULT_SIDE
    run_ten_days(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-ten-days-$side") : first(ARGS);side)
end
