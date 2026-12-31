using Test
include("trust_outing_report.jl")
include("../../../src/lw/configured_paths/passage_probe.jl")

const reports_dir=get(ARGS,1,@__DIR__)
const field_report=JSON3.read(read(joinpath(reports_dir,"trust_outings.json")))
const replay_report=JSON3.read(read(joinpath(reports_dir,"trust_replay.json")))

@testset "Same six four-house outings and directed evidence" begin
    r=field_report
    @test configured_passage_outing(:learned)===nothing
    @test configured_passage_replay(nothing,:learned)===nothing
    @test r.source_sha==reference_outing.source_sha==replay_report.source_sha
    @test r.seeds==[x.seed for x in reference_outing.runs if x.enabled]
    @test r.seconds==reference_outing.seconds
    @test length(r.runs)==length(r.seeds)*length(trust_modes)
    @test Set((s.seed,s.mode) for s in r.runs)==Set((seed,m) for seed in r.seeds for m in trust_modes)
    for mode in trust_modes
        saved=only(row for row in r.totals if row.mode==mode)
        @test JSON3.read(JSON3.write(trust_totals(r.runs,mode)))==saved
    end
    for sample in r.runs
        @test sample.contacts==length(sample.episodes)
        @test sample.recontacts==sample.contacts-length(Set((e.a,e.b) for e in sample.episodes))
        @test length(sample.views)==length(sample.collisions)==sample.impacts
        @test all(h->any(e->h.a==e.a && h.b==e.b && e.start<=h.t<=e.stop,sample.episodes),sample.collisions)
        @test allunique((e.t,e.actor) for e in sample.receipt_audit)
        @test sample.departures==sum(p->length(p.trips),sample.people)
        @test sample.returns==sum(p->count(t->t.arrival!==nothing,p.trips),sample.people)
        @test sample.unloaded==sum(p->sum(d->length(d.refs),p.deposits;init=0),sample.people)
        for e in sample.receipt_audit
            @test e.recall===nothing || (e.recall.t>e.t && e.recall.actor==e.actor && e.recall.other==e.other)
            @test (e.evidence=="touch")==!isempty(e.peers)
            @test !e.masked || (sample.mode=="clear_only" && !e.learned)
            e.learned || continue
            @test e.other!==nothing && e.after.samples==e.before.samples+1
            @test (e.after.estimated>e.before.estimated)==(e.evidence=="touch")
            @test e.after.margin==(sample.mode=="neutral" ? r.margin : e.after.estimated)
        end
    end
    @test all(p->p.changed===nothing || (p.first_touch!==nothing && p.changed>p.first_touch),r.comparisons)
end

@testset "Matched replay after the same physical contact" begin
    for seed in unique(s.seed for s in replay_report.runs)
        control,learned=[only(s for s in replay_report.runs if s.seed==seed && s.mode==m)
            for m in ("clear_only","learned")]
        @test first(control.hits)==first(learned.hits)==control.t==learned.t
        @test first(control.episodes).start==first(learned.episodes).start==control.t
        @test control.views[1:2]==learned.views[1:2]
        @test all(e->!e.learned || e.evidence!="touch",control.observations)
        for e in learned.observations
            e.evidence=="touch" || continue
            seen=only(v for v in learned.views if v.actor==e.actor && v.k==e.t)
            @test seen.evidence=="touch"
            @test e.learned==(length(seen.visible)==1 && seen.visible==seen.near)
            e.learned || continue
            @test only(seen.visible)==e.other
            @test e.after.margin>e.before.margin
            next_read=findfirst(s->s.t>e.t && s.actor==e.actor && s.other==e.other,learned.steps)
            @test next_read!==nothing && learned.steps[next_read].margin==e.after.margin
        end
    end
end
