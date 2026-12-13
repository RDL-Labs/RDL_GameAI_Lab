using Test
include("../../src/lw/LW.jl")
const M = LW.Materials

@testset "Vine frame and long grass" begin
    short = M.World(1, 0; vines=2, long_grass=6)
    @test M.build_frame!(short) == :insufficient_vines
    @test M.weave_basket!(short) == :requires_frame
    @test (short.transport.vines, short.transport.long_grass) == (2, 6)
    partial = M.World(1, 0; vines=3, long_grass=5)
    @test M.build_frame!(partial) == :frame
    @test M.weave_basket!(partial) == :insufficient_grass
    @test partial.transport.long_grass == 5
    @test M.load_clay!(partial, 1) == :unfinished
end

@testset "Clay bank to camp and pottery" begin
    world = M.World(4, 2; vines=3, long_grass=6, site=:bank)
    basket = world.transport
    original = copy(world.pieces)
    @test M.build_frame!(world) == :frame
    @test M.weave_basket!(world) == :woven
    @test (basket.vines, basket.long_grass) == (0, 0)
    @test M.build_frame!(world) == :already_started
    for id in 1:3
        @test M.load_clay!(world, id) == :loaded
    end
    @test M.load_clay!(world, 1) == :already_loaded
    @test M.load_clay!(world, 4) == :full
    @test M.carry_basket!(world, :camp) == :arrived
    @test M.wet!(world, 1) == :unload_first
    @test M.unload_basket!(world) == :unloaded
    @test M.unload_basket!(world) == :empty
    @test basket.piece_sites == [:camp, :camp, :camp, :bank]
    @test M.load_clay!(world, 4) == :out_of_reach
    @test M.wet!(world, 1) == :wetted
    @test M.form_bowl!(world, 1) == :formed
    @test M.expose!(world, 1, 120) == :dry
    @test M.expose!(world, 1, 180; heat=3) == :fired
    @test M.properties(original[1]).retains_water
    @test M.load_clay!(world, 1) == :not_clay_lump
    M.carry_basket!(world, :bank)
    @test M.load_clay!(world, 4) == :loaded
    M.carry_basket!(world, :camp)
    M.unload_basket!(world)
    @test all(==(:camp), basket.piece_sites)
    @test world.pieces == original
    @test count(p -> p.substance == :clay, world.pieces) == 3
end
