include("run.jl")

const HABIT_MODE=only(mode for mode in CONDITIONS if mode.practice && mode.residual)

# Observer labels. No group identity or consensus enters either choice.
function leaning(probabilities)
    maximum(probabilities)<.5 ? :left : minimum(probabilities)>.5 ? :right : :mixed
end
passage_rates(actors)=map(a->snapshot(a,HABIT_MODE).right_probability,actors)
function alignment(rates)
    n=length(RESIDENTS)
    a,b=leaning(rates[1:n]),leaning(rates[n+1:end])
    a==b && return a
    a==:left && b==:right && return :original
    a==:right && b==:left && return :reversed
    :mixed
end

function trained_pairs(config,gap)
    training=config.training
    pool=map(training.seed:training.seed+training.villages-1) do seed
        actors=train_village(training,gap,HABIT_MODE,seed).actors
        (;seed,actors,side=leaning(passage_rates(actors)))
    end
    rng=Xoshiro(config.seed)
    left=shuffle!(rng,filter(group->group.side==:left,pool))
    right=shuffle!(rng,filter(group->group.side==:right,pool))
    pairs=[(;left_seed=l.seed,right_seed=r.seed,schedule=rand(rng,UInt32),
            actors=(l.actors...,r.actors...)) for (l,r) in zip(left,right)]
    counts=(left=length(left),right=length(right),mixed=length(pool)-length(left)-length(right))
    (;counts,pairs)
end

# Each round is a perfect matching. Shuffle seats before each full cycle.
# For occasional contact rotate the outside partners over four cycles.
function meeting_cycle(rng,contact,training,visitors,cycle)
    n=length(RESIDENTS)
    rounds=Vector{Tuple{Int,Int}}[]
    if contact==:all
        seats=randperm(rng,2n)
        for _ in 1:2n-1
            push!(rounds,[(seats[i],seats[2n+1-i]) for i in 1:n])
            insert!(seats,2,pop!(seats))
        end
    elseif contact==:occasional
        for _ in 1:2, match in training.pairs
            push!(rounds,[(i+k,j+k) for k in (0,n) for (i,j) in match])
        end
        push!(rounds,[(i,n+visitors[mod1(i+cycle-1,n)]) for i in 1:n])
    else
        throw(ArgumentError("unknown contact schedule"))
    end
    shuffle!(rng,rounds)
end

function mix_pair(pair,config,gap,contact;extend=false)
    actors=deepcopy(pair.actors) # includes private RNGs and signed forecast ledgers
    n=length(RESIDENTS)
    training=config.training
    rng=Xoshiro(pair.schedule)
    visitors=randperm(rng,n)
    rounds_per_cycle=2n-1
    cycles=extend ? config.cycles*config.extension : config.cycles
    horizon=cycles*rounds_per_cycle
    sample_cycles=(1,2,4,8,16,config.cycles÷4,config.cycles÷2,3*config.cycles÷4,config.cycles,
                   cycles÷4,cycles÷2,3*cycles÷4,cycles)
    cross=within=cross_pass=within_pass=0
    history=NamedTuple[]
    residents=map(a->snapshot(a,HABIT_MODE),actors)
    push!(history,(;t=0,cross,within,cross_pass,within_pass,residents))
    first_agreement=nothing
    stable_from=nothing
    side=:mixed
    t=0
    for cycle in 1:cycles
        for match in meeting_cycle(rng,contact,training,visitors,cycle)
            t+=1
            for (i,j) in match
                attempt=encounter!(actors[i],actors[j],HABIT_MODE,training.encounters+t,gap,training.offset)
                if (i<=n)!=(j<=n)
                    cross+=1
                    cross_pass+=attempt.motion.passed
                else
                    within+=1
                    within_pass+=attempt.motion.passed
                end
            end
            current=leaning(passage_rates(actors))
            if current!=side
                stable_from=current==:mixed ? nothing : t
                if current!=:mixed && first_agreement===nothing
                    first_agreement=(;t,side=current)
                end
                side=current
            end
        end
        if cycle in sample_cycles
            residents=map(a->snapshot(a,HABIT_MODE),actors)
            @assert all(r->r.left+r.right==training.encounters+t,residents)
            push!(history,(;t,cross,within,cross_pass,within_pass,residents))
            cross=within=cross_pass=within_pass=0
        end
    end
    @assert t==horizon && all(a->a.loop.sequence==training.encounters+t &&
        a.loop.trial===nothing && a.loop.H==0 && isempty(a.loop.credit_path),actors)
    before,after=history[end-1].residents,history[end].residents
    actual=map((a,b)->(b.right-a.right)/(horizon-history[end-1].t),before,after)
    rates=passage_rates(actors)
    (;left_seed=pair.left_seed,right_seed=pair.right_seed,schedule=pair.schedule,
      first_agreement,stable_from,side,actual,rates,history)
end

function mix_checkpoint(runs,index)
    rows=[run.history[index] for run in runs]
    rates=[map(r->r.right_probability,row.residents) for row in rows]
    sides=leaning.(rates)
    left=count(==(:left),sides)
    right=count(==(:right),sides)
    split=alignment.(rates)
    (;t=first(rows).t,left,right,mixed=length(rows)-left-right,
       original=count(==(:original),split),reversed=count(==(:reversed),split),
       cross=sum(row.cross for row in rows),cross_pass=sum(row.cross_pass for row in rows),
       within=sum(row.within for row in rows),within_pass=sum(row.within_pass for row in rows))
end

function member_report(r)
    final=r.history[end]
    interval=(;from=r.history[end-1].t+1,to=final.t,final.cross,final.cross_pass,
              final.within,final.within_pass)
    (;r.left_seed,r.right_seed,r.schedule,r.first_agreement,r.stable_from,
      r.side,alignment=alignment(r.rates),r.rates,r.actual,interval)
end

function contact_summary(pairs,config,gap,contact)
    runs=[mix_pair(pair,config,gap,contact) for pair in pairs]
    progression=[mix_checkpoint(runs,i) for i in eachindex(first(runs).history)]
    stable=[run.stable_from for run in runs if run.stable_from!==nothing]
    decided=count(run->run.first_agreement!==nothing,runs)
    persistent=count(t->t<=progression[end-1].t+1,stable)
    same_actions=count(run->run.side!=:mixed && run.side==leaning(run.actual),runs)
    summary=(;decided,persistent,same_actions,
        median_stable_from=isempty(stable) ? nothing : median(stable))
    members=member_report.(runs)
    reversed_example=findfirst(m->m.alignment==:reversed,members)
    reversal=isnothing(reversed_example) ? nothing :
        (;index=reversed_example,history=runs[reversed_example].history)
    # No early stop on a temporary agreement. Check the identical 840-round
    # prefix before using the extra rounds as a conditional follow-up.
    extension=map(findall(r->r.side==:mixed,runs)) do index
        extended=mix_pair(pairs[index],config,gap,contact;extend=true)
        prefix=length(progression)
        @assert extended.history[1:prefix]==runs[index].history
        member_report(extended)
    end
    (;contact,progression,summary,members,example=first(runs).history,reversal,extension)
end

function mixing_main()
    config=configured_peer_mixing(BODY_ACTION;enabled=true)
    gap=initial_gap(config.training.sec)
    println("Local only | symmetric gap=",gap,", radius=",HUMAN_COLLISION_RADIUS,
        " | left/right only, no override or communication | ",config," | ",HABIT_MODE)
    println("Pretrain 4+4, carry RNG, H and practice. All peers vs occasional (1 outside in 7).")
    pool=trained_pairs(config,gap)
    println("Initial groups ",pool.counts,"; independent pairs ",length(pool.pairs))
    conditions=map(config.contacts) do contact
        row=contact_summary(pool.pairs,config,gap,contact)
        println(contact," ",row.summary)
        foreach(println,row.progression)
        println("Previously mixed at extended endpoint ",map(m->m.alignment,row.extension))
        row
    end
    output=normpath(joinpath(@__DIR__,"../../../outputs/peer-passage"))
    mkpath(output)
    report=(;config,gap,radius=HUMAN_COLLISION_RADIUS,mode=HABIT_MODE,julia=string(VERSION),
        initial=pool.counts,conditions)
    write(joinpath(output,"mixing.json"),JSON3.write(report)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    mixing_main()
end
