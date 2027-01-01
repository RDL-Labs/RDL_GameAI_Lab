using Test
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")

# Designer checks only. This closure asks what could be reached in principle.
# It does not allocate scarce inputs, execute a recipe or populate anyone's MB.
function possible_craft_results(inputs...)
    possible=Set{Symbol}(inputs)
    pending=collect(possible)
    while !isempty(pending)
        for relation in LW.craft_uses(pop!(pending))
            issubset(relation.needs,possible) || continue
            for output in relation.gives
                output in possible && continue
                push!(possible,output)
                push!(pending,output)
            end
        end
    end
    possible
end

@testset "Island deer resources: sources and uses" begin
    for edge in LW.DEER_RESOURCE_RELATIONS
        @test !isempty(edge.needs) && !isempty(edge.gives)
        @test all(item->edge in LW.craft_uses(item),edge.needs)
        @test all(item->edge in LW.craft_sources(item),edge.gives)
    end
    @test all(!isempty(LW.craft_uses(part)) && !isempty(LW.craft_sources(part)) for part in
        (:raw_meat,:animal_fat,:pelt,:fur_hide,:hide,:hair,:bone,:marrow,:antler,:sinew,
         :intestine,:stomach,:bladder,:hoof,:tooth,:blood,:offal))
    @test Set(first(r.needs) for r in LW.craft_sources(:fishhook))==Set((:antler,:bone))
    @test Set(first(r.needs) for r in LW.craft_sources(:bonded_joint))==Set((:animal_glue,:soft_resin))
    @test only(LW.craft_sources(:cooked_meat)).operation==only(LW.hearth_sources(:heated_food)).operation
    @test isempty(LW.hearth_uses(:tallow))
    @test LW.craft_sources(:live_ember)==LW.hearth_sources(:live_ember)
    @test LW.craft_sources(:dry_wood)==LW.hearth_sources(:dry_wood)
end

@testset "Island deer resources: conditions, alternatives and missing traits" begin
    fishing=(:stick,:cutting_edge,:tensile_strength)
    @test :fishing_rod in possible_craft_results(:shed_antler,:long_grass,fishing...)
    @test :fishing_rod in possible_craft_results(:deer_carcass,:flexible,fishing...)
    @test :fishing_rod ∉ possible_craft_results(:shed_antler,fishing...)
    found=possible_craft_results(:deer,:shedding,:antler_attached,:weathered_bone,:striking_stone,
                                 :cutting_edge,:fresh)
    @test :antler in found && :bone in found
    @test :bone_fragments in found
    @test :marrow in possible_craft_results(:bone,:marrow_present,:striking_stone)
    @test isdisjoint(found,(:raw_meat,:animal_fat,:pelt,:marrow,:deer_carcass,:leaf_antler))
    remains=possible_craft_results(:deer_carcass,:cutting_edge)
    @test :bone in remains && :sinew in remains && :pelt in remains
    @test isdisjoint(remains,(:raw_meat,:blood,:animal_fat,:antler,:fur_hide))
    @test :carried_water in possible_craft_results(:bladder,:intact,:cord,:watertight,:water)
    @test :carried_water ∉ possible_craft_results(:stomach,:cord,:watertight,:water)
    @test :heatproof_vessel ∉ possible_craft_results(:bladder,:intact,:cord,:watertight)
    @test :faint_light ∉ possible_craft_results(:pelt,:fur_intact)
    @test :faint_light in possible_craft_results(:pelt,:fur_intact,:retained_luminescence)
    @test :ornament in possible_craft_results(:deer,:antler_attached,:living_buds,:spring,
                                              :shedding,:leaves_intact)
    @test :tallow in possible_craft_results(:animal_fat,:heatproof_vessel,:heat)
    @test any(r->r.operation==:burn && r.needs==(:tallow,:wick,:lamp,:live_ember),
              LW.craft_sources(:light))
    fire=(:fire_starter,:branch,:dry)
    @test :cooked_meat in possible_craft_results(fire...,:raw_meat,:facility)
    @test :bonded_joint in possible_craft_results(fire...,:hard_resin,:parts)
    @test :bonded_joint in possible_craft_results(fire...,:sinew,:cutting_edge,:water,
                                                  :dry_clay,:bowl,:heat_resistant,:parts)
    @test :bonded_joint ∉ possible_craft_results(fire...,:sinew,:cutting_edge,:water,:parts)
end
