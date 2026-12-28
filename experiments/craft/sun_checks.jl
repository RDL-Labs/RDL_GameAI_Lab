# The probe supplies a chance to look up. No time, bearing or new drying
# rule is assigned to the observer. Use the same island as the branch trials.
include("rain_shelter_checks.jl")

@testset "One sun on the shared LW clock" begin
    clock=LW.native_clock()
    night=clock.phase_boundaries_us[3]
    third=night÷3
    for (us,position) in ((0,:east_low),(third-1,:east_low),(third,:high),
                          (2third-1,:high),(2third,:west_low),(night-1,:west_low),
                          (night,:below_horizon),(clock.day_us-1,:below_horizon),
                          (clock.day_us,:east_low))
        stamp=LW.lw_tick_time(clock,us,0)
        @test LW.sun_state(clock,us)==(;day=stamp.world_day,position)
        @test (position==:below_horizon)==iszero(stamp.illumination)
    end
    @test LW.sun_state((day_us=3,phase_boundaries_us=(0,0,0,3)),0).position==:below_horizon
    @test LW.sun_state((day_us=3,phase_boundaries_us=(0,0,3,3)),2).position==:west_low
    @test_throws ArgumentError LW.sun_state(clock,-1)
    @test only(LW.hearth_uses(:sun)).gives==(:direct_sunlight,)
    @test only(LW.hearth_uses(:direct_sunlight)).gives==(:faster_drying,)
    @test LW.Moisture.exposure(1;sun=true)>LW.Moisture.exposure(1)
end

@testset "Visible sun without clock or compass information" begin
    (;island,world,district,obstacles)=branch_rain_fixture()
    home=LW.ISLAND_DISTRICT.local_home
    roofs=LW.personal_houses((;home,personal_houses=true,landscape=district,obstacles,food=[]),[LW.IDS[1]])
    house=only(roofs)
    b=LW.IDS[2]
    observer=(positions=Dict(b=>(house.x,house.z)),)
    cell=LW.island_cell_from_district(district,observer.positions[b])
    surface=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=136,weather_seed=WetIsland.ISLAND_WATER.seed,moving_clouds=true))
    clock=LW.native_clock()
    night=clock.phase_boundaries_us[3]
    start_us()=(surface.day-1)*clock.day_us
    see(us;cover=())=LW.island_sun_view(surface,district,observer,b,clock,start_us()+us;
        sky_visible=true,roofs=cover)
    branch_sky!(surface,cell)
    before=deepcopy(surface.vegetation.clouds)
    morning,noon,evening,dark=map(see,(0,night÷2,night-1,night))
    @test morning==evening==(;actor=b,day=surface.day,cue=:low_sun)
    @test noon==(;actor=b,day=surface.day,cue=:high_sun)
    @test dark==see(night÷2;cover=roofs)==(;actor=b,day=surface.day,cue=nothing)
    @test LW.island_sun_view(surface,district,observer,b,clock,start_us())==dark
    @test_throws ArgumentError see(clock.day_us)
    @test before.active==surface.vegetation.clouds.active
    @test before.motion_rng==surface.vegetation.clouds.motion_rng
    for rain in (0.,16.)
        branch_sky!(surface,cell;rain,shade=1.)
        @test LW.sun_state(clock,start_us()+night÷2).position==:high
        @test see(night÷2).cue===nothing
    end
    println((;morning,noon,evening,dark))
end
