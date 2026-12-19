# Small island. Include the native clock, birth, shared pickup and travel checks.
include("journey_checks.jl")

@testset "A human site is a projection of shared acorns" begin
    saved=autumn_fixture()
    herd=saved.run.trial.island_run.herd
    forage=saved.model.forage
    ground=forage.ground
    k=herd.animals.current_cell[1]
    x,z=H.center(herd.world,k)
    w=LW.world(true)
    a,b,c=LW.IDS
    # A stands in an adjacent cell and can reach the site, B stands on it.
    # C targets the same spot but is out of reach.
    for (actor,offset) in zip(LW.IDS,(-1.1,0.,2.))
        w.positions[actor]=(x+offset,z)
        w.inventory[actor]=0
    end
    patch=Deer.AcornPatch(0.,1.25,0.)
    ground.acorns.patches[k]=patch
    ground.acorns.fallen=patch.remaining
    ground.vegetation.cells[k]=Deer.MeadowCell(0.,0.,0.,0.,0.)
    stock=[1]
    food=[(;x,z,food_kind=LW.RDLBody.RAW_ACORN,stock=1)]
    stores=Dict(actor=>0 for actor in LW.IDS)
    foods=LW.food_resources((typed_food=true,),w,food,stock,0,stores)
    no_pickup=deepcopy(foods)
    life=(cells=[k],patches=[patch],receipts=NamedTuple[],pending=Dict{String,Int}(),
        opening=1,picked=Ref(0),unavailable=Ref(0))
    @test LW.island_life_claims(life,w,food,LW.D())===nothing
    plans=LW.D(actor=>LW.D("action"=>"pickup","food_ref"=>0) for actor in LW.IDS)
    claims=LW.island_life_claims(life,w,food,plans)
    @test claims==Dict(k=>[a,b])
    LW.allocate_island_acorns!(life.receipts,(tick=herd.tick,claims=claims),herd,forage,Deer)
    LW.island_life_refresh!(life,stock)
    @test stock==[0] && patch.remaining==.25
    @test_throws AssertionError LW.island_life_audit!(life,stock)
    actor=only(keys(life.pending))
    @test LW.island_life_receive!(life,actor,1)
    @test !LW.island_life_receive!(life,actor,1)
    w.inventory[actor]+=1
    LW.food_push!(foods,actor,LW.RDLBody.RAW_ACORN)
    @test LW.island_life_audit!(life,stock)==0
    @test LW.food_audit!(foods,w,stock,0,stores)===nothing
    @test Deer.acorn_balance(ground.acorns;picked=life.picked[]).remaining==.25

    # A continuous bite can remove a visible *whole portion* even when most
    # of it remains on the ground. Never debit the full portion to a deer.
    fractional=Deer.AcornPatch(0.,1.01,0.)
    projections=merge(life,(patches=[fractional],receipts=NamedTuple[],picked=Ref(0)))
    stock[1]=1
    fractional.remaining-=.02
    LW.island_life_refresh!(projections,stock)
    @test LW.island_life_audit!(projections,stock)==1
    @test stock==[0] && projections.picked[]==0 && fractional.remaining≈.99
    @test_throws ErrorException LW.food_audit!(foods,w,stock,0,stores;unavailable_acorns=1)
    w.inventory[actor]=0
    @test LW.food_audit!(no_pickup,w,stock,0,stores;unavailable_acorns=1)===nothing
end
