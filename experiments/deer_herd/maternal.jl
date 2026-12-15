# Matched replay of the habitat experiment. All measurements are for the
# observer; the mother only gets her usual pre-movement visual observations.
include("habitats.jl")

function maternal_trial(herd,seed,condition,out;stimulus_at=disturbance)
    young_count=length(YOUNG)
    last_seen=fill(-1,young_count)
    last_miss=fill(-3,young_count)
    identified=zeros(Int,young_count)
    repeated=zeros(Int,young_count)
    missed=zeros(Int,young_count)
    recovered=zeros(Int,young_count)
    unseen_seconds=zeros(Int,young_count)
    gaze_changes=zeros(Int,young_count)
    previous_gaze=copy(herd.gaze)
    pair_distance=zeros(young_count)
    nearby=zeros(Int,young_count)
    same_split=zeros(Int,young_count)
    histogram=zeros(Int,3,length(START))
    function sample(h,groups)
        record_sizes!(histogram,h,groups)
        t=h.tick-1  # step! just advanced the clock
        for (k,child) in enumerate(YOUNG)
            mother=MOTHERS[child]
            trace=only(h.attention[mother].young)
            @assert trace.child==child
            if trace.seen_tick==t
                identified[k]+=1
                if last_seen[k]>=0 && 1<t-last_seen[k]<=Deer.HERD.memory_seconds
                    recovered[k]+=1
                    unseen_seconds[k]+=t-last_seen[k]-1
                end
                last_seen[k]=t
            elseif last_seen[k]>=0 && last_seen[k]==t-1
                missed[k]+=1
                repeated[k]+=last_miss[k]==t-2
                last_miss[k]=t
            end
            # Same heading and turn limit, omitting only this tick's bias.
            scan=h.animals.heading[mother]+Deer.SENSE.scan_amplitude*sin(t/Deer.SENSE.scan_period+mother)
            ordinary=Deer.P.turn_gaze(previous_gaze[mother],scan)
            gaze_changes[k]+=h.gaze[mother]!=ordinary
            previous_gaze[mother]=h.gaze[mother]
            gap=Deer.distance(Deer.position(h.animals,child),Deer.position(h.animals,mother))
            pair_distance[k]+=gap
            nearby[k]+=gap<=Deer.HERD.companion_gap
            same_split[k]+=!all(==(1),groups) && groups[child]==groups[mother]
        end
    end
    trial=continuous_trial(herd,TRIAL_DAYS;stimulus_at,observe_groups=sample)
    @assert all(herd.alive) && sum(histogram)==length(START)*herd.tick
    @assert all(recovered.<=missed)
    hist=(forest=histogram[1,:],grassland=histogram[2,:],other=histogram[3,:])
    kin=(;identified,missed,repeated,recovered,unseen_seconds,gaze_changes,pair_distance,nearby,same_split)
    row=(;seed,condition,weight=herd.young_gaze_weight,day_seconds=DAY,hist,kin,trial...)
    open(joinpath(out,"$condition-$seed.json"),"w") do io
        JSON3.pretty(io,row)
    end
    println(condition," ",seed," weight ",row.weight," reidentified ",sum(recovered),"/",
            sum(missed)," gaze changes ",sum(gaze_changes)," linked ",sum(d.linked for d in row.daily))
    flush(stdout)
    row
end

function maternal_control(herd,seed,condition,out,baseline;stimulus_at=disturbance)
    herd.young_gaze_weight=0.
    row=maternal_trial(herd,seed,condition,out;stimulus_at)
    @assert all(iszero,row.kin.gaze_changes)
    if baseline!==nothing
        old=JSON3.read(read(joinpath(baseline,"$condition-$seed.json")))
        replay=JSON3.read(JSON3.write(row))
        @assert all(k->old[k]==replay[k],(:hist,:daily,:changes,:death_tick))
    end
end

function maternal_summary(out)
    for name in ("mixed",map(arm->arm.name,PLOT_ARMS)...)
        rows=[JSON3.read(read(joinpath(out,"$name-$seed.json"))) for seed in SEEDS]
        samples=length(YOUNG)*length(rows)*DAY*TRIAL_DAYS
        total(key)=sum(sum(row.kin[key]) for row in rows)
        together=partition_times(rows).together
        println(name," ",(;distance=total(:pair_distance)/samples,near=total(:nearby)/samples,
                sight=total(:identified)/samples,missed=total(:missed),repeated=total(:repeated),
                recovered=total(:recovered),gaze_changes=total(:gaze_changes)/samples,
                same_group=(length(YOUNG)*together+total(:same_split))/samples))
    end
end

function maternal_trials(out;baseline=nothing)
    mkpath(out)
    controls=joinpath(out,"control")
    mkpath(controls)
    println("6 deer, young ",YOUNG,", bonds and synchrony, ",TRIAL_DAYS," days, seeds ",SEEDS,
            ", pulse ",PULSE,", gaze ",Deer.HERD.young_gaze_weight,", memory ",Deer.HERD.memory_seconds,
            " LW s, original map and plots ",PLOT_ARMS,", replay controls ",baseline)
    for arm in PLOT_ARMS, seed in SEEDS
        trees=plot_trees(seed)
        maternal_trial(plot_family(seed,arm,trees),seed,arm.name,out;stimulus_at=plot_pulse)
        maternal_control(plot_family(seed,arm,trees),seed,arm.name,controls,baseline;stimulus_at=plot_pulse)
    end
    for seed in SEEDS
        maternal_trial(family(seed;side=ORIGINAL_SIDE),seed,"mixed",out)
        maternal_control(family(seed;side=ORIGINAL_SIDE),seed,"mixed",controls,baseline)
    end
    for dir in (controls,out)
        println(dir)
        habitat_summary(dir)
        maternal_summary(dir)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-maternal-smooth-10d") : first(ARGS)
    maternal_trials(out;baseline=length(ARGS)>=2 ? ARGS[2] : nothing)
end
