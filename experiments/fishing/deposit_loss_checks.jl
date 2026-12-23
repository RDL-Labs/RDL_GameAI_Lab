using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

const DEPOSIT_DAY_US=17_280_000_000
const DEPOSIT_RAW=LW.RDLBody.RAW_SHELLFISH
const DEPOSIT_BAD=LW.RDLBody.SPOILED_FOOD

function deposit_fixture(kinds;shared=false,batches=true)
    actor=LW.IDS[2]
    scene=LW.world(true)
    stores=Dict(a=>0 for a in LW.IDS)
    for a in LW.IDS
        scene.inventory[a]=a==actor ? length(kinds) : 0
        scene.positions[a]=(0.,0.)
    end
    spec=(typed_food=true,food_batch_expiry=batches,
        initial_inventory_kinds=[a==actor ? kinds : Int[] for a in LW.IDS])
    foods=LW.food_resources(spec,scene,Any[],Int[],0,stores)
    map=LW.mb_map_state(actor)
    cooked=LW.RDLBody.COOKED_SHELLFISH
    LW.food_remember_taste!(map,cooked,2,1.,0)
    map["food_taste_experiences"][LW.food_taste_key(cooked,2)]["composition"]=(0.,1.,0.)
    stock=shared ? foods.shared : foods.personal[actor]
    (;actor,scene,stores,foods,map,stock,shared)
end

function unload_fixture!(f,now;observed=true)
    quantity=f.scene.inventory[f.actor]
    if observed
        LW.food_deposit_observed!(f.map,f.foods,f.actor,f.shared,now,DEPOSIT_DAY_US)
    else
        LW.food_deposit!(f.foods,f.actor,f.shared)
    end
    f.scene.inventory[f.actor]=0
    f.shared || (f.stores[f.actor]+=quantity)
    @test LW.food_audit!(f.foods,f.scene,Int[],sum(f.foods.shared),f.stores)===nothing
end

@testset "B unloads six shells between polls, then observes one overnight loss" begin
    for shared in (false,true), observed in (false,true)
        f=deposit_fixture(fill(DEPOSIT_RAW,6);shared)
        # Same 26-second gap as B. No second visit before expiry.
        LW.food_condition_observe!(f.map,f.foods.inventory[f.actor],f.stock,false,1128_000_000,DEPOSIT_DAY_US)
        before=f.map["food_conditions"]
        schedule=(before["next_us"],before["day"])
        unload_fixture!(f,1154_000_000;observed)
        @test (before["next_us"],before["day"])==schedule
        @test isempty(before["pending"])
        if observed
            @test before["last_deposit"]["by_kind"]==f.stock
            @test before["last_deposit"]["shared"]==shared
            @test before["views"]["stored:9"]["fresh"]==6
            @test before["views"]["held:9"]["fresh"]==0
        end
        io=IOBuffer()
        serialize(io,f)
        saved=deserialize(seekstart(io))
        LW.food_expire_batches!(saved.foods,Any[],Int[],sum(saved.foods.shared),1)
        @test saved.stock[DEPOSIT_BAD]==6
        state=saved.map["food_conditions"]
        LW.food_condition_observe!(saved.map,Int[],saved.stock,false,DEPOSIT_DAY_US,DEPOSIT_DAY_US)
        @test isempty(state["pending"])
        bins=[(id=2,x=0.,z=0.,work_radius=1.25,accepts_waste=true)]
        cargo=Dict(a=>Any[] for a in LW.IDS)
        for i in 1:6
            @test LW.food_discard_observed!(saved.map,saved.foods,saved.scene,cargo,
                saved.stores,bins,saved.actor,DEPOSIT_BAD,2,true,shared,"discard-$i",
                DEPOSIT_DAY_US+i*1_000_000,DEPOSIT_DAY_US)=="discarded"
        end
        @test LW.food_audit!(saved.foods,saved.scene,Int[],sum(saved.foods.shared),saved.stores)===nothing
        if observed
            @test state["last_deposit"]["by_kind"][DEPOSIT_RAW]==6
            loss=only(state["pending"])
            @test (loss["scope"],loss["source_kind"],loss["observed_quantity"])==("stored",DEPOSIT_RAW,6)
            @test loss["unexpected_loss"]==6*LW.RDLBody.MEAL_ENERGY*.5
            @test state["storage"]["9"]["unusable_episodes"]==1
            @test LW.food_storage_survival(saved.map,DEPOSIT_RAW,1)<.5
        else
            @test isempty(state["storage"]) && isempty(state["pending"])
        end
    end
end

@testset "deposit distinguishes a replacement from moving an already spoiled item" begin
    f=deposit_fixture([DEPOSIT_RAW])
    unload_fixture!(f,DEPOSIT_DAY_US-1_000_000)
    LW.food_expire_batches!(f.foods,Any[],Int[],0,1)
    LW.food_push!(f.foods,f.actor,DEPOSIT_RAW)
    f.foods.initial[DEPOSIT_RAW]+=1
    f.scene.inventory[f.actor]=1
    unload_fixture!(f,DEPOSIT_DAY_US)
    state=f.map["food_conditions"]
    @test only(state["pending"])["evidence"]=="deposit_inspection"
    @test state["views"]["stored:9"]["fresh"]==1
    @test state["views"]["stored:9"]["changed"]==1
    @test state["day"]==-1 && state["next_us"]==0
    LW.food_condition_observe!(f.map,Int[],f.stock,true,DEPOSIT_DAY_US,DEPOSIT_DAY_US)
    @test state["day"]==1 && state["storage"]["9"]["unusable_episodes"]==1

    f=deposit_fixture([DEPOSIT_RAW,LW.RDLBody.RAW_ACORN])
    LW.food_condition_observe!(f.map,f.foods.inventory[f.actor],f.stock,true,0,DEPOSIT_DAY_US)
    LW.food_expire_batches!(f.foods,Any[],Int[],0,1)
    unload_fixture!(f,DEPOSIT_DAY_US)
    state=f.map["food_conditions"]
    @test only(state["pending"])["scope"]=="held"
    @test state["last_deposit"]["by_kind"][DEPOSIT_BAD]==1
    @test state["last_deposit"]["by_kind"][LW.RDLBody.RAW_ACORN]==1
    prior=deepcopy(state)
    unload_fixture!(f,DEPOSIT_DAY_US+1_000_000)
    @test prior==state
end

@testset "deposited quantity is a baseline, not an automatic loss" begin
    fish=LW.RDLBody.FISH_FOOD
    for taken in (1,3)
        f=deposit_fixture(fill(fish,3);batches=false)
        unload_fixture!(f,1_000_000)
        for _ in 1:taken
            LW.food_retrieve!(f.foods,f.actor,false,nothing,0.;kind=fish)
            f.stores[f.actor]-=1
            f.scene.inventory[f.actor]+=1
            # The removed food goes to another individual, out of the observer's store.
            other=first(LW.IDS)
            LW.food_give!(f.foods,f.actor,other)
            f.scene.inventory[f.actor]-=1
            f.scene.inventory[other]+=1
        end
        LW.food_expire_fish!(f.foods,f.scene,nothing,Any[],Int[],f.stores,0,1)
        LW.food_condition_observe!(f.map,Int[],f.stock,true,DEPOSIT_DAY_US,DEPOSIT_DAY_US)
        losses=f.map["food_conditions"]["pending"]
        if taken==3
            @test isempty(losses)
        else
            @test only(losses)["observed_quantity"]==3-taken
            @test !haskey(only(losses),"unexpected_loss")
        end
        @test LW.food_audit!(f.foods,f.scene,Int[],0,f.stores)===nothing
    end
end
