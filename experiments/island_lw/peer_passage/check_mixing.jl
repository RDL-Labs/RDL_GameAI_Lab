using Test
include("mixing.jl")

@testset "Pairings preserve equal contact and rounds" begin
    @test configured_peer_mixing(BODY_ACTION)===nothing
    config=configured_peer_mixing(BODY_ACTION;enabled=true)
    n=length(RESIDENTS)
    for contact in config.contacts
        rng=Xoshiro(config.seed)
        visitors=randperm(rng,n)
        counts=zeros(Int,2n,2n)
        rounds=[meeting_cycle(rng,contact,config.training,visitors,k) for k in 1:config.cycles]
        @test all(block->length(block)==2n-1,rounds)
        @test all(match->sort(collect(Iterators.flatten(match)))==collect(1:2n),
                  Iterators.flatten(rounds))
        for block in rounds, match in block, (i,j) in match
            counts[i,j]+=1
            counts[j,i]+=1
        end
        inner=contact==:all ? config.cycles : 2*config.cycles
        outer=contact==:all ? config.cycles : config.cycles÷n
        @test all(counts[i,j]==(i==j ? 0 : (i<=n)==(j<=n) ? inner : outer)
                  for i in 1:2n,j in 1:2n)
    end
    @test leaning((.5,.8))==:mixed
    @test alignment((fill(.1,n)...,fill(.9,n)...))==:original
    @test alignment((fill(.9,n)...,fill(.1,n)...))==:reversed
end

@testset "Replay trained villages without resetting habits or streams" begin
    config=configured_peer_mixing(BODY_ACTION;enabled=true)
    gap=initial_gap(config.training.sec)
    pool=trained_pairs(config,gap)
    saved=JSON3.read(read(joinpath(@__DIR__,"result.json"),String))
    training=only(row for row in saved.conditions if row.mode.name==HABIT_MODE.name)
    @test pool.counts.left==training.progression[end].left
    @test pool.counts.right==training.progression[end].right
    ids=[seed for p in pool.pairs for seed in (p.left_seed,p.right_seed)]
    @test length(unique(ids))==length(ids)==2*min(pool.counts.left,pool.counts.right)
    for pair in pool.pairs
        rates=passage_rates(pair.actors)
        @test alignment(rates)==:original
        for (seed,group) in ((pair.left_seed,rates[1:4]),(pair.right_seed,rates[5:8]))
            @test mean(group)≈only(row.next_right for row in training.villages if row.seed==seed)
        end
    end
    pair=first(pool.pairs)
    state(actors)=map(a->(snapshot(a,HABIT_MODE),loop_snapshot(a.loop),copy(a.loop.rng)),actors)
    initial=state(pair.actors)
    for contact in config.contacts
        run=mix_pair(pair,config,gap,contact)
        @test initial==state(pair.actors)
        @test run==mix_pair(pair,config,gap,contact)
        @test run.history[1].residents==map(first,initial)
        @test run.history[end].t==config.cycles*7
        @test run.side==leaning(run.rates)
        @test (run.stable_from===nothing)==(run.side==:mixed)
        interval=member_report(run).interval
        @test interval.cross+interval.within==4*(interval.to-interval.from+1)
        for (a,b) in zip(run.history,run.history[2:end])
            @test b.cross+b.within==4*(b.t-a.t)
            @test 2*(b.cross_pass+b.within_pass)==sum(r.passed for r in b.residents)-
                sum(r.passed for r in a.residents)
        end
    end
end
