using Test
include("pottery_checks.jl")

@testset "Local waterworks" begin
    sites = M.WaterSites(:bank, 10)
    world = M.World(1, 2; site=:camp)
    M.wet!(world, 1)
    M.form_bowl!(world, 1)
    M.expose!(world, 1, 120)
    M.expose!(world, 1, 180; heat=3)
    @test M.flow!(sites, :bank, 4) == 0
    bank = M.dig_basin!(sites, :bank, 5)
    @test bank.water == 0
    @test M.flow!(sites, :bank, 9) == 5
    @test M.fill_water!(world, 1, 1; sites) == :no_basin
    @test M.dig_channel!(sites, :camp) == :no_basin
    camp = M.dig_basin!(sites, :camp, 3)
    @test M.flow!(sites, :camp, 4) == 0
    @test M.dig_channel!(sites, :camp) == :connected
    @test M.dig_channel!(sites, :camp) == :already_connected
    @test M.flow!(sites, :camp, 4) == 3
    @test M.fill_water!(world, 1, 4; sites) == :insufficient_water
    @test M.flow!(sites, :camp, 0) == 0
    @test camp.water == 3
    @test M.fill_water!(world, 1, 3; sites) == :filled
    M.dig_basin!(sites, :camp, 2)
    @test M.flow!(sites, :camp, 9) == 2
    @test M.fill_water!(world, 1, 2; sites) == :insufficient_capacity
    @test M.fill_water!(world, 1, 1; sites) == :filled
    @test M.flow!(sites, :bank, 5) == 0
    @test sites.supply == world.water == 0
    @test bank.water + camp.water + world.pieces[1].contents == 10
    @test_throws ArgumentError M.flow!(sites, :camp, -1)
    @test_throws ArgumentError M.dig_basin!(sites, :bank, 0)
    println("bank=", bank.water, " camp=", camp.water, " vessel=", world.pieces[1].contents)
end
