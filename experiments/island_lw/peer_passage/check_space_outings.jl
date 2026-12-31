using Test
include("space_outing_report.jl")

@testset "Contact is continuous only across a touching joint" begin
    d=reference_space.diameter
    function measure(ranges...)
        frames=[(;paths=[fill((0.,0.),length(xs)),[(r,0.) for r in xs]],
            times=collect(range(0.,1.;length=length(xs))),impacts=[]) for xs in ranges]
        measured_contacts(frames,fill((sight=[3],),length(frames)),("A","B"),d)
    end
    @test measure([1.,d,1.]).contacts==1
    @test measure([1.,d+1e-6,1.]).contacts==0
    held=measure([1.,d],[d,d],[d,1.])
    @test held.contacts==1 && held.pair_seconds==3 && held.impacts==0
    @test only(held.episodes).stop==3
    apart=measure([1.,d,.5],[.5,d,1.])
    @test apart.contacts==apart.pair_seconds==2
    twice=measure([1.,d,.5,d,1.])
    @test twice.contacts==2 && twice.pair_seconds==1
    @test_throws AssertionError measure([1.,d-.01,1.])
end

@testset "Stored outings, matching contacts and returns" begin
    from_raw="--raw" in ARGS
    report=if from_raw
        # Smoke test a completed seed even while the other seeds are running.
        sample=[summarize_outing(first(r.seed for r in reference_outing.runs if r.enabled),m) for m in space_modes]
        JSON3.read(JSON3.write((;runs=sample,seconds=reference_outing.seconds)))
    else
        JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"space_outings.json"))))
    end
    if !from_raw
        @test report.source_sha==reference_outing.source_sha
        @test report.seeds==[r.seed for r in reference_outing.runs if r.enabled]
        @test length(report.runs)==length(report.seeds)*length(space_modes)
        @test Set((r.seed,r.mode) for r in report.runs)==Set((s,m) for s in report.seeds for m in space_modes)
        for m in space_modes
            total=only(r for r in report.totals if r.mode==m)
            @test JSON3.read(JSON3.write(outing_totals(report.runs,m)))==total
        end
    end
    for r in report.runs
        @test r.contacts==length(r.episodes)
        @test r.impacts==length(r.collisions)
        @test all(hit->hit.speed>0 && any(e->e.a==hit.a && e.b==hit.b &&
            e.start<=hit.t<=e.stop,r.episodes),r.collisions)
        @test r.pair_seconds==length(Set((e.a,e.b,t) for e in r.episodes for t in e.start:e.stop))
        @test r.ab_contacts==count(e->(e.a,e.b)==("npc_a","npc_b"),r.episodes)
        @test iszero(r.profiles)==(r.mode=="control")
        @test r.departures==sum(p->length(p.trips),r.people)
        @test r.returns==sum(p->count(t->t.arrival!==nothing,p.trips),r.people)
        @test r.loaded==sum(p->count(t->t.arrival!==nothing && t.load>0,p.trips),r.people)
        @test r.unloaded==sum(p->sum(d->length(d.refs),p.deposits;init=0),r.people)
        @test r.pickups==sum(p->length(p.pickups),r.people)
        @test all(p->all(t->t.arrival===nothing || t.depart<t.arrival<=report.seconds,p.trips),r.people)
        @test Set((x.actor,x.trip.depart) for x in r.follow)==
            Set((p.actor,t.depart) for p in r.people for t in p.trips if t.arrival===nothing)
        @test all(x->x.trip.arrival===nothing || x.trip.arrival>report.seconds,r.follow)
    end
end
