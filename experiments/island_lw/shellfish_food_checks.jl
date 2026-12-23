using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

@testset "restore pre-shellfish inventories without changing food IDs" begin
    actor=first(LW.IDS)
    scene=LW.world(true)
    for id in LW.IDS
        scene.inventory[id]=0
    end
    stores=Dict(id=>Int(id==actor) for id in LW.IDS)
    counts=[0,0,0,0,0,0,0,1]
    spec=(typed_food=true,food_batch_expiry=true,initial_shared_food_counts=counts,
          initial_personal_food_counts=Dict(Symbol(actor)=>counts))
    foods=LW.food_resources(spec,scene,NamedTuple[],Int[],1,stores)
    foods.waste["facilities"]["home"]=zeros(Int,8)
    @test foods.shared==foods.personal[actor]==last(LW.item_terms(Int[],counts))==vcat(counts,0,0)
    @test LW.food_restore_kinds!(nothing)===nothing
    # A serialized pre-shellfish state has 8 columns only in dense counters.
    for counter in (foods.shared,foods.initial,foods.added,foods.consumed,foods.processed,
                    foods.scratch,foods.waste["counts"],values(foods.personal)...)
        resize!(counter,8)
    end
    stream=IOBuffer()
    serialize(stream,foods)
    restored=deserialize(seekstart(stream))
    malformed=deepcopy(restored)
    pop!(malformed.waste["counts"])
    @test_throws ArgumentError LW.food_restore_kinds!(malformed)
    @test length(malformed.initial)==8
    original_store=restored.personal[actor]
    @test LW.food_restore_kinds!(restored)===restored
    @test restored.personal[actor]===original_store
    @test LW.food_restore_kinds!(restored)===restored
    @test restored.initial==2 .* vcat(counts,0,0)
    @test LW.food_audit!(restored,scene,Int[],1,stores)===nothing
    terms=LW.D("give_food"=>copy(counts),"want_food"=>zeros(Int,8))
    items=LW.D("offers"=>LW.D("open"=>terms),"records"=>Any[deepcopy(terms)])
    @test LW.item_restore_food_terms!(nothing)===nothing
    @test LW.item_restore_food_terms!(LW.item_restore_food_terms!(items))===items
    @test terms["give_food"]==original_store && terms["want_food"]==zero(original_store)
    @test LW.item_food_available(restored,actor,terms["give_food"])
    @test items["records"][1]["give_food"]==counts
end

@testset "shelf life begins at harvest, shellfish tracked separately from fish" begin
    body=LW.RDLBody
    raw,cooked=body.RAW_SHELLFISH,body.COOKED_SHELLFISH
    actor=first(LW.IDS)
    for batch in (false,true)
        scene=LW.world(true)
        for id in LW.IDS
            scene.inventory[id]=id==actor ? 2 : 0
        end
        stores=Dict(id=>0 for id in LW.IDS)
        spec=(typed_food=true,food_batch_expiry=batch,
              initial_inventory_kinds=[id==actor ? [raw,cooked] : Int[] for id in LW.IDS])
        sites=Any[(food_kind=raw,shellfish_bed=true)]
        stock=[3]
        foods=LW.food_resources(spec,scene,sites,stock,0,stores)
        @test LW.food_process!(foods,actor;kind=raw)=="processing"
        @test LW.food_expire_fish!(foods,scene,nothing,sites,stock,stores,0,1)==0
        @test foods.site_kinds==[raw] && stock==[3]
        @test foods.inventory[actor]==fill(body.SPOILED_FOOD,2)
        @test foods.progress[actor]==(0,0)
        @test foods.game.expired_fish==0
        @test foods.game.expired_by_kind[raw]==foods.game.expired_by_kind[cooked]==1
        @test LW.food_audit!(foods,scene,stock,0,stores)===nothing
    end
    @test LW.food_fresh_context(cooked,0,0).bonus>0
    @test LW.food_aroma_feature(raw)!=LW.food_aroma_feature(cooked)
    @test LW.game_food_skill(raw)==LW.game_food_skill(body.FISH_FOOD)
    @test LW.food_storage_survival(nothing,raw,1)==LW.food_storage_survival(nothing,cooked,1)==.5
    map=LW.D("food_taste_experiences"=>LW.D(),"acquisition"=>LW.D("methods"=>LW.D(
        "pickup"=>LW.D("energy_successes"=>2,"spent_energy"=>4.),
        "fishing"=>LW.D("energy_successes"=>1,"spent_energy"=>30.))))
    tasted=LW.D("composition"=>[.15,.75,.1],"samples"=>1)
    map["food_taste_experiences"][LW.food_taste_key(body.COOKED_FISH,2)]=tasted
    @test LW.food_storage_loss_forecast(map,raw)===nothing
    map["food_taste_experiences"][LW.food_taste_key(cooked,2)]=tasted
    @test LW.food_storage_loss_forecast(map,raw)["effort"]==2.
    @test LW.owned_food_loss_evidence(map,nothing,raw)["source"]=="remembered_shellfish_use_and_acquisition"
end
