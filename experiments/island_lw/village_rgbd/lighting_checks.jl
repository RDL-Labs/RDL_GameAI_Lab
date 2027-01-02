# CPU optics regressions. No Godot or OpenCL process required.
using Test
include("village.jl")

mutable struct TestClockEye
    lighting::Any
end

@testset "Temporary village wait follows the LW night, including the next dawn" begin
    clock=(day_us=18_000_000,phase_boundaries_us=(1_000_000,9_000_000,12_000_000,18_000_000))
    for day in 0:1, (sec,expected) in ((0,false),(11,false),(12,true),(17,true),(18,false))
        tick=LW.lw_tick_time(clock,day*clock.day_us+sec*1_000_000,0)
        @test LW.configured_village_night_wait(tick.phase;enabled=true)==expected
        @test !LW.configured_village_night_wait(tick.phase)
    end
    plan=LW.configured_village_wait_plan()
    @test plan["action"]=="rest" && plan["configured_rule"]=="night_wait"
    @test plan["configured_observation"] && plan["selection_mode"]=="configured"
end

@testset "One solar clock and a shadowed night exposure" begin
    clock=(day_us=18_000_000,phase_boundaries_us=(1_000_000,9_000_000,12_000_000,18_000_000))
    camera=TestClockEye(nothing)
    home=(0.,6.)
    lamp=(x=0.,z=6.,radius=.08,height=1.4,light_source=.04,solid=false)
    wall=(x=0.,z=4.5,radius=.4,height=2.,solid=true)
    lit=LW.prepare_local_lighting([lamp])
    blocked=LW.prepare_local_lighting([lamp,wall])
    state(t;field=lit,mode=:all)=VillageLight.sync!(camera,clock,t,field,[lamp],home;mode)
    @test [state(t*1_000_000).sky.phase for t in (0,4,8,12,18)]==
        [:east_low,:high,:west_low,:below_horizon,:east_low]
    @test !state(11_999_999).sky.dark && state(12_000_000).sky.dark
    @test state(12_000_001)===state(12_000_000)
    @test LW.local_illumination(blocked,(0.,3.),0.)==0
    @test LW.local_illumination(lit,(0.,3.),0.)>0
    # Include negative cells, disc edges, a light in a corner, overlapping
    # emitters, and a wall whose shadow covers only part of a tile.
    other=merge(lamp,(x=-2.25,z=3.125))
    field=LW.prepare_local_lighting([lamp,wall,other,merge(wall,(x=-1.3,z=3.))])
    tiles=VillageLight.light_tiles(field)
    @test all(Iterators.product(-7:.125:4, -1:.125:10)) do p
        tile=get(tiles,floor.(Int,p),nothing)
        LW.local_illumination(tile,p,0.)==LW.local_illumination(field,p,0.)
    end
    # A pixel three LW ahead is outside unaided night range. The test
    # source and occluder are behind it, not on the viewing segment.
    function sample(s,d;offset=(0,0))
        image=(rgb=fill(GroveEye.GRASS,32,64),depth=fill(Float32(d),32,64))
        VillageLight.expose(s,image,(0.,0.),0.,0.,60.,offset)
    end
    noon=sample(state(5_000_000),3)
    night=sample(state(12_000_000),3)
    shadow=sample(state(12_000_000;field=blocked),3)
    dark=sample(state(12_000_000;mode=:off),3)
    @test noon.depth[16,32]==night.depth[16,32]==3
    @test shadow.depth[16,32]==dark.depth[16,32]==0
    @test shadow.rgb[16,32]==dark.rgb[16,32]==0
    @test night.light_rgb[16,32]!=noon.light_rgb[16,32]
    @test sample(state(12_000_000),3;offset=(80,0)).depth[16,32]==0
    @test all(iszero,dark.depth)
    near=sample(state(12_000_000;mode=:off),.45)
    @test near.depth[16,32]>0 && near.rgb[16,32]==VillageLight.SHAPE_ONLY
    # Same pose, no fires. Two identical phases at noon and a direct
    # night-to-night jump must use absolute world time without a second clock.
    night_at(d)=state((d-1)*clock.day_us+12_000_000;mode=:off)
    @test [night_at(d).sky.fraction for d in (1,8,15,22,29)]==[0.,.5,1.,.5,0.]
    @test issorted([night_at(d).sky.unaided for d in 1:15])
    @test issorted([night_at(d).sky.unaided for d in 15:29];rev=true)
    @test night_at(1).sky==night_at(29).sky
    @test night_at(15).sky.unaided≈LW.AmbientVision.range_factor(:human,0.)
    @test night_at(8).sky.sky==night_at(22).sky.sky
    @test night_at(8).sky.age!=night_at(22).sky.age
    @test VillageLight.daylight(:high,1)==VillageLight.daylight(:high,15)
    @test [sample(night_at(d),1.).depth[16,32] for d in (1,8,15)]==[0.,1.,1.]
    @test [sample(night_at(d),2.).depth[16,32] for d in (1,8,15)]==[0.,0.,2.]
    @test [sample(night_at(d),.45).rgb[16,32] for d in (1,8,15)]==
        [VillageLight.SHAPE_ONLY,VillageLight.SHAPE_ONLY,GroveEye.GRASS]
    @test sample(night_at(1),.1).rgb[16,32]==GroveEye.GRASS
    @test sample(night_at(1),1).light_rgb[16,32]==night_at(1).sky.sky
    @test sample(night_at(15),1).light_rgb[16,32]!=night_at(15).sky.sky
    obs=GroveEye.decode((dark,dark))
    @test all(s->s["status"]=="unknown",GroveEye.lateral(obs,"dark")["samples"])
    @test GroveEye.edibles!(GroveEye.Tracks(),obs,(0.,0.),0.).coverage=="partial"
    @test GroveEye.camp(obs)===nothing
    @test isempty(GroveEye.social(obs,"npc_a",0)["peers"])
end

@testset "A torch can be a beacon without becoming the hearth or another resident" begin
    rgb=fill(UInt32(0),32,64)
    depth=zeros(Float32,32,64)
    rgb[1,32]=GroveEye.TORCH_FLAME
    depth[1,32]=3
    image=(;rgb,depth,dark=true)
    obs=GroveEye.decode((image,image))
    @test length(GroveEye.features(obs,"light",false)["lights"])==2
    @test GroveEye.camp(obs)===nothing && isempty(obs.clusters)
    @test isempty(GroveEye.social(obs,"npc_b",0)["peers"])
end
