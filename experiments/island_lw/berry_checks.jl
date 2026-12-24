using Test, Serialization
include("../../src/lw/LW.jl")
const Deer=LW.LWGrazing.DeerHerd
const H=LW.LWGrazing.H
const test_day=84
const gatherer=first(LW.IDS)

# 暫定固定 berry_checks 専用（通常LWは無効）。同じ群落の競合を再現するため
# 初期位置と人の採取秒を指定。採取先は視認結果から取得し、通常接続時は
# 人の行動候補から選ぶ。最終一口の境界検査のみ鹿の要求量も直接与える。
println("Local only | island=",Deer.ISLAND_TERRAIN.min_side," day=",test_day,
    " | 2 deer at a ripe edge, human pickup at second 20 or first bite | no human route or policy",
    " | boundary checks inject requests | crop=",Deer.BERRY_CROP)
flush(stdout)

function berry_fixture()
    side=Deer.ISLAND_TERRAIN.min_side
    _,world=Deer.island_base_world(side,Deer.ISLAND_TERRAIN.seed)
    patches=Deer.berry_patches(world)
    @test !isempty(patches) && all(k->Deer.berry_edge(world,k),keys(patches))
    dense=Deer.berry_patches(world;edge_fraction=0.5)
    @test length(dense)>length(patches)
    @test all(k->haskey(dense,k) && dense[k].phase==patches[k].phase,keys(patches))
    @test all(k->Deer.berry_edge(world,k),keys(dense))
    @test isempty(Deer.berry_patches(world;edge_fraction=0))
    @test_throws ArgumentError Deer.berry_patches(world;edge_fraction=1.1)
    k=minimum(keys(patches))
    x,z=H.center(world,k)
    @test Deer.berry_patches(world,[k])[k].phase==patches[k].phase
    island=Deer.seasonal_herd([(x,z),(x,z)],[0,0];side,seed=20261215)
    herd=island.herd
    @test all(==(k),herd.animals.current_cell)
    base=Deer.browse_metabolism((trial=(island_run=island,),elapsed=0))
    model=Deer.berry_metabolism(base,patches)
    for day in 1:test_day
        Deer.prepare_forage_day!(model.forage,day)
        day<test_day && Deer.finish_pasture_day!(island.pasture,model.forage)
    end
    herd.tick=(test_day-1)*Deer.ISLAND_YEAR.seconds
    people=LW.world(true)
    land=(origin=(x-1,z-7),)
    people.obstacles=[LW.RDLMigrationProbe.Circle(o.x-land.origin[1],o.z-land.origin[2],o.radius)
                      for o in herd.world.obstacles]
    for (i,a) in enumerate(LW.IDS)
        people.inventory[a]=0
        people.positions[a]=(.5,7.0+(i-1)*.4)
    end
    g=LW.island_berry_gathering((;people,land),model.forage,[k])
    @test LW.island_berry_stock(g)==[3]
    println("island patches=",length(patches)," selected cell=",k," center=",(x,z))
    (;island,model,g,k)
end

function human_pick(g,a=gatherer)
    visible,_,_=LW.visible_food_sites(g.people.positions[a],90.,g.food,LW.island_berry_stock(g),
        g.people.obstacles,(),1.,nothing,nothing)
    site=only(visible)
    @test site["appearance"]=="red_berry_cluster" && !haskey(site,"stock")
    LW.D(a=>LW.D("action"=>"pickup","food_ref"=>site["ref"]))
end

function graze_trial!(state,pickup_second;seconds=1500)
    (;island,model,g,k)=state
    herd=island.herd
    patch=g.patches[k]
    empty_plans=LW.D()
    first_bite=nothing
    for second in 1:seconds
        plans=second==pickup_second ? human_pick(g) : empty_plans
        settle=(h,f)->LW.settle_island_berries!(g,plans,h,f)
        Deer.step!(island;metabolism=model,light=1.,allocate_meal! = settle)
        if first_bite===nothing && patch.eaten>0
            first_bite=second
        end
        if second==pickup_second
            @test LW.island_pickup_result(g,herd.tick-1,gatherer)==(status="picked_up",received=1)
            println("second ",second," receipt=",only(g.receipts))
        end
    end
    balance=LW.island_berry_balance(g)
    @test patch.picked==1 && patch.eaten>0
    @test balance.eaten≈sum(p->p.consumed,model.forage.intake)
    energy=Deer.deer_ration_energy(herd.animals,model.forage)
    @test energy≈sum(b->b.ingested,model.bodies)
    @test any(p->Deer.grass_expectation(p)>1,model.forage.intake)
    if seconds==1500
        @test sum(p->p.digested,model.forage.intake)>0
    end
    println(seconds," ticks | first bite=",first_bite," | shared patch=",patch," | island=",balance,
        " | berry intake=",map(p->p.consumed,model.forage.intake)," | all food E=",energy)
    first_bite
end

function eat_or_store!(g)
    a=gatherer
    @test LW.food_inventory_deadline(g.foods,a,1)==test_day+2
    @test only(LW.food_condition_visuals(g.foods,a,false))["condition"]==0
    stored=deepcopy(g)
    LW.food_deposit!(stored.foods,a,false)
    stored.stores[a]+=stored.people.inventory[a]
    empty!(stored.cargo[a])
    stored.people.inventory[a]=0
    for day in test_day+1:test_day+2
        LW.food_expire_batches!(stored.foods,NamedTuple[],Int[],0,day)
        kind=day==test_day+1 ? LW.RDLBody.FRUIT_FOOD : LW.RDLBody.SPOILED_FOOD
        @test stored.foods.personal[a][kind]==1
        @test only(LW.food_condition_visuals(stored.foods,a,true))["condition"]==day-test_day
        LW.island_berry_balance(stored)
    end
    kind=LW.food_remove!(g.foods,a,1)
    @test kind==LW.RDLBody.FRUIT_FOOD
    popfirst!(g.cargo[a])
    g.people.inventory[a]-=1
    g.people.consumed+=1
    gut=LW.RDLBody.Digestion(;macronutrients=true)
    now=g.last_tick[]*1_000_000
    liking=LW.RDLBody.ingest!(gut,kind,50.,now)
    LW.food_record_meal!(g.foods,a,kind,liking,now)
    @test gut.eaten==1 && gut.gut_components==(.95,.03,.02)
    LW.island_berry_balance(g)
end

# Limit the controlled bite to berries. Only these boundary checks bypass
# the deer action choice. Use the normal bite, mix, allocator and gut ledger.
function boundary_tick!(state,plans,deer_ids)
    (;island,model,g,k)=state
    herd=island.herd
    f=model.forage
    empty!(herd.active)
    requests=map(deer_ids) do i
        food=Deer.deer_food(herd.world.grass[k],f,k,i)
        request=min(Deer.BODY.bite,food.amount)
        plan=Deer.forage_plan(f,(;request),food)
        if request>0
            iszero(herd.demand[k]) && push!(herd.active,k)
            herd.demand[k]+=request
            Deer.request_portions!(f,k,plan)
        end
        plan
    end
    rng=copy(herd.rng)
    LW.settle_island_berries!(g,plans,herd,f)
    @test_throws ArgumentError LW.settle_island_berries!(g,plans,herd,f)
    @test herd.rng==rng
    for (i,plan) in zip(deer_ids,requests)
        plan.request>0 || continue
        amount,_=Deer.take_forage!(f,i,k,plan,herd.ratio[k])
        herd.animals.gut[i]+=amount
        herd.animals.consumed[i]+=amount
    end
    herd.demand[k]=0.
    herd.tick+=1
    LW.island_berry_balance(g)
    Deer.deer_ration_energy(herd.animals,f)
    g.patches[k]
end

function last_serving!(initial)
    (;island,model,g,k)=initial
    island.herd.world.grass[k]=0.
    model.forage.base.sasa[k]=0.
    delete!(g.ground.acorns.patches,k)
    patch=g.patches[k]
    patch.ripened=patch.remaining=1.
    plans=human_pick(g)
    human_first=deepcopy(initial)
    @test boundary_tick!(human_first,plans,()).picked==1
    @test boundary_tick!(human_first,LW.D(),(1,)).eaten==0
    deer_first=deepcopy(initial)
    @test boundary_tick!(deer_first,LW.D(),(1,)).eaten==Deer.BODY.bite
    @test LW.island_berry_stock(deer_first.g)==[0]
    p=boundary_tick!(deer_first,plans,(2,))
    @test p.picked==0 && p.remaining≈1-2*Deer.BODY.bite
    @test only(deer_first.g.receipts).status=="not_found"
    println("deer first | two bites, human missed | remaining=",p.remaining)
    for day in test_day+1:test_day+Deer.BERRY_CROP.interval
        Deer.berry_dawn!(deer_first.g.patches,day)
    end
    @test LW.island_berry_stock(deer_first.g)==[1]
    @test p.remaining≈2-2*Deer.BODY.bite
    LW.island_berry_balance(deer_first.g)

    ticks=island.herd.tick .+ (1:4096)
    wins=[!isempty(LW.island_pickup_winners(t,k,[gatherer],1.,Deer.BODY.bite)) for t in ticks]
    @test any(wins) && !all(wins)
    for winner in (true,false)
        state=deepcopy(initial)
        state.island.herd.tick=ticks[findfirst(==(winner),wins)]
        p=boundary_tick!(state,plans,(1,))
        @test p.picked==Int(winner) && p.eaten==(winner ? 0. : Deer.BODY.bite)
        @test p.remaining≈1-p.picked-p.eaten
    end
    println("last serving | single human vs single bite over 4096 tick keys | human=",
        count(wins)," deer=",count(!,wins))
    multiple=deepcopy(initial)
    p=boundary_tick!(multiple,merge(plans,human_pick(g,LW.IDS[2])),())
    @test p.picked==1 && sum(values(multiple.g.people.inventory))==1
    blocked=deepcopy(initial)
    blocked.g.people.positions[gatherer]=(-1.,7.)
    @test boundary_tick!(blocked,plans,()).picked==0
    blocked.g.people.positions[gatherer]=(.5,7.)
    push!(blocked.g.people.obstacles,LW.RDLMigrationProbe.Circle(.75,7.,.1))
    @test boundary_tick!(blocked,plans,()).picked==0
    patch.ripened=patch.remaining=1+Deer.BODY.bite
    p=boundary_tick!(initial,plans,(1,2))
    @test p.picked==1 && p.eaten≈Deer.BODY.bite && p.remaining==0
    @test all(b->b.consumed≈Deer.BODY.bite/2,model.forage.intake)
end

function check_restart(replay)
    io=IOBuffer()
    serialize(io,replay)
    restored=deserialize(seekstart(io))
    @test restored.g.patches===restored.model.forage.patches
    @test restored.g.ground.world===restored.island.herd.world
    @test_throws ArgumentError LW.settle_island_berries!(restored.g,LW.D(),
        restored.island.herd,replay.model.forage)
    plans=LW.D()
    for s in (replay,restored)
        settle=(h,f)->LW.settle_island_berries!(s.g,plans,h,f)
        for _ in 1:500
            Deer.step!(s.island;metabolism=s.model,light=1.,allocate_meal! = settle)
        end
        @test Deer.deer_ration_energy(s.island.herd.animals,s.model.forage)≈sum(b->b.ingested,s.model.bodies)
    end
    @test restored.island.herd.rng==replay.island.herd.rng
    @test restored.island.herd.animals.consumed==replay.island.herd.animals.consumed
    @test LW.island_berry_balance(restored.g)==LW.island_berry_balance(replay.g)
    @test restored.g.foods.inventory==replay.g.foods.inventory
end

function season_checks()
    patches=Dict(i=>Deer.BerryPatch(phase=i-1) for i in 1:3)
    for day in 1:Deer.ISLAND_YEAR.days
        Deer.berry_dawn!(patches,day)
        before=Deer.berry_balance(patches)
        Deer.berry_dawn!(patches,day)
        @test before==Deer.berry_balance(patches)
        day==74 && @test before.remaining==0
        day in 75:77 && @test before.remaining==day-74
        day==84 && @test before.remaining==9
        day==120 && @test before.remaining==9
        day>120 && @test before.remaining==0 && before.lost==9
    end
    @test_throws ArgumentError Deer.berry_dawn!(patches,362)
end

# Exercise the usual human district accounting independently of whether a
# free-ranging herd happens to cross this particular settlement in ten days.
function joint_projection!(initial)
    (;island,model,g,k)=initial
    herd=island.herd
    forage=model.forage
    a=gatherer
    food=[merge(only(g.food),(berry=true,stock=3,
        harvested_lifetime_days=LW.ISLAND_BERRY_PICKUP.lifetime_days))]
    sites=LW.island_life_sites(g.ground,[k],food,Deer;berry_patches=g.patches)
    @test isempty(sites.fruit_sites) && sites.berry_sites[k]==1
    @test_throws ArgumentError LW.island_life_sites(g.ground,[k],food,Deer)
    life=(;sites...,cells=[k],ecology=Deer,receipts=NamedTuple[],opening=3,
        pending=Dict{String,Int}(),picked=Ref(0),unavailable=Ref(0))
    stock=[3]
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),g.people,food,stock,0,g.stores)
    claims=LW.island_life_claims(life,g.people,food,human_pick(g))
    bite=Deer.BODY.bite
    plan=(portions=(0.,0.,0.,0.),berry_request=bite)
    push!(herd.active,k)
    herd.demand[k]=bite
    Deer.request_portions!(forage,k,plan)
    LW.allocate_island_shared!(life,(tick=herd.tick,claims=claims),herd,forage)
    taken,_=Deer.take_forage!(forage,1,k,plan,herd.ratio[k])
    @test taken==bite && only(life.receipts).deer_request==bite
    LW.island_life_refresh!(life,stock)
    @test stock==[1] && g.patches[k].remaining≈2-bite
    @test LW.island_life_receive!(life,a,1)
    @test !LW.island_life_receive!(life,a,1)
    @test life.berry_picked[]==life.berry_lost[]==LW.island_life_audit!(life,stock)==1
    deadline=LW.food_acquisition_deadline(foods,1,only(food))
    @test deadline==foods.game.expiry_day+2
    @test LW.food_acquisition_deadline(foods,1)==foods.game.expiry_day+5
    LW.food_pickup!(foods,a,1,only(food))
    @test LW.food_inventory_deadline(foods,a,1)==deadline
    @test only(LW.food_condition_visuals(foods,a,false))["condition"]==0
    g.people.inventory[a]+=1
    @test LW.food_audit!(foods,g.people,stock,0,g.stores;unavailable_fruit=1)===nothing
    @test LW.island_acorns_picked((picked=1,berry_picked=1))==0
    # Crossing the next ripening boundary restores one available whole
    # serving. No second production from the ordinary fruit tree calendar.
    state=Dict{Symbol,Any}(:stock=>stock,:food=>food,:foods=>foods,:replenished=>0)
    prior=(sites=1,opening=3,remaining=1,picked=1,unavailable=1,fruit_lost=1)
    for day in test_day+1:test_day+Deer.BERRY_CROP.interval
        Deer.berry_dawn!(g.patches,day)
    end
    dawn=LW.island_life_dawn!(state,prior,sites.patches,sites.exposed;berries=sites.berries)
    @test dawn.gained==1 && dawn.lost==0 && stock==[2]
    @test LW.food_audit!(foods,g.people,stock,0,g.stores;unavailable_fruit=dawn.fruit_lost)===nothing
    prior=merge(prior,(opening=dawn.opening,remaining=2))
    for day in test_day+Deer.BERRY_CROP.interval+1:Deer.BERRY_CROP.last_day+1
        Deer.berry_dawn!(g.patches,day)
    end
    faded=LW.island_life_dawn!(state,prior,sites.patches,sites.exposed;berries=sites.berries)
    @test faded.lost==2 && faded.fruit_lost==3 && stock==[0]
    @test LW.food_audit!(foods,g.people,stock,0,g.stores;unavailable_fruit=faded.fruit_lost)===nothing
end

@testset "Shared woodland edge berry patches" begin
    initial=berry_fixture()
    season_checks()
    joint_projection!(deepcopy(initial))
    run=deepcopy(initial)
    first_bite=graze_trial!(run,20)
    eat_or_store!(run.g)
    replay=deepcopy(initial)
    graze_trial!(replay,first_bite;seconds=first_bite)
    @test only(replay.g.receipts).deer_request>0
    check_restart(replay)
    last_serving!(initial)
end
