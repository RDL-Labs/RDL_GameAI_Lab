using Printf
include("fixture.jl")

const ARMS=((name="independent",bonds=false,synchrony=false),
            (name="bonds",bonds=true,synchrony=false),
            (name="synchrony",bonds=true,synchrony=true))
const LINK_DISTANCE=8. # Diagnostic only, transitive spatial links in LW units.
const YOUNG=(5,6)
const TRACE_INTERVAL=60
const PAIRS=[(i,j) for i in eachindex(START) for j in 1:i-1]

function trial(herd,seconds;pulse=true,trace=nothing)
    a=herd.animals
    diameter=mother_gap=0.
    together=graze_pairs=rest_pairs=splits=reunions=complete_ticks=grazing_ticks=0
    intake_ticks=intake_pairs=0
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
                println(trace,join((t,Char('A'+i-1),a.x[i],a.z[i],H.STATES[a.state[i]],
                    a.energy[i],o.nearby,o.direct,o.heard,o.watch,herd.calling[i]),','))
            end
        end
        # Compare spacing and co-activity only while the original six are alive.
        all(herd.alive) || continue
        complete_ticks+=1
        grazing_ticks+=count(==(H.GRAZE),a.state)
        # Count only animals that actually received grass on this tick.
        eating=count(i->a.consumed[i]>previous_intake[i],eachindex(previous_intake))
        intake_ticks+=eating
        intake_pairs+=eating*(eating-1)÷2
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
    @assert vec(sum(a.counts;dims=2)).+inactive==fill(seconds,length(START))
    (;complete_ticks,span=diameter/complete_ticks,mother_gap=mother_gap/(complete_ticks*length(YOUNG)),
      connected=together/complete_ticks,splits,reunions,graze=graze_pairs/(complete_ticks*length(PAIRS)),
      graze_given_graze=2graze_pairs/max(1,grazing_ticks*(length(START)-1)),
      intake_ticks,intake_given_intake=2intake_pairs/max(1,intake_ticks*(length(START)-1)),
      rest=rest_pairs/(complete_ticks*length(PAIRS)),meals=sum(a.consumed),
      min_energy=minimum(a.energy),starved=count(!,herd.alive),
      behavior=vec(sum(a.counts;dims=1)),direct,heard,watched,first_response)
end

function main(out)
    println("LW shared-rod terrain / one family of six / no people, other animals or births")
    println("A-C adults, D yearling, E with B, F with C. No assigned actions or leader.")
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
                println(io,"tick,deer,x,z,state,energy,nearby,direct,heard,peer_alarm,calling")
                @assert trial(build(),DAY;trace=io)==metrics
            end
        end
        extra=findall(.!metrics.direct .& (metrics.first_response.>=0) .& (quiet.first_response.<0))
        push!(rows,(;seed,arm=arm.name,metrics...,quiet=quiet.first_response,extra,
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
            (:span,:mother_gap,:connected,:splits,:reunions,:graze,:graze_given_graze,:intake_given_intake,:rest,:meals,:seconds,:bytes)])
        println("direct ",sum(sum(row.direct) for row in group)," additional indirect ",
            sum(length(row.extra) for row in group)," first seed ",group[1].first_response,
            " quiet ",group[1].quiet," behavior ",group[1].behavior)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    main(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-herd") : only(ARGS))
end
