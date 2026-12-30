using Test
include("encounter_metrics.jl")

@testset "Swept pair contact independent of decisions" begin
    pair(xs...)=encounter_metrics([[(0.,0.),(x,0.)] for x in xs],("A","B"),.4)
    @test pair(1.,2.).pair_seconds==0
    # A crossing in each second, with separation at the intervening frame.
    cross=pair(1.,-1.,1.)
    @test cross.pair_seconds==2
    @test [e.start for e in cross.episodes]==[1,2]
    @test all(e->e.start==e.stop && e.movers==1 && e.closest==0,cross.episodes)
    # Touch at a tick boundary counts in both closed intervals but once overall.
    tangent=pair(1.,.4,1.)
    @test tangent.pair_seconds==2
    @test only(tangent.episodes).closest==.4
    held=pair(.3,.3,.1,.7)
    @test only(held.episodes)==(a="A",b="B",start=1,stop=3,closest=.1,movers=0,initial_overlap=true)
    # Two different pairs, including one with opposite motion.
    frames=[[(-1.,0.),(1.,0.),(0.,2.),(0.,2.1)],
            [(1.,0.),(-1.,0.),(0.,2.),(0.,2.1)]]
    allpairs=encounter_metrics(frames,("A","B","C","D"),.4)
    @test allpairs.pair_seconds==2
    @test [(e.a,e.b,e.movers) for e in allpairs.episodes]==[("A","B",2),("C","D",0)]
end
