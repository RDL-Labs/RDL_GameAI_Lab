# No checkpoint needed. Also rerun the unmodified clock/birth controls.
include("clock_checks.jl")

function pickup_fixture(ground,k,day)
    x,z=H.center(ground.world,k)
    land=(extent=(-64.,64.,-58.,70.),origin=[x-1,z-7],cell=2,n=64,
        island_n=ground.world.nx,first_day=day)
    people=LW.world(true)
    for (i,a) in enumerate(LW.IDS)
        people.inventory[a]=0
        people.positions[a]=(.5i,7.)
        @assert LW.island_cell_from_district(land,people.positions[a])==k
    end
    LW.island_gathering((;land,people),ground)
end

# Synthetic mass units large enough to force contention. Both deer request
# half the aggregate ground bite. No other plants or sky updates in this test.
function mixed_bite(state,stock,grass,demand,actors;tick=1,snow=0.)
    run,model=deepcopy((state.run,state.model))
    herd=run.trial.island_run.herd
    ground=model.forage.ground
    k=herd.animals.current_cell[1]
    gathering=pickup_fixture(ground,k,1)
    herd.tick=tick
    ground.acorns.patches[k]=Deer.AcornPatch(0.,stock,0.)
    ground.acorns.fallen=stock
    ground.vegetation.cells[k]=Deer.MeadowCell(snow,0.,0.,grass,0.)
    ground.world.grass[k]=grass
    herd.demand[k]=demand
    plan=(portions=(demand/2,0.,0.,0.),)
    if demand>0
        push!(herd.active,k)
        for i in 1:2
            Deer.request_portions!(model.forage,k,plan)
        end
    end
    batch=LW.island_pickup_requests(gathering,tick,actors)
    rng=copy(herd.rng)
    LW.settle_island_pickups!(gathering,batch,herd,model.forage,Deer)
    @test herd.rng==rng
    @test_throws ArgumentError LW.settle_island_pickups!(gathering,batch,herd,model.forage,Deer)
    @test_throws ArgumentError LW.island_pickup_requests(gathering,tick,actors)
    report=LW.island_pickup_balance(gathering,Deer)
    @test report.remaining>=0 && stock≈report.remaining+report.eaten+report.picked
    if demand>0
        for i in 1:2
            taken,_=Deer.take_forage!(model.forage,i,k,plan,herd.ratio[k])
            @test ground.acorns.intake[i].consumed≈report.eaten/2
            @test taken≈(report.eaten+ground.world.eaten)/2
        end
    end
    (;report,gathering,grass_eaten=ground.world.eaten)
end

@testset "Single stock, proportional whole portions and actual mixed bites" begin
    state=autumn_fixture()
    k=state.run.trial.island_run.herd.animals.current_cell[1]
    one=("npc_a",)
    both=("npc_a","npc_b")
    # Equal demand for the final portion. No permanent priority or actor-order bias.
    winners=[length(LW.island_pickup_winners(t,k,one,1.,1.)) for t in 1:4096]
    @test .46<sum(winners)/length(winners)<.54
    println("Equal claim on the last portion | human ",sum(winners)," deer ",length(winners)-sum(winners))
    # Two nuts requested in total, half of the deer bite is grass. Even when
    # the human wins, the deer eat the grass component and no phantom nut.
    human=mixed_bite(state,1.,1.,2.,one;tick=findfirst(==(1),winners))
    deer=mixed_bite(state,1.,1.,2.,one;tick=findfirst(iszero,winners))
    @test human.report.picked==1 && human.report.eaten==0
    @test deer.report.picked==0 && deer.report.eaten==1
    @test human.grass_eaten==deer.grass_eaten==1
    mixed=mixed_bite(state,1.25,1.25,2.5,one;tick=findfirst(==(1),winners))
    @test mixed.report.picked==1 && mixed.report.eaten≈.25 && mixed.grass_eaten≈1.25
    @test mixed.report.remaining==0 && mixed.gathering.ground.acorns.patches[k].fraction≈1/6
    @test isempty(deer.gathering.cargo["npc_a"])
    @test only(deer.gathering.receipts).status=="not_found"
    @test LW.island_pickup_result(deer.gathering,deer.gathering.last_tick[],"npc_a")==
        (status="not_found",received=0)
    @test LW.island_pickup_result(human.gathering,human.gathering.last_tick[],"npc_a")==
        (status="picked_up",received=1)
    @test isnothing(LW.island_pickup_result(human.gathering,human.gathering.last_tick[],"npc_b"))
    @test isnothing(LW.island_pickup_result(human.gathering,human.gathering.last_tick[]+1,"npc_a"))
    empty=mixed_bite(state,0.,0.,0.,one)
    @test empty.report.picked==0
    fragment=mixed_bite(state,.75,0.,.25,one)
    @test fragment.report.picked==0 && fragment.report.remaining≈.5
    snow=mixed_bite(state,2.,0.,.25,one;snow=Deer.ISLAND_WATER.snow_cover_mm)
    @test only(snow.gathering.receipts).covered && snow.report.picked==0 && snow.report.remaining≈1.75
    clear=mixed_bite(state,2.,0.,.25,one)
    @test clear.report.picked==1 && clear.report.remaining≈.75
    repeated=mixed_bite(state,3.,0.,0.,("npc_a","npc_a"))
    @test repeated.report.picked==1 && length(repeated.gathering.receipts)==1
    a=mixed_bite(state,1.25,0.,0.,both)
    b=mixed_bite(state,1.25,0.,0.,reverse(both))
    @test a.report.remaining==.25 && a.gathering.receipts==b.gathering.receipts
    @test count(r->r.status=="picked_up",a.gathering.receipts)==1
    @test_throws ArgumentError LW.island_pickup_requests(a.gathering,2,["unknown"])
end

@testset "Picked acorns enter existing ownership, exchange, processing and disposal once" begin
    g=mixed_bite(autumn_fixture(),2.,0.,0.,("npc_a","npc_b")).gathering
    (;foods,people,stores,cargo)=g
    raw=LW.RDLBody.RAW_ACORN
    meal=LW.RDLBody.ACORN_MEAL
    for tick in 1:LW.RDLBody.FOOD_PROCESS_TICKS[raw]
        LW.food_process!(foods,"npc_b";kind=raw,now=tick*1_000_000)
    end
    @test only(foods.inventory["npc_b"])==meal
    for a in ("npc_a","npc_b")
        LW.food_deposit!(foods,a,false)
        stores[a]+=people.inventory[a]
        empty!(cargo[a])
        people.inventory[a]=0
    end
    trade=LW.food_exchange_state()
    home=(1.,7.)
    offer=LW.food_exchange_execute!(trade,foods,people,stores,home,"npc_a","ask","trade_offer",0;
        target="npc_b",give_kind=raw,give_count=1,want_kind=meal,want_count=1)
    accepted=LW.food_exchange_execute!(trade,foods,people,stores,home,"npc_b","yes","trade_accept",
        1_000_000;offer_id=offer["offer_id"])
    @test accepted["status"]=="exchanged" && foods.personal["npc_b"][raw]==1
    @test foods.personal["npc_a"][meal]==1
    @test LW.island_pickup_balance(g,Deer).picked==2
    bin=[(id=2,x=1.,z=7.,work_radius=1.,accepts_waste=true)]
    for _ in 1:2
        @test LW.food_discard!(foods,people,cargo,stores,bin,"npc_b",raw,2,true,false,
            "discard",2_000_000)=="discarded"
    end
    @test foods.waste["counts"][raw]==1 && LW.island_pickup_balance(g,Deer).picked==2
end

@testset "Joined dusk and restart with ageing" begin
    state=autumn_fixture()
    ground=state.model.forage.ground
    day=state.run.elapsed+1
    function advance(s,g,d)
        LW.island_day!(s.run,s.model;day=d,acorn_decay=s.acorn_decay,
            whole_herd=true,place_checks=s.place_checks,joined_day=day,gathering=g,
            request_pickups=t->t.opens_day ? ("npc_a",) : ())
    end
    # This fixture advances the calendar without a summer thaw. The largest
    # fall is still buried, so also test a dry site for successful pickups.
    patches=sort!(collect(keys(ground.acorns.patches)))
    snowy=argmax(k->ground.acorns.patches[k].annual,patches)
    winter=deepcopy(state)
    buried=pickup_fixture(winter.model.forage.ground,snowy,day)
    @test advance(winter,buried,day).acorns.picked==0
    @test only(buried.receipts).covered && only(buried.receipts).stock>=1
    clear=filter(k->iszero(ground.vegetation.cells[k].snow),patches)
    k=argmax(k->ground.acorns.patches[k].annual,clear)
    gathering=pickup_fixture(ground,k,day)
    first_report=advance(state,gathering,day)
    @test first_report.acorns.picked==1
    @test sum(f->sum(f.quantity),state.acorn_decay.falls)≈first_report.acorns.remaining
    restored,joined=mktemp() do _,io
        serialize(io,(state,gathering))
        seekstart(io)
        deserialize(io)
    end
    @test joined.ground===restored.model.forage.ground
    @test_throws ArgumentError LW.island_pickup_requests(joined,gathering.last_tick[],("npc_a",))
    @test_throws ArgumentError advance(restored,gathering,day+1)
    next=advance(state,gathering,day+1)
    @test next==advance(restored,joined,day+1)
    @test next.acorns.picked==2 && next.acorns.lost>0
    @test joined.foods.game.age.inventory==gathering.foods.game.age.inventory
    @test joined.cargo==gathering.cargo && joined.receipts==gathering.receipts
    @test joined.people.inventory==gathering.people.inventory
    @test restored.run.trial.island_run.herd.rng==state.run.trial.island_run.herd.rng
    @test sum(f->sum(f.quantity),restored.acorn_decay.falls)≈next.acorns.remaining
end
