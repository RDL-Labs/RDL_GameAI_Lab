include("stone_site_checks.jl")

# Local comparison only: full observed properties and a fixed trip.
# The same aptitude and carrying costs apply to both uses.
const TRIAL_FIT = (plate=(size=.34, shape=:flatness), grinder=(size=.15, shape=:roundness))
function stone_score(stone, use)
    goal = getproperty(TRIAL_FIT, use)
    fit = max(0., 1 - abs(stone.size - goal.size)/goal.size)
    .45 * getproperty(stone, goal.shape) + .35 * fit + .10 * stone.hardness +
        .10 * stone.roughness - .10 * stone.mass/5
end

function paired_choices(stones)
    feasible = filter(s -> s.mass <= 5, stones)
    isempty(feasible) && return nothing
    (plate=argmax(s -> stone_score(s, :plate), feasible),
     grinder=argmax(s -> stone_score(s, :grinder), feasible))
end

@testset "Shared candidates and finite stock" begin
    site = L.StoneSite(:riverbank, (0.,0.), 5, 42)
    sample = L.search_stones!(site, 0)
    @test length(sample) == 4
    @test L.search_stones!(site, 1) == sample
    for s in sample
        println((s.site_ref, round.((s.size,s.flatness,s.roundness,s.mass,
            stone_score(s,:plate),stone_score(s,:grinder)); digits=3)))
    end
    picked = paired_choices(sample)
    println("plate=",picked.plate.site_ref," grinder=",picked.grinder.site_ref)
    taken = L.take_stone!(site, picked.plate.site_ref)
    @test taken == picked.plate
    @test isnothing(L.take_stone!(site, taken.site_ref))
    again = L.search_stones!(site, 2)
    @test length(intersect(sample,again)) == 3
    @test site.remaining == 0
    @test L.search_stones!(site,301) == again
    buffer = IOBuffer()
    serialize(buffer, site)
    seekstart(buffer)
    restored = deserialize(buffer)
    fresh = L.search_stones!(site,601)
    @test L.search_stones!(restored,601) == fresh
    @test isempty(intersect(getproperty.(fresh,:site_ref),getproperty.(again,:site_ref)))
    @test isnothing(L.take_stone!(site,again[1].site_ref))
    @test length(fresh) + site.remaining + 1 == 5
    @test_throws ArgumentError L.search_stones!(site,600)
    items = L.stone_trial_items([taken], L.world(true); kind=6)
    @test L.item_snapshot(items)["items"][1]["stone"] == taken
    for s in fresh
        L.take_stone!(site,s.site_ref)
    end
    @test isempty(L.search_stones!(site,1000))
end

for terrain in (:riverbank,:outcrop)
    different = feasible = 0
    for seed in 1:1000
        candidates = L.search_stones!(L.StoneSite(terrain,(0.,0.),4,seed),0)
        chosen = paired_choices(candidates)
        isnothing(chosen) && continue
        feasible += 1
        if different == 0 && chosen.plate.site_ref != chosen.grinder.site_ref
            println(terrain, " first split seed=", seed)
            for s in chosen
                println(s.site_ref, " ", round.((s.size, s.flatness, s.roundness, s.mass,
                    stone_score(s,:plate), stone_score(s,:grinder)); digits=3))
            end
        end
        different += chosen.plate.site_ref != chosen.grinder.site_ref
    end
    println(terrain, " different=",different," feasible=",feasible)
    @test 0 < different < feasible
end
