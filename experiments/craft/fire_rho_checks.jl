# Local world-only test. Seed, placement, initial glow, fuel, times and
# interventions are fixtures; no clock or action rule is installed in lw_day.
using Test, Serialization
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")

function rho_fire_fixture(kind; start=37, glow=LW.HEARTH_RULES.strong_ember_s)
    trees = LW.tree_landscape_scene(20261005).tree_resources
    branches = [p for id in sort!(collect(keys(trees.trees))) for p in LW.tree_parts(trees,id,:branch,0)]
    fire = LW.Hearth(0.,4.; kind, now_s=start, ember_s=glow)
    @assert LW.feed_branch!(fire,trees,first(branches),0)
    (;fire,trees,branches)
end

function fire_signature(fire)
    (;fire.kind, fire.position, fire.now_s, fire.hot_s, fire.ember_s, drying=copy(fire.drying),
      balance=LW.fire_balance(fire), phase=LW.fire_phase(fire), visual=LW.fire_visual(fire),
      heat=LW.fire_heat_at(fire,fire.position))
end

@testset "Fire rho: common clock, independent of fixture and observer" begin
    @test_throws ArgumentError LW.Hearth(0,0;kind=:unknown)
    @test length(LW.hearth_sources(:lit_surroundings)) == 2
    @test only(LW.hearth_uses(:torch)).operation == only(LW.hearth_uses(:hearth)).operation
    for kind in (:torch,:hearth)
        (;fire) = rho_fire_fixture(kind)
        start = fire.now_s
        rules = LW.HEARTH_RULES
        @test LW.world_fire_rho(fire) == (kind == :torch ? :low : :medium)
        @test LW.world_fire_rho(fire;distant=true) == :low
        @test LW.world_fire_rho(fire;rho=:low,expose=identity) == :medium
        @test LW.world_fire_rho(fire;rho=:low,combustion=identity) == :high
        @test_throws ArgumentError LW.advance_fire!(fire,start+1;rho=:unknown)
        @test_throws ArgumentError LW.dry_fire_signal(fire,start-1)
        before = fire_signature(fire)
        end_flame = fire.dry_wood
        end_heat = end_flame + rules.ember_cap_s - rules.strong_ember_s + 1
        end_hot = end_flame + rules.ember_cap_s
        # Read-only previews in deliberately nonmonotone order.
        for elapsed in (end_hot+1,0,end_flame,end_flame-1,end_flame+1,end_heat-1,end_heat,end_hot-1,end_hot)
            until_s = start + elapsed
            signal = LW.dry_fire_signal(fire,until_s)
            reference = deepcopy(fire)
            LW.advance_fire!(reference,until_s;rho=:medium)
            @test signal.phase == LW.fire_phase(reference)
            @test signal.heat == LW.fire_heat_at(reference,fire.position)
            @test signal.light_source == LW.fire_output(reference).light_source
            @test signal.flame_left + signal.glow_left == max(0,end_hot-elapsed)
            for rho in (:low,:high,:auto)
                other = deepcopy(fire)
                LW.advance_fire!(other,until_s;rho)
                @test fire_signature(other) == fire_signature(reference)
            end
        end
        @test before == fire_signature(fire)
        high = deepcopy(fire)
        automatic = deepcopy(fire)
        for t in start+1:start+end_hot+5
            LW.advance_fire!(high,t;rho=:high)
            LW.advance_fire!(automatic,t;distant=isodd(t))
            @test (automatic.ember_s,automatic.hot_s,automatic.dry_wood,automatic.burned) ==
                  (high.ember_s,high.hot_s,high.dry_wood,high.burned)
        end
        @test LW.fire_visual(automatic) === nothing
        @test_throws ArgumentError LW.advance_fire!(automatic,start)
        # The heat intervals are still delivered once, even after future reads.
        exposed = Tuple{Symbol,Int}[]
        observer(h,n) = push!(exposed,(LW.fire_phase(h),n))
        LW.advance_fire!(fire,start+end_hot+5;rho=:low,expose=observer)
        LW.advance_fire!(fire,start+end_hot+5;rho=:low,expose=observer)
        @test exposed == [(:flame,end_flame),(:embers,end_heat-end_flame),(:faint,end_hot-end_heat),(:out,5)]
        @test fire_signature(fire) == fire_signature(automatic)
        @test LW.collect_ash!(fire) == div(end_flame,rules.wood_per_ash)
        @test LW.collect_ash!(fire) == 0
    end
end

@testset "Fire fixtures: camp torch and hearth retain distinct ranges at every rho" begin
    torch = rho_fire_fixture(:torch).fire
    hearth = rho_fire_fixture(:hearth).fire
    target = LW.fire_visual(torch)
    @test target.light_source == LW.CAMP_TORCH_DEFAULTS.light_source
    @test (target.radius,target.height) == (LW.CAMP_TORCH_DEFAULTS.radius,LW.CAMP_TORCH_DEFAULTS.height)
    blocker = (x=0.,z=0.,radius=.5,height=3.,color="gray",solid=true,light_source=0.)
    @test length(LW.light_fan([target],(0.,-4.),0.;night=true)) == 1
    @test isempty(LW.light_fan([target,blocker],(0.,-4.),0.;night=true))
    for fire in (torch,hearth)
        field = LW.prepare_local_lighting([LW.fire_visual(fire)])
        lit = LW.local_illumination(field,(5.,4.),0.)
        heat = LW.fire_heat_at(fire,(1.,4.))
        @test (lit>0.) == (fire.kind == :hearth)
        @test (heat>0) == (fire.kind == :hearth)
        @test LW.fire_heat_at(fire,fire.position) == 3
        println((;fire.kind, rho=LW.world_fire_rho(fire), lit_at_5=lit, heat_at_1=heat))
    end
end

@testset "Interventions: relight, partial ash, wet branch, checkpoint and handoff" begin
    scene = rho_fire_fixture(:torch)
    reference = deepcopy(scene)
    auto = scene.fire
    exact = reference.fire
    flows = NamedTuple[]
    log_flow(h,flux) = push!(flows,(;start=h.now_s,flux...))
    for f in (auto,exact)
        @test LW.dry_fire_signal(f,560).phase == :out
    end
    for (i,current) in enumerate((scene,reference))
        (;fire,trees,branches) = current
        rho = i==1 ? :auto : :high
        LW.advance_fire!(fire,180;rho)
        @test LW.collect_ash!(fire) == 2
        @test LW.feed_branch!(fire,trees,branches[2],0;moisture=1.)
        @test LW.world_fire_rho(fire;distant=true) == :high
        @test_throws ArgumentError LW.dry_fire_signal(fire,560)
        @test LW.advance_fire!(fire,181;rho) == :flame
    end
    buffer = IOBuffer()
    serialize(buffer,auto)
    auto = deserialize(seekstart(buffer))
    @test fire_signature(auto) == fire_signature(exact)
    LW.advance_fire!(auto,400;rho=:low)
    for t in 182:400
        LW.advance_fire!(exact,t;rho=:high)
    end
    @test fire_signature(auto) == fire_signature(exact)
    @test LW.world_fire_rho(auto) == :low
    @test LW.dry_fire_signal(auto,560).phase != :out
    cold = rho_fire_fixture(:hearth;start=400,glow=0).fire
    @test LW.dry_fire_signal(cold,450).phase == :out
    @test LW.share_embers!(auto,cold,auto.ember_s)
    @test LW.dry_fire_signal(auto,450).phase == :out
    @test LW.dry_fire_signal(cold,450).phase == :flame
    # A new forecast cannot revive the extinguished donor or consume its fuel.
    remaining = auto.dry_wood
    LW.advance_fire!(auto,1_000_000)
    @test auto.dry_wood == remaining > 0 && LW.fire_phase(auto) == :out
    @test LW.collect_ash!(auto)+2 == div(auto.burned,LW.HEARTH_RULES.wood_per_ash)

    detailed = rho_fire_fixture(:hearth).fire
    initial = detailed.ember_s
    LW.advance_fire!(detailed,900;distant=true,combustion=log_flow)
    @test sum(f.span for f in flows) == 900-37
    @test sum(f.flame_s for f in flows) == detailed.burned == detailed.supplied
    @test any(f->f.flame_s>0 && f.glow_used_s>0,flows)
    @test initial+sum(f.glow_formed_s-f.glow_used_s for f in flows) == detailed.ember_s == 0
    println((;flows))
    # Close to the maximum clock the duration must not overflow on preview.
    late = rho_fire_fixture(:torch;start=typemax(Int)-1).fire
    @test LW.dry_fire_signal(late,typemax(Int)).flame_left == late.dry_wood-1
    @test LW.advance_fire!(late,typemax(Int)) == :flame
end

@testset "Stable signal windows match explicit time progression" begin
    for kind in (:hearth,:torch)
        (;fire,trees,branches) = rho_fire_fixture(kind;start=0)
        @test LW.fire_window(fire,50).end_s == 50
        @test LW.fire_window(fire,10_000).end_s == fire.dry_wood
        @test LW.fire_window(fire,10_000;rho=:high).end_s == 90
        @test LW.advance_fire!(fire,10) == :flame
        @test_throws ArgumentError LW.fire_window(fire,9)
        @test LW.feed_branch!(fire,trees,branches[2],0;moisture=.2)
        @test LW.feed_branch!(fire,trees,branches[3],0;moisture=.7)
        @test LW.fire_window(fire,10_000;distant=true).end_s < 90
        oracle = deepcopy(fire)
        stop = 2000
        planned = NamedTuple[]
        while fire.now_s < stop
            signal = LW.fire_window(fire,stop)
            @test fire.now_s < signal.end_s <= stop
            push!(planned,signal)
            @test all(fire.now_s:signal.end_s-1) do t
                LW.advance_fire!(oracle,t;rho=:high)
                actual = LW.fire_output(oracle)
                LW.fire_phase(oracle) == signal.phase && actual.heat == signal.heat &&
                    actual.light_source == signal.light_source && actual.heat_radius == signal.heat_radius
            end
            LW.advance_fire!(fire,signal.end_s)
            LW.advance_fire!(oracle,signal.end_s;rho=:high)
            @test fire_signature(fire) == fire_signature(oracle)
        end
        @test first(planned).phase == :flame && last(planned).phase == :out
        @test LW.fire_window(fire,typemax(Int)).end_s == typemax(Int)
    end
end
