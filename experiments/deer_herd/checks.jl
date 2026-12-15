using Test, Serialization, Random
include("fixture.jl")
@testset "LW habitat and local sensory boundary" begin
    herd=family(first(SEEDS))
    w=herd.world
    @test w.xmax-w.xmin==w.zmax-w.zmin==128
    @test !isempty(w.obstacles)
    @test all(p->H.clear(w,p,p),START)
    @test all(t->H.clear(w,disturbance(t),disturbance(t)),PULSE)
    herd.gaze[1]=pi
    @test Deer.observe(herd,1,disturbance(0),1.).direct
    @test !Deer.observe(herd,1,disturbance(0),0.).direct
    herd.gaze[1]=0.
    @test !Deer.observe(herd,1,disturbance(0),1.).direct
    herd.gaze[1]=pi
    push!(w.obstacles,H.RDLMigrationProbe.Circle(-13.,26.,.5))
    @test !Deer.observe(herd,1,disturbance(0),1.).direct
    herd.calling[2]=true
    @test Deer.observe(herd,1,nothing,1.).heard>0
    herd.animals.x[2]=20.
    @test Deer.observe(herd,1,nothing,1.).heard==0
    @test Deer.observe(herd,5,nothing,1.).contact===nothing
    @test_throws ArgumentError Deer.build(SCENE,START,[0,1,1,0,2,6];seed=1)
end
@testset "No hidden mother tracking or same-tick alarm propagation" begin
    herd=family(first(SEEDS))
    herd.gaze[1]=pi
    herd.gaze[5]=pi/2
    obs=Deer.step!(herd;stimulus=disturbance(0))
    @test all(o->o.heard==0,obs)
    @test obs[5].contact==START[2]
    @test !obs[5].direct
    herd.animals.x[2]=20.
    herd.animals.current_cell[2]=H.cell(herd.world,20.,herd.animals.z[2])
    herd.calling[1]=true # Inject an audible event, no forced receiver action.
    other=deepcopy(herd)
    other.synchrony=false
    obs=Deer.step!(herd)
    Deer.step!(other)
    @test obs[5].contact===nothing && herd.attention[5].remembered_mother==START[2]
    @test obs[5].heard>0 && herd.attention[5].risk>other.attention[5].risk
    @test herd.attention[5].escape==(0.,0.)
    @test rand(copy(herd.rng))==rand(copy(other.rng))
end
@testset "Shared grass ration, nonnegative stock, day replay" begin
    herd=family(first(SEEDS))
    w=herd.world
    k=herd.animals.current_cell[1]
    stock=w.grass[k]
    @test stock>0
    herd.demand[k]=2stock
    H.allocate_grass!(w,herd.demand,herd.ratio,[k])
    @test herd.ratio[k]≈.5 && w.grass[k]==0 && w.eaten≈stock
    @test w.initial+w.grown≈sum(w.grass)+w.eaten
    herd=family(first(SEEDS))
    for t in 0:2
        Deer.step!(herd;stimulus=disturbance(t))
    end
    io=IOBuffer()
    serialize(io,herd)
    resumed=deserialize(seekstart(io))
    for model in (herd,resumed)
        for t in model.tick:DAY-1
            Deer.step!(model;stimulus=disturbance(t))
        end
    end
    a=herd.animals
    w=herd.world
    @test all(>=(0),w.grass)
    @test w.initial+w.grown≈sum(w.grass)+w.eaten
    @test w.eaten≈sum(a.consumed)>0
    @test a.consumed≈a.gut.+a.digested
    @test all(==(DAY),sum(a.counts;dims=2))
    @test all(i->H.clear(w,Deer.position(a,i),Deer.position(a,i)),eachindex(a.x))
    @test all(f->getfield(a,f)==getfield(resumed.animals,f),fieldnames(H.Animals))
    @test all(f->getfield.(herd.attention,f)==getfield.(resumed.attention,f),fieldnames(Deer.Attention))
    @test w.grass==resumed.world.grass && w.updated==resumed.world.updated
    @test herd.alive==resumed.alive && herd.calling==resumed.calling &&
        herd.gaze==resumed.gaze && herd.moved==resumed.moved
    @test rand(copy(herd.rng))==rand(copy(resumed.rng))
end
@testset "Depleted animal leaves the active roster" begin
    herd=family(first(SEEDS))
    herd.animals.energy[1]=Deer.BODY.quiet_cost/2
    Deer.step!(herd)
    @test !herd.alive[1] && !herd.calling[1]
    consumed=herd.animals.consumed[1]
    @test Deer.step!(herd;stimulus=disturbance(1))[1]===nothing
    @test herd.animals.consumed[1]==consumed && sum(herd.animals.counts[1,:])==1
end
@testset "Rabbit two-layer allocation after extracting the common allocator" begin
    herd=family(first(SEEDS))
    w=herd.world
    H.enable_grass_layers!(w)
    k=herd.animals.current_cell[1]
    short=w.layers.short[k]
    tall=w.layers.long[k]
    herd.demand[k]=short/2
    w.layers.long_demand[k]=2tall
    H.allocate_grass!(w,herd.demand,herd.ratio,[k])
    @test herd.ratio[k]==1 && w.layers.long_ratio[k]==.5
    @test w.layers.short_eaten≈short/2 && w.layers.long_eaten≈tall
    @test w.grass[k]≈short/2 && w.eaten≈short/2+tall
    @test w.initial≈sum(w.grass)+w.eaten
end
