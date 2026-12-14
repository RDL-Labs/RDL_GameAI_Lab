using Test, Serialization
include("../../src/lw/LW.jl")
const L = LW

function run_trial()
    for terrain in (:riverbank, :outcrop)
        site = L.StoneSite(terrain, (0., 0.), 1000, 20261214)
        stones = [L.discover_stone!(site) for _ in 1:1000]
        @test site.remaining == 0
        @test isnothing(L.discover_stone!(site))
        println(terrain, " mean size, roundness, flatness, mass: ",
            [round(sum(getproperty(s, k) for s in stones)/length(stones); digits=3)
             for k in (:size, :roundness, :flatness, :mass)])
    end
    site = L.StoneSite(:riverbank, (0., 0.), 3, 42)
    first_stone = L.discover_stone!(site)
    io = IOBuffer()
    serialize(io, site)
    seekstart(io)
    restored = deserialize(io)
    second = L.discover_stone!(site)
    @test L.discover_stone!(restored) == second
    world = L.world(true)
    empty!(world.obstacles)
    a, b = L.IDS[1:2]
    for actor in (a,b)
        world.positions[actor] = (0.,0.)
        world.inventory[actor] = 0
    end
    items = L.stone_trial_items([first_stone, second], world; kind=6)
    stores = Dict(actor=>0 for actor in L.IDS)
    act(actor, action, t) = L.item_execute!(items, nothing, world, stores, (0.,0.),
        actor, "stone:$t", action, t*1_000_000; item_id=1)["status"]
    @test act(a,"item_pickup",1) == "picked_up"
    @test act(b,"item_pickup",2) == "unavailable"
    @test act(a,"item_drop",3) == "dropped"
    @test act(b,"item_pickup",4) == "picked_up"
    L.item_audit!(items,world)
    snapshot = L.item_snapshot(items)["items"]
    @test snapshot[1]["owner"] == b
    @test snapshot[1]["stone"] == first_stone
    @test snapshot[2]["stone"] == second
    @test site.remaining + length(snapshot) == 3
end
@testset "Finite stone sites" begin
    run_trial()
end
