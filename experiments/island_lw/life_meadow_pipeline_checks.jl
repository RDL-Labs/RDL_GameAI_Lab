# Small ledger test. The recorded summer day has a fruit pickup but no
# acorn pickup, so exercise this ordering on a separate autumn fixture.
include("life_meadow_pipeline.jl")

function meadow_fixture()
    day=first(Deer.DEER_AUTUMN.fall_days)
    map,world=Deer.island_base_world(Deer.ISLAND_TERRAIN.min_side,Deer.ISLAND_TERRAIN.seed)
    vegetation=Deer.island_vegetation(map,world;weather_seed=Deer.ISLAND_WATER.seed,
        first_day=day,seasonal_weather=true)
    cell=argmax(world.capacity)
    @assert cell in vegetation.land
    world.initial=sum(k->Deer.biomass(vegetation.cells[k]),vegetation.land)
    nuts=Deer.AutumnForage(day=day-1,patches=Dict(cell=>Deer.AcornPatch(annual=Deer.DEER_AUTUMN.crop)))
    decay=Deer.AcornDecay(nuts)
    ground=Deer.IslandForage(vegetation,world,nuts,NTuple{3,Deer.GrassExperience}[],
        0.,0.,world.initial,(0.,0.,0.))
    Deer.prepare_forage_day!(ground,day;acorn_decay=decay)
    (;ground,cell,decay,day)
end

function recorded_debit!(fixture)
    (;ground,day,cell,decay)=fixture
    before=ground.acorns.patches[cell].remaining
    claims=Dict(cell=>[first(LW.IDS)])
    receipts=NamedTuple[]
    LW.allocate_island_acorns!(receipts,(;tick=(day-1)*DAY,claims),nothing,ground,Deer)
    @test only(receipts).status=="picked_up"
    @test ground.acorns.patches[cell].remaining==before-LW.ISLAND_ACORN_PICKUP.portion
    Deer.reconcile_acorn_falls!(ground.acorns,decay)
end

@testset "No harvest rollback during meadow lookahead" begin
    cpu=parse(Int,only(ARGS))
    @assert Threads.nthreads(:default)==Threads.nthreads(:interactive)==1
    current=meadow_fixture()
    serial=deepcopy(current)
    (;ground,day,cell,decay)=current
    rng=copy(ground.vegetation.rng)
    clouds=state_digest(ground.vegetation.clouds)
    task=start_meadow(ground,cpu)
    forecast=try
        recorded_debit!(current)
        fetch(task)
    finally
        wait(task)
    end
    @test ground.vegetation.day==ground.acorns.day==day
    @test ground.vegetation.rng==rng
    @test state_digest(ground.vegetation.clouds)==clouds
    @test ground.vegetation.cells==serial.ground.vegetation.cells
    @test ground.world.grass==serial.ground.world.grass
    recorded_debit!(serial)
    Deer.prepare_forage_day!(serial.ground,day+1;acorn_decay=serial.decay)
    install_meadow!(ground,decay,forecast)
    @test ground.vegetation.cells==serial.ground.vegetation.cells
    @test ground.world.grass==serial.ground.world.grass
    @test ground.vegetation.rng==serial.ground.vegetation.rng
    @test state_digest(ground.vegetation.clouds)==state_digest(serial.ground.vegetation.clouds)
    @test state_digest(decay)==state_digest(serial.decay)
    picked=LW.ISLAND_ACORN_PICKUP.portion
    @test Deer.acorn_balance(ground.acorns;picked)==Deer.acorn_balance(serial.ground.acorns;picked)
    @test ground.acorns.patches[cell].remaining==serial.ground.acorns.patches[cell].remaining
    @test_throws AssertionError install_meadow!(ground,decay,forecast)
end
