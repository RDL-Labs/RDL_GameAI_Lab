using Test
include("continuity.jl")

# The clear-path test gets the precomputed central gap and coverage only,
# not depth pixels or labels.
function clear_example()
    trace=JSON3.read(read(joinpath(@__DIR__,"../../../gui-p5/village/eyes-sample.json"),String))
    b3=only(s for s in trace.scenes if s.actor=="B" && s.trial=="return" && s.sec==3)
    high=only(im for im in b3.images if im.width==128)
    center=only(findall(iszero,trace.lens.angles))
    (;front=high.first[center],reach=trace.lens.reach)
end

function test_continuation(clear,b5,rules)
    calls=PassageCalls()
    # One drawing unit of already selected walking, not a new review interval.
    same=(enrolled=true,reconsider=false)
    probe=review_segment(clear,rules.walk,rules.walk,rules,calls;same...)
    @testset "Straight motion before planning" begin
        @test probe.status===:continue && probe.report===nothing
        @test rules.walk < clear.front < clear.reach
        @test review_segment(clear,rules.walk,rules.walk,rules,calls;enrolled=false,reconsider=false).status===:reconsider
        @test review_segment(clear,rules.walk,rules.walk,rules,calls;enrolled=true,reconsider=true).status===:reconsider
        for gap in (missing,nothing,NaN,Inf,-1.,clear.reach+1)
            @test review_segment((front=gap,reach=clear.reach),rules.walk,rules.walk,rules,calls;same...).status===:observe
        end
        @test review_segment(clear,clear.reach,rules.walk,rules,calls;same...).status===:observe
        @test configured_passage_review(b5.front,b5.reach,b5.front;same...)===:inspect
        incomplete=PassageCalls()
        no_depth=(front=b5.front,reach=b5.reach,radius=b5.radius,pixels=[])
        @test review_segment(no_depth,TEST.goal,rules.walk,rules,incomplete;same...).status===:observe
        @test (incomplete.inspections,incomplete.comparisons,incomplete.estimates)==(1,0,0)
        @test review_segment(b5,rules.run,rules.run,rules,incomplete;goal=rules.run,same...).status===:observe
        @test (calls.inspections,calls.comparisons,calls.estimates)==(0,0,0)
    end
    (;sec=3,clear.front,segment=rules.walk,probe.status,calls)
end

function compare_entry(input,baseline,rules,gait;segment=TEST.goal)
    calls=PassageCalls()
    entry=getproperty(rules,gait)
    result=review_segment(input,segment,entry,rules,calls;enrolled=true,reconsider=false)
    @test result.status===:compare
    @test (calls.inspections,calls.comparisons,calls.estimates)==(1,1,5)
    report=result.report
    @test sum(o.count for o in report.options)==TEST.repetitions
    @test sum(o.probability for o in report.options)≈1.
    @test sum(o.count for o in report.options[4:5])/TEST.repetitions ≈ report.detour atol=.04
    for (o,b) in zip(report.options,baseline.options)
        @test o.key==b.key && o.points==b.points
        @test (o.seconds,o.energy,o.success,o.progress_loss)==(b.seconds,b.energy,b.success,b.progress_loss)
        @test o.change.cost>=0 && o.total_energy≈b.energy+o.change.cost
        @test o.score≈b.score-o.change.cost
        if iszero(rules.weight)
            @test o.count==b.count && o.probability≈b.probability
        end
    end
    println("weight=",rules.weight," ",gait," detour=",round(report.detour;digits=4),
            "  counts=",join([o.count for o in report.options],"/"),
            "  changes=",round.([o.change.cost for o in report.options];digits=3))
    (;gait,entry,segment,result.status,rules.weight,calls,report.cross,report.detour,report.options)
end

function main()
    rules=configured_passage_motion(BODY_ACTION)
    println("B return 3s / 5s | existing plan, no interruptions | opt-in local only")
    println("B3 walk 1; B5 segment ",TEST.goal," | velocity ratios ",rules)
    println("seed ",TEST.seed," draws per comparison ",TEST.repetitions,
            " | no learning | constant travel/time/risk | transition weights x0, x0.5, x1, x2")
    input=JSON3.read(read(joinpath(@__DIR__,"b5.json"),String))
    @assert input.scene.trial=="return" && input.scene.actor=="B" && input.scene.sec==5
    clear=test_continuation(clear_example(),input,rules)
    println("B3 ",clear)
    println("B5 additional control: one motion tick of existing commitment per entry speed")
    obstacle=observe_barrier(input.pixels,input.radius,TEST.goal)
    base=compare_passage(obstacle,input.radius,"B5")
    rows=NamedTuple[]
    walk_calls=PassageCalls()
    short=review_segment(input,rules.walk,rules.walk,rules,walk_calls;enrolled=true,reconsider=false)
    fast=compare_entry(input,base,rules,:run;segment=rules.run)
    one_tick=(walk=(segment=rules.walk,status=short.status,calls=walk_calls),
              run=(segment=fast.segment,status=fast.status,calls=fast.calls))
    println("B5 one tick ",one_tick)
    @testset "B5 entry velocities, direction and resumption" begin
        @test short.status===:continue && short.report===nothing
        @test (walk_calls.inspections,walk_calls.comparisons,walk_calls.estimates)==(0,0,0)
        @test turn_effort([(0.,0.),(0.,1.),(0.,3.)],rules.run,rules.run)==0
        @test turn_effort([(0.,0.),(1.,0.)],rules.walk,rules.walk)==4.
        @test turn_effort([(0.,0.),(-1.,0.)],rules.walk,rules.walk)==4.
        @test turn_effort([(0.,0.),(1.,0.)],rules.run,rules.run)==4rules.run^2
        for factor in (0.,.5,1.,2.), gait in (:walk,:run)
            cfg=merge(rules,(weight=rules.weight*factor,))
            push!(rows,compare_entry(input,base,cfg,gait))
        end
        walk,run=filter(r->r.weight==rules.weight,rows)
        @test run.options==fast.options
        @test walk.options[1].change.cost==run.options[2].change.cost==0
        @test walk.options[2].change.cost≈run.options[1].change.cost
        for o in run.options[4:5]
            @test o.change.cost<=rules.weight*turn_effort(o.points,rules.run,rules.run)
            @test o.change.cost<=rules.weight*turn_effort(o.points,rules.run,rules.walk)
        end
    end
    out=normpath(joinpath(@__DIR__,"../../../outputs/log-b5"))
    mkpath(out)
    write(joinpath(out,"continuity.json"),JSON3.write((;rules,clear,one_tick,sec=5,input.front,
        segment=TEST.goal,TEST.seed,TEST.repetitions,rows))*"\n")
end
main()
