using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

function food_lifetime_fixture()
    scene=LW.world(true)
    for actor in LW.IDS
        scene.inventory[actor]=0
    end
    fruit=LW.RDLBody.FRUIT_FOOD
    sites=Any[(food_kind=fruit,harvested_lifetime_days=LW.ISLAND_BERRY_PICKUP.lifetime_days)]
    stores=Dict(actor=>0 for actor in LW.IDS)
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),scene,sites,[5],0,stores)
    foods,sites
end

function fruit_stages(foods,actor;shared=false)
    rows=LW.food_condition_visuals(foods,actor,true;shared_stores=shared)
    @test all(Set(keys(row))==Set(("kind","appearance","condition","count")) for row in rows)
    Dict(row["condition"]=>row["count"] for row in rows if row["kind"]==LW.RDLBody.FRUIT_FOOD)
end

@testset "original harvest lifespan and appearance in a mixed fruit lot" begin
    fruit=LW.RDLBody.FRUIT_FOOD
    a,b=LW.IDS[1:2]
    foods,sites=food_lifetime_fixture()
    # Original five-day fruit and fresh two-day berries will expire together.
    LW.food_push!(foods,a,fruit)
    LW.food_deposit!(foods,a,false)
    LW.food_expire_batches!(foods,sites,[5],0,3)
    @test fruit_stages(foods,a)==Dict(1=>1)
    LW.food_pickup!(foods,a,1,sites[1])
    @test LW.food_inventory_deadline(foods,a,1)==5
    @test only(LW.food_condition_visuals(foods,a,false))["condition"]==0
    LW.food_deposit!(foods,a,false)
    @test foods.game.age.stores[a]==Dict((fruit,2,5)=>2)
    @test fruit_stages(foods,a)==Dict(0=>1,1=>1)
    stream=IOBuffer()
    serialize(stream,foods)
    foods=deserialize(seekstart(stream))
    @test fruit_stages(foods,a)==Dict(0=>1,1=>1)
    LW.food_retrieve!(foods,a,false,nothing,100;kind=fruit)
    @test only(LW.food_condition_visuals(foods,a,false))["condition"]==1
    outgoing=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS));outgoing[fruit]=1
    LW.food_quality_swap!(foods,a,b,outgoing,zero(outgoing))
    foods.personal[a].-=outgoing
    foods.personal[b].+=outgoing
    @test fruit_stages(foods,b)==Dict(0=>1)
    @test LW.food_age_audit!(foods)===nothing
    LW.food_expire_batches!(foods,sites,[5],0,4)
    @test fruit_stages(foods,b)==Dict(1=>1)
    LW.food_expire_batches!(foods,sites,[5],0,5)
    @test foods.game.expired_by_kind[fruit]==2
    @test foods.personal[b][LW.RDLBody.SPOILED_FOOD]==1
    @test foods.inventory[a]==[LW.RDLBody.SPOILED_FOOD]
    @test isempty(foods.game.freshness["lifetime_store:$b"])
end

@testset "berry appearance follows transfers, drops and shared storage" begin
    fruit=LW.RDLBody.FRUIT_FOOD
    a,b=LW.IDS[1:2]
    foods,sites=food_lifetime_fixture()
    LW.food_push!(foods,a,fruit)
    LW.food_pickup!(foods,a,1,sites[1])
    LW.food_quality_set!(foods,a,2,3)
    LW.food_remove!(foods,a,1)
    LW.food_give!(foods,a,b)
    @test LW.food_quality(foods,b,1)==3
    @test fruit_stages(foods,b)==Dict(0=>1)
    dropped=LW.D("origins"=>Dict(2=>(drop_operation=12,dropper=b)))
    push!(sites,(food_kind=fruit,))
    LW.food_track_cargo!(foods,dropped,sites,b,12,"drop","dropped",2)
    LW.food_track_cargo!(foods,dropped,sites,b,13,"recover","recovered",2)
    @test fruit_stages(foods,b)==Dict(0=>1)
    LW.food_deposit!(foods,b,true)
    @test fruit_stages(foods,a;shared=true)==Dict(0=>1)
    LW.food_retrieve!(foods,a,true,nothing,100;kind=fruit,quality=3)
    @test LW.food_quality(foods,a,1)==3
    @test LW.food_inventory_deadline(foods,a,1)==2
    @test fruit_stages(foods,a)==Dict(0=>1)
    LW.food_expire_batches!(foods,sites,[4,0],0,1)
    @test fruit_stages(foods,a)==Dict(1=>1)
    LW.food_expire_batches!(foods,sites,[4,0],0,2)
    @test foods.game.expired_by_kind[fruit]==1
    @test LW.food_quality(foods,a,1)==2
    @test LW.food_age_audit!(foods)===nothing
end
