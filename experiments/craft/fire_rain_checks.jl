# Local world trial. The fire gets a constant liquid rain intensity during
# each specified interval. No island daily total is used as an hourly rate.
include("rain_shelter_checks.jl")

function rain_fire_fixture()
    (;island,world,district,trees,obstacles,branch)=branch_rain_fixture()
    home=LW.ISLAND_DISTRICT.local_home
    roofs=LW.personal_houses((;home,personal_houses=true,landscape=district,obstacles,food=[]),[LW.IDS[1]])
    house=only(roofs)
    vegetation=WetIsland.island_vegetation(island,world;first_day=136,
        weather_seed=WetIsland.ISLAND_WATER.seed,moving_clouds=true)
    surface=WetIsland.SurfaceWetness(vegetation)
    branch_sky!(surface,LW.island_cell_from_district(district,home))
    fire=LW.Hearth(house.x,house.z;ember_s=LW.HEARTH_RULES.starter_ember_s)
    @test LW.under_roof(roofs,fire.position)
    @test LW.feed_island_branch!(fire,trees,branch,surface.day,surface)
    fresh=deepcopy(fire)
    @test LW.advance_fire!(fire,60)==:flame
    @test (fire.supplied,fire.dry_wood,LW.fire_reserve_s(fire))==(301,241,61.)
    (;fire,fresh,roofs,trees,branch,day=surface.day)
end

# The heat recipient sees intervals before fuel and heat are updated.
function rain_fire_trace(start,rain_mm_h,roofs)
    fire=deepcopy(start)
    ends=Dict{Symbol,Int}()
    flows=NamedTuple[]
    function receive!(h,span)
        ends[LW.fire_phase(h)]=h.now_s+span
        @test (LW.fire_heat_at(h,h.position)>0)==(LW.fire_phase(h)!=:out)
    end
    function account!(h,flux)
        @test flux.glow_used_s==flux.natural_loss_s+flux.rain_loss_s+flux.overflow_s
        @test min(flux.natural_loss_s,flux.rain_loss_s,flux.overflow_s)>=0
        push!(flows,flux)
    end
    @test LW.advance_fire!(fire,600;rain_mm_h,roofs,expose=receive!,combustion=account!)==:out
    @test LW.fire_reserve_s(start)+sum(f.glow_formed_s-f.glow_used_s for f in flows)==0
    @test fire.now_s==ends[:out]==600 && fire.hot_s==get(ends,:faint,ends[:flame])
    @test LW.fire_visual(fire)===nothing && LW.fire_heat_at(fire,fire.position)==0
    balance=LW.fire_balance(fire)
    @test fire.burned+balance.dry+balance.damp==balance.supplied
    @test fire.burned==balance.ash*LW.HEARTH_RULES.wood_per_ash+balance.remainder
    (;flame_end=ends[:flame],out=fire.hot_s,remaining=balance.dry,
      rain_loss=sum(f.rain_loss_s for f in flows))
end

function rain_fire_checks()
    (;fire,fresh,roofs,trees,branch,day)=rain_fire_fixture()
    @test :rain in only(LW.hearth_sources(:rain_heat_loss)).needs
    @test :rain_blocked in only(LW.hearth_sources(:sheltered_heat)).needs
    @test LW.world_fire_rho(fire;distant=true,rain_mm_h=16.)==:high
    @test LW.world_fire_rho(fire;distant=true,rain_mm_h=16.,roofs)==:low
    @test LW.fire_window(fire,600;rho=:low,rain_mm_h=16.).end_s==121
    @test LW.fire_window(fire,600;rho=:low,rain_mm_h=16.,roofs).end_s==301

    for (rate,flame,out) in ((0.,301,421),(2.,301,397),(6.,301,370),(8.,301,332),
                             (12.,182,182),(16.,121,121),(32.,81,81))
        open=rain_fire_trace(fire,rate,())
        covered=rain_fire_trace(fire,rate,roofs)
        @test (open.flame_end,open.out,open.remaining)==(flame,out,fire.supplied-flame)
        @test covered==(flame_end=301,out=421,remaining=0,rain_loss=0.)
        @test (open.rain_loss>0)==(rate>0)
        println((;rain_mm_h=rate,open,covered))
    end

    # Same rain and same original branch, different prior heat storage.
    for (warmup,lifetime) in ((0,1),(60,61),(120,120))
        h=deepcopy(fresh)
        LW.advance_fire!(h,warmup)
        LW.advance_fire!(h,600;rain_mm_h=16.)
        @test h.hot_s-warmup==lifetime && h.dry_wood>0
    end
    # Same initial heat as the established flame, but no fresh fuel.
    bed=LW.Hearth(fire.position...;ember_s=fire.ember_s)
    protected=deepcopy(bed)
    LW.advance_fire!(bed,100;rain_mm_h=16.)
    LW.advance_fire!(protected,100;rain_mm_h=16.,roofs)
    @test (bed.hot_s,protected.hot_s)==(21,61)

    # A change of cover stops further losses. Exposure too long leaves
    # unburned wood and clearing weather alone cannot re-ignite it.
    saved,quenched=deepcopy(fire),deepcopy(fire)
    @test LW.advance_fire!(saved,120;rain_mm_h=16.)==:flame
    @test LW.fire_reserve_s(saved)==1.
    @test LW.advance_fire!(saved,180;rain_mm_h=16.,roofs)==:flame
    @test LW.fire_reserve_s(saved)==61.
    @test LW.advance_fire!(quenched,121;rain_mm_h=16.)==:out
    @test LW.advance_fire!(quenched,600)==:out
    @test quenched.dry_wood==180 && quenched.hot_s==121
    @test LW.collect_ash!(quenched)==2 && LW.collect_ash!(quenched)==0

    # Drying cannot borrow heat beyond extinction. A later dry interval
    # never credits a cold bed with hot seconds.
    piece=LW.tree_parts(trees,branch.id,:branch,day)[2]
    wet=deepcopy(fire)
    @test LW.feed_branch!(wet,trees,piece,day;moisture=1.)
    @test LW.advance_fire!(wet,600;rho=:low,rain_mm_h=32.)==:out
    water=LW.fire_water(wet)
    @test wet.hot_s==81 && water.supplied>water.retained>0
    @test LW.advance_fire!(wet,900)==:out && LW.fire_water(wet)==water

    # Equal results at all requested resolutions, from single ticks, stable
    # windows or a single call. Include fractional losses and the cap.
    for rate in (0.,2.5,7.9,8.,8.01,10.75,16.,1e10)
        ticks=deepcopy(fire)
        first_s=fire.now_s
        timeline=map(first_s:600) do t
            LW.advance_fire!(ticks,t;rain_mm_h=rate)
        end
        for rho in (:auto,:low,:medium,:high)
            h=deepcopy(fire)
            while h.now_s<600
                w=LW.fire_window(h,600;rho,rain_mm_h=rate)
                @test h.now_s<w.end_s<=600
                @test all(==(w.phase),@view timeline[h.now_s-first_s+1:w.end_s-first_s])
                LW.advance_fire!(h,w.end_s;rho,rain_mm_h=rate)
                @test LW.fire_phase(h)==timeline[h.now_s-first_s+1]
            end
            bulk=deepcopy(fire)
            LW.advance_fire!(bulk,600;rho,rain_mm_h=rate)
            state(f)=(f.hot_s,LW.fire_reserve_s(f),LW.fire_balance(f))
            @test state(bulk)==state(h)==state(ticks)
        end
    end

    # When rain stops, the partial tick survives until saturation. A dry
    # preview must agree with the actual heat stage at the roast boundary.
    partial=deepcopy(fire)
    LW.advance_fire!(partial,61;rain_mm_h=10.)
    @test LW.fire_reserve_s(partial)==60.75
    LW.advance_fire!(partial,120)
    @test LW.fire_reserve_s(partial)==119.75
    LW.advance_fire!(partial,121)
    @test LW.fire_reserve_s(partial)==120.
    h=LW.Hearth(0.,0.;ember_s=31)
    @test LW.advance_fire!(h,1;rain_mm_h=2.)==:faint
    @test LW.fire_reserve_s(h)==29.75
    h=rain_roundtrip(h)
    @test LW.dry_fire_signal(h,1).phase==:faint
    receiver=LW.Hearth(0.,0.;now_s=1)
    @test !LW.share_embers!(h,receiver,30)
    @test LW.share_embers!(h,receiver,29)
    @test LW.fire_reserve_s(h)==.75 && LW.fire_reserve_s(receiver)==29
    @test LW.advance_fire!(h,2)==:out && LW.fire_reserve_s(h)==0
    for rate in (-1.,Inf,NaN)
        @test_throws ArgumentError LW.advance_fire!(fire,120;rain_mm_h=rate,roofs)
        @test_throws ArgumentError LW.fire_window(fire,120;rain_mm_h=rate)
    end
    @test fire.now_s==60 && LW.fire_reserve_s(fire)==61.
end

@testset "Fire heat balance in rain with and without a roof" begin
    rain_fire_checks()
end
