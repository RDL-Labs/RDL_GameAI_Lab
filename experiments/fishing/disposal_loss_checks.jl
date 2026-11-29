using Test, Serialization
include("../../src/lw/LW.jl")
const DISPOSAL_DAY_US=17_280_000_000
const DISPOSAL_ACTOR=first(LW.IDS)

# Controlled fixture, not an actor policy: one known fish (or a visible pile)
# becomes spoiled while the observer is away, then is handled inside the poll gap.
function disposal_fixture(;amount=1,known=true,held=false,shared=false)
    world=LW.world(true);empty!(world.obstacles)
    stores=Dict(a=>0 for a in LW.IDS)
    for a in LW.IDS;world.inventory[a]=0;world.positions[a]=(0.,0.);end
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true,),world,Any[],Int[],0,stores)
    cargo=Dict(a=>Any[] for a in LW.IDS)
    actor=DISPOSAL_ACTOR
    for i in 1:amount
        LW.food_push!(foods,actor,5);foods.initial[5]+=1
        world.inventory[actor]+=1;push!(cargo[actor],"fixture:$i")
    end
    if !held
        LW.food_deposit!(foods,actor,shared);world.inventory[actor]=0;empty!(cargo[actor])
        shared || (stores[actor]=amount)
    end
    facilities=[(id=2,x=0.,z=0.,work_radius=1.25,accepts_waste=true)]
    map=LW.mb_map_state(actor)
    LW.food_remember_taste!(map,7,2,1.,0)
    map["food_taste_experiences"][LW.food_taste_key(7,2)]["composition"]=(0.,1.,0.)
    LW.acquisition_result!(map,"fishing",1,100.,100.,true;now=0,energy=10.)
    observed_stock=shared ? foods.shared : foods.personal[actor]
    known && LW.food_condition_observe!(map,foods.inventory[actor],observed_stock,true,0,DISPOSAL_DAY_US)
    LW.food_expire_batches!(foods,Any[],Int[],0,1)
    (;world,stores,foods,cargo,facilities,map,actor,shared)
end
function discard_observed!(f,op,now;at_home=true,facilities=f.facilities)
    LW.food_discard_observed!(f.map,f.foods,f.world,f.cargo,f.stores,facilities,f.actor,6,2,at_home,f.shared,op,now,DISPOSAL_DAY_US)
end
function disposal_audit(f)
    LW.food_audit!(f.foods,f.world,Int[],f.shared ? sum(f.foods.shared) : 0,f.stores)
end

@testset "disposal observes loss inside the periodic gap" begin
    for shared in (false,true)
        f=disposal_fixture(;shared)
        stock=shared ? f.foods.shared : f.foods.personal[f.actor]
        LW.food_condition_observe!(f.map,Int[],stock,false,DISPOSAL_DAY_US,DISPOSAL_DAY_US)
        LW.food_condition_observe!(f.map,Int[],stock,true,DISPOSAL_DAY_US+9_000_000,DISPOSAL_DAY_US)
        @test isempty(f.map["food_conditions"]["storage"]) # old poll path misses it
        acquisition_before=deepcopy(f.map["acquisition"])
        body_before=f.world.bodies[f.actor]
        @test discard_observed!(f,"first",DISPOSAL_DAY_US+9_000_000)=="discarded"
        state=f.map["food_conditions"];episode=only(state["pending"])
        @test episode["evidence"]=="discard_inspection"
        @test episode["observed_quantity"]==1
        @test episode["gross_loss"]==50.
        @test episode["unexpected_loss"]==25.
        @test state["storage"]["5"]["unusable_episodes"]==1
        @test state["storage"]["5"]["loss_weight"]==.625
        @test LW.food_storage_survival(f.map,5,1)≈.5/2.625
        @test state["views"]["stored:5"]["changed"]==0
        @test f.world.bodies[f.actor]==body_before
        @test f.map["acquisition"]==acquisition_before
        @test disposal_audit(f)===nothing
        # Serialization preserves the evidence marker; retrying physical disposal,
        # observing and inspecting cannot charge the same visible change again.
        buffer=IOBuffer();serialize(buffer,f);seekstart(buffer);f=deserialize(buffer)
        learned=deepcopy(f.map["food_conditions"]["storage"])
        @test discard_observed!(f,"first",DISPOSAL_DAY_US+9_000_000)=="discarded"
        LW.food_condition_result!(f.map,6,false,DISPOSAL_DAY_US+10_000_000)
        LW.food_condition_observe!(f.map,Int[],shared ? f.foods.shared : f.foods.personal[f.actor],true,DISPOSAL_DAY_US+65_000_000,DISPOSAL_DAY_US)
        @test f.map["food_conditions"]["storage"]==learned
        @test f.foods.waste["counts"][6]==1
        @test disposal_audit(f)===nothing
    end
end
@testset "ordinary sight and several discarded units share one loss episode" begin
    f=disposal_fixture(amount=2)
    LW.food_condition_observe!(f.map,Int[],f.foods.personal[f.actor],true,DISPOSAL_DAY_US,DISPOSAL_DAY_US)
    learned=deepcopy(f.map["food_conditions"]["storage"])
    @test only(f.map["food_conditions"]["pending"])["gross_loss"]==100.
    for i in 1:2
        @test discard_observed!(f,"pile:$i",DISPOSAL_DAY_US+i*1_000_000)=="discarded"
        @test f.map["food_conditions"]["storage"]==learned
    end
    @test f.foods.waste["counts"][6]==2
    @test disposal_audit(f)===nothing
    # A later, newly observed fish can produce a new loss after the old one was removed.
    LW.food_push!(f.foods,f.actor,5);f.foods.initial[5]+=1;f.world.inventory[f.actor]=1
    push!(f.cargo[f.actor],"new-fish")
    LW.food_condition_observe!(f.map,f.foods.inventory[f.actor],f.foods.personal[f.actor],true,DISPOSAL_DAY_US+3_000_000,DISPOSAL_DAY_US;force=true)
    LW.food_expire_batches!(f.foods,Any[],Int[],0,2)
    @test discard_observed!(f,"new-day",2DISPOSAL_DAY_US)=="discarded"
    @test f.map["food_conditions"]["storage"]["5"]["unusable_episodes"]==2
    @test f.map["food_conditions"]["storage"]["5"]["unexpected_loss"]>learned["5"]["unexpected_loss"]
    @test disposal_audit(f)===nothing
end
@testset "unobserved origin, remote stores and failed actions" begin
    f=disposal_fixture(known=false)
    @test discard_observed!(f,"unknown",DISPOSAL_DAY_US)=="discarded"
    @test isempty(f.map["food_conditions"]["storage"])
    @test isempty(f.map["food_conditions"]["pending"])
    @test disposal_audit(f)===nothing
    f=disposal_fixture()
    @test discard_observed!(f,"remote",DISPOSAL_DAY_US;at_home=false)=="disposal_unavailable"
    @test isempty(f.map["food_conditions"]["storage"])
    @test f.foods.personal[f.actor][6]==1
    @test disposal_audit(f)===nothing
    f=disposal_fixture(held=true)
    @test discard_observed!(f,"held",DISPOSAL_DAY_US;at_home=false)=="discarded"
    @test only(f.map["food_conditions"]["pending"])["scope"]=="held"
    @test f.map["food_conditions"]["storage"]["5"]["loss_weight"]>0
    @test disposal_audit(f)===nothing
    f=disposal_fixture()
    @test discard_observed!(f,"missing-bin",DISPOSAL_DAY_US;facilities=[])=="disposal_unavailable"
    learned=deepcopy(f.map["food_conditions"]["storage"])
    @test learned["5"]["unusable_episodes"]==1 # sight, not successful disposal
    @test discard_observed!(f,"retry-bin",DISPOSAL_DAY_US+1_000_000)=="discarded"
    @test f.map["food_conditions"]["storage"]==learned
    @test disposal_audit(f)===nothing
end
