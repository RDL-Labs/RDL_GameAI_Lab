# Standalone regression. Includes clock, birth, pickup competition and restart.
include("acorn_checks.jl")

@testset "Travel, shared stock and restart outside the original district" begin
    state=autumn_fixture()
    herd=state.run.trial.island_run.herd
    ground=state.model.forage.ground
    w=herd.world
    # A tiny district across the island centre, with a controlled test strip.
    land=(rule=LW.ISLAND_DISTRICT_RULE,extent=(-4.,4.,2.,10.),origin=[0.,0.],
        cell=2,n=4,island_n=w.nx,first_day=state.run.elapsed+1)
    people=LW.world(true)
    a,b=LW.IDS[1:2]
    for actor in LW.IDS
        people.inventory[actor]=0
        people.positions[actor]=(3.,7.)
    end
    home=people.positions[a]
    patch=(5.,7.)
    empty!(w.obstacles)
    k=H.cell(w,patch...)
    w.material[k]=w.material[H.cell(w,home...)]=H.GRASSLAND
    ground.acorns.patches[k]=Deer.AcornPatch(0.,1.25,0.)
    ground.acorns.fallen=1.25
    ground.vegetation.cells[k]=Deer.MeadowCell(0.,0.,0.,0.,0.)
    camp=(;land,people)
    fixed=LW.island_gathering(camp,ground)
    g=LW.island_gathering(camp,ground;mobile=true)
    walk(q)=LW.island_walk!(g,herd,a,q,Deer)
    @test_throws ArgumentError LW.island_walk!(fixed,herd,a,patch,Deer)
    @test LW.district_cell(land,patch)==0
    @test LW.island_patch_sample(g,b,patch)==(cell=k,stock=1.25)
    @test walk(patch)=="performed" && people.positions[a]==(3.5,7.)
    # A solid just outside the original window, and the rim of a bay.
    push!(w.obstacles,H.RDLMigrationProbe.Circle(4.2,7.,.2))
    @test walk(patch)=="blocked" && people.positions[a]==(3.5,7.)
    empty!(w.obstacles)
    w.material[k]=H.OCEAN
    @test walk(patch)=="blocked" && people.positions[a]==(3.5,7.)
    w.material[k]=H.WATER
    @test walk(patch)=="performed" && people.positions[a]==(4.,7.)
    @test LW.landscape_resistance(LW.island_actor_land(g,a),people.positions[a])==3.
    w.material[k]=H.GRASSLAND
    @test walk(patch)=="performed" && walk(patch)=="performed"
    @test people.positions[a]==patch
    @test_throws ArgumentError LW.island_pickup_requests(fixed,herd.tick,(a,))
    @test LW.island_actor_land(g,a).extent!=LW.island_actor_land(g,b).extent
    batch=LW.island_pickup_requests(g,herd.tick,(a,))
    LW.settle_island_pickups!(g,batch,herd,state.model.forage,Deer)
    @test LW.island_patch_sample(g,b,patch)==(cell=k,stock=.25)
    @test LW.island_pickup_balance(g,Deer).picked==1
    saved,joined=mktemp() do _,io
        serialize(io,(state,g))
        seekstart(io)
        deserialize(io)
    end
    restored=saved.run.trial.island_run.herd
    @test joined.ground===saved.model.forage.ground && joined.ground.world===restored.world
    @test joined.people.positions[a]==patch && joined.people.inventory[a]==1
    @test_throws ArgumentError LW.island_pickup_requests(joined,restored.tick,(a,))
    for q in (home,patch)
        for _ in 1:4
            @test LW.island_walk!(joined,restored,a,q,Deer)=="performed"
        end
        @test joined.people.positions[a]==q
    end
    @test LW.island_patch_sample(joined,a,patch)==(cell=k,stock=.25)
    @test joined.people.positions[b]==home
    @test !LW.island_step_clear(joined,restored,home,(w.xmax,7.),Deer)
    tick=restored.tick
    for (pickups,walks) in (((a,),(a=>patch,)),((),(a=>patch,a=>home)),((),(a=>(NaN,7.),)))
        @test_throws ArgumentError LW.island_seconds!(Deer.breeding_second!,saved.run,(;),
            LW.native_clock(),0,nothing,1,joined,t->pickups,Deer,t->walks)
        @test restored.tick==tick && joined.people.positions[a]==patch
    end
end
