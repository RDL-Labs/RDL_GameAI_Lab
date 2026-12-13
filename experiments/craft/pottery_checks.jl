using Test
include("../../src/lw/LW.jl")
const M = LW.Materials
const rules = M.CLAY_RULES

@testset "LW clay and pottery" begin
    world = M.World(2, rules.forming_water)
    bowl, lump = world.pieces
    @test M.form_bowl!(world, 1) == :not_moldable
    @test M.wet!(world, 1) == :wetted
    @test M.wet!(world, 1) == :already_wet
    @test M.wet!(world, 2) == :insufficient_water
    @test world.water == lump.moisture == 0
    @test M.form_bowl!(world, 1) == :formed
    @test M.fill_water!(world, 1, 1) == :not_a_vessel
    @test !M.properties(bowl).retains_water
    dry = rules.forming_water * rules.drying_seconds_per_unit
    fire = rules.firing_seconds
    heat = rules.firing_heat
    @test M.expose!(world, 1, dry-1) == :drying
    @test M.expose!(world, 1, fire; heat) == :too_wet
    @test bowl.firing_seconds == 0
    @test M.expose!(world, 1, 1) == :dry
    @test M.expose!(world, 1, fire; heat=heat-1) == :dry
    @test M.expose!(world, 1, fire-1; heat) == :firing
    @test !M.properties(bowl).retains_water
    resumed = deepcopy(world)
    @test M.expose!(world, 1, 1; heat) == :fired
    @test M.properties(bowl).retains_water
    @test M.properties(bowl).capacity == rules.vessel_capacity
    @test M.expose!(world, 1, fire; heat) == :already_fired
    @test M.wet!(world, 1) == :rigid
    @test M.expose!(world, 2, fire; heat) == :fired
    @test M.properties(lump).rigid && !M.properties(lump).retains_water
    @test length(world.pieces) == 2
    @test world.water + world.evaporated + sum(p.moisture for p in world.pieces) == rules.forming_water
    M.expose!(resumed, 1, 1)
    @test M.expose!(resumed, 1, 1; heat) == :firing
    @test resumed.pieces[1].firing_seconds == 1
    @test_throws ArgumentError M.expose!(world, 1, -1)
    world.water += rules.vessel_capacity # supply from river after firing
    @test M.fill_water!(world, 2, 1) == :not_a_vessel
    @test M.fill_water!(world, 1, rules.vessel_capacity) == :filled
    @test M.fill_water!(world, 1, 1) == :insufficient_capacity
    @test world.water == 0 && bowl.contents == rules.vessel_capacity
    println("bowl: ", M.properties(bowl), " evaporated=", world.evaporated, " stored=", bowl.contents)
end
