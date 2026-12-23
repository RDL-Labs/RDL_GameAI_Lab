using Test
include("../../src/body/RDLBody.jl")

@testset "Food IDs and shellfish processing" begin
    B=RDLBody
    @test (B.FRUIT_FOOD,B.MEAT_FOOD,B.RAW_ACORN,B.ACORN_MEAL,B.FISH_FOOD,
        B.SPOILED_FOOD,B.COOKED_FISH,B.SALTED_FISH)==Tuple(1:8)
    @test (B.RAW_SHELLFISH,B.COOKED_SHELLFISH)==(9,10)
    @test B.FOOD_KIND_IDS==Tuple(eachindex(B.FOOD_KIND_IDS))
    for table in (B.FOOD_KIND_LABELS,B.FOOD_APPEARANCE,B.FOOD_EDIBLE,B.FOOD_STORAGE,
                  B.FOOD_PROCESS_OUTPUT,B.FOOD_PROCESS_TICKS,B.FOOD_COMPOSITION,
                  B.FOOD_LIKING,B.FOOD_NUTRIENT_ENERGY)
        @test length(table)==length(B.FOOD_KIND_IDS)
    end
    @test allunique(B.FOOD_APPEARANCE) && allunique(B.FOOD_KIND_LABELS)
    raw,cooked=B.RAW_SHELLFISH,B.COOKED_SHELLFISH
    @test !B.food_edible(raw) && B.food_edible(cooked)
    @test B.FOOD_STORAGE[raw]==B.FOOD_STORAGE[cooked]=="same_day"
    @test B.FOOD_PROCESS_OUTPUT[raw]==cooked && B.FOOD_PROCESS_OUTPUT[cooked]==0
    @test B.FOOD_PROCESS_TICKS[raw]==B.FOOD_PROCESS_TICKS[B.FISH_FOOD]>0
    @test B.FOOD_NUTRIENT_ENERGY[raw]==B.FOOD_NUTRIENT_ENERGY[cooked]==(6.,30.,4.)
end

@testset "Shellfish taste and digestion" begin
    B=RDLBody
    for macronutrients in (false,true)
        gut=B.Digestion(;macronutrients,reserve=50.)
        body=macronutrients ? B.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second) :
            B.Body(10.,0.,50.,0.)
        energy=B.body_energy(body)
        @test_throws ErrorException B.ingest!(gut,B.RAW_SHELLFISH,energy,0)
        @test isempty(gut.records) && gut.gut==0
        taste=B.ingest!(gut,B.COOKED_SHELLFISH,energy,0)
        @test taste>0 && only(gut.records).kind==B.COOKED_SHELLFISH
        @test B.body_energy(body)==energy && gut.gut==1
        @test gut.gut_components==B.FOOD_COMPOSITION[B.RAW_SHELLFISH]
        B.digest!(gut,body,B.DIGEST_SECONDS)
        snapshot=B.digestion_snapshot(gut)
        @test snapshot["eaten"]==1 && snapshot["absorbed"]≈B.MEAL_ENERGY
        macronutrients && @test abs(snapshot["energy_residual"])<=1e-6
    end
end
