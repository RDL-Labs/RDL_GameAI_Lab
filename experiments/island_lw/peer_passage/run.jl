using JSON3, Statistics
include("passage.jl")

const CONDITIONS=(
    (name="neutral", practice=false,residual=false),
    (name="practice",practice=true,residual=false),
    (name="H",       practice=false,residual=true),
    (name="both",    practice=true,residual=true))
const RESIDENTS=("A","B","C","D")

function initial_gap(sec)
    # Only the pre-action separation is imported. In particular, do not
    # infer a heading from the residents' next positions.
    recording=read(joinpath(@__DIR__,"../../../gui-p5/village/recorded.js"),String)
    track=split(recording,"const villageReturnRecording = [";limit=2)[2]
    frame=JSON3.read(rstrip(strip(split(strip(track),'\n')[sec+1]),','))
    @assert frame.sec==sec && frame.sight[4]==3 && frame.actions[2:3]==["walk","walk"]
    hypot((frame.positions[2].-frame.positions[3])...)
end

function snapshot(actor,mode)
    left,right=actor.experience["left"],actor.experience["right"]
    pressure(side)=haskey(actor.loop.methods,side) ? actor.loop.methods[side].H : 0.
    side_index=findfirst(==("right"),actor.sides)
    probability=method_distribution(actor.loop,side_candidates(actor,mode))[side_index]
    (;right_probability=probability,left=left.executed,right=right.executed,
      passed=left.passed+right.passed,left_H=pressure("left"),right_H=pressure("right"))
end

function train_village(config,gap,mode,seed)
    # Paired controls use the same match order and one private random
    # stream per resident. No direction is assigned by name or by seed.
    schedule=Xoshiro(seed)
    actors=map(_->walker(rand(schedule,UInt64),config.sides),RESIDENTS)
    rounds=collect(config.pairs)
    n=config.encounters
    @assert n%length(rounds)==0 && n%2==0
    history=NamedTuple[]
    checkpoints=(0,1,3,12,30,60,n÷2,n)
    for t in 0:n
        if t>0
            slot=mod1(t,length(rounds))
            slot==1 && shuffle!(schedule,rounds)
            for (i,j) in rounds[slot]
                encounter!(actors[i],actors[j],mode,t,gap,config.offset)
            end
        end
        if t in checkpoints
            residents=map(actor->snapshot(actor,mode),actors)
            @assert all(r->r.left+r.right==t,residents)
            push!(history,(;t,residents))
        end
    end
    @assert all(a->a.loop.trial===nothing && a.loop.H==0 && isempty(a.loop.credit_path) &&
                   all(node->node.reward==0,values(a.loop.methods)),actors)
    (;actors,history)
end

function village(config,gap,mode,seed)
    history=train_village(config,gap,mode,seed).history
    n=config.encounters
    halfway=only(row.residents for row in history if row.t==n÷2)
    final=history[end].residents
    # Pick the more used side from the first half only. Score a tie as
    # half, without consuming a draw or dropping an undecided resident.
    repeat_share=map(halfway,final) do early,late
        right_rate=(late.right-early.right)/(n÷2)
        early.right==early.left ? .5 : early.right>early.left ? right_rate : 1-right_rate
    end
    rates=map(r->r.right_probability,final)
    totals=(right_share=mean(r.right/n for r in final),next_right=mean(rates),
        mean_bias=mean(abs(p-.5) for p in rates),within_sd=std(collect(rates);corrected=false),
        repeat_share=mean(repeat_share),unanimous=Int(minimum(rates)>.5 || maximum(rates)<.5),
        first_pass=mean(r.passed/(n÷2) for r in halfway),
        late_pass=mean((r.passed-e.passed)/(n÷2) for (r,e) in zip(final,halfway)))
    (;seed,totals,history)
end

# Inspect agreement within each independent run before averaging across runs.
# A mean near 1/2 can otherwise describe both no habit and opposite conventions.
function population_checkpoint(runs,idx)
    t=runs[1].history[idx].t
    groups=[map(r->r.right_probability,run.history[idx].residents) for run in runs]
    left=count(g->maximum(g)<.5,groups)
    right=count(g->minimum(g)>.5,groups)
    weakest=mean(max(minimum(g),1-maximum(g)) for g in groups)
    spread=mean(std(collect(g);corrected=false) for g in groups)
    (;t,left,right,mixed_or_tied=length(runs)-left-right,weakest,spread)
end

function compare_villages(config,gap)
    map(CONDITIONS) do mode
        runs=[village(config,gap,mode,config.seed+i) for i in 0:config.villages-1]
        metrics=keys(first(runs).totals)
        averages=NamedTuple{metrics}(map(k->mean(getproperty(r.totals,k) for r in runs),metrics))
        progression=[population_checkpoint(runs,i) for i in eachindex(first(runs).history)]
        (;mode,averages,progression,example=first(runs).history,
          villages=[(;r.seed,r.totals...) for r in runs])
    end
end

function main()
    config=configured_peer_passage(BODY_ACTION;enabled=true)
    gap=initial_gap(config.sec)
    println("B/C return, LW gap=",gap,", radius=",HUMAN_COLLISION_RADIUS,
        " | symmetric face-to-face reset, two sides only, equal step cost, no reward or lateral_side")
    println("A-D, independent streams, matched schedules | ",config," | ",CONDITIONS)
    conditions=compare_villages(config,gap)
    for row in conditions
        println(row.mode.name," ",row.averages," ",last(row.progression))
    end
    for row in last(conditions).example
        println(row.t," -> P(right) ",map(r->round(r.right_probability;digits=3),row.residents))
    end
    output=normpath(joinpath(@__DIR__,"../../../outputs/peer-passage"))
    mkpath(output)
    report=(;config,gap,radius=HUMAN_COLLISION_RADIUS,residents=RESIDENTS,
             julia=string(VERSION),conditions)
    write(joinpath(output,"result.json"),JSON3.write(report)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    main()
end
