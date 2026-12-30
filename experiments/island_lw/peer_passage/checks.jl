using Test
include("run.jl")

@testset "Two moving discs, body-relative left and right" begin
    @test configured_peer_passage(BODY_ACTION)===nothing
    cfg=configured_peer_passage(BODY_ACTION;enabled=true)
    gap=initial_gap(cfg.sec)
    @test gap≈.8780825090681628
    for side in cfg.sides
        parallel=pass_motion(gap,cfg.offset,side,side)
        @test parallel.passed && parallel.first_x≈-parallel.second_x
        @test parallel.closest>2HUMAN_COLLISION_RADIUS
        other=side=="left" ? "right" : "left"
        contact=pass_motion(gap,cfg.offset,side,other)
        @test !contact.passed && contact.first_x≈contact.second_x
        @test contact.closest≈2HUMAN_COLLISION_RADIUS
        @test 0<contact.travel<parallel.travel/2
        @test gap*(1-abs(contact.first_x)/cfg.offset)≈contact.closest
        # The world checks geometry, not a hardcoded equality of the choices.
        @test !pass_motion(gap,HUMAN_COLLISION_RADIUS,side,side).passed
    end
end

@testset "Execution support, local forecast and actor isolation" begin
    cfg=configured_peer_passage(BODY_ACTION;enabled=true)
    neutral,practice,pressure,both=CONDITIONS
    gap=initial_gap(cfg.sec)
    actor=walker(cfg.seed,cfg.sides)
    for mode in CONDITIONS
        @test snapshot(actor,mode).right_probability==.5
    end
    attempt=choose_side!(actor,both,1)
    other=attempt.side=="right" ? "left" : "right"
    @test attempt.expected==.5
    @test all(e->e.executed==0,values(actor.experience))
    contact=pass_motion(gap,cfg.offset,attempt.side,other)
    @test finish_side!(actor,both,attempt,contact)
    @test !finish_side!(actor,both,attempt,contact)
    @test actor.experience[attempt.side].executed==1
    @test actor.experience[attempt.side].passed==0
    @test actor.experience[other].executed==0
    @test actor.loop.methods[attempt.side].H==.5
    @test actor.loop.methods[other].H==actor.loop.H==0
    @test all(n->n.reward==0,values(actor.loop.methods))
    selected=findfirst(==(attempt.side),cfg.sides)
    function probability(mode)
        method_distribution(actor.loop,side_candidates(actor,mode))[selected]
    end
    @test .5<probability(both)<2/3
    @test probability(pressure)<.5
    blocked=pass_motion(2HUMAN_COLLISION_RADIUS,cfg.offset,"left","left")
    before=snapshot(actor,both)
    cancelled=choose_side!(actor,both,2)
    @test !finish_side!(actor,both,cancelled,blocked)
    @test actor.loop.trial===nothing && before==snapshot(actor,both)
    for mode in CONDITIONS
        a=walker(cfg.seed,cfg.sides)
        b=walker(cfg.seed+1,cfg.sides)
        first_attempt=choose_side!(a,mode,1)
        @test first_attempt.side==attempt.side
        @test finish_side!(a,mode,first_attempt,contact)
        @test snapshot(b,mode).right_probability==.5
        @test all(n->n.executed==0,values(b.experience))
        if !mode.residual
            @test a.loop.methods[attempt.side].H==0
            @test method_distribution(a.loop,side_candidates(a,mode))[selected]≈(mode.practice ? 2/3 : .5)
        end
    end
end

@testset "Matched repetitions, no assigned side or shared credit" begin
    cfg=configured_peer_passage(BODY_ACTION;enabled=true)
    gap=initial_gap(cfg.sec)
    @test sort([pair for match in cfg.pairs for pair in match])==
          [(i,j) for i in 1:4 for j in 1:4 if i<j]
    @test all(match->sort(collect(Iterators.flatten(match)))==collect(1:4),cfg.pairs)
    for mode in CONDITIONS
        trial=village(cfg,gap,mode,cfg.seed)
        @test trial==village(cfg,gap,mode,cfg.seed)
        mirror=village(merge(cfg,(sides=reverse(cfg.sides),)),gap,mode,cfg.seed)
        for (row,reversed_row) in zip(trial.history,mirror.history)
            @test iseven(sum(r.passed for r in row.residents))
            @test all(r->0<=r.passed<=row.t,row.residents)
            @test all(r.left==m.right && r.right==m.left && r.passed==m.passed &&
                      r.left_H==m.right_H && r.right_H==m.left_H &&
                      r.right_probability+m.right_probability≈1.
                      for (r,m) in zip(row.residents,reversed_row.residents))
            if !mode.residual
                for r in row.residents
                    @test r.right_probability≈(mode.practice ? (1+r.right)/(2+row.t) : .5)
                end
            end
        end
    end
end
