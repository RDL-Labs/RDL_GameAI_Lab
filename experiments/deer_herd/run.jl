using Printf
include("fixture.jl")

const ARMS=((name="independent",bonds=false,synchrony=false),
            (name="bonds",bonds=true,synchrony=false),
            (name="synchrony",bonds=true,synchrony=true))
const LINK_DISTANCE=8. # Diagnostic only, transitive spatial links in LW units.
const TRACE_INTERVAL=60
const LOW_FILL=.01 # Diagnostic: at most 1% full, even with a fractional tail.
const PAIRS=[(i,j) for i in eachindex(START) for j in 1:i-1]

function trial(herd,seconds;pulse=true,trace=nothing)
    a=herd.animals
    diameter=mother_gap=0.
    together=graze_pairs=rest_pairs=splits=reunions=complete_ticks=grazing_ticks=0
    all_grazing=all_quiet=mixed_grazing_quiet=graze_starts=0
    was_grazing=falses(length(START))
    intake_ticks=intake_pairs=0
    chew_ticks=chew_pairs=five_eating=one_chewing=low_ticks=0
    total_fill=peak_fill=0.
    first_split=nothing
    previous_intake=copy(a.consumed)
    inactive=zeros(Int,length(START))
    connected=true
    direct=falses(length(START))
    heard=falses(length(START))
    watched=falses(length(START))
    first_response=fill(-1,length(START))
    parent=collect(eachindex(a.x))
    function root(i)
        while parent[i]!=i
            i=parent[i]
        end
        i
    end
    for t in 0:seconds-1
        observations=Deer.step!(herd;stimulus=pulse ? disturbance(t) : nothing)
        span=0.
        for i in eachindex(a.x)
            parent[i]=i
            if observations[i]===nothing
                inactive[i]+=1
                continue
            end
            if t<WINDOW
                direct[i]|=observations[i].direct
                heard[i]|=observations[i].heard>0
                watched[i]|=observations[i].watch>0
                if first_response[i]<0 && a.state[i] in (H.ALERT,H.FLEE)
                    first_response[i]=t
                end
            end
            if trace!==nothing && (t<WINDOW || t%TRACE_INTERVAL==0)
                o=observations[i]
                rumen=herd.rumens[i]
                println(trace,join((t,Char('A'+i-1),a.x[i],a.z[i],Deer.STATES[a.state[i]],
                    a.energy[i],o.nearby,o.direct,o.heard,o.watch,herd.calling[i],
                    a.gut[i],rumen.fine,rumen.downstream,a.consumed[i]-previous_intake[i]),','))
            end
        end
        # Compare spacing and co-activity only while the original six are alive.
        all(herd.alive) || continue
        complete_ticks+=1
        # Group scans classify visible activity, independently of bite size.
        grazing=count(==(H.GRAZE),a.state)
        quiet=count(state->state in (H.REST,Deer.RUMINATE),a.state)
        grazing_ticks+=grazing
        all_grazing+=grazing==length(START)
        all_quiet+=quiet==length(START)
        mixed_grazing_quiet+=grazing>0 && quiet>0 && grazing+quiet==length(START)
        for i in eachindex(a.state)
            graze_starts+=!was_grazing[i] && a.state[i]==H.GRAZE
            was_grazing[i]=a.state[i]==H.GRAZE
        end
        # Count only animals that actually received grass on this tick.
        eating=count(i->a.consumed[i]>previous_intake[i],eachindex(previous_intake))
        intake_ticks+=eating
        intake_pairs+=eating*(eating-1)÷2
        chewing=count(==(Deer.RUMINATE),a.state)
        chew_ticks+=chewing
        chew_pairs+=chewing*(chewing-1)÷2
        for gut in a.gut
            fullness=gut/Deer.BODY.gut_limit
            total_fill+=fullness
            peak_fill=max(peak_fill,fullness)
            low_ticks+=fullness<=LOW_FILL
        end
        if eating==length(START)-1
            five_eating+=1
            one_chewing+=chewing==1
            if chewing==1 && first_split===nothing
                first_split=(;t,deer=findfirst(==(Deer.RUMINATE),a.state),
                             gut=copy(a.gut),fine=getfield.(herd.rumens,:fine))
            end
        end
        copyto!(previous_intake,a.consumed)
        for (i,j) in PAIRS
            gap=Deer.distance(Deer.position(a,i),Deer.position(a,j))
            span=max(span,gap)
            gap<=LINK_DISTANCE && (parent[root(i)]=root(j))
            graze_pairs+=a.state[i]==a.state[j]==H.GRAZE
            rest_pairs+=a.state[i]==a.state[j]==H.REST
        end
        for i in YOUNG
            mother_gap+=Deer.distance(Deer.position(a,i),Deer.position(a,MOTHERS[i]))
        end
        diameter+=span
        joined=all(i->root(i)==root(1),eachindex(a.x))
        together+=joined
        splits+=connected && !joined
        reunions+=!connected && joined
        connected=joined
    end
    w=herd.world
    @assert w.initial+w.grown≈sum(w.grass)+w.eaten && w.eaten≈sum(a.consumed)
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    @assert vec(sum(a.counts;dims=2)).+inactive==fill(seconds,length(START))
    (;complete_ticks,span=diameter/complete_ticks,mother_gap=mother_gap/(complete_ticks*length(YOUNG)),
      connected=together/complete_ticks,splits,reunions,graze=graze_pairs/(complete_ticks*length(PAIRS)),
      graze_given_graze=2graze_pairs/max(1,grazing_ticks*(length(START)-1)),
      all_grazing,all_quiet,mixed_grazing_quiet,graze_starts,grazing_ticks,
      intake_ticks,intake_given_intake=2intake_pairs/max(1,intake_ticks*(length(START)-1)),
      chew_ticks,chew_given_chew=2chew_pairs/max(1,chew_ticks*(length(START)-1)),
      five_eating,one_chewing,first_split,peak_fill,low_ticks,
      mean_fill=total_fill/(complete_ticks*length(START)),
      rest=rest_pairs/(complete_ticks*length(PAIRS)),meals=sum(a.consumed),
      end_energy=copy(a.energy),min_energy=minimum(a.energy),starved=count(!,herd.alive),
      behavior=vec(sum(a.counts;dims=1)),direct,heard,watched,first_response)
end

function main(out)
    println("LW deer island ",DEFAULT_SIDE," x ",DEFAULT_SIDE," / indexed / one family of six / no people, other animals or births")
    println("A-C adults, D yearling, E with B, F with C. No assigned actions or leader.")
    println("Grass per LW second: intake up to ",Deer.BODY.bite,", rumination up to ",Deer.RUMEN.chew)
    println("Seeds ",SEEDS,", fixed habitat ",first(SEEDS),", day ",DAY,
            " seconds. Pulse ",PULSE," seconds plus paired quiet controls. Arms ",ARMS)
    mkpath(out)
    trial(family(first(SEEDS)),WINDOW)
    rows=NamedTuple[]
    for seed in SEEDS, arm in (isodd(seed) ? ARMS : reverse(ARMS))
        build()=family(seed;bonds=arm.bonds,synchrony=arm.synchrony)
        quiet=trial(build(),WINDOW;pulse=false)
        herd=build()
        # No disk writes or trace generation in the timed interval.
        run=@timed trial(herd,DAY)
        metrics=run.value
        if seed==first(SEEDS)
            open(joinpath(out,arm.name*".csv"),"w") do io
                println(io,"tick,deer,x,z,state,energy,nearby,direct,heard,peer_alarm,calling,gut,fine,downstream,intake")
                @assert trial(build(),DAY;trace=io)==metrics
            end
        end
        extra=findall(.!metrics.direct .& (metrics.first_response.>=0) .& (quiet.first_response.<0))
        push!(rows,(;seed,side=DEFAULT_SIDE,island=H.island_world(herd.world),indexed=true,arm=arm.name,bite=Deer.BODY.bite,metrics...,quiet=quiet.first_response,extra,
                     seconds=run.time,bytes=run.bytes,gc=run.gctime))
        @printf("%d %-12s %6.3fs span %5.2f mother %5.2f joined %6.2f%% pairs G %5.2f%% R %5.2f%% starvation %d\n",
            seed,arm.name,run.time,metrics.span,metrics.mother_gap,100metrics.connected,
            100metrics.graze,100metrics.rest,metrics.starved)
    end
    open(joinpath(out,"summary.json"),"w") do io
        JSON3.pretty(io,rows)
    end
    for arm in ARMS
        group=filter(row->row.arm==arm.name,rows)
        avg(key)=sum(getproperty(row,key) for row in group)/length(group)
        println(arm.name," mean ",[(key,round(avg(key);digits=5)) for key in
            (:span,:mother_gap,:connected,:splits,:reunions,:graze,:graze_given_graze,:intake_given_intake,
             :chew_given_chew,:mean_fill,:peak_fill,:rest,:meals,:seconds,:bytes)])
        println("totals ",[(key,sum(getproperty(row,key) for row in group)) for key in
            (:low_ticks,:intake_ticks,:chew_ticks,:five_eating,:one_chewing,:starved,
             :all_grazing,:all_quiet,:mixed_grazing_quiet,:graze_starts,:grazing_ticks)])
        println("direct ",sum(sum(row.direct) for row in group)," additional indirect ",
            sum(length(row.extra) for row in group)," first seed ",group[1].first_response,
            " quiet ",group[1].quiet," behavior ",group[1].behavior)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    main(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-herd-$DEFAULT_SIDE") : only(ARGS))
end
