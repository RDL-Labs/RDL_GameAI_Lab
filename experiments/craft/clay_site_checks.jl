using Test, Serialization, JSON3
include("../../src/lw/LW.jl")
const M = LW.Materials
@testset "Finite clay banks on LW map" begin
    path=joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")
    scene=JSON3.read(read(isempty(ARGS) ? path : first(ARGS))).scene
    sites=LW.clay_sites(scene)
    @test length(unique(s.location for s in sites))==length(sites)==6
    @test JSON3.write(sites)==JSON3.write(LW.clay_sites(scene))
    for s in sites
        x,z=s.position
        @test LW.landscape_material(scene.landscape,s.position)=="bank"
        @test all(o->hypot(o.x-x,o.z-z)>=o.radius+LW.CLAY_BANK.clearance,
            Iterators.flatten((scene.obstacles,scene.low_obstacles)))
        @test all(o->hypot(o.x-x,o.z-z)>=LW.CLAY_BANK.clearance,scene.food)
    end
    println(JSON3.write(sites))
    site=first(sites)
    n=site.remaining
    world=M.World(0,2;vines=3,long_grass=6)
    @test LW.dig_clay!(world,site)==:out_of_reach
    @test isempty(world.pieces) && site.remaining==n
    M.build_frame!(world)
    M.weave_basket!(world)
    M.carry_basket!(world,site.location)
    @test LW.dig_clay!(world,sites[2])==:out_of_reach
    id=LW.dig_clay!(world,site)
    @test id==1 && site.remaining==n-1
    @test M.load_clay!(world,id)==:loaded
    io=IOBuffer()
    serialize(io,(world,site))
    world,site=deserialize(seekstart(io))
    M.carry_basket!(world,:camp)
    @test M.unload_basket!(world)==:unloaded
    @test M.wet!(world,id)==:wetted
    @test M.form_bowl!(world,id)==:formed
    @test M.expose!(world,id,120)==:dry
    @test M.expose!(world,id,180;heat=3)==:fired
    M.carry_basket!(world,site.location)
    for i in 2:n
        @test LW.dig_clay!(world,site)==i
    end
    @test LW.dig_clay!(world,site)==:depleted
    @test site.remaining==0 && length(world.pieces)==length(world.transport.piece_sites)==n
end
